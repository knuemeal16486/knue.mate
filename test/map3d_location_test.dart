import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:knue_mate/features/map/map3d_data.dart';
import 'package:knue_mate/features/map/map3d_location.dart';

Position _p(double lat, double lon, {double acc = 8, double speed = 0, double heading = 0}) => Position(
  latitude: lat,
  longitude: lon,
  timestamp: DateTime(2026, 12, 31),
  accuracy: acc,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: heading,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: 0,
);

// 정류장 표의 실제 좌표
final _campus = _p(36.60817908, 127.35814249); // 교원문화관 앞
final _city = _p(36.62646, 127.51753); // 청주 시내

class _Gps extends Map3dGps {
  bool on = true;
  LocationPermission perm = LocationPermission.whileInUse;
  LocationPermission answer = LocationPermission.whileInUse;
  int asked = 0, open = 0;
  bool? near;
  StreamController<Position>? _c;
  Stream<Position>? _shared;

  @override
  Future<bool> enabled() async => on;
  @override
  Future<LocationPermission> check() async => perm;
  @override
  Future<LocationPermission> request() async {
    asked++;
    return perm = answer;
  }

  @override
  Stream<Position> watch({required bool near}) {
    // 진짜 플러그인처럼, 끊기지 않은 흐름이 있으면 새 설정을 무시하고 그걸 돌려준다.
    if (_shared != null) return _shared!;
    this.near = near;
    open++;
    final c = StreamController<Position>(sync: true, onCancel: () => open--);
    _c = c;
    return _shared = c.stream
        .asBroadcastStream(
          onCancel: (s) {
            s.cancel();
            _shared = null;
          },
        )
        .map((p) => p);
  }

  Future<void> fix(Position p) async {
    _c!.add(p);
    await pumpEventQueue();
  }

  Future<void> fail(Object e) async {
    _c!.addError(e);
    await pumpEventQueue();
  }
}

({Map3dLocator loc, List<Map<String, Object?>> sent, List<(String, String?)> said}) _make(_Gps gps) {
  final sent = <Map<String, Object?>>[];
  final said = <(String, String?)>[];
  final loc = Map3dLocator(send: sent.add, notice: (t, [l, _]) => said.add((t, l)), gps: gps);
  addTearDown(loc.dispose);
  return (loc: loc, sent: sent, said: said);
}

Map<String, Object?> _s(String s) => {'t': 'me', 's': s};

void main() {
  group('지도 안팎', () {
    test('교내와 원룸촌, 정문·후문 정류장은 안이고 시내와 옆 동네는 밖이다', () {
      for (final (lat, lon) in [
        (36.60817908, 127.35814249), // 교원문화관 앞
        (36.60698452, 127.35358464), // 정문
        (36.61744094, 127.35560899), // 후문
        (36.6153606, 127.3555380),
        (36.6122030, 127.352673),
      ]) {
        expect(map3dPlace(lon, lat, 10), Map3dPlace.inside, reason: '$lat, $lon');
      }
      for (final (lat, lon) in [
        (36.62646, 127.51753), // 청주 시내
        (36.5970, 127.3580), // 남쪽
        (36.6092, 127.3440), // 서쪽
        (36.6092, 127.3750), // 동쪽
        (36.6250, 127.3580), // 북쪽
      ]) {
        expect(map3dPlace(lon, lat, 10), Map3dPlace.outside, reason: '$lat, $lon');
      }
    });

    test('경계에서는 깜빡이지 않게 나갈 때 30m를 봐준다', () {
      const lon = 127.3580, edge = 36.6092 + 1240 / 111320; // 북쪽 끝
      const out20 = edge + 20 / 111320, out40 = edge + 40 / 111320;
      expect(map3dPlace(lon, out20, 10), Map3dPlace.outside);
      expect(map3dPlace(lon, out20, 10, wasInside: true), Map3dPlace.inside);
      expect(map3dPlace(lon, out40, 10, wasInside: true), Map3dPlace.outside);
    });

    test('오차가 크면 안이라고 하지 않는다', () {
      expect(map3dPlace(127.358, 36.609, 2000), Map3dPlace.rough);
      expect(map3dPlace(127.51753, 36.62646, 2000), Map3dPlace.outside);
    });
  });

  test('자리는 앱 지도 좌표로, 가는 쪽은 걷고 있을 때만 넘긴다', () {
    final m = map3dMe(_p(36.6092, 127.3544, acc: 7.6, speed: 0.2, heading: 90));
    expect(m, {'t': 'me', 'x': 0.0, 'y': 0.0, 'a': 8});
    expect(map3dMe(_p(36.6092, 127.3544, speed: 1.3, heading: 359.8))['h'], 0);
  });

  test('지도가 하는 말', () {
    final a = Map3dEvent.parse('{"t":"me","on":true}');
    expect((a.type, a.on, a.ask), (Map3dEventType.me, true, false));
    final b = Map3dEvent.parse('{"t":"me","on":true,"ask":true}');
    expect((b.on, b.ask), (true, true));
    expect(Map3dEvent.parse('{"t":"me","on":false}').on, false);
  });

  group('켜고 끄기', () {
    test('허락해 둔 폰은 묻지 않고 켜지고, 자리가 바뀔 때마다 넘긴다', () async {
      final gps = _Gps();
      final t = _make(gps);
      await t.loc.start();
      expect((gps.asked, gps.near), (0, true));
      await gps.fix(_campus);
      await gps.fix(_p(36.6083, 127.3582));
      expect(t.sent.first, _s('wait'));
      expect(t.sent.skip(1).map((m) => m.containsKey('x')), [true, true]);
      expect(t.said, isEmpty);
    });

    test('지도를 열었다고 권한을 묻지 않는다. 단추를 눌러야 묻는다', () async {
      final gps = _Gps()..perm = LocationPermission.denied;
      final t = _make(gps);
      await t.loc.start();
      expect((gps.asked, gps.open), (0, 0));
      expect(t.said, isEmpty);
      await t.loc.start(ask: true);
      expect((gps.asked, gps.open), (1, 1));
    });

    test('거절하면 까닭을, 아주 막아 두었으면 설정을 여는 단추를 보여 준다', () async {
      final gps = _Gps()
        ..perm = LocationPermission.denied
        ..answer = LocationPermission.denied;
      final t = _make(gps);
      await t.loc.start(ask: true);
      expect(t.sent.last, _s('off'));
      expect(t.said.single.$2, isNull);
      gps.perm = LocationPermission.deniedForever;
      await t.loc.start(ask: true);
      expect(t.said.last.$2, '설정 열기');
      // 설정에서 허용하고 돌아오면 저절로 켜진다.
      gps.perm = LocationPermission.whileInUse;
      t.loc.pause(true);
      t.loc.pause(false);
      await pumpEventQueue();
      expect(gps.open, 1);
    });

    test('위치 기능이 꺼져 있거나 도중에 끄면 알린다', () async {
      final gps = _Gps()..on = false;
      final t = _make(gps);
      await t.loc.start(ask: true);
      expect(t.said.single.$2, '위치 켜기');
      gps.on = true;
      await t.loc.start(ask: true);
      await gps.fix(_campus);
      await gps.fail(const LocationServiceDisabledException());
      expect(t.sent.last, _s('off'));
      expect((t.said.length, gps.open), (2, 0));
    });

    test('끄거나 앱을 내리거나 닫으면 GPS를 놓는다', () async {
      final gps = _Gps();
      final t = _make(gps);
      await t.loc.start();
      expect(gps.open, 1);
      t.loc.pause(true);
      await pumpEventQueue();
      expect(gps.open, 0);
      t.loc.pause(false);
      await pumpEventQueue();
      expect(gps.open, 1);
      t.loc.stop();
      await pumpEventQueue();
      expect(gps.open, 0);
      t.loc.pause(true);
      t.loc.pause(false);
      await pumpEventQueue();
      expect(gps.open, 0, reason: '꺼 둔 것은 돌아와도 켜지 않는다');
      await t.loc.start();
      t.loc.dispose();
      await pumpEventQueue();
      expect(gps.open, 0);
    });
  });

  group('지도 밖', () {
    test('자리를 넘기지 않고 드물게만 확인하다가, 들어오면 다시 자주 받는다', () async {
      final gps = _Gps();
      final t = _make(gps);
      await t.loc.start();
      await gps.fix(_city);
      expect(t.sent, [_s('wait'), _s('out')]);
      expect((gps.near, gps.open), (false, 1));
      await gps.fix(_city);
      expect(t.sent.length, 2, reason: '같은 말을 되풀이하지 않는다');
      await gps.fix(_campus); // 드물게 받던 어림값
      expect(t.sent.length, 2);
      expect((gps.near, gps.open), (true, 1));
      await gps.fix(_campus);
      expect(t.sent.last.containsKey('x'), true);
      await gps.fix(_city);
      expect(t.sent.last, _s('out'));
    });

    test('밖에서 단추를 다시 누르면 새로 확인하고 다시 알린다', () async {
      final gps = _Gps();
      final t = _make(gps);
      await t.loc.start();
      await gps.fix(_city);
      await t.loc.start(ask: true);
      expect((gps.near, gps.open), (true, 1));
      await gps.fix(_city);
      expect(t.sent.last, _s('out'));
    });
  });

  testWidgets('대강의 위치만 오면 20초 뒤에 정확한 위치를 켜 달라고 한다', (tester) async {
    final gps = _Gps();
    final t = _make(gps);
    await tester.runAsync(() async {}); // 시계를 시험 것으로
    unawaited(t.loc.start(ask: true));
    await tester.pump();
    gps._c!.add(_p(36.609, 127.358, acc: 2000));
    await tester.pump(const Duration(seconds: 10));
    gps._c!.add(_p(36.609, 127.358, acc: 2000));
    await tester.pump(const Duration(seconds: 5));
    expect(t.said, isEmpty);
    await tester.pump(const Duration(seconds: 6));
    expect(t.sent.last, _s('rough'));
    expect(t.said.single.$2, '설정 열기');
    // 그 뒤에 정확한 값이 오면 찍는다.
    gps._c!.add(_campus);
    await tester.pump();
    expect(t.sent.last.containsKey('x'), true);
    t.loc.dispose();
    await tester.pump();
  });
}
