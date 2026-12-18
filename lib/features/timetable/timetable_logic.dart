// 내 시간표의 순수 함수 — 테스트 대상(test/timetable_logic_test.dart).
import '../../building_data.dart';
import '../map/building_levels.dart';
import 'timetable_model.dart';

const kWeekdayNames = ['월', '화', '수', '목', '금', '토'];

String hhmm(int min) => '${min ~/ 60}:${(min % 60).toString().padLeft(2, '0')}';

/// 격자 왼쪽 시각 글자. 학생들이 보던 에브리타임처럼 12시간(13시 → '1').
String hourLabel(int h) => '${h > 12 ? h - 12 : h}';

/// 호실 번호로 층을 짐작한다: '440' → 4, '1103' → 11. 숫자로 시작하지 않으면 null.
int? floorFromRoom(String room) {
  final m = RegExp(r'^(\d{3,4})').firstMatch(room.trim());
  if (m == null) return null;
  final n = int.parse(m[1]!);
  return n ~/ 100 == 0 ? null : n ~/ 100;
}

/// 다음(또는 지금 하는) 수업.
class NextClass {
  final TimetableCourse course;
  final ClassSlot slot;
  final DateTime start, end;
  final bool ongoing;
  const NextClass(this.course, this.slot, this.start, this.end, {required this.ongoing});
}

/// 지금 하는 수업이 있으면 그것, 없으면 앞으로 가장 먼저 시작하는 수업(일주일 안).
/// 끝나는 분은 지난 수업으로 본다.
NextClass? nextClass(List<TimetableCourse> courses, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  NextClass? best;
  for (var offset = 0; offset <= 7; offset++) {
    final day = DateTime(today.year, today.month, today.day + offset);
    for (final c in courses) {
      for (final s in c.slots) {
        if (s.weekday != day.weekday) continue;
        final start = day.add(Duration(minutes: s.startMin));
        final end = day.add(Duration(minutes: s.endMin));
        if (!end.isAfter(now)) continue;
        if (best == null || start.isBefore(best.start)) {
          best = NextClass(c, s, start, end, ongoing: !now.isBefore(start));
        }
      }
    }
    if (best != null) return best;
  }
  return null;
}

/// 홈 카드의 때 글자: '수업 중 · 32분 남음', '25분 뒤 · 10:30', '오늘 13:00', '내일 9:00', '금요일 10:30'.
String nextClassWhen(NextClass n, DateTime now) {
  if (n.ongoing) return '수업 중 · ${n.end.difference(now).inMinutes}분 남음';
  final at = hhmm(n.start.hour * 60 + n.start.minute);
  final today = DateTime(now.year, now.month, now.day);
  final days = DateTime(n.start.year, n.start.month, n.start.day).difference(today).inDays;
  if (days == 0) {
    final left = n.start.difference(now).inMinutes;
    return left <= 60 ? '$left분 뒤 · $at' : '오늘 $at';
  }
  if (days == 1) return '내일 $at';
  return '${kWeekdayNames[n.start.weekday - 1]}요일 $at';
}

/// 층 값 → '3층' · '지하 1층'. 못 읽으면 null.
String? floorLabel(dynamic floor) {
  final n = parseLevelNumber(floor);
  if (n == null) return null;
  return n > 0 ? '$n층' : '지하 ${-n}층';
}

/// '자연과학관 3층 302호'. 아는 것만 잇는다.
String slotPlace(ClassSlot s) => [
  if (s.buildingName != null) s.buildingName!,
  if (s.buildingName != null) ?floorLabel(s.floor),
  if (s.room != null && s.room!.trim().isNotEmpty) s.room!.trim(),
].join(' ');

bool slotsOverlap(ClassSlot a, ClassSlot b) =>
    a.weekday == b.weekday && a.startMin < b.endMin && b.startMin < a.endMin;

/// [draft]와 시간이 겹치는 저장된 과목(같은 과목 자신은 뺀다).
List<TimetableCourse> overlapsIn(List<TimetableCourse> saved, TimetableCourse draft) => [
  for (final c in saved)
    if (c.id != draft.id && c.slots.any((s) => draft.slots.any((d) => slotsOverlap(s, d)))) c,
];

/// 주간 격자의 범위: 월~금(토요일 수업이 있으면 토까지), 9~18시를 기본으로 수업에 맞춰 늘인다.
({int days, int startHour, int endHour}) layoutWeek(List<TimetableCourse> courses) {
  var days = 5, start = 9, end = 18;
  for (final c in courses) {
    for (final s in c.slots) {
      if (s.weekday == 6) days = 6;
      if (s.startMin ~/ 60 < start) start = s.startMin ~/ 60;
      final e = (s.endMin + 59) ~/ 60;
      if (e > end) end = e;
    }
  }
  return (days: days, startHour: start, endHour: end);
}

/// 건물 안내 자료의 호실 중 [query](호실 글자나 층)가 든 것. 비었으면 전부.
/// 캠퍼스맵 장소 탭의 강의실 검색과 같은 규칙이다.
List<Map<String, dynamic>> roomCandidates(BuildingData building, String query) {
  final q = query.trim().toLowerCase();
  return [
    for (final f in building.floors)
      for (final room in f.rooms)
        if (q.isEmpty || room.toLowerCase().contains(q) || f.floor.toString().contains(q))
          {'floor': f.floor, 'room': room},
  ];
}

/// 과목 이름 자동완성. 띄어쓰기는 무시하고, 앞부분이 맞는 이름을 먼저, 가나다순으로 [limit]개.
List<String> courseNameCandidates(Iterable<String> names, String query, {int limit = 8}) {
  final q = query.replaceAll(' ', '');
  if (q.isEmpty) return const [];
  final hits = {
    for (final n in names)
      if (n.replaceAll(' ', '').contains(q)) n,
  }.toList()
    ..sort((a, b) {
      final pa = a.replaceAll(' ', '').startsWith(q) ? 0 : 1;
      final pb = b.replaceAll(' ', '').startsWith(q) ? 0 : 1;
      return pa != pb ? pa - pb : a.compareTo(b);
    });
  return hits.take(limit).toList();
}
