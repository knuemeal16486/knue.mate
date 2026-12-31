import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../housing_model.dart' show lonLatToHousingWorld;

/// 3D 캠퍼스맵으로 만든 땅(앱 지도 좌표, 동·남쪽이 +). 학교, 원룸촌, 서호아파트,
/// 정문 쪽 월탄1리와 후문 쪽 탑연삼거리까지다. 이 안에 있을 때만 내 위치를 보여 준다.
const Rect2 kMap3dArea = (left: -570, top: -1181, right: 1231, bottom: 670);
typedef Rect2 = ({double left, double top, double right, double bottom});

/// 이보다 오차가 크면 점을 찍지 않는다. 건물 하나를 가리키지 못한다.
const double kMap3dMaxError = 150;

/// 경계에 서 있을 때 켜졌다 꺼졌다 하지 않게, 나갈 때는 이만큼 더 봐준다.
const double kMap3dLeave = 30;

/// 지금 자리가 지도 안인가. [rough]는 안일 수도 있지만 오차가 너무 큰 것이다.
enum Map3dPlace { inside, outside, rough }

Map3dPlace map3dPlace(double lon, double lat, double error, {bool wasInside = false}) {
  final w = lonLatToHousingWorld(lon, lat);
  final rough = error > kMap3dMaxError;
  final m = rough ? math.min(error, 1500.0) : (wasInside ? kMap3dLeave : 0.0);
  const a = kMap3dArea;
  final on = w.dx >= a.left - m && w.dx <= a.right + m && w.dy >= a.top - m && w.dy <= a.bottom + m;
  if (!on) return Map3dPlace.outside;
  return rough ? Map3dPlace.rough : Map3dPlace.inside;
}

/// 지도에 넘기는 내 위치. 가는 쪽은 걷고 있을 때만 믿을 만하다.
Map<String, Object?> map3dMe(Position p) {
  final w = lonLatToHousingWorld(p.longitude, p.latitude);
  double r(double v) => (v * 10).roundToDouble() / 10;
  return {
    't': 'me',
    'x': r(w.dx),
    'y': r(w.dy),
    'a': math.max(1, p.accuracy.round()),
    if (p.speed >= 0.8 && p.heading >= 0 && p.heading <= 360) 'h': p.heading.round() % 360,
  };
}

/// 기기의 위치 기능. 시험에서 바꿔 끼운다.
class Map3dGps {
  const Map3dGps();
  Future<bool> enabled() => Geolocator.isLocationServiceEnabled();
  Future<LocationPermission> check() => Geolocator.checkPermission();
  Future<LocationPermission> request() => Geolocator.requestPermission();
  Future<void> openSettings() async => Geolocator.openAppSettings();
  Future<void> openService() async => Geolocator.openLocationSettings();

  /// [near]면 GPS로 1초마다, 아니면 배터리를 아끼며 드물게 받는다.
  Stream<Position> watch({required bool near}) {
    final accuracy = near ? LocationAccuracy.best : LocationAccuracy.medium;
    final filter = near ? 0 : 50;
    return Geolocator.getPositionStream(
      locationSettings: switch (defaultTargetPlatform) {
        TargetPlatform.android => AndroidSettings(
          // 정확도를 낮추면 "위치 정확도"가 꺼진 폰은 값을 아예 안 준다. 간격만 늘린다.
          accuracy: near ? accuracy : LocationAccuracy.high,
          distanceFilter: filter,
          intervalDuration: near ? const Duration(seconds: 1) : const Duration(seconds: 20),
          // 구글 위치 서비스를 쓰면 "위치 정확도"가 꺼진 폰에서 지도를 열기만 해도
          // 설정 창이 뜨고, 거절하면 위치를 못 받는다. 폰의 위치 기능을 바로 쓴다.
          forceLocationManager: true,
        ),
        TargetPlatform.iOS => AppleSettings(
          accuracy: accuracy,
          distanceFilter: filter,
          activityType: ActivityType.fitness,
          allowBackgroundLocationUpdates: false,
        ),
        _ => LocationSettings(accuracy: accuracy, distanceFilter: filter),
      },
    );
  }
}

/// 사용자에게 알릴 말과, 있으면 누를 단추.
typedef Map3dNotice = void Function(String text, [String? label, Future<void> Function()? action]);

/// 3D 캠퍼스맵이 떠 있는 동안 내 위치를 받아 지도에 넘긴다.
///
/// - 지도를 열 때는 묻지 않는다. 이미 허락해 둔 폰이면 바로 켜지고, 아니면
///   지도의 "내 위치" 단추를 눌렀을 때 묻는다([start]의 `ask`).
/// - 지도 밖이면 자리를 넘기지 않고, 드물게만 확인하다가 들어오면 다시 자주 받는다.
/// - 앱을 내리면([pause]) 멈추고 돌아오면 잇는다. 자리는 저장하지도 보내지도 않는다.
class Map3dLocator {
  final void Function(Map<String, Object?>) send;
  final Map3dNotice notice;
  final Map3dGps gps;

  Map3dLocator({required this.send, required this.notice, this.gps = const Map3dGps()});

  /// 자리를 찾지 못한다고 알리기까지 기다리는 시간.
  static const _patience = Duration(seconds: 20);

  StreamSubscription<Position>? _sub;
  Timer? _late;
  bool _want = false, _busy = false, _paused = false, _gone = false;
  bool _asked = false;
  bool _near = true;
  int _turn = 0; // 다시 신청하는 사이에 꺼지면 옛 신청을 버린다
  Map3dPlace? _place;

  void _say(String s) {
    if (!_gone) send({'t': 'me', 's': s});
  }

  Future<void> start({bool ask = false}) async {
    _want = true;
    if (ask) _asked = true;
    if (_busy || _gone) return;
    _busy = true;
    try {
      // 누르자마자 단추가 "찾는 중"이 된다. 묻지 않은 때는 켜질 때까지 조용히 둔다.
      if (ask) _say('wait');
      _cancel(); // 켜진 채로 다시 눌러도 처음부터 확인한다
      if (!await gps.enabled()) {
        return _off(ask ? '휴대폰의 위치 기능이 꺼져 있어요.' : null, '위치 켜기', gps.openService);
      }
      var p = await gps.check();
      if (p == LocationPermission.denied && ask) p = await gps.request();
      if (p != LocationPermission.always && p != LocationPermission.whileInUse) {
        final forever = p == LocationPermission.deniedForever;
        return _off(
          !ask ? null : forever ? '위치 권한이 꺼져 있어요. 설정에서 허용해 주세요.' : '위치 권한을 허용하면 지도에 내 위치가 나와요.',
          forever ? '설정 열기' : null,
          forever ? gps.openSettings : null,
        );
      }
      if (!_want || _gone || _paused) return;
      _say('wait');
      _late = Timer(_patience, _tooLong);
      await _listen(near: true);
    } catch (e) {
      debugPrint('Map3dLocator: $e');
      _off(ask ? '내 위치를 가져오지 못했어요.' : null);
    } finally {
      _busy = false;
    }
  }

  /// 오래 기다려도 쓸 만한 자리가 오지 않는다. 까닭은 눌러서 켠 때만 말한다.
  void _tooLong() {
    if (_gone) return;
    if (_place == Map3dPlace.rough) {
      _say('rough');
      if (_asked) notice('대강의 위치만 받고 있어요. 정확한 위치를 켜면 지도에 나와요.', '설정 열기', gps.openSettings);
    } else if (_place == null && _asked) {
      notice('위치 신호를 찾고 있어요. 건물 안이면 창가나 밖에서 더 잘 잡혀요.');
    }
  }

  /// 켜지 못했다. 설정에서 바꾸고 돌아오면 [pause]가 다시 해 본다.
  void _off(String? why, [String? label, Future<void> Function()? action]) {
    _cancel();
    _say('off');
    if (why != null && !_gone) notice(why, label, action);
  }

  Future<void> _listen({required bool near}) async {
    _near = near;
    final turn = ++_turn;
    final old = _sub;
    _sub = null;
    // 플러그인은 위치 흐름을 하나만 두고 나눠 쓴다. 값을 받는 도중에 바로 다시
    // 신청하면 끊기지 않은 옛 흐름을 돌려줘서 간격이 안 바뀐다. 다 끊고 신청한다.
    await old?.cancel();
    if (turn != _turn || _gone) return;
    _sub = gps.watch(near: near).listen(_on, onError: (Object e) {
      debugPrint('Map3dLocator: $e');
      // 쓰는 도중 위치 기능을 끄거나 권한을 거둔 것이다.
      _off(e is LocationServiceDisabledException ? '휴대폰의 위치 기능이 꺼졌어요.' : null, '위치 켜기', gps.openService);
    });
  }

  void _on(Position p) {
    if (_gone || !_want || _paused) return;
    final was = _place;
    final now = map3dPlace(p.longitude, p.latitude, p.accuracy, wasInside: was == Map3dPlace.inside);
    _place = now;
    // GPS가 잡히기 전 잠깐은 대강의 값이 흔하다. 그동안은 점을 그대로 두고 기다린다.
    if (now != Map3dPlace.rough) {
      _late?.cancel();
    } else if (was != now && was != null) {
      _late?.cancel();
      _late = Timer(_patience, _tooLong);
    }
    // 드물게 받던 값은 어림이라, 자주 받기 시작한 다음 값부터 찍는다.
    if (now == Map3dPlace.inside && _near) send(map3dMe(p));
    if (now == Map3dPlace.outside && was != now) _say('out');
    final near = now != Map3dPlace.outside;
    if (near != _near) unawaited(_listen(near: near));
  }

  void _cancel() {
    _turn++;
    _late?.cancel();
    _sub?.cancel();
    _sub = null;
    _place = null;
  }

  /// 사용자가 껐다.
  void stop() {
    _want = _asked = false;
    _cancel();
  }

  void pause(bool on) {
    if (_paused == on) return;
    _paused = on;
    if (on) {
      _cancel();
    } else if (_want && !_busy) {
      unawaited(start());
    }
  }

  void dispose() {
    _gone = true;
    _cancel();
  }
}
