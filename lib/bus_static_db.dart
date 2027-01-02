// 청주 정적 버스 DB(assets/bus/cheongju_db.json, tool/build_bus_db.py가 만든다).
// 정류장 이름 검색·정류장 경유 노선·노선 번호 검색·노선의 정류장 순서를 호출 없이 한다.
// 방향·세종은 여기 없다 — 그건 API가 맡는다.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'bus_any_stop.dart';
import 'bus_model.dart' show RouteStop, stopHeadingOrNumber;
import 'nearby_stop.dart' show kCheongjuCityCode;

const String kBusStaticDbAsset = 'assets/bus/cheongju_db.json';

class BusStaticDb {
  BusStaticDb._(this._stops, this._routesOfNode, this._routes, this._seqOfRoute);

  final List<BusStopRef> _stops;
  final Map<String, List<BusRouteRef>> _routesOfNode;
  final List<BusRouteRef> _routes;
  final Map<String, List<int>> _seqOfRoute;

  static BusStaticDb? _cached;

  /// 에셋을 한 번만 읽는다. 읽지 못하면 null — 호출하는 쪽이 API 경로로 간다(기능이 사라지지 않게).
  static Future<BusStaticDb?> load({AssetBundle? bundle}) async {
    if (bundle == null && _cached != null) return _cached;
    try {
      // 읽은 것은 _cached가 들고 있다. 묶음에도 담으면 글자 340KB가 두 벌 남고, 위젯 테스트에서는 끝나지 않은
      // 읽기가 담겨 그 뒤의 테스트가 멈춘다.
      final text = await (bundle ?? rootBundle).loadString(kBusStaticDbAsset, cache: false);
      if (bundle == null && _cached != null) return _cached; // 기다리는 사이 다른 화면이 읽어 뒀다.
      final db = BusStaticDb.fromJsonString(text);
      if (bundle == null) _cached = db;
      return db;
    } catch (e) {
      debugPrint('BusStaticDb.load: $e');
      return null;
    }
  }

  static BusStaticDb fromJsonString(String text) =>
      fromJson(jsonDecode(text) as Map<String, dynamic>);

  /// 형식이 다르면 [FormatException]. 순수 함수 — 테스트 대상.
  static BusStaticDb fromJson(Map<String, dynamic> j) {
    if (j['schema'] != 1) throw FormatException('schema ${j['schema']}');
    if (j['cityCode'] != kCheongjuCityCode) throw FormatException('cityCode ${j['cityCode']}');

    final stopsJson = (j['stops'] as List).cast<Map<String, dynamic>>();
    BusRouteRef routeOf(Map<String, dynamic> r) {
      final no = r['no'] as String, seq = (r['seq'] as List).cast<int>();
      final variant = (r['label'] as String).replaceFirst(no, '').trim();
      final (start, end) = (stopsJson[seq.first]['name'] as String, stopsJson[seq.last]['name'] as String);
      return BusRouteRef(
        routeId: r['id'] as String,
        routeNo: no,
        cityCode: kCheongjuCityCode,
        variant: variant.isEmpty ? null : variant,
        // 대부분은 떠난 곳으로 돌아오는 한 줄이라 양 끝이 같다. 그때는 적을 것이 없다.
        startName: start == end ? null : start,
        endName: start == end ? null : end,
      );
    }

    final routes = [for (final r in (j['routes'] as List).cast<Map<String, dynamic>>()) routeOf(r)];
    final stops = <BusStopRef>[];
    final routesOfNode = <String, List<BusRouteRef>>{};
    for (final s in stopsJson) {
      final id = s['id'] as String;
      stops.add(BusStopRef(
        nodeId: id,
        name: s['name'] as String,
        nodeNo: s['no'] as String?,
        sources: [(cityCode: kCheongjuCityCode, nodeId: id)],
        latitude: (s['lat'] as num).toDouble(),
        longitude: (s['lon'] as num).toDouble(),
      ));
      routesOfNode[id] = [for (final ri in (s['routes'] as List).cast<int>()) routes[ri]];
    }
    return BusStaticDb._(stops, routesOfNode, routes, {
      for (final r in (j['routes'] as List).cast<Map<String, dynamic>>())
        r['id'] as String: (r['seq'] as List).cast<int>(),
    });
  }

  /// 이름에 [query]가 들어간 청주 정류장(띄어쓰기는 가리지 않는다). 없으면 앞의 "청주"를 떼고 다시
  /// 찾는다 — 청주터미널의 정류장 이름은 '고속버스터미널'이다. 숫자만이면 빈 목록(번호 검색은 API).
  List<BusStopRef> searchStops(String query) {
    final q = query.replaceAll(' ', '');
    if (q.isEmpty || RegExp(r'^\d+$').hasMatch(q)) return const [];
    final hits = [for (final s in _stops) if (s.name.replaceAll(' ', '').contains(q)) s];
    if (hits.isEmpty && q.startsWith('청주')) return searchStops(q.substring(2));
    return rankStopSearch(hits, q);
  }

  /// 이 정류장을 지나는 청주 노선. 모르는 정류장이면 빈 목록.
  List<BusRouteRef> routesOfStop(String nodeId) => _routesOfNode[nodeId] ?? const [];

  /// 이 노선이 서는 정류장을 지나는 순서대로(가는 길과 오는 길이 한 줄). 모르는 노선이면 빈 목록.
  List<RouteStop> stopsOfRoute(String routeId) => [
    for (final (i, si) in (_seqOfRoute[routeId] ?? const <int>[]).indexed)
      RouteStop(
        nodeId: _stops[si].nodeId,
        nodeName: _stops[si].name,
        nodeNo: _stops[si].nodeNo,
        nodeOrd: i + 1,
        latitude: _stops[si].latitude,
        longitude: _stops[si].longitude,
      ),
  ];

  /// 어느 쪽 정류장인지 — "월탄1리 방면"(여러 노선이 가는 다음 정류장), 더 가는 노선이 없으면 "종점".
  /// 이름과 이 글자까지 같은 정류장이 또 있으면 번호를 붙인다. 모르는 정류장이면 null.
  String? headingOf(String nodeId) => _headings[nodeId];

  late final Map<String, String> _headings = _buildHeadings();

  Map<String, String> _buildHeadings() {
    final nextOf = <String, Map<String, int>>{}; // 정류장 → (다음 정류장 이름 → 노선 수)
    for (final seq in _seqOfRoute.values) {
      String? name, next; // 끝에서부터 본다. next = 이름이 다른 첫 다음 정류장(길 건너 같은 이름은 건너뛴다).
      for (final i in seq.reversed) {
        final s = _stops[i];
        if (s.name != name) (name, next) = (s.name, name);
        final counts = nextOf.putIfAbsent(s.nodeId, () => {});
        if (next != null) counts.update(next, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final out = <String, String>{
      for (final MapEntry(key: id, value: counts) in nextOf.entries)
        id: counts.isEmpty
            ? '종점'
            : '${counts.entries.reduce((a, b) => b.value > a.value ? b : a).key} 방면',
    };
    final twins = <(String, String?), List<BusStopRef>>{};
    for (final s in _stops) {
      twins.putIfAbsent((s.name, out[s.nodeId]), () => []).add(s);
    }
    for (final MapEntry(key: (_, heading), value: same) in twins.entries) {
      if (heading == null || same.length == 1) continue;
      for (final s in same) {
        if (s.nodeNo != null) out[s.nodeId] = '$heading · ${s.nodeNo}';
      }
    }
    return out;
  }

  /// 노선 번호가 [routeNo]로 시작하는 청주 노선.
  List<BusRouteRef> searchRoutes(String routeNo) {
    final q = routeNo.trim();
    if (q.isEmpty) return const [];
    return [for (final r in _routes) if (r.routeNo.startsWith(q)) r];
  }
}

/// 정류장 이름 곁에 적는 말 — 사용자가 정한 이름, 청주 자료의 "~ 방면", 표지판 번호 순.
/// 순수 함수 — 테스트 대상.
String stopSideLabel(BusStopRef stop, BusStaticDb? db) =>
    stopHeadingOrNumber(stop.nodeId, db?.headingOf(stop.nodeId) ?? stop.nodeNo);
