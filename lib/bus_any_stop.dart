// 아무 정류장·아무 노선 조회의 모델과 순수 함수(2026-12-13).
//
// 청주(33010)·세종(12) 정류장과 노선을 이름·번호로 찾는다. 네트워크 호출은
// 따로 두고 여기엔 응답 해석·합치기·정렬만 둔다(전부 테스트 대상).

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'bus_model.dart';
import 'nearby_stop.dart';

const int kSejongCityCode = 12;

/// 차 위치를 다시 받는 최소 간격(당겨서 새로 고침은 무시).
const Duration kRouteVehicleMinGap = Duration(seconds: 20);

/// 정류장 경유 노선·노선 정류장 목록을 기기에 두는 기간.
const Duration kBusLookupCacheAge = Duration(days: 7);

/// 노선정보 키(BUS_ROUTE_API_KEY). bus_service.dart와 같은 읽는 법, 없으면 빈 문자열
/// (서비스가 apiKey로 폴백한다).
String busRouteApiKey() {
  const defined = String.fromEnvironment('BUS_ROUTE_API_KEY');
  if (defined.isNotEmpty) return defined;
  return (dotenv.isInitialized ? dotenv.env['BUS_ROUTE_API_KEY'] : null) ?? '';
}

/// 검색할 도시들.
const List<int> kBusSearchCities = [kCheongjuCityCode, kSejongCityCode];

/// 검색에서 고른 정류장. 같은 자리·같은 번호로 겹친 다른 도시 정류장은 [sources]에 모은다.
@immutable
class BusStopRef {
  final String nodeId;
  final String name;
  final String? nodeNo;
  final List<StopSource> sources;
  final double? latitude;
  final double? longitude;

  const BusStopRef({
    required this.nodeId,
    required this.name,
    required this.sources,
    this.nodeNo,
    this.latitude,
    this.longitude,
  });

  int get cityCode => sources.first.cityCode;

  Map<String, dynamic> toJson() => {
        'nodeId': nodeId,
        'name': name,
        'nodeNo': nodeNo,
        'latitude': latitude,
        'longitude': longitude,
        'sources': [
          for (final s in sources) {'cityCode': s.cityCode, 'nodeId': s.nodeId},
        ],
      };

  /// 기기에 저장된 값을 읽는다. 깨졌으면 null — 앱이 죽지 않게. 순수 함수 — 테스트 대상.
  static BusStopRef? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['nodeId'];
    final name = j['name'];
    final src = j['sources'];
    if (id is! String || name is! String || src is! List) return null;
    final sources = <StopSource>[];
    for (final s in src) {
      if (s is! Map || s['cityCode'] is! int || s['nodeId'] is! String) return null;
      sources.add((cityCode: s['cityCode'] as int, nodeId: s['nodeId'] as String));
    }
    if (sources.isEmpty) return null;
    final no = j['nodeNo'];
    final lat = j['latitude'];
    final lng = j['longitude'];
    return BusStopRef(
      nodeId: id,
      name: name,
      nodeNo: no is String ? no : null,
      sources: sources,
      latitude: lat is num ? lat.toDouble() : null,
      longitude: lng is num ? lng.toDouble() : null,
    );
  }

  @override
  bool operator ==(Object other) => other is BusStopRef && other.nodeId == nodeId;

  @override
  int get hashCode => nodeId.hashCode;
}

@immutable
class BusRouteRef {
  final String routeId;
  final String routeNo;
  final int cityCode;
  final String? routeType;
  final String? startName;
  final String? endName;

  /// 번호가 같은 노선을 가르는 말("단축"). 청주 자료에만 있다.
  final String? variant;

  const BusRouteRef({
    required this.routeId,
    required this.routeNo,
    required this.cityCode,
    this.routeType,
    this.startName,
    this.endName,
    this.variant,
  });

  /// 화면에 적는 번호 — "747", "747 단축".
  String get title => variant == null ? routeNo : '$routeNo $variant';
}

double? _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v');

/// 정류장 검색 응답(getSttnNoList 등) → 정류장 목록. 순수 함수 — 테스트 대상.
List<BusStopRef> parseStopSearch(Map<String, dynamic> json, int cityCode) {
  final out = <BusStopRef>[];
  for (final e in tagoItems(json)) {
    final id = e['nodeid']?.toString();
    final name = e['nodenm']?.toString().trim();
    if (id == null || name == null || name.isEmpty) continue;
    out.add(BusStopRef(
      nodeId: id,
      name: name,
      nodeNo: e['nodeno']?.toString(),
      sources: [(cityCode: cityCode, nodeId: id)],
      latitude: _d(e['gpslati']),
      longitude: _d(e['gpslong']),
    ));
  }
  return out;
}

bool _sameSpot(BusStopRef a, BusStopRef b) {
  if (a.nodeNo == null || a.nodeNo != b.nodeNo) return false;
  if (a.latitude == null || a.longitude == null || b.latitude == null || b.longitude == null) {
    return false;
  }
  return distanceMeters(a.latitude!, a.longitude!, b.latitude!, b.longitude!) < kSameStopMeters;
}

/// 같은 번호·40m 안의 정류장(도시만 다른 겹침)을 하나로. 청주 것이 대표고
/// 입력 순서를 지킨다. 순수 함수 — 테스트 대상.
List<BusStopRef> mergeSameStops(List<BusStopRef> stops) {
  final out = <BusStopRef>[];
  for (final s in stops) {
    final i = out.indexWhere((o) => _sameSpot(o, s));
    if (i < 0) {
      out.add(s);
      continue;
    }
    final o = out[i];
    final sFirst = s.cityCode == kCheongjuCityCode && o.cityCode != kCheongjuCityCode;
    final rep = sFirst ? s : o;
    out[i] = BusStopRef(
      nodeId: rep.nodeId,
      name: rep.name,
      nodeNo: rep.nodeNo,
      latitude: rep.latitude,
      longitude: rep.longitude,
      sources: sFirst ? [...s.sources, ...o.sources] : [...o.sources, ...s.sources],
    );
  }
  return out;
}

/// 이름이 query와 같은 것 → query로 시작 → 나머지, 각 묶음은 이름순.
/// 순수 함수 — 테스트 대상.
List<BusStopRef> rankStopSearch(List<BusStopRef> stops, String query) {
  final q = query.trim();
  int tier(BusStopRef s) => s.name == q ? 0 : (s.name.startsWith(q) ? 1 : 2);
  return [...stops]..sort((a, b) {
      final t = tier(a) - tier(b);
      return t != 0 ? t : a.name.compareTo(b.name);
    });
}

/// 노선 목록 응답(getRouteNoList·getSttnThrghRouteList 공용) → 노선. 순수 함수 — 테스트 대상.
List<BusRouteRef> parseRouteList(Map<String, dynamic> json, int cityCode) {
  final out = <BusRouteRef>[];
  for (final e in tagoItems(json)) {
    final id = e['routeid']?.toString();
    final no = e['routeno']?.toString().trim();
    if (id == null || no == null || no.isEmpty) continue;
    out.add(BusRouteRef(
      routeId: id,
      routeNo: no,
      cityCode: cityCode,
      routeType: e['routetp']?.toString(),
      startName: e['startnodenm']?.toString(),
      endName: e['endnodenm']?.toString(),
    ));
  }
  return out;
}

@immutable
class RouteDirection {
  final String label;
  final List<RouteStop> stops;
  const RouteDirection({required this.label, required this.stops});
}

/// 노선 정류장을 방향(updowncd)별로 가른다. 방향마다 nodeOrd순이고 이름은 끝 정류장
/// 기준("C 방면"). 한 묶음뿐이고 첫·끝 이름이 같으면 "순환". 순수 함수 — 테스트 대상.
List<RouteDirection> splitRouteDirections(List<RouteStop> stops) {
  final groups = <int, List<RouteStop>>{};
  for (final s in stops) {
    groups.putIfAbsent(s.upDownCd ?? 0, () => []).add(s);
  }
  final keys = groups.keys.toList()..sort();
  return [
    for (final k in keys)
      () {
        final list = groups[k]!..sort((a, b) => a.nodeOrd.compareTo(b.nodeOrd));
        final circular = keys.length == 1 && list.first.nodeName == list.last.nodeName;
        return RouteDirection(
          label: circular ? '순환' : '${list.last.nodeName} 방면',
          stops: list,
        );
      }(),
  ];
}

/// 차를 이 방향 정류장 인덱스에 붙인다. nodeord가 어느 정류장과도 안 맞는 차는
/// 버린다(정류장 사이를 짐작하지 않는다). 순수 함수 — 테스트 대상.
Map<int, List<BusLocation>> vehiclesByStopIndex(
    List<RouteStop> dirStops, List<BusLocation> vehicles) {
  final byOrd = {for (var i = 0; i < dirStops.length; i++) dirStops[i].nodeOrd: i};
  final out = <int, List<BusLocation>>{};
  for (final v in vehicles) {
    final i = byOrd[v.nodeOrd];
    if (i != null) out.putIfAbsent(i, () => []).add(v);
  }
  return out;
}

@immutable
class StopBoardRow {
  final String routeNo;
  final String? routeId;

  /// 경유 노선 목록에 없는 노선의 도착이면 null.
  final BusRouteRef? route;

  /// 도착 정보가 없으면 null.
  final StopArrival? arrival;

  const StopBoardRow({required this.routeNo, this.routeId, this.route, this.arrival});
}

int _naturalRouteNo(String a, String b) {
  final na = int.tryParse(a);
  final nb = int.tryParse(b);
  if (na != null && nb != null) return na != nb ? na.compareTo(nb) : a.compareTo(b);
  if (na != null) return -1;
  if (nb != null) return 1;
  return a.compareTo(b);
}

/// 정류장 판 줄: 도착 있는 줄(빨리 오는 순) 뒤에 도착 없는 노선(번호 자연 정렬).
/// 노선과는 routeId 먼저, 없으면 번호로 묶는다. 순수 함수 — 테스트 대상.
List<StopBoardRow> stopBoardRows(List<BusRouteRef> routes, List<StopArrival> arrivals) {
  BusRouteRef? match(StopArrival a) {
    for (final r in routes) {
      if (a.routeId != null && r.routeId == a.routeId) return r;
    }
    for (final r in routes) {
      if (r.routeNo == a.routeNo) return r;
    }
    return null;
  }

  final sorted = [...arrivals]..sort((a, b) => a.arrivalSeconds.compareTo(b.arrivalSeconds));
  final used = <BusRouteRef>{};
  final rows = <StopBoardRow>[];
  for (final a in sorted) {
    final r = match(a);
    if (r != null) used.add(r);
    rows.add(StopBoardRow(
        routeNo: a.routeNo, routeId: a.routeId ?? r?.routeId, route: r, arrival: a));
  }
  final rest = [for (final r in routes) if (!used.contains(r)) r]
    ..sort((a, b) => _naturalRouteNo(a.routeNo, b.routeNo));
  for (final r in rest) {
    rows.add(StopBoardRow(routeNo: r.routeNo, routeId: r.routeId, route: r));
  }
  return rows;
}

/// 조회 오류 → 사용자 문구. 한도 초과는 HTTP 200으로도 오니 결과 없음과 구별한다.
/// 순수 함수 — 테스트 대상.
String busLookupErrorText(Object error) {
  if (error is TagoApiException) {
    final m = error.message;
    final code = m.split(' ').first;
    if (code == '22' || m.contains('LIMITED_NUMBER')) {
      return '오늘 버스 조회 한도에 걸렸어요. 자정에 풀려요.';
    }
    // 403은 data.go.kr이 등록 안 된 키에 주는 응답이다.
    if (code == '30' || code == '31' || code == '32' || m.contains('SERVICE_KEY') || m == 'HTTP 403') {
      return '버스 조회 키에 문제가 있어요. 앱 업데이트를 기다려 주세요.';
    }
  }
  return '버스 정보를 못 받았어요. 잠시 뒤 다시 시도해 주세요.';
}
