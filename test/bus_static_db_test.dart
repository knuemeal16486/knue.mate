// 청주 정적 버스 DB(2026-12-13). 작은 JSON으로 규칙을 고정하고, 실제 에셋이 번들에 들어 있는지도 본다.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/bus_route_snapshot.dart';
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

  test('headingOf: 많은 노선이 가는 다음 정류장, 이름이 같으면 건너뛰고, 더 가지 않으면 종점', () {
    BusStaticDb of(List<String> names, List<List<int>> seqs) => BusStaticDb.fromJson({
          'schema': 1,
          'cityCode': 33010,
          'routes': [
            for (final (i, seq) in seqs.indexed) {'id': 'R$i', 'no': '$i', 'label': '$i', 'seq': seq},
          ],
          'stops': [
            for (final (i, name) in names.indexed)
              {'id': 'S$i', 'name': name, 'no': '10$i', 'lat': 36.6, 'lon': 127.3, 'routes': <int>[]},
          ],
        });
    final one = of(['역', '시장', '학교'], [[0, 2], [0, 1, 2], [0, 1]]);
    expect(one.headingOf('S0'), '시장 방면');
    expect(one.headingOf('S1'), '학교 방면'); // 여기서 끝나는 노선은 세지 않는다
    expect(one.headingOf('S2'), '종점');
    expect(one.headingOf('없음'), isNull);
    // 나란히 선 같은 이름의 정류장은 방면까지 같아서 번호로 가른다.
    final twin = of(['역', '역', '시장'], [[0, 1, 2]]);
    expect([twin.headingOf('S0'), twin.headingOf('S1')], ['시장 방면 · 100', '시장 방면 · 101']);
  });

  test('stopSideLabel: 사용자가 정한 이름, 자료의 방면, 번호 순', () {
    BusStopRef stop(String id, {String? no}) =>
        BusStopRef(nodeId: id, name: '역', nodeNo: no, sources: [(cityCode: 33010, nodeId: id)]);
    expect(stopSideLabel(stop('CJB271000402', no: '3333'), db), '월탄1리 방면');
    expect(stopSideLabel(stop('S1', no: '7'), db), '오송역앞 방면');
    expect(stopSideLabel(stop('세종', no: '7'), db), '7');
    expect(stopSideLabel(stop('S1'), null), '');
  });

  test('실제 자료에서 이름이 같은 정류장은 곁말이 모두 다르다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final real = (await BusStaticDb.load())!;
    List<String> rows(String q) =>
        [for (final s in real.searchStops(q)) '${s.name} ${stopSideLabel(s, real)}'];
    expect(rows('교원대'), hasLength(6));
    expect(rows('탑연삼거리'), unorderedEquals(['탑연삼거리 궁평3리 방면', '탑연삼거리 월곡초등학교 방면']));
    expect(rows('월탄1리'), unorderedEquals(['월탄1리 교원대 방면', '월탄1리 교원대 후문 방면']));
    for (final q in ['교원대', '탑연삼거리', '월탄1리', '조치원역', '청주역', '오송역', '고속버스터미널']) {
      expect(rows(q).toSet(), hasLength(rows(q).length), reason: '${rows(q)}');
    }
  });

  test('실제 자료에서 띄어 쓰거나 앞에 청주를 붙여도 정류장을 찾는다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final real = (await BusStaticDb.load())!;
    Set<String> names(String q) => {for (final s in real.searchStops(q)) s.name};
    expect(names('교원대 정문'), {'한국교원대정문'});
    expect(names('청주터미널'), containsAll(['고속버스터미널', '시외버스터미널']));
    expect(names('청주역'), {'청주역'});
    expect(names('청주없는곳'), isEmpty);
  });

  // "747"과 "747 단축"이 검색에 똑같은 "747" 두 줄로 나왔다.
  test('실제 자료에서 번호가 같은 노선은 단축인지, 어디서 어디까지인지로 가려진다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final real = (await BusStaticDb.load())!;
    List<String> rows(String no) => [
      for (final r in real.searchRoutes(no)) [r.title, r.startName, r.endName].nonNulls.join(' '),
    ];
    expect(rows('747'), ['747', '747 단축 오송역5 고속버스터미널']);
    expect(rows('B3'), ['B3', 'B3 단축 청주국제공항 오송역종점', 'B3 단축 세종터미널 출발 오송역종점']);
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

  test('실제 자료는 공식 노선과 정류장 순서·번호가 같다(교차로 같은 도로 지점이 섞이지 않는다)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final real = (await BusStaticDb.load())!;
    for (final e in kRouteStopsSnapshot.entries) {
      final mine = real.stopsOfRoute(e.key);
      expect(mine.map((s) => s.nodeId), e.value.map((s) => s.nodeId), reason: e.key);
      expect(mine.map((s) => s.nodeOrd), e.value.map((s) => s.nodeOrd), reason: e.key);
      for (final (i, s) in mine.indexed) {
        if (s.nodeNo != null) expect(s.nodeNo, e.value[i].nodeNo, reason: s.nodeName);
      }
    }
    expect(real.stopsOfRoute('없음'), isEmpty);
    // 도로 지점은 버스가 서지 않아, 골라도 도착 정보가 영영 안 나온다.
    expect(real.searchStops('노드0001'), isEmpty);
    expect(
      real.searchStops('탑연삼거리').map((s) => s.nodeNo),
      unorderedEquals(['3308', '3309']),
    );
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

    test('routeStops: 노선정보를 못 받으면 앱에 든 청주 노선으로, 세종은 실패를 알린다', () async {
      final svc = NearbyStopService(
        apiKey: 'k',
        staticDb: () async => db,
        client: MockClient((_) async => http.Response('', 403)),
      );
      final stops = await svc.routeStops(
        const BusRouteRef(routeId: 'R511', routeNo: '511', cityCode: 33010),
      );
      expect(stops.map((s) => (s.nodeName, s.nodeOrd)), [('오송역', 1), ('오송역앞', 2)]);
      // 학교 노선은 방향까지 든 공식 자료가 먼저다.
      final campus = await svc.routeStops(
        BusRouteRef(routeId: kRouteStopsSnapshot.keys.first, routeNo: '513', cityCode: 33010),
      );
      expect(campus.map((s) => s.upDownCd).toSet(), {0, 1});
      await expectLater(
        svc.routeStops(const BusRouteRef(routeId: 'SJB1', routeNo: '991', cityCode: 12)),
        throwsA(isA<TagoApiException>()),
      );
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
