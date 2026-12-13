// 청주 정적 버스 DB(assets/bus/cheongju_db.json, tool/build_bus_db.py가 만든다).
// 정류장 이름 검색·정류장 경유 노선·노선 번호 검색을 호출 없이 한다.
// 방향·정류소 번호·세종은 여기 없다 — 그건 API가 맡는다.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'bus_any_stop.dart';
import 'nearby_stop.dart' show kCheongjuCityCode;

const String kBusStaticDbAsset = 'assets/bus/cheongju_db.json';

class BusStaticDb {
  BusStaticDb._(this._stops, this._routesOfNode, this._routes);

  final List<BusStopRef> _stops;
  final Map<String, List<BusRouteRef>> _routesOfNode;
  final List<BusRouteRef> _routes;

  static BusStaticDb? _cached;

  /// 에셋을 한 번만 읽는다. 읽지 못하면 null — 호출하는 쪽이 API 경로로 간다(기능이 사라지지 않게).
  static Future<BusStaticDb?> load({AssetBundle? bundle}) async {
    if (bundle == null && _cached != null) return _cached;
    try {
      final text = await (bundle ?? rootBundle).loadString(kBusStaticDbAsset);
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

    final routes = <BusRouteRef>[
      for (final r in (j['routes'] as List).cast<Map<String, dynamic>>())
        BusRouteRef(routeId: r['id'] as String, routeNo: r['no'] as String, cityCode: kCheongjuCityCode),
    ];
    final stopsJson = (j['stops'] as List).cast<Map<String, dynamic>>();
    final stops = <BusStopRef>[];
    final routesOfNode = <String, List<BusRouteRef>>{};
    for (final s in stopsJson) {
      final id = s['id'] as String;
      stops.add(BusStopRef(
        nodeId: id,
        name: s['name'] as String,
        sources: [(cityCode: kCheongjuCityCode, nodeId: id)],
        latitude: (s['lat'] as num).toDouble(),
        longitude: (s['lon'] as num).toDouble(),
      ));
      routesOfNode[id] = [for (final ri in (s['routes'] as List).cast<int>()) routes[ri]];
    }
    return BusStaticDb._(stops, routesOfNode, routes);
  }

  /// 이름에 [query]가 들어간 청주 정류장. 숫자만이면 빈 목록(번호 검색은 API).
  List<BusStopRef> searchStops(String query) {
    final q = query.trim();
    if (q.isEmpty || RegExp(r'^\d+$').hasMatch(q)) return const [];
    return rankStopSearch([for (final s in _stops) if (s.name.contains(q)) s], q);
  }

  /// 이 정류장을 지나는 청주 노선. 모르는 정류장이면 빈 목록.
  List<BusRouteRef> routesOfStop(String nodeId) => _routesOfNode[nodeId] ?? const [];

  /// 노선 번호가 [routeNo]로 시작하는 청주 노선.
  List<BusRouteRef> searchRoutes(String routeNo) {
    final q = routeNo.trim();
    if (q.isEmpty) return const [];
    return [for (final r in _routes) if (r.routeNo.startsWith(q)) r];
  }
}
