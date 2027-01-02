import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../campus_map_screen.dart';
import '../../constants.dart';
import '../../housing_screen.dart' show HousingFocusRequest;
import '../../legal_tips.dart' show keepKoreanWords;
import '../../root_screen.dart';
import '../../ui_utils.dart';
import '../map/map3d_screen.dart';
import '../splash/season_splash.dart';
import 'feature_guide.dart';
import 'feature_guide_screen.dart';
import 'feature_tours.dart';
import 'guide_tour.dart';

/// [item]의 해보기. 없으면 null. '동작 줄이기'([still])에서는 시작 화면과 날씨가
/// 아예 안 나오므로 그것을 보여 주는 것도 뺀다.
GuideTour? tourOf(GuideItem item, {required bool still}) {
  final tour = GuideTourHost.tours[item.title];
  final moving = switch (tour?.from) {
    TourFrom.splash || TourFrom.specialSplash || TourFrom.snow => true,
    _ => false,
  };
  return still && moving ? null : tour;
}

/// 마친 뒤 [text]를 읽고 저절로 넘어갈 때까지. 1초에 열 자쯤 읽는다고 본다.
Duration readingTime(String text) =>
    Duration(milliseconds: 2000 + 100 * text.length);

/// 학생이 한 일이 [move]와 같은지. [far]는 밀었다고 칠 거리. 순수 함수 — 테스트 대상.
bool didTourMove(
  TourMove move,
  Offset moved, {
  bool held = false,
  double far = 40,
}) {
  final sideways = moved.dx.abs() > moved.dy.abs();
  return switch (move) {
    // 보기만 하는 것도 누르면 넘어간다. 그 누름은 앱에 닿지 않는다(build의 Listener).
    TourMove.tap || TourMove.look => moved.distance < 24,
    TourMove.hold => held,
    TourMove.left => sideways && moved.dx < -far,
    TourMove.right => sideways && moved.dx > far,
    TourMove.up => !sideways && moved.dy < -far,
    TourMove.down => !sideways && moved.dy > far,
    TourMove.pinch || TourMove.wait => false, // 두 손가락은 따로 본다
  };
}

/// 톺아보기의 '해보기'를 앱 맨 위에 띄운다. 밑의 앱은 그대로 살아 있고, 밝게 남긴
/// 자리만 눌린다. 팝업과 시트 위에도 보여야 해서 Navigator 바깥을 감싼다.
class GuideTourHost extends StatefulWidget {
  const GuideTourHost({super.key, required this.child});

  static final hostKey = GlobalKey<GuideTourHostState>();

  @visibleForTesting
  static Map<String, GuideTour> tours = kFeatureTours;

  final Widget child;

  @override
  State<GuideTourHost> createState() => GuideTourHostState();
}

class GuideTourHostState extends State<GuideTourHost>
    with SingleTickerProviderStateMixin {
  static const _tick = Duration(milliseconds: 120);
  static const _noMap = '3D 지도를 열지 못했어요. 인터넷 연결을 확인하고 다시 열어 보세요.';

  final _app = GlobalKey();
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  GuideItem? _item;

  /// 묶음째 하는 중에는 없을 수 있다. 그러면 걸음 없이 바로 설명이 나온다.
  GuideTour? _tour;
  List<TourStep> get _steps => _tour?.steps ?? const [];

  /// 묶음째 하는 중이면 그 묶음과 몇 번째인지.
  GuideSection? _course;
  int _nth = 0;
  bool get _more => _course != null && _nth + 1 < _course!.items.length;

  /// 마친 화면을 만졌다. 둘러보는 중이니 저절로 넘어가지 않는다.
  bool _stay = false;
  late final AppLifecycleListener _life;

  /// 지금 걸음. [_steps]의 길이와 같으면 다 해본 것이다.
  int _at = 0;

  /// 걸음이 바뀔 때마다 오른다. 늦게 온 답을 버리는 데 쓴다.
  int _run = 0;

  /// 해보기를 시작할 때마다 새로 만든다. 지난번에 틀던 시작 화면을 멈추는 데 쓴다.
  Object? _token;
  Timer? _timer;
  bool _busy = false;
  bool _scrolling = false;
  int _sweep = 0; // 목록을 훑어 찾기: 0 아직, 1 내려가는 중, 2 다 봄
  int _lost = 0; // 못 찾고 지난 시간(ms)
  String? _why; // 누를 곳이 없는 까닭
  _Found? _found;
  Rect? _seen;

  /// 밝게 남길 자리. 못 찾았으면 null이고, 그동안은 화면을 가리지 않는다.
  Rect? _rect;
  Rect? _last;
  Offset? _cheer;
  final _downs = <int, Offset>{};
  final _nows = <int, Offset>{};

  /// 다 흘렀으면 꾹 누른 것이다.
  Timer? _hold;
  double _spread = 0;

  /// 연습으로 내리는 눈과 진짜 날씨.
  KnueWeatherInfo? _snow, _weather;

  bool get running => _item != null;

  @visibleForTesting
  ({int at, int of, Rect? rect, bool absent, TourStep? step}) get now => (
    at: _at,
    of: _tour?.steps.length ?? 0,
    rect: _rect,
    absent: _why != null,
    step: _tour?.steps.elementAtOrNull(_at),
  );

  @override
  void initState() {
    super.initState();
    // 권한을 묻는 창이나 다른 앱에 가 있는 동안 넘어가면 안 된다.
    _life = AppLifecycleListener(onInactive: _linger);
  }

  @override
  void dispose() {
    _life.dispose();
    _timer?.cancel();
    _hold?.cancel();
    currentWeatherNotifier.removeListener(_keepSnow);
    _beat.dispose();
    super.dispose();
  }

  /// [item] 하나만 해본다. [test]는 테스트용.
  void start(GuideItem item, {@visibleForTesting GuideTour? test}) {
    final tour = test ?? GuideTourHost.tours[item.title];
    if (tour != null) _open(item, tour);
  }

  /// [course]의 기능을 [nth]번째부터 차례로 다 해본다.
  void startAll(GuideSection course, [int nth = 0]) {
    final item = course.items[nth];
    final still = MediaQuery.disableAnimationsOf(context);
    _open(item, tourOf(item, still: still), course, nth);
  }

  /// 열려 있는 화면을 닫고 시작하는 탭으로 간다.
  void _open(
    GuideItem item,
    GuideTour? tour, [
    GuideSection? course,
    int nth = 0,
  ]) {
    final root = RootNavigationScreen.navKey.currentContext;
    if (root == null) return;
    stop();
    final nav = Navigator.of(root)..popUntil((r) => r.isFirst);
    _item = item;
    _tour = tour;
    _course = course;
    _nth = nth;
    _stay = false;
    _last = null;
    _at = 0;
    _token = Object();
    Map3dScreen.guided.value = tour != null;
    switch (tour?.from) {
      case null:
        break;
      case TourFrom.home:
        RootNavigationScreen.switchTab(AppTab.home);
      case TourFrom.meal:
        RootNavigationScreen.switchTab(AppTab.meal, fresh: true);
      case TourFrom.busTime:
        RootNavigationScreen.switchTab(AppTab.bus, subTabIndex: 0);
      case TourFrom.busLive:
        RootNavigationScreen.switchTab(AppTab.bus, subTabIndex: 1);
      case TourFrom.map:
        RootNavigationScreen.switchTab(AppTab.map);
        CampusMapScreen.externalFocus.value = const HousingFocusRequest.home();
      case TourFrom.settings:
        RootNavigationScreen.switchTab(AppTab.settings);
      case TourFrom.snow:
        RootNavigationScreen.switchTab(AppTab.home);
        _weather = currentWeatherNotifier.value;
        _snow = KnueWeatherInfo(
          // 지금 기온과 달라야 숫자가 굴러가는 것을 볼 수 있다.
          temp: _weather?.temp.round() == -2 ? -7 : -2,
          weatherCode: 73,
          windSpeed: 3,
        );
        currentWeatherNotifier
          ..value = _snow
          ..addListener(_keepSnow);
      case TourFrom.splash:
        unawaited(
          _playSplash(nav, [
            for (final month in [4, 7, 10, 2]) DateTime(2027, month),
          ]),
        );
      case TourFrom.specialSplash:
        unawaited(
          _playSplash(nav, [
            DateTime(2027, 10, 31),
            DateTime(2026, 12, 25),
            DateTime(2027, 3, 2),
            DateTime(2027),
          ]),
        );
    }
    _go(0);
  }

  /// 하던 것을 그만둔다. 하고 있지 않았으면 false.
  bool stop() {
    if (_item == null) return false;
    _run++;
    _timer?.cancel();
    _timer = null;
    _beat.stop();
    Map3dScreen.guided.value = false;
    if (_snow != null) {
      currentWeatherNotifier.removeListener(_keepSnow);
      if (identical(currentWeatherNotifier.value, _snow)) {
        currentWeatherNotifier.value = _weather;
      }
      _snow = null;
    }
    setState(() {
      _item = _token = _rect = null;
    });
    _closeSplash();
    return true;
  }

  /// 틀고 있던 시작 화면을 바로 걷는다. 그대로 두면 다 써질 때까지 앱을 덮고 있다.
  void _closeSplash() {
    final root = RootNavigationScreen.navKey.currentContext;
    if (root == null) return;
    if (_tour?.from case TourFrom.splash || TourFrom.specialSplash) {
      Navigator.of(root).popUntil((r) => r.isFirst);
    }
  }

  /// 홈이 그사이 받아 온 진짜 날씨는 챙겨만 두고 눈을 계속 내린다.
  void _keepSnow() {
    final now = currentWeatherNotifier.value;
    if (identical(now, _snow)) return;
    _weather = now;
    currentWeatherNotifier.value = _snow;
  }

  /// 걸음마다 그날의 시작 화면을 튼다. 누를 때까지 같은 것을 다시 튼다.
  Future<void> _playSplash(NavigatorState nav, List<DateTime> days) async {
    final token = _token;
    while (mounted && identical(_token, token) && _at < _steps.length) {
      await nav.push(
        PageRouteBuilder<void>(
          opaque: false,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => SeasonSplash(
            key: const ValueKey('splash'),
            now: days[math.min(_at, days.length - 1)],
            onDone: () => Navigator.of(context).pop(),
            child: const AbsorbPointer(child: SizedBox.expand()),
          ),
        ),
      );
    }
  }

  /// [touched]는 학생이 해낸 자리. 저절로 넘어가거나 건너뛰면 없다.
  void _go(int at, [Offset? touched]) {
    _run++;
    _lost = 0;
    _sweep = 0;
    _found = null;
    _seen = null;
    _downs.clear();
    setState(() {
      _at = at;
      _cheer = touched;
      _rect = _why = null;
    });
    if (at >= _steps.length) {
      _timer?.cancel();
      _timer = null;
      _beat.stop();
      // 마친 화면은 마음대로 만져 볼 수 있다.
      Map3dScreen.guided.value = false;
      return;
    }
    _timer ??= Timer.periodic(_tick, (_) => unawaited(_look()));
    if (MediaQuery.disableAnimationsOf(context)) {
      _beat.value = 0.4;
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  // ── 누를 곳 찾기 ─────────────────────────────────────────────────────

  Future<void> _look() async {
    if (_busy) return;
    _busy = true;
    final run = _run;
    final step = _steps[_at];
    final rect = await _find(step);
    // 이 기기에 없는 걸음은 뒤의 것이 보이면 건너뛴다. 늦게 나올 수 있는 것과 글자를
    // 적는 동안은 기다린다.
    int? hop;
    if (rect != null) {
      if (step.move == TourMove.wait) hop = _at + 1;
    } else if (_lost >= 700) {
      for (var i = _at; hop == null && i + 1 < _steps.length; i++) {
        final s = _steps[i];
        if (s.absent != null || s.text.contains('“')) break;
        if (await _find(_steps[i + 1], peek: true) != null) hop = i + 1;
      }
    }
    _busy = false;
    if (!mounted || run != _run) return;
    if (hop != null) return _go(hop);
    if (rect == null) {
      final web = step.spot.kind == SpotKind.web;
      // 3D 지도를 받는 동안은 기다린다. 끝내 못 받으면 지도가 스스로 닫힌다.
      final opening = web && Map3dScreen.live && !Map3dScreen.ready;
      _lost = opening ? 0 : _lost + _tick.inMilliseconds;
      _seen = null;
      final why = web && !Map3dScreen.live
          ? (_lost > 7000 ? _noMap : null)
          : (_lost > 3500 ? step.absent : null);
      // 화면이 다시 그려지는 사이 한 번 놓친 것으로는 걷지 않는다.
      if (_rect != null && (opening || _lost > 200) || why != _why) {
        setState(() {
          _rect = null;
          _why = why;
        });
      }
      if (!web && step.move != TourMove.wait && _lost > 900) {
        unawaited(_scrollOn());
      }
      return;
    }
    _lost = 0;
    // 화면이 넘어가는 동안은 자리가 움직인다. 멈춘 다음에 비춘다.
    final still =
        _rect != null ||
        (_seen != null && (_seen!.center - rect.center).distance < 2);
    _seen = rect;
    if (still && rect != _rect) {
      setState(() {
        _rect = _last = rect;
        _why = null;
      });
    }
  }

  void _linger() {
    if (_item != null && _at >= _steps.length && !_stay) {
      setState(() => _stay = true);
    }
  }

  /// 안 하고 넘어간다. 묶음째 할 때는 다음 기능으로. 하나만 할 때는, 앞을 안 했으면
  /// 뒤도 대개 없으니 지금 보이는 걸음까지 가고 없으면 마친다.
  Future<void> _skip() async {
    if (_more) return startAll(_course!, _nth + 1);
    if (_course != null) {
      _go(_steps.length);
      return _closeSplash();
    }
    final run = _run;
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    if (run != _run) return;
    _busy = true;
    var to = _at + 1;
    while (to < _steps.length && await _find(_steps[to], peek: true) == null) {
      to++;
    }
    _busy = false;
    if (mounted && run == _run) {
      _go(to);
      _closeSplash();
    }
  }

  /// [peek]이면 있는지만 본다(목록을 움직이지 않는다).
  Future<Rect?> _find(TourStep step, {bool peek = false}) async {
    final spot = step.spot;
    if (spot.kind == SpotKind.web) return Map3dScreen.rectOf(spot.value!);
    final root = _app.currentContext as Element?;
    final app = root?.findRenderObject();
    if (root == null || app is! RenderBox || !app.hasSize) return null;
    final look = step.move == TourMove.look;
    bool ok(_Found f) => f.alive && (f.touchable(app) || look && f.inside(app));

    var found = peek ? null : _found;
    if (found == null || !ok(found)) {
      final all = <_Found>[];
      void visit(Element e) {
        if (_matches(e.widget, spot)) {
          final f = _Found.of(e, spot, app.size);
          if (f != null) all.add(f);
        }
        e.debugVisitOnstageChildren(visit);
      }

      root.debugVisitOnstageChildren(visit);
      int order(_Found a, _Found b) {
        final p = a.rect(app), q = b.rect(app);
        final dy = p.top.compareTo(q.top);
        return dy != 0 ? dy : p.left.compareTo(q.left);
      }

      all.sort(order);
      found = all.where(ok).firstOrNull;
      if (peek) return found?.rect(app);
      _found = found;
      if (found == null) {
        if (all.isNotEmpty) unawaited(_reveal(all.first));
        return null;
      }
      if (found.cut(app)) unawaited(_reveal(found));
    }
    return found.rect(app);
  }

  static bool _matches(Widget w, Spot spot) {
    String bare(String? s) =>
        (s ?? '').replaceAll(RegExp('[\u200D\u2060]'), '');
    return switch (spot.kind) {
      SpotKind.text =>
        w is Text && bare(w.data ?? w.textSpan?.toPlainText()) == spot.value,
      SpotKind.tip => switch (w) {
        Tooltip() => w.message == spot.value,
        Semantics() => w.properties.label == spot.value,
        Icon() => w.semanticLabel == spot.value,
        _ => false,
      },
      SpotKind.icon => w is Icon && w.icon == spot.icon,
      SpotKind.key => w.key == ValueKey<String>(spot.value!),
      SpotKind.web => false,
    };
  }

  /// 화면 밖이면 보이는 데까지 목록을 움직인다.
  Future<void> _reveal(_Found f) async {
    if (_scrolling) return;
    _scrolling = true;
    final lists = <(ScrollPosition, RenderObject)>[];
    BuildContext at = f.element;
    for (
      var s = Scrollable.maybeOf(at);
      s != null;
      s = Scrollable.maybeOf(at)
    ) {
      // 탭이나 날짜를 넘기는 PageView를 움직이면 옆 장으로 밀린다.
      if (s.position is! PageMetrics) {
        lists.add((s.position, at.findRenderObject()!));
      }
      at = s.context;
    }
    for (final (list, box) in lists) {
      if (!box.attached) break;
      await list.ensureVisible(
        box,
        alignment: 0.4,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
    _scrolling = false;
  }

  /// 아직 안 만들어진 줄은 목록을 내려야 생긴다. 맨 위부터 한 번 훑고 돌아온다.
  Future<void> _scrollOn() async {
    final app = _app.currentContext?.findRenderObject();
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final root = RootNavigationScreen.navKey.currentContext;
    if (_scrolling ||
        _sweep == 2 ||
        typing ||
        root == null ||
        app is! RenderBox) {
      return;
    }
    // 메뉴나 팝업에서 무언가 고르는 중이면 그 목록을 움직이지 않는다.
    Route<void>? top;
    Navigator.of(root).popUntil((r) {
      top = r;
      return true;
    });
    if (top is PopupRoute) return;
    ScrollableState? list;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        final box = e.findRenderObject();
        if (s.axisDirection == AxisDirection.down &&
            s.position.hasContentDimensions &&
            s.position.maxScrollExtent > 0 &&
            box is RenderBox &&
            box.size.height > app.size.height * 0.3) {
          list = s;
        }
      }
      e.debugVisitOnstageChildren(visit);
    }

    (_app.currentContext! as Element).debugVisitOnstageChildren(visit);
    final p = list?.position;
    if (p == null) return;
    final first = _sweep == 0;
    final end = !first && p.extentAfter < 1;
    _sweep = end ? 2 : 1;
    _scrolling = true;
    await p.animateTo(
      first || end
          ? 0
          : math.min(p.pixels + p.viewportDimension * 0.7, p.maxScrollExtent),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
    _scrolling = false;
  }

  // ── 학생이 한 일 보기 ────────────────────────────────────────────────

  void _onDown(PointerDownEvent e) {
    if (!(_rect?.inflate(10).contains(e.position) ?? false)) return;
    // 그사이 화면이 밀려 딴 곳을 눌렀으면 한 것으로 치지 않는다.
    final press =
        _steps[_at].move == TourMove.tap || _steps[_at].move == TourMove.hold;
    final app = _app.currentContext?.findRenderObject();
    if (press && app is RenderBox && _found?.hits(app, e.position) == false) {
      return;
    }
    _downs[e.pointer] = _nows[e.pointer] = e.position;
    _hold?.cancel();
    _hold = Timer(const Duration(milliseconds: 450), () {});
    if (_downs.length == 2) _spread = _gap();
  }

  double _gap() {
    final [a, b, ...] = [for (final p in _downs.keys) _nows[p]!];
    return (a - b).distance;
  }

  void _onMove(PointerMoveEvent e) {
    if (_downs.containsKey(e.pointer)) _nows[e.pointer] = e.position;
  }

  void _onUp(PointerEvent e) {
    final down = _downs[e.pointer];
    if (down == null) return;
    final step = _steps[_at];
    final pinched = _downs.length > 1 && (_gap() - _spread).abs() > 40;
    _downs.remove(e.pointer);
    final done = step.move == TourMove.pinch
        ? pinched
        : e is PointerUpEvent &&
              didTourMove(
                step.move,
                e.position - down,
                held: !_hold!.isActive,
                // 새로 고침은 끝까지 당겨야 된다. 지도 카드는 조금만 밀어도 접힌다.
                far:
                    step.move == TourMove.down && step.spot.kind != SpotKind.web
                    ? 110
                    : 40,
              );
    if (!done) return;
    // 당겨서 새로 받은 진짜 기온은 보여 준다.
    if (step.move == TourMove.down) {
      currentWeatherNotifier.removeListener(_keepSnow);
    }
    HapticFeedback.lightImpact();
    _go(_at + 1, e.position);
  }

  // ── 그리기 ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final rect = _rect;
    final size = MediaQuery.sizeOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final finished = item != null && _at >= _steps.length;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final stack = Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        KeyedSubtree(key: _app, child: widget.child),
        if (item != null && rect != null) ...[
          Listener(
            // 보기만 하라는 단추('평가하기' 등)가 정말 눌리면 안 된다.
            behavior: _steps[_at].move == TourMove.look
                ? HitTestBehavior.opaque
                : HitTestBehavior.translucent,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
          ),
          TweenAnimationBuilder<Rect?>(
            // 화면 전체에서 누를 곳으로 좁혀 들어가 눈길을 끈다.
            tween: RectTween(
              begin: Offset.zero & size,
              end: rect.inflate(6).intersect(Offset.zero & size),
            ),
            duration: Duration(milliseconds: still ? 0 : 380),
            curve: Curves.easeOutCubic,
            builder: (context, hole, _) => CustomPaint(
              painter: _TourPainter(
                beat: _beat,
                hole: hole!,
                at: tourFocus(rect, size),
                move: _steps[_at].move,
                accent: themeColor.value,
              ),
            ),
          ),
        ],
        if (item != null && _cheer != null && !still)
          _Cheer(key: ValueKey((item, _at)), at: _cheer!),
        if (item != null)
          CustomSingleChildLayout(
            delegate: _BubbleLayout(
              hole: rect,
              // 물방울이 누를 곳 아래로 내려오는 만큼. 아니면 물결이 보일 만큼만.
              gap: !finished && _steps[_at].move == TourMove.down
                  ? 190
                  : math.max(16, 56 - (rect?.height ?? 0) / 2),
              safe: MediaQuery.paddingOf(context).copyWith(
                bottom: math.max(MediaQuery.paddingOf(context).bottom, insets),
              ),
              // 마친 뒤에는 방금 누른 곳의 반대쪽에 둔다 — 열린 것을 가리지 않게.
              top: finished && (_last?.center.dy ?? 0) > size.height * 0.55,
            ),
            child: finished ? _finish(item) : _bubble(item, _steps[_at]),
          ),
      ],
    );
    return Listener(onPointerDown: (_) => _linger(), child: stack);
  }

  /// 묶음째 할 때는 몇 번째 기능인지 앞에 붙는다.
  String _title(GuideItem item) => _course == null
      ? item.title
      : '${_nth + 1}/${_course!.items.length} · ${item.title}';

  Widget _bubble(GuideItem item, TourStep step) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = KnueTokens.accentForeground(themeColor.value, isDark);
    final next = step.move == TourMove.look && _rect != null;
    final retry = identical(_why, _noMap);
    final text = _why ?? step.text;
    // 3D 지도는 처음 여는 데 몇 초 걸린다.
    final loading =
        _rect == null &&
        _why == null &&
        step.spot.kind == SpotKind.web &&
        !Map3dScreen.ready;
    return _BubbleCard(
      isDark: isDark,
      onClose: stop,
      head: Row(
        children: [
          Flexible(
            child: Text(
              _title(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
          if (_course == null && _steps.length > 1)
            Text(
              '  ${_at + 1}/${_steps.length}',
              style: TextStyle(fontSize: 12, color: KnueTokens.caption(isDark)),
            ),
        ],
      ),
      body: [
        Semantics(
          liveRegion: true,
          label: text,
          excludeSemantics: true,
          child: Text(
            keepKoreanWords(text),
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF1C1C1E),
            ),
          ),
        ),
        if (loading)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '지도를 여는 중이에요',
                  style: TextStyle(
                    fontSize: 12,
                    color: KnueTokens.caption(isDark),
                  ),
                ),
              ],
            ),
          ),
      ],
      actions: [
        if (_course != null || !retry && !next)
          TextButton(onPressed: _skip, child: const Text('건너뛰기')),
        if (retry)
          _primary('다시 열기', () => _open(item, _tour, _course, _nth))
        else if (next)
          _primary('다음', () => _go(_at + 1)),
      ],
    );
  }

  Widget _finish(GuideItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = KnueTokens.accentForeground(themeColor.value, isDark);
    final next = _nextOf(item);
    final done = _tour?.done;
    final course = _course;
    // 묶음째 할 때는 빨리 넘어가게 짧은 쪽만 보여 준다. 설명은 목록에 다 있다.
    final lines = [?done, if (course == null || done == null) item.how];
    final closing = course == null || _more
        ? null
        : '${course.title} ${course.items.length}가지를 모두 둘러봤어요.';
    final flows =
        _more &&
        !_stay &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    Widget line(String s, TextStyle style) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(keepKoreanWords(s), semanticsLabel: s, style: style),
    );
    final body = TextStyle(
      fontSize: 13,
      height: 1.5,
      color: isDark ? Colors.white70 : Colors.black87,
    );
    return _BubbleCard(
      isDark: isDark,
      onClose: stop,
      head: Row(
        children: [
          Icon(
            _tour == null
                ? Icons.lightbulb_rounded
                : Icons.check_circle_rounded,
            size: 18,
            color: _tour == null ? accent : const Color(0xFF34C759),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _title(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF1C1C1E),
              ),
            ),
          ),
        ],
      ),
      body: [
        for (final s in lines)
          line(
            s,
            s == done
                ? body.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)
                : body,
          ),
        if (item.note case final note?)
          line(
            note,
            TextStyle(
              fontSize: 12,
              height: 1.4,
              color: KnueTokens.caption(isDark),
            ),
          ),
        if (closing != null)
          line(
            closing,
            body.copyWith(color: accent, fontWeight: FontWeight.w700),
          ),
      ],
      bar: flows
          ? TweenAnimationBuilder<double>(
              key: ObjectKey(_token),
              tween: Tween(begin: 0, end: 1),
              duration: readingTime([...lines, ?item.note].join()),
              onEnd: next!.$2,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            )
          : null,
      actions: [
        TextButton(onPressed: () => _toList(item), child: const Text('목록')),
        if (next case (final name, final go)?)
          Flexible(child: _primary('다음: $name', go)),
      ],
    );
  }

  Widget _primary(String label, VoidCallback onPressed) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: themeColor.value,
      foregroundColor: KnueTokens.onAccent(themeColor.value),
      padding: const EdgeInsets.symmetric(horizontal: 16),
    ),
    onPressed: onPressed,
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  /// 마친 뒤 이어서 할 것. 묶음째면 다음 기능, 그 묶음이 끝났으면 다음 묶음.
  (String, VoidCallback)? _nextOf(GuideItem item) {
    if (_course case final course?) {
      if (_more) {
        return (course.items[_nth + 1].title, () => startAll(course, _nth + 1));
      }
      final next = guideHere()
          .skipWhile((s) => s.title != course.title)
          .skip(1)
          .firstOrNull;
      return next == null ? null : (next.title, () => startAll(next));
    }
    final still = MediaQuery.disableAnimationsOf(context);
    final next = guideHere()
        .expand((s) => s.items)
        .where((e) => tourOf(e, still: still) != null)
        .skipWhile((e) => e.title != item.title)
        .skip(1)
        .firstOrNull;
    return next == null ? null : (next.title, () => start(next));
  }

  void _toList(GuideItem item) {
    stop();
    final root = RootNavigationScreen.navKey.currentContext;
    if (root == null) return;
    final nav = Navigator.of(root)..popUntil((r) => r.isFirst);
    RootNavigationScreen.switchTab(AppTab.settings);
    nav.push(
      MaterialPageRoute<void>(builder: (_) => FeatureGuideScreen(back: item)),
    );
  }
}

/// 물방울이 떨어질 곳. 화면을 거의 다 차지하면 가운데 그림을 가리지 않게 조금 아래.
Offset tourFocus(Rect rect, Size screen) => rect.height > screen.height * 0.6
    ? Offset(rect.center.dx, rect.top + rect.height * 0.62)
    : rect.center;

/// 찾은 곳.
class _Found {
  _Found(this.element, this.box);

  final Element element;
  final RenderBox box;

  /// 글자나 그림에서 그것을 품은 단추를 찾는다. 단추가 없거나 화면 절반만 하면(바탕
  /// 전체를 누르게 해 둔 화면) 글자 자리만 쓴다.
  static _Found? of(Element e, Spot spot, Size screen) {
    final own = e.findRenderObject();
    if (own is! RenderBox || !own.hasSize || own.size.isEmpty) return null;
    if (spot.kind == SpotKind.key) return _Found(e, own);
    Element? button;
    void down(Element c) {
      if (button != null) return;
      if (_taps(c.widget)) {
        button = c;
      } else {
        c.visitChildren(down);
      }
    }

    down(e);
    if (button == null) {
      e.visitAncestorElements((a) {
        if (_taps(a.widget)) button = a;
        return button == null && a.widget is! Scrollable;
      });
    }
    final box = button?.findRenderObject();
    final fits =
        box is RenderBox &&
        box.hasSize &&
        box.size.width * box.size.height < screen.width * screen.height * 0.45;
    return fits ? _Found(button!, box) : _Found(e, own);
  }

  static bool _taps(Widget w) =>
      w is RawGestureDetector &&
      (w.gestures.containsKey(TapGestureRecognizer) ||
          w.gestures.containsKey(LongPressGestureRecognizer));

  bool get alive => element.mounted && box.attached && box.hasSize;

  Rect rect(RenderBox app) => MatrixUtils.transformRect(
    box.getTransformTo(app),
    Offset.zero & box.size,
  );

  bool inside(RenderBox app) =>
      (Offset.zero & app.size).contains(rect(app).center);

  /// [at]을 누르면 정말 여기가 눌리는지.
  bool hits(RenderBox app, Offset at) {
    final hit = BoxHitTestResult();
    app.hitTest(hit, position: at);
    return hit.path.any((h) => identical(h.target, box));
  }

  /// 지금 누를 수 있는지. 다른 창에 덮였거나 화면 밖이면 아니다.
  bool touchable(RenderBox app) {
    final r = rect(app);
    return inside(app) &&
        (hits(app, r.center) ||
            // 가운데가 빈 묶음(Row 사이 등)도 있다.
            hits(app, Offset.lerp(r.center, r.topLeft, 0.6)!) ||
            hits(app, Offset.lerp(r.center, r.bottomRight, 0.6)!));
  }

  /// 목록 가장자리에 걸려 일부가 잘렸는지.
  bool cut(RenderBox app) {
    final s = Scrollable.maybeOf(element);
    final view = s?.context.findRenderObject();
    if (s == null || s.position is PageMetrics || view is! RenderBox) {
      return false;
    }
    final v = MatrixUtils.transformRect(
      view.getTransformTo(app),
      Offset.zero & view.size,
    );
    final r = rect(app);
    return r.height < v.height &&
        r.width <= v.width &&
        (r.top < v.top - 1 ||
            r.bottom > v.bottom + 1 ||
            r.left < v.left - 1 ||
            r.right > v.right + 1);
  }
}

/// 말풍선 자리: 누를 곳 아래, 안 되면 위, 그것도 안 되면 먼 쪽 끝.
class _BubbleLayout extends SingleChildLayoutDelegate {
  const _BubbleLayout({
    required this.hole,
    required this.gap,
    required this.safe,
    required this.top,
  });

  final Rect? hole;
  final double gap;
  final EdgeInsets safe;
  final bool top;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) {
    final half = math.max(120.0, (c.maxHeight - safe.vertical) * 0.5);
    final h = hole;
    final room = h == null
        ? half
        : math.max(
            c.maxHeight - safe.bottom - 12 - h.bottom - gap,
            h.top - 16 - safe.top - 12,
          );
    return BoxConstraints(
      maxWidth: math.min(c.maxWidth - 32, 420),
      // 누를 곳을 가리면 갇힌다. 자리가 좁으면 글을 밀어 보게 한다.
      maxHeight: room < 140 ? half : math.min(half, room),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final lo = safe.top + 12;
    final hi = math.max(lo, size.height - safe.bottom - 12 - child.height);
    final h = hole;
    final double y;
    if (h == null) {
      y = top ? lo : math.max(lo, hi - 66); // 아래 탭 줄은 비켜 둔다
    } else if (h.bottom + gap <= hi) {
      y = h.bottom + gap;
    } else if (h.top - 16 - child.height >= lo) {
      y = h.top - 16 - child.height;
    } else {
      y = h.center.dy <= size.height * 0.55 ? hi : lo;
    }
    return Offset((size.width - child.width) / 2, y);
  }

  @override
  bool shouldRelayout(_BubbleLayout old) =>
      hole != old.hole || gap != old.gap || safe != old.safe || top != old.top;
}

class _BubbleCard extends StatelessWidget {
  const _BubbleCard({
    required this.isDark,
    required this.onClose,
    required this.head,
    required this.body,
    required this.actions,
    this.bar,
  });

  final bool isDark;
  final VoidCallback onClose;
  final Widget head;
  final List<Widget> body;
  final List<Widget> actions;

  /// 저절로 넘어갈 때까지 차오르는 줄.
  final Widget? bar;

  @override
  Widget build(BuildContext context) => Material(
    color: isDark ? const Color(0xFF2C2C2E) : Colors.white,
    elevation: 12,
    shadowColor: Colors.black54,
    borderRadius: BorderRadius.circular(18),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: head),
              // 여기는 Navigator 바깥이라 Tooltip을 못 쓴다.
              IconButton(
                onPressed: onClose,
                iconSize: 20,
                color: KnueTokens.caption(isDark),
                icon: const Icon(Icons.close_rounded, semanticLabel: '그만하기'),
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: body,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 8),
            child: SizedBox(height: 3, child: bar),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
        ],
      ),
    ),
  );
}

/// 물방울이 떨어진 자리에서 번지는 고리 하나. 여러 겹으로 겹치거나 명암을 세게 주면 눈이
/// 아프다(사용자 의견). 흐리고 작게, 한 번에 둘까지만 쓴다.
void _paintWave(
  Canvas canvas,
  Offset at,
  double age, {
  required Color accent,
  double reach = 64,
  double power = 1,
}) {
  if (age <= 0 || age >= 1) return;
  final r = reach * Curves.easeOutSine.transform(age);
  final wide = 10 + 12 * age; // 번질수록 낮고 넓어진다.
  final inner = math.max(0.0, r - wide / 2), outer = r + wide / 2;
  final strength = power * (1 - age);
  canvas.drawCircle(
    at,
    (inner + outer) / 2,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = outer - inner
      // 어두운 곳에서는 흰빛이, 흰 카드 위에서는 앱 색이 보인다.
      ..shader = ui.Gradient.radial(
        at,
        outer,
        [
          accent.withValues(alpha: 0),
          accent.withValues(alpha: 0.3 * strength),
          Colors.white.withValues(alpha: 0.5 * strength),
          Colors.white.withValues(alpha: 0),
        ],
        [
          for (final x in [0.0, 0.4, 0.65, 1.0])
            (inner + (outer - inner) * x) / outer,
        ],
      ),
  );
}

/// 누른 자리에서 한 번 번지는 물결과 잠깐 뜨는 체크.
class _Cheer extends StatelessWidget {
  const _Cheer({super.key, required this.at});

  final Offset at;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      builder: (_, t, check) => CustomPaint(
        painter: _SplashPainter(at, t),
        child: Stack(
          textDirection: TextDirection.ltr,
          children: [
            Positioned(
              left: at.dx - 26,
              top: at.dy - 26,
              child: Opacity(
                opacity: 1 - ((t - 0.45) / 0.25).clamp(0, 1),
                child: Transform.scale(
                  scale: Curves.easeOutBack.transform(math.min(1, t * 3.5)),
                  child: check,
                ),
              ),
            ),
          ],
        ),
      ),
      child: const DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF34C759),
        ),
        child: Icon(Icons.check_rounded, size: 52, color: Colors.white),
      ),
    ),
  );
}

class _SplashPainter extends CustomPainter {
  const _SplashPainter(this.at, this.t);

  final Offset at;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    _paintWave(canvas, at, t, accent: themeColor.value, reach: 84);
  }

  @override
  bool shouldRepaint(_SplashPainter old) => t != old.t || at != old.at;
}

/// 누를 곳만 남긴 어둠과 시범을 보이는 물방울. 떨어진 자리에서 물결이 한 번 번지고 잠깐
/// 쉰다.
class _TourPainter extends CustomPainter {
  _TourPainter({
    required this.beat,
    required this.hole,
    required this.at,
    required this.move,
    required this.accent,
  }) : super(repaint: beat);

  final Animation<double> beat;
  final Rect hole;
  final Offset at;
  final TourMove move;
  final Color accent;

  /// 밝게 남긴 자리는 밑의 앱으로 지나가고, 나머지는 여기서 막는다.
  @override
  bool hitTest(Offset position) => !hole.contains(position);

  @override
  void paint(Canvas canvas, Size size) {
    final t = beat.value;
    final shape = RRect.fromRectAndRadius(
      hole,
      Radius.circular(math.min(14, hole.shortestSide / 2)),
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(shape),
      Paint()..color = const Color(0xB3061420),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      shape.inflate(1),
      line..color = Colors.white.withValues(alpha: 0.9),
    );
    switch (move) {
      case TourMove.look || TourMove.wait:
        // 누를 것이 아니니 물방울 없이 둘레만 한 번 번진다.
        final age = _part(t, 0.1, 0.7);
        canvas.drawRRect(
          shape.inflate(1 + 14 * age),
          line..color = Colors.white.withValues(alpha: 0.4 * (1 - age)),
        );
      case TourMove.tap:
        _wave(canvas, at, _part(t, 0.16, 0.66), 64, 1);
        _wave(canvas, at, _part(t, 0.3, 0.72), 42, 0.5);
        final fall = _part(t, 0, 0.16);
        _drop(
          canvas,
          at,
          high: 1 - fall * fall,
          alpha: _part(t, 0, 0.07) - _part(t, 0.16, 0.22),
        );
      case TourMove.hold:
        // 누르고 있는 동안 물방울이 퍼지고 물결이 천천히 이어진다.
        for (final born in [0.1, 0.34, 0.58]) {
          _wave(canvas, at, _part(t, born, born + 0.36), 52, 0.7);
        }
        _drop(
          canvas,
          at,
          high: 1 - _part(t, 0, 0.1),
          wide: 1 + 0.9 * _part(t, 0.1, 0.8),
          alpha: _part(t, 0, 0.07) - _part(t, 0.82, 0.9),
        );
      case TourMove.pinch:
        const way = Offset(0.74, -0.67);
        _glide(canvas, t, at - way * 24, at - way * 92);
        _glide(canvas, t, at + way * 24, at + way * 92);
      case TourMove.left:
        _swipe(canvas, t, const Offset(-1, 0));
      case TourMove.right:
        _swipe(canvas, t, const Offset(1, 0));
      case TourMove.up:
        _swipe(canvas, t, const Offset(0, -1));
      case TourMove.down:
        _swipe(canvas, t, const Offset(0, 1));
    }
  }

  /// [a]에서 [b]까지를 0~1로.
  static double _part(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  void _wave(Canvas canvas, Offset p, double age, double reach, double power) =>
      _paintWave(canvas, p, age, accent: accent, reach: reach, power: power);

  void _swipe(Canvas canvas, double t, Offset way) {
    final long = way.dx != 0 ? hole.width : hole.height;
    final run = way.dy > 0 ? 160.0 : (long * 0.6).clamp(80.0, 160.0);
    // 밝은 곳 안에서 시작해야 한다.
    final from = at - way * math.min(run / 2, long * 0.3);
    _glide(canvas, t, from, from + way * run);
  }

  /// 물방울이 [a]에서 [b]로 미끄러진다. 지나온 자리에는 옅은 물살이, 멈춘 자리에는 물결이 남는다.
  void _glide(Canvas canvas, double t, Offset a, Offset b) {
    final now = Offset.lerp(
      a,
      b,
      Curves.easeInOutSine.transform(_part(t, 0.14, 0.56)),
    )!;
    final trail = _part(t, 0.14, 0.3) - _part(t, 0.5, 0.7);
    if (trail > 0 && now != a) {
      canvas.drawLine(
        a,
        now,
        Paint()
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
          ..shader = ui.Gradient.linear(a, now, [
            accent.withValues(alpha: 0),
            Color.lerp(
              accent,
              Colors.white,
              0.5,
            )!.withValues(alpha: 0.5 * trail),
          ]),
      );
    }
    _wave(canvas, b, _part(t, 0.52, 0.9), 52, 0.9);
    _drop(
      canvas,
      now,
      high: 1 - _part(t, 0, 0.1),
      alpha: _part(t, 0, 0.07) - _part(t, 0.58, 0.68),
    );
  }

  /// 속이 비치는 물방울. [high]는 수면에서 떠 있는 높이(0이면 닿았다).
  void _drop(
    Canvas canvas,
    Offset p, {
    required double high,
    required double alpha,
    double wide = 1,
  }) {
    if (alpha <= 0) return;
    final r = 11 * wide * (1 + 0.9 * high);
    Color white(double a) => Colors.white.withValues(alpha: a * alpha);
    Color tint(double a) => accent.withValues(alpha: a * alpha);
    canvas.drawCircle(
      p + Offset(3, 5) * (0.4 + 2.2 * high),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.3 * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 5 * high),
    );
    // 빛은 왼쪽 위로 들어와 오른쪽 아래 안쪽에 모인다.
    canvas.drawCircle(
      p,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          p + Offset(r, r) * 0.38,
          r * 1.5,
          [white(0.85), tint(0.35), tint(0.8)],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawCircle(
      p,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = white(0.95),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: p - Offset(r, r) * 0.42,
        width: r * 0.6,
        height: r * 0.42,
      ),
      Paint()..color = white(0.95),
    );
  }

  @override
  bool shouldRepaint(_TourPainter old) =>
      hole != old.hole ||
      at != old.at ||
      move != old.move ||
      accent != old.accent;
}
