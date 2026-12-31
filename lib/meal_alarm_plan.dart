// 식단 알림 시각표. 시각은 식당 운영 시간([mealTimeRangeFor])에서 나온다 —
// 시작 시각은 운영 시작, 마감 임박은 운영 종료 10분 전.
//
// 예전엔 매일 같은 시각에 반복했다(메뉴가 없는 날에도 울림). 이제는 받아 둔 7일 식단을
// 보고, 메뉴가 있는 끼니에만 그 날짜로 한 번씩 예약한다. 시작 알림에는 그날 메뉴를 붙인다.
// test/meal_alarm_plan_test.dart가 시각·문구 규칙을 고정한다.

import 'package:flutter/foundation.dart';

import 'constants.dart';
import 'meal_favorites.dart' show MealDay, menusOf;

class MealAlarmSlot {
  final int id;
  final int hour;
  final int minute;
  final String title;
  final String body;
  final MealType type;

  /// 마감 임박(운영 종료 10분 전)이면 true, 시작 알림이면 false.
  final bool closing;
  const MealAlarmSlot({
    required this.id,
    required this.hour,
    required this.minute,
    required this.title,
    required this.body,
    required this.type,
    required this.closing,
  });
}

/// 식당별 식단 알림 여섯 개(ID 1~6, 하루 기준 시각표). 교직원 식당은 조식을 운영하지 않아 ID 1·2가 없다.
List<MealAlarmSlot> mealAlarmPlan(MealSource source) {
  // 식당 이름은 MealSource에서 가져온다 — 문구에 직접 박아두면 출처가 바뀔 때 또 어긋난다.
  final name = source.shortLabel;
  if (source == MealSource.a) {
    return [
      MealAlarmSlot(
        id: 1,
        hour: 7,
        minute: 30,
        title: "$name 아침 식사 ☀️",
        body: "아침 식사가 시작되었습니다. 든든하게 챙겨 드세요!",
        type: MealType.breakfast,
        closing: false,
      ),
      MealAlarmSlot(
        id: 2,
        hour: 8,
        minute: 50,
        title: "$name 아침 마감 임박 ⏰",
        body: "10분 뒤 배식이 종료됩니다.",
        type: MealType.breakfast,
        closing: true,
      ),
      MealAlarmSlot(
        id: 3,
        hour: 11,
        minute: 30,
        title: "$name 점심 식사 🍽️",
        body: "맛있는 점심 시간입니다!",
        type: MealType.lunch,
        closing: false,
      ),
      MealAlarmSlot(
        id: 4,
        hour: 13,
        minute: 20,
        title: "$name 점심 마감 임박 🏃‍♂️",
        body: "10분 뒤 점심 식사가 종료됩니다.",
        type: MealType.lunch,
        closing: true,
      ),
      MealAlarmSlot(
        id: 5,
        hour: 17,
        minute: 30,
        title: "$name 저녁 식사 🌙",
        body: "저녁 식사가 준비되었습니다.",
        type: MealType.dinner,
        closing: false,
      ),
      MealAlarmSlot(
        id: 6,
        hour: 18,
        minute: 50,
        title: "$name 저녁 마감 임박 ⚠️",
        body: "10분 뒤 저녁 배식이 끝납니다.",
        type: MealType.dinner,
        closing: true,
      ),
    ];
  }
  return [
    MealAlarmSlot(
      id: 3,
      hour: 11,
      minute: 0,
      title: "$name 점심 시작 🍽️",
      body: "$name 점심 식사가 시작되었습니다!",
      type: MealType.lunch,
      closing: false,
    ),
    MealAlarmSlot(
      id: 4,
      hour: 13,
      minute: 50,
      title: "$name 점심 마감 임박 🏃‍♂️",
      body: "10분 뒤 식당이 문을 닫습니다.",
      type: MealType.lunch,
      closing: true,
    ),
    MealAlarmSlot(
      id: 5,
      hour: 17,
      minute: 0,
      title: "$name 저녁 시작 🌙",
      body: "$name 저녁 식사 시간입니다.",
      type: MealType.dinner,
      closing: false,
    ),
    MealAlarmSlot(
      id: 6,
      hour: 18,
      minute: 20,
      title: "$name 저녁 마감 임박 ⚠️",
      body: "10분 뒤 저녁 운영이 종료됩니다.",
      type: MealType.dinner,
      closing: true,
    ),
  ];
}

/// 한 번 예약할 식단 알림 하나(절대 시각).
class MealAlarmOccurrence {
  final int id;
  final DateTime at;
  final String title;
  final String body;
  const MealAlarmOccurrence({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
  });
}

/// 식단 알림 ID 범위: 7일 × 여섯 개 = 42개. 좋아하는 메뉴(200번대)·버스(1000번대)와 겹치지 않는다.
const int kMealWeekAlarmIdBase = 300;
const int kMealWeekAlarmIdCount = 42;

/// 식단 알림이 쓰는 번호 전부. 1~6은 예전 매일 반복 알림이다.
/// 끌 때 하나라도 빠지면 껐는데도 최대 7일 동안 알림이 온다.
final List<int> kMealAlarmIds = [
  1, 2, 3, 4, 5, 6, //
  for (var i = 0; i < kMealWeekAlarmIdCount; i++) kMealWeekAlarmIdBase + i,
];

/// 받아 둔 날짜별 식단으로 예약할 알림 목록. 메뉴가 없는 끼니는 건너뛰고, 지난 시각도 뺀다.
/// 순수 함수 — 테스트 대상. [days]는 오늘부터 최대 7일.
List<MealAlarmOccurrence> mealAlarmOccurrences({
  required MealSource source,
  required Iterable<MealDay> days,
  required DateTime now,
}) {
  final plan = mealAlarmPlan(source);
  final out = <MealAlarmOccurrence>[];
  var dayIndex = 0;
  for (final d in days) {
    if (dayIndex >= 7) break;
    final day = DateTime(d.date.year, d.date.month, d.date.day);
    for (final s in plan) {
      final menus = menusOf(d.meals, s.type);
      if (menus.isEmpty) continue;
      final at = DateTime(day.year, day.month, day.day, s.hour, s.minute);
      if (!at.isAfter(now)) continue;
      final body = s.closing
          ? s.body
          : '${s.body}\n오늘 메뉴: ${menus.take(4).join(', ')}';
      out.add(
        MealAlarmOccurrence(
          id: kMealWeekAlarmIdBase + dayIndex * 6 + (s.id - 1),
          at: at,
          title: s.title,
          body: body,
        ),
      );
    }
    dayIndex++;
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// 식단 알림을 다시 짠다: 예전 매일 반복 알림(1~6)과 이전 주 예약(300번대)을 지우고, 받아 둔 7일로 새로 예약한다.
/// 식단 캐시가 바뀔 때, 알림을 켤 때, 식당을 바꿀 때 부른다.
Future<void> rescheduleMealAlarms({
  required MealSource source,
  DateTime? now,
}) async {
  if (kIsWeb) return;
  final at = now ?? DateTime.now();
  final service = NotificationService();
  final exact = await service.exactAlarmsAllowed();
  await service.cancelMealAlarms();
  final today = DateTime(at.year, at.month, at.day);
  final days = <MealDay>[];
  for (var i = 0; i < 7; i++) {
    final date = today.add(Duration(days: i));
    final cached = await MealCache.load(date, source);
    final meals = cached?['meals'];
    days.add((
      source: source,
      date: date,
      meals: meals is Map ? Map<String, dynamic>.from(meals) : null,
    ));
  }
  for (final o in mealAlarmOccurrences(source: source, days: days, now: at)) {
    await service.scheduleAlarm(
      id: o.id,
      title: o.title,
      body: o.body,
      scheduledTime: o.at,
      daily: false,
      exact: exact,
    );
  }
}
