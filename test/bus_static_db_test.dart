// 청주 정적 버스 DB(2026-12-13). 작은 JSON으로 규칙을 고정하고, 실제 에셋이 번들에 들어 있는지도 본다.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/bus_static_db.dart';
import 'package:knue_mate/nearby_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _small() => {
      'schema': 1,
      'asOf': '2026-11-18',
      'cityCode': 33010,
      'routes': [
        {'id': 'R511', 'no': '511', 'label': '511', 'seq': [0, 1]},
        {'id': 'RB3', 'no': 'B3', 'label': 'B3 단축', 'seq': [1]},
      ],
      'stops': [
        {'id': 'S1', 'name': '오송역', 'lat': 36.62, 'lon': 127.28, 'routes': [0]},
        {'id': 'S2', 'name': '오송역앞', 'lat': 36.63, 'lon': 127.29, 'routes': [0, 1]},
        {'id': 'S3', 'name': '청주터미널', 'lat': 36.64, 'lon': 127.43, 'routes': [1]},
      ],
    };

void main() {
  final db = BusStaticDb.fromJson(_small());

  test('searchStops: 이름이 query를 포함하고 정확히 같은 것이 먼저', () {
    expect(db.searchStops('오송역').map((s) => s.name), ['오송역', '오송역앞']);
  });

  test('searchStops: 숫자만이면 빈 목록(번호 검색은 API)', () {
    expect(db.searchStops('12345'), isEmpty);
    expect(db.searchStops('  '), isEmpty);
  });

  test('searchStops: 결과 정류장은 청주 TAGO ID를 그대로 가진다', () {
    final s = db.searchStops('청주터미널').single;
    expect(s.nodeId, 'S3');
    expect(s.sources, [(cityCode: 33010, nodeId: 'S3')]);
    expect(s.latitude, 36.64);
  });

  test('routesOfStop: 경유 노선 목록, 모르는 정류장은 빈 목록', () {
    expect(db.routesOfStop('S2').map((r) => r.routeNo), ['511', 'B3']);
    expect(db.routesOfStop('없음'), isEmpty);
  });

  test('searchRoutes: 앞 글자가 맞는 노선만, 단축도 번호로 찾는다', () {
    expect(db.searchRoutes('51').map((r) => r.routeId), ['R511']);
    expect(db.searchRoutes('B').map((r) => r.routeId), ['RB3']);
    expect(db.searchRoutes(''), isEmpty);
  });

  test('fromJson: schema·cityCode가 다르면 예외', () {
    expect(() => BusStaticDb.fromJson({..._small(), 'schema': 2}), throwsFormatException);
    expect(() => BusStaticDb.fromJson({..._small(), 'cityCode': 12}), throwsFormatException);
  });

  test('load: 에셋이 없으면 null, 번들 에셋은 읽힌다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final missing = await BusStaticDb.load(bundle: _EmptyBundle());
    expect(missing, isNull);
    final real = await BusStaticDb.load();
    expect(real, isNotNull);
    expect(real!.searchStops('한국교원대학교'), isNotEmpty);
  });

  group('NearbyStopService + 정적 DB', () {
    late List<Uri> calls;

    NearbyStopService make() {
      calls = [];
      return NearbyStopService(
        apiKey: 'k',
        staticDb: () async => db,
        client: MockClient((req) async {
          calls.add(req.url);
          return http.Response(jsonEncode({
            'response': {
              'header': {'resultCode': '00'},
              'body': {'items': ''},
            },
          }), 200);
        }),
      );
    }

    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('searchStops: 청주는 호출 없이 DB, 세종만 API(이름 검색)', () async {
      final r = await make().searchStops('오송역');
      expect(r.map((s) => s.nodeId), ['S1', 'S2']);
      expect(calls, hasLength(1));
      expect(calls.single.queryParameters['cityCode'], '12');
      expect(calls.single.queryParameters['nodeNm'], '오송역');
    });

    test('searchStops: 번호 검색은 기존처럼 두 도시 API', () async {
      await make().searchStops('12345');
      expect(calls, hasLength(2));
      expect(calls.every((u) => u.queryParameters['nodeNo'] == '12345'), isTrue);
    });

    test('searchRoutes: 청주는 DB, 세종만 API', () async {
      final r = await make().searchRoutes('511');
      expect(r.map((x) => x.routeId), ['R511']);
      expect(calls.single.queryParameters['cityCode'], '12');
    });

    test('stopRoutes: DB에 있는 청주 정류장은 호출 없음', () async {
      final r = await make().stopRoutes(db.searchStops('청주터미널').single);
      expect(r.map((x) => x.routeNo), ['B3']);
      expect(calls, isEmpty);
    });

    test('stopRoutes: DB에 없는 청주 정류장은 API로 묻는다', () async {
      const stop = BusStopRef(
        nodeId: 'UNKNOWN',
        name: '옛 정류장',
        sources: [(cityCode: 33010, nodeId: 'UNKNOWN')],
      );
      await make().stopRoutes(stop);
      expect(calls, hasLength(1));
      expect(calls.single.path, contains('getSttnThrghRouteList'));
    });

    test('DB가 없으면(null) 모든 도시를 API로', () async {
      final s = NearbyStopService(
        apiKey: 'k',
        staticDb: () async => null,
        client: MockClient((req) async {
          calls.add(req.url);
          return http.Response(jsonEncode({'response': {'header': {'resultCode': '00'}, 'body': {'items': ''}}}), 200);
        }),
      );
      calls = [];
      await s.searchStops('오송역');
      expect(calls, hasLength(2));
    });
  });
}

class _EmptyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw StateError('no asset $key');
}
