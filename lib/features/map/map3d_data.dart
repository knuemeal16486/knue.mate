/// 3D 캠퍼스맵(웹뷰)에 넘기는 자료와 주고받는 말. 순수 함수 — 화면·네트워크 없음.
///
/// 지도 묶음에는 건물 **모양만** 있고, 이름·호실·시세·연락처는 전부 여기서
/// 앱이 지금 가진 값으로 만들어 넘긴다. 그래서 시세 제보가 올라오거나 관리자가
/// 번호를 고치면 지도를 다시 만들지 않아도 바로 바뀌고, 집주인 번호가 웹에
/// 파일로 올라가지 않는다.
library;

import 'dart:convert';
import 'dart:ui' show Offset, Rect;

import '../../admin_staff_data.dart';
import '../../building_data.dart';
import '../../housing_iso.dart' show BaseBuilding;
import '../../housing_model.dart';
import '../../housing_service.dart';
import '../../housing_survey.dart';
import '../../korean_holidays.dart';
import 'building_levels.dart';
import 'campus_facilities_data.dart';
import 'facility_hours.dart';
import 'place_query.dart';
import 'walk_route.dart';

/// 지도 화면과 앱이 말을 맞춘 판 번호. 어느 한쪽 모양을 바꾸면 같이 올린다.
const int kMap3dFormat = 2;

/// 지도 묶음이 올라간 주소(끝에 `/`). 비어 있으면 3D 캠퍼스맵을 켜지 않고 기존
/// 3D 둘러보기를 쓴다 — 올릴 곳이 정해지기 전에 앱이 나가도 달라지는 게 없다.
/// `--dart-define=MAP3D_URL=https://…/map3d/2/`
const String kMap3dUrl = String.fromEnvironment('MAP3D_URL');

/// 자취방 한 동. [name]은 지도에 뜨는 이름표다.
Map<String, Object?> map3dHousing(
  BaseBuilding b, {
  required String name,
  required HousingBuildingOverride? edit,
  required HousingSummary? summary,
  required OneRoomName? known,
}) {
  final s = summary ?? HousingSummary.empty;
  final admin = parseContactPhones([edit?.landlordPhone, edit?.landlordPhone2]);
  final phones = effectiveLandlordPhones(
    admin: [edit?.landlordPhone, edit?.landlordPhone2],
    reported: s.publicContactPhones,
  );
  // 관리자가 고친 이름에는 준공 연도가 빠져 있기 쉽다. 원룸 사전에서 채운다.
  final listed = oneRoomByName(name);
  final road = [b.road, b.buildingNo].whereType<String>().join(' ').trim();
  final address = (edit?.address ?? '').trim();
  final noAddress = address.contains('없음'); // '주소 정보 없음'
  // 월세 0은 전세 제보다. 월세와 섞어 평균 내면 보증금이 부풀어서 따로 적는다.
  final monthly = [
    for (final r in s.reports)
      if (r.monthlyRent > 0) r,
  ];
  final m = monthly.length == s.reports.length
      ? s
      : HousingSummary.from(monthly);
  final prices = [
    for (final p in housingPricePoints(m, edit))
      [
        p.roomType?.label,
        p.deposit,
        p.monthlyRent,
        p.maintenanceKnown ? p.monthlyTotal - p.monthlyRent : null,
        if (!p.fromReports)
          0
        else if (p.roomType == null)
          m.reportCount
        else
          m.reports.where((r) => r.roomType == p.roomType).length,
        p.asOf,
      ],
  ];
  final jeonse = [
    for (final r in s.reports)
      if (r.monthlyRent <= 0)
        [r.deposit, [?r.roomType?.label, '학생 제보'].join(' · ')],
    for (final j in housingJeonseFor(name)) [j.deposit, j.note],
  ];
  final latest = s.latestReport;
  return _compact({
    'b': b.id,
    'n': name,
    'a': noAddress ? null : (address.isNotEmpty ? address : road),
    'y': edit?.builtYear ?? known?.builtYear ?? builtYearByName(name),
    'z': known?.zone.label,
    'note': known?.note ?? listed?.note,
    'fl': edit?.floors ?? (b.floors >= 3 ? b.floors : null),
    's': prices,
    'j': jeonse,
    if (s.hasData) 'sr': '${s.sourceLabel}${s.isThin ? ' · 참고용' : ''}',
    if (s.hasData && latest != null)
      'sd': '${latest.year}.${'${latest.month}'.padLeft(2, '0')}',
    'g': s.topFeatures,
    'x': s.topDrawbacks,
    'u': s.commonUtilities.toList(),
    'rv': s.recentReviews.take(3).toList(),
    'ph': phones,
    if (phones.isNotEmpty) 'pc': admin.isNotEmpty ? 1 : 0,
    // 지도 묶음에 없는 새 건물은 이 윤곽으로 세운다.
    'r': [
      for (final p in b.ring) [_m(p.dx), _m(p.dy)],
    ],
  });
}

/// 교내 건물 하나의 설명과 층별 호실.
Map<String, Object?> map3dCampus(BuildingData info) => _compact({
  'n': info.name,
  's': info.shortName,
  // 학생들이 부르는 줄임말. 지도 검색이 앱 검색과 같은 말로 찾게 한다.
  'al': kBuildingAliases[info.name],
  'd': info.description,
  'f': [
    for (final l in buildingLevels(info)?.levels ?? const <Level>[])
      if (l.sections.isNotEmpty)
        [
          l.number,
          [
            for (final s in l.sections) [s.name, s.rooms],
          ],
        ],
  ],
});

/// 편의시설 하나. 시간은 지도가 폰 시계로 "영업 중"을 계산하게 분 단위로 준다.
Map<String, Object?> map3dFacility(
  MapFacility f,
  DateTime now, {
  required bool vacation,
}) {
  final base = f.hours;
  final h = vacation ? (base?.vacation ?? base) : base;
  final at = lonLatToHousingWorld(f.position.longitude, f.position.latitude);
  final weekendOff =
      h != null &&
      h.byWeekday.length == 2 &&
      (h.byWeekday[DateTime.saturday]?.isEmpty ?? false) &&
      (h.byWeekday[DateTime.sunday]?.isEmpty ?? false);
  List<HourRange> ranges() => weekendOff ? h.base : h!.rangesOnDay(now);
  return _compact({
    'n': f.name.trim(),
    'k': f.type.name,
    'g': [_m(at.dx), _m(at.dy)],
    if (f.place case final p?) 'at': [p.building, p.floor, ?p.room],
    if (h != null)
      'h': h.allDay
          ? 'all'
          : [
              for (final r in ranges()) [r.openMin, r.closeMin],
            ],
    if (weekendOff) 'w': 1,
    if (weekendOff && isKoreanHoliday(now)) 'o': 1,
    if (base != null)
      'q': facilityUnusualDay(base, now, vacation: vacation),
    if (h?.note == '무인') 'm': 1,
  });
}

/// 지도에 넘길 자료 한 벌.
///
/// [names]는 지도에 뜨는 이름표(건물 id별, [housingMapStyle])다. 교내가 아니면서
/// 원룸으로 보이거나 시세·연락처가 있는 건물만 자취방으로 넘긴다.
Map<String, Object?> map3dData({
  required Iterable<BaseBuilding> buildings,
  required Map<String, String> names,
  required Map<String, HousingBuildingOverride> edits,
  required Map<String, HousingSummary> summaries,
  required OneRoomName? Function(String id) knownOf,
  required List<BuildingData> campus,
  required List<MapFacility> facilities,
  required DateTime now,
  required bool vacation,
  List<DeptOffice> offices = kDeptOffices,
  List<AdminStaff> staff = kAdminStaff,
}) => {
  't': 'data',
  'fmt': kMap3dFormat,
  'H': [
    for (final b in buildings)
      if (names[b.id] case final name?)
        if (isMap3dHousing(b, edits[b.id], summaries[b.id], knownOf(b.id)))
          map3dHousing(
            b,
            name: name,
            edit: edits[b.id],
            summary: summaries[b.id],
            known: knownOf(b.id),
          ),
  ],
  'B': [for (final c in campus) map3dCampus(c)],
  'F': [
    for (final f in facilities) map3dFacility(f, now, vacation: vacation),
  ],
  'O': [
    for (final o in offices) [o.dept, o.building, o.room, o.phone],
  ],
  'T': [
    for (final s in staff) [s.category, s.dept, s.duties, s.phone],
  ],
  'term': kDormCostTerm,
  'hn': kFacilityHoursCaveat,
  // 지도는 한 학기 212일로 센다. 일수가 바뀌면 맞춰 넘긴다.
  'dorm': [
    for (final d in kDormCosts)
      [d.name, (d.semesterHousingWon * 212 / d.days).round()],
  ],
};

/// 이 건물을 지도의 자취방 목록에 넣을지. 이름표가 달렸어도 가게·마을 건물은
/// 뺀다: 원룸 이름 사전에 있거나, 시세·연락처가 있거나, 집 이름인 것만.
bool isMap3dHousing(
  BaseBuilding b,
  HousingBuildingOverride? edit,
  HousingSummary? summary,
  OneRoomName? known,
) {
  if (b.isCampus || edit?.zone == HousingZone.campus) return false;
  if (summary?.hasData ?? false) return true;
  if (edit != null && edit.prices.isNotEmpty) return true;
  if (parseContactPhones([
    edit?.landlordPhone,
    edit?.landlordPhone2,
    ...?summary?.publicContactPhones,
  ]).isNotEmpty) {
    return true;
  }
  final name = (known?.name ?? b.officialName ?? '').trim();
  if (name.startsWith('교수아파트')) return false; // 학교 관사
  return _homeName.hasMatch(name) || oneRoomByName(name) != null;
}

final _homeName = RegExp(
  r'(빌|빌라|학사|성균관|하우스|아파트|타운)( ?\S{1,5}동)?$',
);

/// 지도를 열면서 바로 보여 줄 곳. 없으면 null(전체 보기).
Map<String, Object?>? map3dFocus({
  String? housingId,
  String? campusName,
  int? level,
  String? room,
  bool housingMode = false,
}) {
  if (campusName != null) {
    return _compact({
      't': 'focus',
      'n': campusName,
      'f': level,
      'r': room == null ? null : RegExp(r'^\S+').stringMatch(room),
    });
  }
  if (housingId != null) return {'t': 'focus', 'b': housingId};
  return housingMode ? {'t': 'focus', 'mode': 'h'} : null;
}

/// 지도로 보낼 자바스크립트 한 줄.
String map3dCall(Map<String, Object?> message) => 'KNUE(${jsonEncode(message)})';

/// 지도가 앱에 하는 말.
enum Map3dEventType { hello, loading, ready, full, select, open, close, me, way, spot, fail, other }

class Map3dEvent {
  final Map3dEventType type;

  /// `select`·`open`의 앱 건물 id.
  final String? buildingId;

  /// `select`: 무언가 고른 상태인지(뒤로가기가 지도를 닫을지 고른 걸 풀지 가른다).
  final bool selected;

  /// `me`: 내 위치를 켜는지, 단추를 눌러 켰는지(그때만 권한을 묻는다).
  final bool on;
  final bool ask;

  /// `fail`의 까닭: webgl·off·fmt·load·lost.
  final String? reason;

  /// `way`: 길찾기 물음의 번호와 출발·도착 자리들(앱 지도 좌표, 건물이면 윤곽).
  final int way;
  final List<Offset> from, to;

  /// `spot`: 톺아보기가 물은 것의 자리(지도 화면 왼쪽 위부터). 안 보이면 null.
  final Rect? spot;

  const Map3dEvent(
    this.type, {
    this.buildingId,
    this.selected = false,
    this.on = false,
    this.ask = false,
    this.reason,
    this.way = 0,
    this.from = const [],
    this.to = const [],
    this.spot,
  });

  static List<Offset> _points(Object? v) {
    if (v is! List || v.any((n) => n is! num)) return const [];
    return [
      for (var i = 0; i + 1 < v.length; i += 2)
        Offset((v[i] as num).toDouble(), (v[i + 1] as num).toDouble()),
    ];
  }

  /// 모르는 말은 [Map3dEventType.other] — 새 지도가 옛 앱에서 열려도 안 죽는다.
  static Map3dEvent parse(String message) {
    try {
      final m = jsonDecode(message);
      if (m is! Map) return const Map3dEvent(Map3dEventType.other);
      final b = m['b'];
      final id = b is String && b.isNotEmpty ? b : null;
      return switch (m['t']) {
        'hello' => const Map3dEvent(Map3dEventType.hello),
        'load' => const Map3dEvent(Map3dEventType.loading),
        'ready' => const Map3dEvent(Map3dEventType.ready),
        'full' => const Map3dEvent(Map3dEventType.full),
        'sel' => Map3dEvent(
          Map3dEventType.select,
          buildingId: id,
          selected: m['on'] == true,
        ),
        'open' when id != null => Map3dEvent(
          Map3dEventType.open,
          buildingId: id,
        ),
        'close' => const Map3dEvent(Map3dEventType.close),
        'me' => Map3dEvent(
          Map3dEventType.me,
          on: m['on'] == true,
          ask: m['ask'] == true,
        ),
        'way' => Map3dEvent(
          Map3dEventType.way,
          way: m['id'] is int ? m['id'] as int : 0,
          from: _points(m['a']),
          to: _points(m['b']),
        ),
        'spot' => Map3dEvent(
          Map3dEventType.spot,
          spot: switch (m['r']) {
            [final num x, final num y, final num w, final num h] =>
              Rect.fromLTWH(x + 0.0, y + 0.0, w + 0.0, h + 0.0),
            _ => null,
          },
        ),
        'fail' => Map3dEvent(Map3dEventType.fail, reason: '${m['why']}'),
        _ => const Map3dEvent(Map3dEventType.other),
      };
    } on FormatException {
      return const Map3dEvent(Map3dEventType.other);
    }
  }
}

/// 이번에 어떻게 열지.
enum Map3dMode { full, lite, off }

/// 지난번에 지도를 여는 도중 앱이 꺼진 횟수로 정한다. 메모리가 모자란 폰은
/// 웹뷰가 죽으면서 앱까지 꺼질 수 있어서, 한 번 꺼졌으면 가볍게 열고 두 번
/// 이어지면 [kMap3dRest] 동안 기존 3D를 쓴다.
Map3dMode map3dModeFor({
  required int crashes,
  required DateTime? lastCrashAt,
  required DateTime now,
}) {
  if (crashes <= 0 || lastCrashAt == null) return Map3dMode.full;
  if (crashes == 1) return Map3dMode.lite;
  return now.difference(lastCrashAt) < kMap3dRest
      ? Map3dMode.off
      : Map3dMode.lite;
}

const Duration kMap3dRest = Duration(days: 14);

double _m(double v) => (v * 10).roundToDouble() / 10;

Map<String, Object?> _compact(Map<String, Object?> m) => {
  for (final e in m.entries)
    if (e.value != null && e.value != '' && !(e.value is List && (e.value! as List).isEmpty))
      e.key: e.value,
};

/// 길찾기 답. 길을 못 찾았으면 `p`가 없다.
Map<String, Object?> map3dWay(int id, WalkRoute? r) => {
  't': 'way',
  'id': id,
  if (r != null) ...{
    'p': [
      for (final p in r.points) ...[_m(p.dx), _m(p.dy)],
    ],
    'd': r.meters.round(),
  },
};

/// 지도 월드 좌표를 지도로 보낼 말(자리로 이동).
Map<String, Object?> map3dFocusAt(Offset world) => {
  't': 'focus',
  'x': _m(world.dx),
  'y': _m(world.dy),
};
