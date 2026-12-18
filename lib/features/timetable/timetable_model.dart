// 내 시간표 자료. 기기에만 둔다(학교 서버·Firestore 요청 없음).
// 설계: docs/superpowers/specs/2026-12-18-my-timetable-design.md
import 'dart:convert';

/// 수업 한 번(요일·시각·강의실). 한 과목이 요일마다 다른 강의실을 쓸 수 있어 여기 둔다.
class ClassSlot {
  final int weekday; // 1(월)..6(토)
  final int startMin; // 자정부터 분. 9:00 = 540
  final int endMin;

  /// 건물 안내 자료(BuildingData.name)의 이름. 지도에서 그 건물을 연다.
  final String? buildingName;

  /// 그 자료의 층 값(FloorData.floor) — 자료에서 고른 호실일 때만.
  final dynamic floor;

  /// 호실 글자. 자료에 없는 호실은 글자만 있다.
  final String? room;

  const ClassSlot({
    required this.weekday,
    required this.startMin,
    required this.endMin,
    this.buildingName,
    this.floor,
    this.room,
  });

  bool get isValid => weekday >= 1 && weekday <= 6 && startMin >= 0 && endMin <= 24 * 60 && startMin < endMin;

  Map<String, dynamic> toJson() => {
    'd': weekday,
    's': startMin,
    'e': endMin,
    if (buildingName != null) 'b': buildingName,
    if (floor != null) 'f': floor,
    if (room != null) 'r': room,
  };

  static ClassSlot? fromJson(Object? v) {
    if (v is! Map) return null;
    final d = v['d'], s = v['s'], e = v['e'], f = v['f'];
    if (d is! int || s is! int || e is! int) return null;
    final slot = ClassSlot(
      weekday: d,
      startMin: s,
      endMin: e,
      buildingName: v['b'] is String ? v['b'] as String : null,
      floor: f is int || f is String ? f : null,
      room: v['r'] is String ? v['r'] as String : null,
    );
    return slot.isValid ? slot : null;
  }
}

class TimetableCourse {
  final String id;
  final String name;
  final String? professor;
  final int colorIndex; // 0..7
  final List<ClassSlot> slots;

  const TimetableCourse({
    required this.id,
    required this.name,
    this.professor,
    required this.colorIndex,
    required this.slots,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (professor != null) 'prof': professor,
    'color': colorIndex,
    'slots': [for (final s in slots) s.toJson()],
  };

  static TimetableCourse? fromJson(Object? v) {
    if (v is! Map) return null;
    final id = v['id'], name = v['name'], color = v['color'], slots = v['slots'];
    if (id is! String || name is! String || name.trim().isEmpty || slots is! List) return null;
    final parsed = [for (final s in slots) ?ClassSlot.fromJson(s)];
    if (parsed.isEmpty) return null;
    return TimetableCourse(
      id: id,
      name: name,
      professor: v['prof'] is String ? v['prof'] as String : null,
      colorIndex: color is int ? color % 8 : 0,
      slots: parsed,
    );
  }
}

String encodeTimetable(List<TimetableCourse> courses) =>
    jsonEncode({'v': 1, 'courses': [for (final c in courses) c.toJson()]});

/// 깨진 값은 빈 시간표, 잘못된 과목·시간 줄은 그것만 버린다.
List<TimetableCourse> decodeTimetable(String? raw) {
  if (raw == null) return const [];
  try {
    final j = jsonDecode(raw);
    if (j is! Map || j['courses'] is! List) return const [];
    return [for (final c in j['courses'] as List) ?TimetableCourse.fromJson(c)];
  } on FormatException {
    return const [];
  }
}
