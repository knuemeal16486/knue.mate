// 캠퍼스맵 검색어 해석: 건물 약칭과 "자연관 302호" 같은 강의실 검색.
import '../../building_data.dart';
import 'building_levels.dart';

/// 학생들이 부르는 건물 약칭(사용자가 알려 준 것, 2026-12-18). 건물의 shortName 외에 더 찾히게 할 이름.
/// '학관'은 제1·제2학생회관 둘 다를 부른다.
const kBuildingAliases = <String, List<String>>{
  '자연과학관': ['자연관', '자관'],
  '종합교육관': ['종교관'],
  '제1학생회관': ['학관', '학생회관'],
  '제2학생회관': ['학관', '학생회관'],
  '교양학관': ['교양관'],
  '인문과학관': ['인문관'],
  '응용과학관': ['응용관', '응관'],
  '융합과학관': ['융합관'],
};

String _norm(String s) => s.replaceAll(RegExp(r'[\s-]+'), '').toLowerCase();

/// 건물을 부르는 모든 이름(공식 이름·shortName·약칭).
Set<String> buildingNamesOf(BuildingData b) => {
  b.name,
  if (b.shortName.isNotEmpty) b.shortName,
  ...?kBuildingAliases[b.name],
};

/// 검색어가 이 건물의 이름·약칭 중 하나에 들어 있나.
bool buildingMatchesQuery(BuildingData b, String query) {
  final q = _norm(query);
  return q.isNotEmpty && buildingNamesOf(b).any((n) => _norm(n).contains(q));
}

/// 호실 번호로 층을 짐작한다: '440' → 4, '1103' → 11, 'B104' → -1(지하 1층). 숫자로 시작하지 않으면 null.
int? floorFromRoom(String room) {
  final m = RegExp(r'^(B?)(\d{2,4})', caseSensitive: false).firstMatch(room.trim());
  if (m == null) return null;
  final n = int.parse(m[2]!);
  if (m[1]!.isNotEmpty) return -(n >= 100 ? n ~/ 100 : n);
  return n ~/ 100 == 0 ? null : n ~/ 100;
}

/// "자연관 302호"를 푼 결과. [floor]는 건물 안내 자료의 층 값(자료에 그 층이 없으면 짐작한 층 번호),
/// [room]은 자료의 호실 글자(없으면 '302호'), [known]은 자료에 그 호실이 있었는지.
class RoomQueryHit {
  final BuildingData building;
  final dynamic floor;
  final String room;
  final bool known;
  const RoomQueryHit(this.building, this.floor, this.room, {required this.known});
}

// 건물 + 호실(지하는 B) + 꼬리(-N). 꼬리는 포털 표기의 분반('자연과학관-440-0')이거나 실제 호실의 일부('505-1')다.
// 예: '자연관 302호', '자연관302', '자연과학관-440-0', '도서관 B104', '종교관 505-1'.
final _roomQuery = RegExp(r'^(.*?\D)[\s-]*(B?\d{2,4})\s*호?(?:-(\d+))?$', caseSensitive: false);

/// 검색어가 "건물 + 호실"이면 그 건물·층. 건물 이름이 정확히 맞는 것을 먼저 보고, 없으면 일부만 맞는 것.
List<RoomQueryHit> parseRoomQuery(String query, List<BuildingData> buildings) {
  final m = _roomQuery.firstMatch(query.trim());
  if (m == null) return const [];
  final part = _norm(m[1]!);
  final number = m[2]!.toUpperCase();
  if (part.isEmpty) return const [];
  var hits = buildings.where((b) => buildingNamesOf(b).any((n) => _norm(n) == part)).toList();
  if (hits.isEmpty) hits = buildings.where((b) => buildingMatchesQuery(b, part)).toList();
  final tail = m[3];
  return [
    for (final b in hits) ?_roomIn(b, number, tail),
  ];
}

RoomQueryHit? _roomIn(BuildingData b, String number, String? tail) {
  // '505-1'이 실제 방이면 그 방, 아니면 꼬리를 분반으로 보고 '505'.
  for (final want in [if (tail != null) '$number-$tail', number]) {
    for (final f in b.floors) {
      for (final r in f.rooms) {
        final token = r.trim().split(RegExp(r'\s+')).first.replaceAll('호', '').toUpperCase();
        if (token == want) return RoomQueryHit(b, f.floor, r, known: true);
      }
    }
  }
  final level = floorFromRoom(number);
  if (level == null) return null;
  final floor = b.floors.where((f) => parseLevelNumber(f.floor) == level).firstOrNull?.floor;
  return RoomQueryHit(b, floor ?? level, '$number호', known: false);
}
