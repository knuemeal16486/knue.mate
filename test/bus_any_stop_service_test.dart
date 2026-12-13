// 아무 정류장·노선 조회의 TAGO 호출(2026-12-13). MockClient가 경로별 고정 JSON을 준다.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/nearby_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _ok(dynamic items) => {
      'response': {
        'header': {'resultCode': '00', 'resultMsg': 'OK'},
        'body': {'items': items},
      },
    };

Map<String, dynamic> _err(String code) => {
      'response': {
        'header': {'resultCode': code, 'resultMsg': 'LIMITED_NUMBER_OF_SERVICE_REQUESTS_EXCEEDS_ERROR'},
      },
    };

Map<String, dynamic> _stop(String id, String name, String no, double lat) =>
    {'nodeid': id, 'nodenm': name, 'nodeno': no, 'gpslati': lat, 'gpslong': 127.3};

const _route = BusRouteRef(routeId: 'CJB1', routeNo: '513', cityCode: 33010);

void main() {
  late List<Uri> calls;
  late NearbyStopService svc;

  NearbyStopService make(Map<String, dynamic> Function(Uri) handler) {
    calls = [];
    return NearbyStopService(
      apiKey: 'k',
      staticDb: () async => null,
      client: MockClient((req) async {
        calls.add(req.url);
        return http.Response(jsonEncode(handler(req.url)), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('searchStops: 두 도시를 묻고 겹친 정류장은 합친다', () async {
    svc = make((u) => u.queryParameters['cityCode'] == '33010'
        ? _ok({'item': _stop('CJB1', '오송역', '1001', 36.6)})
        : _ok({'item': [_stop('SJB1', '오송역', '1001', 36.6), _stop('SJB2', '오송역사거리', '1002', 36.7)]}));
    final r = await svc.searchStops('오송역');
    expect(calls, hasLength(2));
    expect(calls.every((u) => u.queryParameters['nodeNm'] == '오송역'), isTrue);
    expect(r.map((s) => s.name), ['오송역', '오송역사거리']);
    expect(r.first.sources, hasLength(2));
  });

  test('searchStops: 숫자만이면 nodeNo로 묻는다', () async {
    svc = make((_) => _ok(''));
    await svc.searchStops('12345');
    expect(calls.first.queryParameters['nodeNo'], '12345');
    expect(calls.first.queryParameters.containsKey('nodeNm'), isFalse);
  });

  test('searchStops: 한 도시만 실패하면 성공한 것만', () async {
    svc = make((u) => u.queryParameters['cityCode'] == '33010'
        ? _err('22')
        : _ok({'item': _stop('SJB1', '오송역', '1001', 36.6)}));
    expect(await svc.searchStops('오송역'), hasLength(1));
  });

  test('searchStops: 둘 다 실패하면 예외', () async {
    svc = make((_) => _err('22'));
    expect(svc.searchStops('오송역'), throwsA(isA<TagoApiException>()));
  });

  test('searchRoutes: 노선 번호꼴이 아니면 요청 없이 빈 목록', () async {
    svc = make((_) => _ok(''));
    expect(await svc.searchRoutes('오송역'), isEmpty);
    expect(await svc.searchRoutes('1234567'), isEmpty);
    expect(calls, isEmpty);
  });

  test('searchRoutes: 같거나 query로 시작하는 노선만', () async {
    svc = make((_) => _ok({
          'item': [
            {'routeid': 'A', 'routeno': '513'},
            {'routeid': 'B', 'routeno': '5130'},
            {'routeid': 'C', 'routeno': '1513'},
          ]
        }));
    final r = await svc.searchRoutes('513');
    expect(calls, hasLength(2));
    expect(calls.first.queryParameters['routeNo'], '513');
    expect(r.map((e) => e.routeId).toSet(), {'A', 'B'});
  });

  test('stopRoutes: 두 번째는 캐시, 노선은 routeId로 중복 제거', () async {
    svc = make((_) => _ok({'item': {'routeid': 'A', 'routeno': '513'}}));
    final stop = BusStopRef(nodeId: 'N', name: 'x', sources: [
      (cityCode: 33010, nodeId: 'N'),
      (cityCode: 12, nodeId: 'M'),
    ]);
    final a = await svc.stopRoutes(stop);
    final b = await svc.stopRoutes(stop);
    expect(calls, hasLength(2));
    expect(calls.first.queryParameters.containsKey('nodeid'), isTrue);
    expect(a, hasLength(1));
    expect(b.single.routeId, 'A');
  });

  test('stopRoutes: 한 도시만 실패하면 그 결과는 캐시하지 않는다', () async {
    svc = make((u) => u.queryParameters['cityCode'] == '33010'
        ? _err('22')
        : _ok({'item': {'routeid': 'S1', 'routeno': '900'}}));
    final stop = BusStopRef(nodeId: 'N', name: 'x', sources: [
      (cityCode: 33010, nodeId: 'N'),
      (cityCode: 12, nodeId: 'M'),
    ]);
    expect((await svc.stopRoutes(stop)).single.routeId, 'S1');
    expect(calls, hasLength(2));
    await svc.stopRoutes(stop);
    expect(calls, hasLength(4));
  });

  test('routeStops: cityCode·routeId를 보내고 캐시한다', () async {
    svc = make((_) => _ok({
          'item': [
            {'nodeid': 'N1', 'nodenm': 'a', 'nodeord': 1, 'updowncd': 0},
            {'nodeid': 'N2', 'nodenm': 'b', 'nodeord': 2, 'updowncd': 0},
          ]
        }));
    final a = await svc.routeStops(_route);
    final b = await svc.routeStops(_route);
    expect(calls, hasLength(1));
    expect(calls.first.queryParameters['cityCode'], '33010');
    expect(calls.first.queryParameters['routeId'], 'CJB1');
    expect(calls.first.queryParameters['numOfRows'], '300');
    expect(a.map((s) => s.nodeId), ['N1', 'N2']);
    expect(b.map((s) => s.nodeOrd), [1, 2]);
  });

  test('routeVehicles: 20초 안엔 캐시, force면 다시', () async {
    svc = make((_) => _ok({'item': {'nodeid': 'N1', 'nodeord': 3, 'vehicleno': '1234'}}));
    final a = await svc.routeVehicles(_route);
    await svc.routeVehicles(_route);
    expect(calls, hasLength(1));
    await svc.routeVehicles(_route, force: true);
    expect(calls, hasLength(2));
    expect(a.$2.single.nodeOrd, 3);
  });

  test('arrivals는 arrivalsFor와 같은 캐시를 쓴다', () async {
    svc = make((_) => _ok({'item': {'routeno': '513', 'arrtime': 120}}));
    final stop = NearbyStop(
        nodeId: 'N', name: 'x', sources: const [(cityCode: 33010, nodeId: 'N')],
        nodeNo: '1', latitude: 0, longitude: 0, distanceMeters: 0);
    await svc.arrivals(stop);
    await svc.arrivalsFor(stop.ref);
    expect(calls, hasLength(1));
  });

  test('arrivalsFor: 도착에 출처 도시 코드를 단다', () async {
    svc = make((u) => u.queryParameters['cityCode'] == '33010'
        ? _ok({'item': {'routeno': '511', 'arrtime': 120}})
        : _ok({'item': {'routeno': 'B1', 'arrtime': 60}}));
    const stop = BusStopRef(
        nodeId: 'C1', name: 'x', sources: [(cityCode: 33010, nodeId: 'C1'), (cityCode: 12, nodeId: 'S1')]);
    final (_, list) = await svc.arrivalsFor(stop);
    expect({for (final a in list) a.routeNo: a.cityCode}, {'511': 33010, 'B1': 12});
  });

  test('노선정보 호출은 routeApiKey, 나머지는 apiKey', () async {
    final keys = <String, String>{};
    final s = NearbyStopService(
      apiKey: 'main',
      staticDb: () async => null,
      routeApiKey: 'route',
      client: MockClient((req) async {
        keys[req.url.path] = req.url.queryParameters['serviceKey']!;
        return http.Response(jsonEncode(_ok('')), 200);
      }),
    );
    await s.searchRoutes('511');
    await s.searchStops('오송역');
    expect(keys.entries.firstWhere((e) => e.key.contains('getRouteNoList')).value, 'route');
    expect(keys.entries.firstWhere((e) => e.key.contains('getSttnNoList')).value, 'main');
  });

  test('routeApiKey를 안 주면 apiKey로 폴백', () async {
    String? key;
    final s = NearbyStopService(
      apiKey: 'main',
      staticDb: () async => null,
      client: MockClient((req) async {
        key = req.url.queryParameters['serviceKey'];
        return http.Response(jsonEncode(_ok('')), 200);
      }),
    );
    await s.searchRoutes('511');
    expect(key, 'main');
  });
}
