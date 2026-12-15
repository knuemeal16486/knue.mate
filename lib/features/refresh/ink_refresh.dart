import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../ui_utils.dart';
import '../splash/season_splash.dart' show SplashSeason, splashSeasonOf;

/// 당겨서 새로 고침 — 당기는 만큼 로고의 'M'이 손글씨로 써진다.
///
/// 언제 새로 고칠지(당김 판정·중복 방지·완료)는 Flutter의 [RefreshIndicator.noSpinner]에
/// 그대로 맡기고, 여기서는 빈자리와 글씨만 그린다.

// ── 애셋(assets/refresh/ink_m.webp): 글씨 모양만 든 흰 그림 30칸(6열 × 5행) ──

const String kInkSheetAsset = 'assets/refresh/ink_m.webp';
const int kInkFrames = 30;
const int kInkColumns = 6;

/// 애셋 한 칸의 픽셀 크기. 애셋을 다시 만들면 같이 고친다 — 테스트가 맞춰 본다.
const Size kInkCell = Size(152, 138);

/// 화면에 그리는 글씨 높이와, 불러오는 동안 벌려 두는 빈자리 높이.
const double kInkHeight = 44;
const double kInkGap = 68;

/// 새로 고침이 순식간에 끝나도 글씨가 번쩍 사라지지 않게 최소한 이만큼은 보여 준다.
/// 내용은 받는 대로 먼저 바뀐다 — 늦어지는 건 글씨가 걷히는 시점뿐이다.
const Duration kInkMinShow = Duration(milliseconds: 450);

/// 당긴 거리 → 0..1. **1이면 지금 놓았을 때 새로 고쳐진다.** 순수 함수 — 테스트 대상.
///
/// RefreshIndicator의 기준이 스크롤 방식마다 다르다(Flutter 3.41.2 소스 확인).
/// 화면 높이의 1/4을 다 당겨야 하는 건 Android(끝에서 멈춤)이고, iPhone(바운스,
/// [bounces])은 그 2/3에서 이미 "놓으면 새로 고침"이 된다.
double inkPullProgress(
  double drag,
  double viewport, {
  required bool bounces,
}) {
  if (viewport <= 0) return 0;
  final need = viewport * 0.25 / (bounces ? 1.5 : 1);
  return (drag / need).clamp(0.0, 1.0);
}

/// 진행률 → 그릴 칸 번호. 아직 획이 없으면 -1. 순수 함수 — 테스트 대상.
int inkFrameOf(double progress) =>
    (progress.clamp(0.0, 1.0) * kInkFrames).ceil() - 1;

/// 불러오는 동안의 반복(0..1) → 글씨 진행률. 다 써진 M을 잠깐 보여 준 뒤 다시 쓴다.
/// 순수 함수 — 테스트 대상.
double inkLoopProgress(double t) => t < 0.22 ? 1 : (t - 0.22) / 0.78;

/// 빈자리를 [gap]만큼 벌리려면 내용을 얼마나 더 내려야 하는지. iPhone은 당기면 내용이
/// 스스로 내려오므로([natural]) 모자란 만큼만 옮긴다. 순수 함수 — 테스트 대상.
double inkExtraShift(double gap, double natural) => math.max(0, gap - natural);

/// 계절 색(왼쪽 → 오른쪽). 시작 화면 로고의 M에서 뽑은 값이다.
List<Color> inkSeasonColors(SplashSeason season, {required bool isDark}) =>
    switch ((season, isDark)) {
      (SplashSeason.spring, false) => const [
        Color(0xFFBE7E90),
        Color(0xFFC37676),
        Color(0xFFC48B6A),
      ],
      (SplashSeason.spring, true) => const [
        Color(0xFFEDA3BD),
        Color(0xFFF09893),
        Color(0xFFE7A67C),
      ],
      (SplashSeason.summer, false) => const [
        Color(0xFF5DBBA5),
        Color(0xFF50B9B9),
        Color(0xFF4090BE),
      ],
      (SplashSeason.summer, true) => const [
        Color(0xFF6ED2BC),
        Color(0xFF54CCCC),
        Color(0xFF63B8EB),
      ],
      (SplashSeason.autumn, false) => const [
        Color(0xFFB68C70),
        Color(0xFFAA6751),
        Color(0xFFAB5143),
      ],
      (SplashSeason.autumn, true) => const [
        Color(0xFFD9AA84),
        Color(0xFFE49677),
        Color(0xFFF08771),
      ],
      (SplashSeason.winter, false) => const [
        Color(0xFF819CB4),
        Color(0xFF7D98BF),
        Color(0xFF7589C2),
      ],
      (SplashSeason.winter, true) => const [
        Color(0xFF9AC3D9),
        Color(0xFF95B7E3),
        Color(0xFF95AFED),
      ],
    };

class InkRefresh extends StatefulWidget {
  final Future<void> Function() onRefresh;

  /// 세로로 스크롤되는 화면 하나. 짧아도 당겨지게 AlwaysScrollableScrollPhysics를 준다.
  final Widget child;

  /// 글씨 색 하나로 칠한다(색 머리글 위). 비우면 계절 색.
  final Color? color;

  /// 글씨가 나올 자리의 위쪽 여백(상태 표시줄을 덮는 화면에서만).
  final double topInset;

  /// 내용을 추가로 내린 거리를 알려 준다 — 머리글 뒤 배경을 이어 칠할 때 쓴다.
  final ValueNotifier<double>? extraShift;

  /// 테스트용(계절). 비우면 지금 시각.
  final DateTime? now;

  const InkRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.color,
    this.topInset = 0,
    this.extraShift,
    this.now,
  });

  @override
  State<InkRefresh> createState() => _InkRefreshState();
}

class _InkRefreshState extends State<InkRefresh> with TickerProviderStateMixin {
  /// 벌리려는 빈자리(픽셀). 당길 땐 손가락을, 놓은 뒤엔 애니메이션을 따른다.
  late final AnimationController _gap = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );

  /// iPhone 바운스로 이미 벌어진 높이.
  final ValueNotifier<double> _natural = ValueNotifier<double>(0);

  double _drag = 0;
  double _progress = 0;
  bool _pulling = false;
  bool _armed = false;
  bool _loading = false;

  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    _onSheet,
    onError: (error, _) => debugPrint('InkRefresh: 그림 읽기 실패: $error'),
  );
  ui.Image? _sheet;

  @override
  void initState() {
    super.initState();
    _gap.addListener(_reportShift);
    _natural.addListener(_reportShift);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = const AssetImage(
      kInkSheetAsset,
    ).resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _onSheet(ImageInfo info, bool _) {
    // 받은 ImageInfo는 우리 몫이라 다 쓰면 dispose한다. 그림은 복제본을 들고 있는다.
    final image = info.image.clone();
    info.dispose();
    if (!mounted) {
      image.dispose();
      return;
    }
    setState(() {
      _sheet?.dispose();
      _sheet = image;
    });
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _sheet?.dispose();
    _gap.dispose();
    _loop.dispose();
    _natural.dispose();
    super.dispose();
  }

  void _reportShift() {
    widget.extraShift?.value = inkExtraShift(_gap.value, _natural.value);
  }

  void _onStatus(RefreshIndicatorStatus? status) {
    switch (status) {
      case RefreshIndicatorStatus.drag:
        _loop
          ..stop()
          ..value = 0;
        _gap.stop();
        _drag = 0;
        _progress = 0;
        _pulling = true;
        _armed = false;
        _loading = false;
      case RefreshIndicatorStatus.armed:
        _armed = true; // 같은 알림이 곧 _onScroll로 올라온다.
      case RefreshIndicatorStatus.snap:
        _pulling = false;
        _progress = 1;
        _loading = true;
        _loop.repeat();
        _settle(kInkGap);
      case RefreshIndicatorStatus.done:
        // 다 써진 M인 채로 걷는다.
        _loop.stop();
        _loading = false;
        _progress = 1;
        _settle(0);
      case RefreshIndicatorStatus.canceled:
        _pulling = false;
        _settle(0);
      case RefreshIndicatorStatus.refresh || null:
        break;
    }
  }

  void _settle(double to) {
    unawaited(
      _gap
          .animateTo(
            to,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          )
          .orCancel
          .then((_) {
            if (mounted && to == 0) _progress = 0;
          })
          .catchError((Object _) {}), // 도중에 다시 당기면 취소된다.
    );
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    _natural.value = math.max(0, n.metrics.minScrollExtent - n.metrics.pixels);
    if (!_pulling) return false;
    if (n is ScrollUpdateNotification) {
      _drag -= n.scrollDelta ?? 0;
    } else if (n is OverscrollNotification) {
      _drag -= n.overscroll;
    } else {
      return false;
    }
    final bounces = _natural.value > 0;
    // iPhone은 한 번 다 채우면 조금 되돌려도 새로 고쳐진다 — 글씨도 그대로 둔다.
    final next = bounces && _armed
        ? 1.0
        : inkPullProgress(
            _drag,
            n.metrics.viewportDimension,
            bounces: bounces,
          );
    if (next >= 1 && _progress < 1) KnueHaptics.light();
    _progress = next;
    _gap.value = kInkGap * next;
    return false;
  }

  Future<void> _refresh() => Future.wait([
    widget.onRefresh(),
    Future<void>.delayed(kInkMinShow),
  ]);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = widget.color;

    // '동작 줄이기'면 Flutter 기본 동그라미를 쓴다.
    if (MediaQuery.disableAnimationsOf(context)) {
      return RefreshIndicator(
        onRefresh: widget.onRefresh,
        edgeOffset: widget.topInset,
        child: widget.child,
      );
    }

    final colors = ink != null
        ? [ink, ink]
        : inkSeasonColors(
            splashSeasonOf(widget.now ?? DateTime.now()),
            isDark: isDark,
          );

    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: RefreshIndicator.noSpinner(
            onRefresh: _refresh,
            onStatusChange: _onStatus,
            child: AnimatedBuilder(
              animation: Listenable.merge([_gap, _natural]),
              builder: (context, child) => Transform.translate(
                offset: Offset(0, inkExtraShift(_gap.value, _natural.value)),
                child: child,
              ),
              child: widget.child,
            ),
          ),
        ),
        Positioned(
          top: widget.topInset,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: Listenable.merge([_gap, _natural, _loop]),
              builder: (context, _) => _buildInk(colors),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInk(List<Color> colors) {
    // 벌어진 만큼만 보인다(내용을 덮지 않는다). 당기는 중이 아닌 평범한 바운스엔 안 나온다.
    if (!_pulling && !_loading && _gap.value < 1) {
      return const SizedBox.shrink();
    }
    final height = math.max(_gap.value, math.min(_natural.value, kInkGap * 1.6));
    if (height < 1) return const SizedBox.shrink();

    final sheet = _sheet;
    final double progress = _loading ? inkLoopProgress(_loop.value) : _progress;
    final Widget mark = sheet == null
        ? SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: colors.first,
              value: _loading ? null : progress,
            ),
          )
        : CustomPaint(
            size: Size(kInkHeight * kInkCell.aspectRatio, kInkHeight),
            painter: _InkPainter(
              sheet: sheet,
              frame: inkFrameOf(progress),
              colors: colors,
            ),
          );

    return Semantics(
      label: _loading ? '새로 고치는 중' : null,
      liveRegion: _loading,
      child: SizedBox(
        height: height,
        child: ClipRect(
          child: OverflowBox(
            minHeight: 0,
            maxHeight: kInkHeight,
            child: Opacity(
              opacity: (_gap.value / (kInkGap * 0.4)).clamp(0.0, 1.0),
              child: Center(child: mark),
            ),
          ),
        ),
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  final ui.Image sheet;

  /// 그릴 칸. -1이면 밑그림만.
  final int frame;
  final List<Color> colors;

  const _InkPainter({
    required this.sheet,
    required this.frame,
    required this.colors,
  });

  static Rect _cell(int i) => Rect.fromLTWH(
    (i % kInkColumns) * kInkCell.width,
    (i ~/ kInkColumns) * kInkCell.height,
    kInkCell.width,
    kInkCell.height,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.saveLayer(rect, Paint());
    // 아직 안 쓴 자리는 옅은 밑그림으로 — 어디까지 당겨야 하는지 보인다.
    canvas.drawImageRect(
      sheet,
      _cell(kInkFrames - 1),
      rect,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = const Color(0x2EFFFFFF),
    );
    if (frame >= 0) {
      canvas.drawImageRect(
        sheet,
        _cell(math.min(frame, kInkFrames - 1)),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    // 흰 글씨 모양에 색을 입힌다.
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = LinearGradient(colors: colors).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InkPainter old) =>
      old.frame != frame || old.sheet != sheet || old.colors != colors;
}
