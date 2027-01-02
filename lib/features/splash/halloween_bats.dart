import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// 박쥐 한 마리의 지금 모습.
typedef BatPose = ({
  /// 몸 가운데(화면 좌표).
  Offset at,

  /// 날개를 다 폈을 때의 너비.
  double span,

  /// 날갯짓(라디안). sin이 1이면 날개를 다 올린 것, -1이면 다 내린 것.
  double phase,

  /// 나는 쪽으로 기운 만큼(라디안).
  double tilt,

  /// 글씨 앞으로 나는지. 아니면 글씨 뒤로 난다.
  bool front,
});

/// 길목: (몇 초, 가로, 세로, 로고 너비에 견준 날개 너비).
/// 가로·세로는 가운데가 0, 로고 끝이 ±1, 화면 끝이 ±2. 2를 넘으면 화면 밖이다.
typedef _Stop = (double, double, double, double);

class _Bat {
  final List<_Stop> stops;

  /// 마지막에 머물 자리. 여기만 로고 크기로 잰다(±1이 로고 끝). 없으면 날아가 버린다.
  final _Stop? home;

  /// 1초에 퍼덕이는 횟수. 몸집이 작을수록 빠르다.
  final double beat;
  final bool front;

  const _Bat(this.stops, {this.home, required this.beat, this.front = true});
}

// 셋은 할로윈 아이콘과 같은 자리(오른쪽 위 큰 것, 왼쪽·오른쪽 작은 것)에 남는다.
const List<_Bat> _bats = [
  // 오른쪽 위에 남는 큰 것. 어두운 화면에서는 달 앞이다.
  _Bat(
    [
      (0.20, -2.5, 1.5, 0.20),
      (0.65, -0.3, 1.4, 0.30),
      (1.05, 1.5, 0.9, 0.36),
      (1.45, 1.2, -1.25, 0.34),
      (1.80, -0.2, -1.5, 0.30),
    ],
    home: (2.45, 0.68, -1.44, 0.32),
    beat: 3.7,
  ),
  // 글씨 뒤로 로고를 한 바퀴 도는 작은 무리
  _Bat(
    [
      (0.00, -2.3, 1.25, 0.13),
      (0.50, -0.7, 0.75, 0.17),
      (0.95, 0.7, -0.15, 0.17),
      (1.35, 1.25, -1.30, 0.15),
      (1.80, 0.1, -1.65, 0.12),
      (2.25, -1.3, -1.20, 0.13),
      (2.70, -1.45, 0.5, 0.15),
      (3.15, -0.3, 1.4, 0.16),
      (3.65, 1.3, 1.6, 0.15),
      (4.15, 2.4, 0.8, 0.13),
    ],
    beat: 5.2,
    front: false,
  ),
  _Bat(
    [
      (0.14, -2.3, 1.45, 0.11),
      (0.66, -0.9, 1.05, 0.14),
      (1.12, 0.5, 0.25, 0.15),
      (1.55, 1.45, -0.95, 0.14),
      (2.00, 0.6, -1.5, 0.12),
      (2.45, -0.7, -1.75, 0.11),
      (2.90, -1.6, -0.9, 0.12),
      (3.40, -1.5, 0.9, 0.14),
      (3.90, -0.5, 2.3, 0.13),
    ],
    beat: 5.6,
    front: false,
  ),
  _Bat(
    [
      (0.30, 2.3, -1.35, 0.11),
      (0.80, 0.6, -1.1, 0.14),
      (1.25, -0.6, -0.3, 0.16),
      (1.70, -1.35, 1.05, 0.16),
      (2.20, -0.1, 1.45, 0.14),
      (2.65, 1.2, 1.25, 0.14),
      (3.10, 1.55, -0.2, 0.14),
      (3.55, 0.9, -1.6, 0.13),
      (4.05, 0.2, -2.3, 0.11),
    ],
    beat: 5.0,
    front: false,
  ),
  _Bat(
    [
      (0.48, 2.3, -1.15, 0.10),
      (1.00, 0.9, -0.85, 0.13),
      (1.48, -0.4, 0.1, 0.14),
      (1.95, -1.3, 1.25, 0.15),
      (2.45, -0.5, 1.7, 0.13),
      (2.95, 0.7, 1.6, 0.13),
      (3.45, 1.6, 0.7, 0.14),
      (3.95, 2.4, -0.6, 0.13),
    ],
    beat: 5.4,
    front: false,
  ),
  // 코앞을 가로지르는 큰 것 둘
  _Bat([
    (0.80, 2.8, -1.25, 0.46),
    (1.20, 0.6, -1.5, 0.52),
    (1.60, -1.2, -1.35, 0.55),
    (2.05, -3.0, -1.1, 0.58),
  ], beat: 3.3),
  _Bat([
    (1.85, -3.0, 1.55, 0.48),
    (2.30, -0.9, 1.6, 0.52),
    (2.75, 0.8, 1.5, 0.56),
    (3.20, 3.0, 1.4, 0.60),
  ], beat: 3.2),
  // 왼쪽과 오른쪽에 남는 작은 것
  _Bat(
    [
      (0.55, 1.2, -2.3, 0.14),
      (1.00, -0.2, -1.45, 0.20),
      (1.40, -1.5, -1.2, 0.23),
      (1.75, -1.5, 0.1, 0.22),
    ],
    home: (2.20, -0.84, -0.86, 0.20),
    beat: 4.6,
  ),
  _Bat(
    [
      (0.90, 2.3, 0.6, 0.14),
      (1.25, 0.8, 1.45, 0.20),
      (1.60, -0.7, 1.35, 0.21),
      (1.95, 1.6, 0.6, 0.18),
      (2.25, 1.55, -0.3, 0.18),
    ],
    home: (2.60, 1.08, -0.64, 0.17),
    beat: 4.9,
  ),
];

final int kBatCount = _bats.length;

/// 머물 자리. 화면 가운데가 기준이고, 눕힌 폰에서도 화면 위로 나가지 않는다.
Offset _perch(_Stop home, Size screen, double logo) {
  final (_, x, y, span) = home;
  return Offset(
    x * logo / 2,
    math.max(y * logo * 660 / 720 / 2, span * logo * 0.25 - screen.height / 2),
  );
}

/// [i]번째 박쥐가 [t]초에 어디서 어떻게 날고 있는지. 순수 함수 — 테스트 대상.
/// [logo]는 화면 한가운데 놓인 로고 그림의 너비.
BatPose batPoseAt(int i, double t, Size screen, double logo) {
  final bat = _bats[i];
  final half = Offset(logo / 2, logo * 660 / 720 / 2);
  final center = screen.center(Offset.zero);

  double spread(double v, double logoHalf, double screenHalf) {
    final a = v.abs();
    return v.sign *
        (a <= 1
            ? a * logoHalf
            : a <= 2
            ? logoHalf + (a - 1) * (screenHalf - logoHalf)
            : screenHalf + (a - 2) * logoHalf);
  }

  // 눕힌 폰은 로고 위아래가 좁다. 큰 박쥐가 글씨를 덮지 않게 그만큼 작아진다.
  final most = math.max((center.dy - half.dy) * 1.5, 24.0);
  final path = [
    for (final (time, x, y, span) in bat.stops)
      (
        time,
        Offset(spread(x, half.dx, center.dx), spread(y, half.dy, center.dy)),
        math.min(span * logo, most),
      ),
    if (bat.home case final home?)
      (home.$1, _perch(home, screen, logo), math.min(home.$4 * logo, most)),
  ];

  // 길목 사이를 모난 데 없이 잇는다. 길목에서의 빠르기는 앞뒤 길목으로 정하고, 머물 자리에는 멈춰 선다.
  final last = path.length - 1;
  (Offset, double) speedAt(int k) {
    if (k == last && bat.home != null) return (Offset.zero, 0);
    final (t0, p0, s0) = path[math.max(k - 1, 0)];
    final (t1, p1, s1) = path[math.min(k + 1, last)];
    return ((p1 - p0) / (t1 - t0), (s1 - s0) / (t1 - t0));
  }

  Offset at;
  Offset velocity;
  double span;
  if (t <= path.first.$1) {
    (_, at, span) = path.first;
    velocity = Offset.zero;
  } else if (t >= path.last.$1) {
    (_, at, span) = path.last;
    velocity = Offset.zero;
  } else {
    final k = path.lastIndexWhere((p) => p.$1 <= t);
    final (t0, p0, s0) = path[k];
    final (t1, p1, s1) = path[k + 1];
    final (v0, g0) = speedAt(k);
    final (v1, g1) = speedAt(k + 1);
    final d = t1 - t0, u = (t - t0) / d, w = 1 - u;
    final h0 = w * w * (1 + 2 * u), h1 = u * u * (1 + 2 * w);
    final m0 = u * w * w * d, m1 = -u * u * w * d;
    at = p0 * h0 + p1 * h1 + v0 * m0 + v1 * m1;
    span = s0 * h0 + s1 * h1 + g0 * m0 + g1 * m1;
    velocity =
        (p1 - p0) * (6 * u * w / d) +
        v0 * (w * (1 - 3 * u)) +
        v1 * (u * (3 * u - 2));
  }

  final phase = 2 * math.pi * (bat.beat * t + i * 0.37);
  // 날개를 내리치면 몸이 떠오르고, 올리면 가라앉는다. 머물러 있을 땐 조금씩 떠다닌다.
  final drift = bat.home == null
      ? 0.0
      : ((t - bat.home!.$1) / 0.6).clamp(0.0, 1.0);
  at += Offset(
    drift * logo * 0.018 * math.sin(t * 2.1 + i),
    math.sin(phase) * span * 0.055 +
        drift * logo * 0.014 * math.sin(t * 2.9 + i * 2),
  );
  return (
    at: center + at,
    span: span,
    phase: phase,
    tilt: (velocity.dx / logo * 0.16).clamp(-0.5, 0.5),
    front: bat.front,
  );
}

/// 할로윈(10월 31일) 시작 화면. 로고([child]) 앞뒤로 박쥐가 화면 전체를 퍼덕이며 날아다닌다.
///
/// 그림 파일이 아니라 앱이 그린다 — 로고 상자 밖까지 날아야 하고, 화면이 바뀔 때마다 그려야 날갯짓이 매끄럽다.
class HalloweenBats extends StatefulWidget {
  final double logoWidth;
  final bool isDark;
  final Widget child;

  const HalloweenBats({
    super.key,
    required this.logoWidth,
    required this.isDark,
    required this.child,
  });

  @override
  State<HalloweenBats> createState() => _HalloweenBatsState();
}

class _HalloweenBatsState extends State<HalloweenBats>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _seconds = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      // 앱이 막 켜질 땐 화면이 자주 멈칫한다. 그만큼 건너뛰지 않고 날던 데서 이어 난다.
      final step =
          (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
      _last = now;
      _seconds.value += math.min(step, 0.05);
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _BatsPainter painter({required bool front}) => _BatsPainter(
      _seconds,
      logo: widget.logoWidth,
      isDark: widget.isDark,
      front: front,
    );
    return CustomPaint(
      painter: painter(front: false),
      foregroundPainter: painter(front: true),
      child: widget.child,
    );
  }
}

class _BatsPainter extends CustomPainter {
  final ValueNotifier<double> seconds;
  final double logo;
  final bool isDark;
  final bool front;

  _BatsPainter(
    this.seconds, {
    required this.logo,
    required this.isDark,
    required this.front,
  }) : super(repaint: seconds);

  @override
  void paint(Canvas canvas, Size size) {
    final t = seconds.value;
    final moon = Rect.fromCircle(
      center:
          size.center(_perch(_bats.first.home!, size, logo)) +
          Offset(logo * 0.03, logo * -0.06),
      radius: logo * 0.19,
    );
    if (isDark && !front) _paintMoon(canvas, moon, t);
    for (var i = 0; i < kBatCount; i++) {
      final bat = batPoseAt(i, t, size, logo);
      if (bat.front != front) continue;
      if (!(Offset.zero & size).inflate(bat.span).contains(bat.at)) continue;
      _paintBat(canvas, bat, isDark ? _pale : _ink, far: !front);
      if (isDark && moon.inflate(bat.span).contains(bat.at)) {
        // 달 앞을 지나는 만큼은 검은 그림자가 된다.
        canvas
          ..save()
          ..clipPath(Path()..addOval(moon));
        _paintBat(canvas, bat, _ink, far: false);
        canvas.restore();
      }
    }
  }

  static const _ink = (Color(0xFF2B1F3A), Color(0xFF45335C), Color(0xFFFFB54D));
  static const _pale = (
    Color(0xFFD3C5F2),
    Color(0xFFA892D8),
    Color(0xFF1D1430),
  );

  void _paintMoon(Canvas canvas, Rect moon, double t) {
    final show = Curves.easeOut.transform((t / 0.8).clamp(0.0, 1.0));
    final center = moon.center, r = moon.width / 2;
    canvas.drawCircle(
      center,
      r * 2.3,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          r * 2.3,
          [
            const Color(0xFFFFDE8A).withValues(alpha: 0.34 * show),
            const Color(0x00FFDE8A),
          ],
          [0.35, 1],
        ),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader =
            ui.Gradient.radial(center + Offset(-r * 0.3, -r * 0.35), r * 1.5, [
              const Color(0xFFFFF3C9).withValues(alpha: show),
              const Color(0xFFFFD978).withValues(alpha: show),
            ]),
    );
    final crater = Paint()
      ..color = const Color(0xFFEFC163).withValues(alpha: 0.35 * show);
    for (final (x, y, s) in const [
      (0.42, -0.38, 0.17),
      (0.58, 0.18, 0.11),
      (-0.18, -0.56, 0.10),
      (-0.45, 0.48, 0.14),
    ]) {
      canvas.drawCircle(center + Offset(x * r, y * r), s * r, crater);
    }
  }

  /// [colors]는 (몸, 날개막, 눈). [far]면 멀리 있는 것처럼 바탕에 조금 묻힌다.
  void _paintBat(
    Canvas canvas,
    BatPose bat,
    (Color, Color, Color) colors, {
    required bool far,
  }) {
    final back = isDark ? const Color(0xFF0D0D0F) : Colors.white;
    Color fade(Color c) => far ? Color.lerp(c, back, 0.32)! : c;
    final body = fade(colors.$1), skin = fade(colors.$2), eye = colors.$3;
    canvas
      ..save()
      ..translate(bat.at.dx, bat.at.dy)
      ..rotate(bat.tilt)
      ..scale(bat.span / 104); // 아래 치수에서 날개를 다 편 너비

    Offset to(Offset from, double length, double degrees) {
      final a = degrees * math.pi / 180;
      return from + Offset(math.cos(a), -math.sin(a)) * length;
    }

    // 어깨부터 흔들고 손목, 손가락이 조금씩 늦게 따라온다.
    final arm = 20 + 42 * math.sin(bat.phase);
    final hand = 4 + 36 * math.sin(bat.phase - 0.9);
    final finger = hand + 8 * math.sin(bat.phase - 1.6);
    const shoulder = Offset(3.5, -3);
    const hip = Offset(2.5, 11);
    final elbow = to(shoulder, 16, arm);
    final wrist = to(elbow, 19, hand);
    final tip = to(wrist, 17, finger - 48);
    final second = to(wrist, 25, finger - 96);
    final third = to(wrist, 25, finger - 146);
    Offset dent(Offset a, Offset b, Offset toward, double k) =>
        Offset.lerp(Offset.lerp(a, b, 0.5), toward, k)!;
    final lead = to(wrist, 11, hand - 6);
    final d1 = dent(tip, second, wrist, 0.38);
    final d2 = dent(second, third, wrist, 0.40);
    final d3 = dent(third, hip, shoulder, 0.42);
    final wing = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(elbow.dx, elbow.dy - 1, wrist.dx, wrist.dy)
      ..quadraticBezierTo(lead.dx, lead.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(d1.dx, d1.dy, second.dx, second.dy)
      ..quadraticBezierTo(d2.dx, d2.dy, third.dx, third.dy)
      ..quadraticBezierTo(d3.dx, d3.dy, hip.dx, hip.dy)
      ..close();
    final bones = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..quadraticBezierTo(elbow.dx, elbow.dy - 1, wrist.dx, wrist.dy)
      ..quadraticBezierTo(lead.dx, lead.dy, tip.dx, tip.dy)
      ..moveTo(wrist.dx, wrist.dy)
      ..lineTo(second.dx, second.dy)
      ..moveTo(wrist.dx, wrist.dy)
      ..lineTo(third.dx, third.dy);
    final fill = Paint()..color = body;
    final line = Paint()
      ..color = body
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..scale(side, 1)
        ..drawPath(wing, Paint()..color = skin)
        ..drawPath(bones, line)
        // 귀와 발
        ..drawPath(
          Path()
            ..moveTo(7.8, -9)
            ..quadraticBezierTo(10, -16, 8.6, -22)
            ..quadraticBezierTo(3.6, -19.5, 1.2, -13)
            ..close(),
          fill,
        )
        ..drawOval(const Rect.fromLTRB(1.2, 9.5, 4.8, 15), fill)
        ..restore();
    }
    canvas
      ..drawOval(const Rect.fromLTRB(-7.2, -7, 7.2, 13.5), fill)
      ..drawCircle(const Offset(0, -8), 8.4, fill);
    for (final x in far ? const <double>[] : const [-3.2, 3.2]) {
      canvas.drawCircle(Offset(x, -8), 1.9, Paint()..color = eye);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BatsPainter old) =>
      old.logo != logo || old.isDark != isDark;
}
