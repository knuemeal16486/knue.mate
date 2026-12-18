// 내 시간표를 기기에 둔다. 설정 초기화(kSettingKeys)에 넣지 않는다 — 초기화에도 남는다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'timetable_model.dart';

const kTimetableKey = 'my_timetable_v1';

/// 시간표가 비었을 때 홈에 뜨는 안내를 닫았는지.
const kTimetableHintDismissedKey = 'timetable_home_hint_dismissed';

class TimetableStore {
  TimetableStore._();

  /// 지금 시간표. [load] 전에는 빈 목록.
  static final ValueNotifier<List<TimetableCourse>> courses = ValueNotifier(const []);
  static final ValueNotifier<bool> hintDismissed = ValueNotifier(false);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    courses.value = decodeTimetable(prefs.getString(kTimetableKey));
    hintDismissed.value = prefs.getBool(kTimetableHintDismissedKey) ?? false;
    _loaded = true;
  }

  static Future<void> save(List<TimetableCourse> next) async {
    courses.value = List.unmodifiable(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kTimetableKey, encodeTimetable(next));
  }

  /// 같은 id면 바꾸고, 없으면 더한다.
  static Future<void> upsert(TimetableCourse c) => save([
    for (final x in courses.value)
      if (x.id != c.id) x,
    c,
  ]);

  static Future<void> remove(String id) => save([
    for (final x in courses.value)
      if (x.id != id) x,
  ]);

  static Future<void> dismissHint() async {
    hintDismissed.value = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kTimetableHintDismissedKey, true);
  }

  /// 새 과목의 색: 쓰지 않은 색 중 첫 번째(다 쓰면 개수 순서대로).
  static int nextColorIndex() {
    final used = {for (final c in courses.value) c.colorIndex};
    for (var i = 0; i < 8; i++) {
      if (!used.contains(i)) return i;
    }
    return courses.value.length % 8;
  }

  @visibleForTesting
  static void debugReset() {
    courses.value = const [];
    hintDismissed.value = false;
    _loaded = false;
    _courseNames = null;
  }

  static List<String>? _courseNames;

  /// 교육과정 자료에 나오는 과목 이름 전부(자동완성·캡처 이름 맞추기용, 한 번만 읽는다).
  /// 학과·교직 과목(assets/academic/courses.json)에 교양 과목(liberal_courses.json)을 더한다.
  static Future<List<String>> courseNames(AssetBundle bundle) async {
    final cached = _courseNames;
    if (cached != null) return cached;
    final raw = await bundle.loadString('assets/academic/courses.json');
    String? liberal;
    try {
      liberal = await bundle.loadString(kLiberalCoursesAsset);
    } catch (_) {
      liberal = null; // 교양 목록이 없어도 학과 과목만으로 돈다.
    }
    final names = await compute(_allNames, (raw, liberal));
    return _courseNames = names;
  }
}

const kLiberalCoursesAsset = 'assets/academic/liberal_courses.json';

List<String> _allNames((String, String?) raws) {
  final out = {..._namesFrom(raws.$1), ...liberalNamesFrom(raws.$2 ?? '')};
  return out.toList()..sort();
}

/// 교양 과목 파일(`{schema: 1, names: [...]}`)의 이름. 형식이 틀리면 빈 목록.
@visibleForTesting
List<String> liberalNamesFrom(String raw) {
  final v = _decode(raw);
  if (v is! Map || v['schema'] != 1) return const [];
  final names = v['names'];
  if (names is! List) return const [];
  return [
    for (final n in names)
      if (n is String && n.trim().isNotEmpty) n.trim(),
  ];
}

List<String> _namesFrom(String raw) {
  final out = <String>{};
  void walk(Object? v) {
    if (v is Map) {
      final n = v['name'];
      if (n is String && v.containsKey('credits')) out.add(n);
      v.values.forEach(walk);
    } else if (v is List) {
      v.forEach(walk);
    }
  }

  walk(_decode(raw));
  return out.toList()..sort();
}

Object? _decode(String raw) {
  try {
    return jsonDecode(raw);
  } on FormatException {
    return null;
  }
}
