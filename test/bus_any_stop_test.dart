// 아무 정류장·노선 조회의 모델과 순수 함수(2026-12-13).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/bus_model.dart';
import 'package:knue_mate/nearby_stop.dart';

Map<String, dynamic> _ok(dynamic items) => {
      'response': {
        'header': {'resultCode': '00', 'resultMsg': 'NORMAL SERVICE.'},
        'body': {'items': items},
      },
    };

BusStopRef _stop(String id, String name, int city,
        {String? no, double lat = 36.6, double lng = 127.3}) =>
    BusStopRef(
      nodeId: id,
      name: name,
      nodeNo: no,
      sources: [(cityCode: city, nodeId: id)],
      latitude: lat,
      longitude: lng,
    );

RouteStop _rs(String id, String name, int ord, int? ud) =>
    RouteStop(nodeId: id, nodeName: name, nodeOrd: ord, upDownCd: ud);

BusRouteRef _route(String no, {String? id}) =>
    BusRouteRef(routeId: id ?? 'R$no', routeNo: no, cityCode: kCheongjuCityCode);

StopArrival _arr(String no, int sec, {String? routeId}) => StopArrival(
    routeNo: no,
    routeId: routeId,
    routeType: null,
    stopsAway: 3,
    arrivalSeconds: sec,
    lowFloor: false);

void main() {
  test('parseStopSearch 한 건(Map) 응답', () {
    final r = parseStopSearch(
        _ok({'item': {'nodeid': 'SJB1', 'nodenm': '오송역', 'nodeno': '1', 'gpslati': 36.6, 'gpslong': 127.3}}),
        kSejongCityCode);
    expect(r, hasLength(1));
    expect(r.first.sources, [(cityCode: 12, nodeId: 'SJB1')]);
  });

  test('parseRouteList 한 건(Map) 응답', () {
    final r = parseRouteList(
        _ok({'item': {'routeid': 'CJB1', 'routeno': 511, 'routetp': '일반', 'startnodenm': 'A', 'endnodenm': 'B'}}),
        kCheongjuCityCode);
    expect(r, hasLength(1));
    expect(r.first.routeNo, '511');
    expect(r.first.endName, 'B');
  });

  test('mergeSameStops 청주·세종 같은 번호 20m', () {
    final r = mergeSameStops([
      _stop('SJB1', '터미널', 12, no: '33010', lat: 36.6, lng: 127.3),
      _stop('CJB1', '터미널', 33010, no: '33010', lat: 36.6, lng: 127.30020),
    ]);
    expect(r, hasLength(1));
    expect(r.first.nodeId, 'CJB1');
    expect(r.first.sources, hasLength(2));
  });

  test('mergeSameStops 같은 이름 다른 번호(길 건너)', () {
    final r = mergeSameStops([
      _stop('A', '정문', 33010, no: '2107'),
      _stop('B', '정문', 33010, no: '3333', lat: 36.6001),
    ]);
    expect(r, hasLength(2));
  });

  test('rankStopSearch', () {
    final r = rankStopSearch([
      _stop('1', '구오송역', 33010),
      _stop('2', '오송역앞', 33010),
      _stop('3', '오송역', 33010),
    ], '오송역');
    expect([for (final s in r) s.name], ['오송역', '오송역앞', '구오송역']);
  });

  test('splitRouteDirections 왕복', () {
    final r = splitRouteDirections([
      _rs('c', 'C', 3, 1), _rs('a', 'A', 1, 0), _rs('b', 'B', 2, 0),
      _rs('c0', 'C', 3, 0), _rs('b1', 'B', 4, 1), _rs('a1', 'A', 5, 1),
    ]);
    expect(r, hasLength(2));
    expect([for (final d in r) d.label], ['C 방면', 'A 방면']);
    expect([for (final s in r[0].stops) s.nodeOrd], [1, 2, 3]);
    expect([for (final s in r[1].stops) s.nodeOrd], [3, 4, 5]);
  });

  test('splitRouteDirections 순환', () {
    final r = splitRouteDirections([
      _rs('a', 'A', 1, 0), _rs('b', 'B', 2, 0), _rs('a2', 'A', 3, 0),
    ]);
    expect(r, hasLength(1));
    expect(r.first.label, '순환');
  });

  test('splitRouteDirections 한 방향, 첫≠끝', () {
    final r = splitRouteDirections([_rs('a', 'A', 1, null), _rs('b', 'B', 2, null)]);
    expect(r, hasLength(1));
    expect(r.first.label, 'B 방면');
  });

  test('vehiclesByStopIndex', () {
    final stops = [_rs('a', 'A', 4, 0), _rs('b', 'B', 5, 0)];
    BusLocation v(String no, int ord) =>
        BusLocation(nodeId: 'x', nodeOrd: ord, nodeNm: 'x', vehicleno: no);
    final r = vehiclesByStopIndex(stops, [v('1', 5), v('2', 99)]);
    expect(r.keys, [1]);
    expect(r[1]!.single.vehicleno, '1');
  });

  test('stopBoardRows 도착 시간순 뒤에 도착 없는 노선', () {
    final r = stopBoardRows(
      [_route('511'), _route('747'), _route('B1')],
      [_arr('511', 900), _arr('747', 60), _arr('511', 300), _arr('999', 120)],
    );
    expect([for (final x in r) x.routeNo], ['747', '999', '511', '511', 'B1']);
    expect(r.last.arrival, isNull);
    expect(r[1].route, isNull);
  });

  test('stopBoardRows 도착 없는 노선은 숫자 우선 자연 정렬', () {
    final r = stopBoardRows([_route('B1'), _route('747'), _route('502'), _route('511')], []);
    expect([for (final x in r) x.routeNo], ['502', '511', '747', 'B1']);
  });

  test('stopBoardRows routeId 우선 매칭', () {
    final r = stopBoardRows(
      [_route('5', id: 'X'), _route('5', id: 'Y')],
      [_arr('5', 100, routeId: 'Y'), _arr('5', 200, routeId: 'X')],
    );
    expect([for (final x in r) (x.routeId, x.arrival?.arrivalSeconds)], [('Y', 100), ('X', 200)]);
    expect(r.every((x) => x.route != null), isTrue);
  });

  test('busLookupErrorText', () {
    expect(busLookupErrorText(TagoApiException('22 LIMITED_NUMBER_OF_SERVICE_REQUESTS_EXCEEDS_ERROR')),
        '오늘 버스 조회 한도에 걸렸어요. 자정에 풀려요.');
    expect(busLookupErrorText(TagoApiException('30 SERVICE_KEY_IS_NOT_REGISTERED_ERROR')),
        '버스 조회 키에 문제가 있어요. 앱 업데이트를 기다려 주세요.');
    expect(busLookupErrorText(TagoApiException('HTTP 403')),
        '버스 조회 키에 문제가 있어요. 앱 업데이트를 기다려 주세요.');
    expect(busLookupErrorText(TimeoutException('x')), '버스 정보를 못 받았어요. 잠시 뒤 다시 시도해 주세요.');
  });

  test('BusStopRef toJson/fromJson 왕복', () {
    final s = BusStopRef(
      nodeId: 'CJB1', name: '터미널', nodeNo: '1', latitude: 36.6, longitude: 127.3,
      sources: [(cityCode: 33010, nodeId: 'CJB1'), (cityCode: 12, nodeId: 'SJB1')],
    );
    final back = BusStopRef.fromJson(s.toJson())!;
    expect(back, s);
    expect(back.toJson(), s.toJson());
    expect(back.cityCode, 33010);
    expect(BusStopRef.fromJson('깨진값'), isNull);
    expect(BusStopRef.fromJson({'nodeId': 1}), isNull);
  });
}
