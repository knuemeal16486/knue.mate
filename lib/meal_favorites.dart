// 좋아하는 메뉴 알림(2026-12-13). 이번 주 식단에서 사용자가 고른 메뉴가 나오는 끼니의
// 30분 전에 한 번 더 알린다. 식단 알림(ID 300~341)과 따로 간다.
//
// 학교 서버는 새로 두드리지 않는다 — 이미 받아 둔 식단 캐시([MealCache])만 읽는다.
// 메뉴 목록·알림 시각은 순수 함수로 두고 test/meal_favorites_test.dart가 고정한다.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';
import 'meal_api.dart' show dietMondayOf;

const String kMealFavoritesKey = 'meal_favorite_menus';

/// 좋아하는 메뉴 알림 ID 범위. 식단 알림(300~341)·버스 알람(1000 이상)과 겹치지 않는다.
const int kFavoriteAlertIdBase = 200;
const int kFavoriteAlertMax = 100;

/// 끼니 시작 몇 분 전에 알릴지.
const Duration kFavoriteAlertLead = Duration(minutes: 30);

/// 메뉴 이름을 비교용으로 다듬는다(앞뒤·가운데 공백 정리).
String normalizeMenu(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

/// 식단 캐시의 한 끼니 메뉴. Firestore 쪽 키(조식·중식·석식)도 받는다.
List<String> menusOf(Map<String, dynamic>? meals, MealType type) {
  if (meals == null) return const [];
  final keys = switch (type) {
    MealType.breakfast => ['breakfast', '아침', '조식'],
    MealType.lunch => ['lunch', '점심', '중식'],
    MealType.dinner => ['dinner', '저녁', '석식'],
  };
  for (final k in keys) {
    final v = meals[k];
    if (v is List) {
      return [
        for (final e in v)
          if (normalizeMenu(e.toString()).isNotEmpty)
            normalizeMenu(e.toString()),
      ];
    }
  }
  return const [];
}

/// 날짜 하나의 식단: 어느 식당의 어느 날 메뉴인지.
typedef MealDay = ({
  MealSource source,
  DateTime date,
  Map<String, dynamic>? meals,
});

/// 주간 식단에서 메뉴 이름을 중복 없이 모은다(가나다순). 선택 목록을 만든다.
List<String> distinctMenus(Iterable<MealDay> days) {
  final set = <String>{};
  for (final d in days) {
    for (final t in MealType.values) {
      set.addAll(menusOf(d.meals, t));
    }
  }
  return set.toList()..sort();
}

class MealFavoriteHit {
  final MealSource source;
  final MealType type;
  final String menu;

  /// 알림이 울 시각(끼니 시작 - [kFavoriteAlertLead]).
  final DateTime at;
  const MealFavoriteHit({
    required this.source,
    required this.type,
    required this.menu,
    required this.at,
  });
}

/// "11:30 ~ 13:30"의 시작 시각을 그 날짜에 붙인다. 운영 안 하면 null.
DateTime? _startOf(DateTime date, MealSource source, MealType type) {
  final range = mealTimeRangeFor(type, source);
  if (range == null) return null;
  final hm = range.split('~').first.trim().split(':');
  return DateTime(
    date.year,
    date.month,
    date.day,
    int.parse(hm[0]),
    int.parse(hm[1]),
  );
}

/// 고른 메뉴가 나오는 끼니의 알림 목록. 지난 시각·중복은 뺀다. 순수 함수 — 테스트 대상.
List<MealFavoriteHit> favoriteHits({
  required Iterable<MealDay> days,
  required Set<String> favorites,
  required DateTime now,
  int max = kFavoriteAlertMax,
}) {
  final wanted = {for (final f in favorites) normalizeMenu(f)}..remove('');
  final out = <MealFavoriteHit>[];
  final seen = <String>{};
  for (final d in days) {
    for (final t in MealType.values) {
      final start = _startOf(d.date, d.source, t);
      if (start == null) continue;
      final at = start.subtract(kFavoriteAlertLead);
      if (!at.isAfter(now)) continue;
      for (final m in menusOf(d.meals, t)) {
        if (!wanted.contains(m)) continue;
        final key = '${d.source.name}|${t.name}|${d.date.toIso8601String()}|$m';
        if (!seen.add(key)) continue;
        out.add(MealFavoriteHit(source: d.source, type: t, menu: m, at: at));
      }
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.length > max ? out.sublist(0, max) : out;
}

/// 저장된 좋아하는 메뉴. 기기에만 둔다(설정 초기화에도 남는다 — bus 즐겨찾기와 같다).
class MealFavorites {
  MealFavorites._();

  /// 고른 메뉴가 바뀔 때마다 올라간다. 화면이 구독해 표시를 다시 그린다.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static Future<Set<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(kMealFavoritesKey) ?? const [];
    return {for (final s in list) normalizeMenu(s)}..remove('');
  }

  static Future<void> save(Set<String> menus) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = {for (final m in menus) normalizeMenu(m)}..remove('');
    await prefs.setStringList(kMealFavoritesKey, clean.toList()..sort());
    changes.value++;
    await rescheduleFavoriteAlerts();
  }
}

/// 한 달 중 고른 메뉴가 나오는 날(일 번호). 받아 둔 캐시만 읽는다.
Future<Set<int>> favoriteDaysInMonth(
  MealSource source,
  DateTime month,
  Set<String> favorites,
) async {
  final out = <int>{};
  if (favorites.isEmpty) return out;
  final days = DateUtils.getDaysInMonth(month.year, month.month);
  for (var d = 1; d <= days; d++) {
    final date = DateTime(month.year, month.month, d);
    final cached = await MealCache.load(date, source);
    final raw = cached?['meals'];
    final meals = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final hit = MealType.values.any(
      (t) => menusOf(meals, t).any(favorites.contains),
    );
    if (hit) out.add(d);
  }
  return out;
}

/// 이번 주(월~일) 두 식당의 캐시된 식단. 받아 둔 것만 읽는다 — 학교에 묻지 않는다.
Future<List<MealDay>> loadWeekDays({DateTime? now}) async {
  final today = now ?? DateTime.now();
  final monday = dietMondayOf(today);
  return _loadDays(monday, 7);
}

/// 오늘부터 7일(두 식당). 알림 예약용.
Future<List<MealDay>> _loadUpcomingDays(DateTime now) async {
  final today = DateTime(now.year, now.month, now.day);
  return _loadDays(today, 7);
}

Future<List<MealDay>> _loadDays(DateTime from, int count) async {
  final out = <MealDay>[];
  for (final source in MealSource.values) {
    for (var i = 0; i < count; i++) {
      final date = from.add(Duration(days: i));
      final cached = await MealCache.load(date, source);
      final meals = cached?['meals'];
      out.add((
        source: source,
        date: date,
        meals: meals is Map ? Map<String, dynamic>.from(meals) : null,
      ));
    }
  }
  return out;
}

/// 좋아하는 메뉴는 두 식당을 다 보는데 앱은 기본 식당만 받는다. 고른 것이 있으면 나머지도 받아 둔다.
/// 공용 문서부터 보고, 받아 둔 것이 하나도 없을 때만 학교에 묻는다.
Future<void> loadFavoriteMeals() async {
  if ((await MealFavorites.load()).isEmpty) return;
  for (final source in MealSource.values) {
    await fillUpcomingMeals(source);
    final day = getWidgetTargetDate(source);
    if (await MealCache.load(day, source) == null) {
      await fetchMealApi(day, source);
    }
  }
}

bool get _alertsSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// 좋아하는 메뉴 알림을 다시 짠다: 기존 것을 지우고, 받아 둔 7일 식단으로 새로 예약한다.
/// 식단 캐시가 바뀔 때·메뉴를 고쳤을 때 부른다.
Future<void> rescheduleFavoriteAlerts({DateTime? now}) async {
  if (!_alertsSupported) return;
  final at = now ?? DateTime.now();
  final service = NotificationService();
  for (var i = 0; i < kFavoriteAlertMax; i++) {
    await service.cancelAlarm(kFavoriteAlertIdBase + i);
  }
  final favorites = await MealFavorites.load();
  if (favorites.isEmpty) return;
  final days = await _loadUpcomingDays(at);
  final hits = favoriteHits(days: days, favorites: favorites, now: at);
  for (var i = 0; i < hits.length; i++) {
    final h = hits[i];
    await service.scheduleAlarm(
      id: kFavoriteAlertIdBase + i,
      title: '좋아하는 메뉴가 나와요 🍽️',
      body: '${h.source.shortLabel} ${h.type.label}: ${h.menu}',
      scheduledTime: h.at,
      daily: false,
    );
  }
}
