import '../../building_data.dart';

// 건물 안내 자료(층 글자 + 호실 목록)를 지도가 쓰는 층 목록으로 바꾼다.
// 자료의 층 글자는 건물마다 제각각이다: '3F', 3, 'B1', '12F (남자)', '본관 2F', 'R (B1)'.
// 못 읽는 줄은 뺀다 — 틀린 층을 칠하느니 안 보여 준다.

/// 한 층 안의 구역(기숙사 남/여, 음악관 본관/후관). 구역이 없으면 [name]이 null.
class LevelSection {
  final String? name;
  final List<String> rooms;
  const LevelSection(this.name, this.rooms);
}

class Level {
  /// 지상 1.., 지하 -1..
  final int number;
  final List<LevelSection> sections;
  const Level(this.number, this.sections);

  String get label => number > 0 ? '$number층' : '지하 ${-number}층';

  /// 층 줄의 칸 글자.
  String get short => number > 0 ? '$number' : 'B${-number}';

  bool get isEmpty => sections.every((s) => s.rooms.isEmpty);
}

class BuildingLevels {
  final int above, below;

  /// 위 → 아래: above..1, -1..-below. 자료에 없는 중간 층도 칸이 있다.
  final List<Level> levels;
  const BuildingLevels(this.above, this.below, this.levels);

  Level? byNumber(int number) {
    for (final l in levels) {
      if (l.number == number) return l;
    }
    return null;
  }
}

// 지하를 먼저 본다 — 'R (B1)'에는 지상 표기가 없지만, 순서를 지켜야 뜻이 분명하다.
final _below = RegExp(r'(?:B|지하)\s*(\d+)\s*층?', caseSensitive: false);
final _above = RegExp(r'(\d+)\s*(?:F|층)', caseSensitive: false);

/// 층 값 하나를 층 번호로. 못 읽으면 null. 지하는 음수.
int? parseLevelNumber(dynamic floor) {
  if (floor is int) return floor == 0 ? null : floor;
  if (floor == null) return null;
  final s = floor.toString().trim();
  final whole = int.tryParse(s);
  if (whole != null) return whole == 0 ? null : whole;
  final b = _below.firstMatch(s);
  if (b != null) {
    final n = int.parse(b.group(1)!);
    return n == 0 ? null : -n;
  }
  final a = _above.firstMatch(s);
  if (a != null) {
    final n = int.parse(a.group(1)!);
    return n == 0 ? null : n;
  }
  return null;
}

/// 층 글자에서 층 표기를 뺀 구역 이름. '12F (남자)' → '남자', '3F' → null.
String? levelSectionName(dynamic floor) {
  if (floor is! String) return null;
  final m = _below.firstMatch(floor) ?? _above.firstMatch(floor);
  if (m == null) return null;
  final rest = floor
      .replaceRange(m.start, m.end, ' ')
      .replaceAll(RegExp(r'[()\[\]]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return rest.isEmpty ? null : rest;
}

/// 건물 안내 자료의 층 목록. 지상층을 하나도 못 읽으면 null(층 높이를 정할 수 없다).
BuildingLevels? buildingLevels(BuildingData info) {
  final byNumber = <int, List<LevelSection>>{};
  var above = 0, below = 0;
  for (final f in info.floors) {
    final n = parseLevelNumber(f.floor);
    if (n == null) continue;
    if (n > above) above = n;
    if (-n > below) below = -n;
    final name = levelSectionName(f.floor);
    final sections = byNumber.putIfAbsent(n, () => []);
    final at = sections.indexWhere((s) => s.name == name);
    if (at < 0) {
      sections.add(LevelSection(name, [...f.rooms]));
    } else {
      sections[at] = LevelSection(name, [...sections[at].rooms, ...f.rooms]);
    }
  }
  if (above == 0) return null;
  return BuildingLevels(above, below, [
    for (var n = above; n >= 1; n--) Level(n, byNumber[n] ?? const []),
    for (var n = 1; n <= below; n++) Level(-n, byNumber[-n] ?? const []),
  ]);
}

/// 자료의 층 값([FloorData.floor])에 해당하는 층. 못 읽거나 없으면 null.
Level? levelOf(BuildingLevels levels, dynamic floor) {
  final n = parseLevelNumber(floor);
  return n == null ? null : levels.byNumber(n);
}
