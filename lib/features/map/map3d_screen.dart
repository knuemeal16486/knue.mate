import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'map3d_data.dart';
import 'map3d_frame_stub.dart'
    if (dart.library.js_interop) 'map3d_frame_web.dart';
import 'map3d_location.dart';
import 'walk_route.dart';

/// 3D 캠퍼스맵을 닫은 까닭. [openBuildingId]면 앱의 건물 상세를 열고,
/// [fallback]이면 기존 3D 둘러보기를 대신 연다.
class Map3dResult {
  final String? openBuildingId;
  final bool fallback;

  /// 기존 3D로 돌아간 까닭을 사용자에게 알릴 말. 원격으로 꺼 둔 때는 없다.
  final String? message;
  const Map3dResult.open(String id)
    : openBuildingId = id,
      fallback = false,
      message = null;
  const Map3dResult.fallback([this.message])
    : openBuildingId = null,
      fallback = true;
}

/// 여는 도중 앱이 꺼졌는지 기기에 적어 둔다([map3dModeFor]).
class Map3dGuard {
  static const _count = 'map3d_crashes', _at = 'map3d_crash_at';

  static Future<Map3dMode> mode([DateTime? now]) async {
    final p = await SharedPreferences.getInstance();
    final at = p.getInt(_at);
    return map3dModeFor(
      crashes: p.getInt(_count) ?? 0,
      lastCrashAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
      now: now ?? DateTime.now(),
    );
  }

  /// 열기 직전. 무사히 닫거나 다 그리면 [survived]가 지운다.
  static Future<void> opening([DateTime? now]) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_count, (p.getInt(_count) ?? 0) + 1);
    await p.setInt(_at, (now ?? DateTime.now()).millisecondsSinceEpoch);
  }

  /// 받는 동안 지운 셈을 되살린다. 이미 세어 둔 것이 있으면 그대로 둔다.
  static Future<void> restart([DateTime? now]) async {
    final p = await SharedPreferences.getInstance();
    if ((p.getInt(_count) ?? 0) == 0) await opening(now);
  }

  /// 무사했다 — 셈을 지운다.
  static Future<void> survived() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_count);
    await p.remove(_at);
  }
}

/// 이 기기에서 3D 캠퍼스맵을 쓸 수 있나. 웹뷰는 안드로이드·아이폰에만 있고,
/// 브라우저에서는 iframe으로 연다.
bool get map3dSupported =>
    kMap3dUrl.isNotEmpty &&
    (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// 3D 캠퍼스맵. 화면(글자·코드)은 앱 에셋이고, 건물 모양은 [kMap3dUrl]에서 처음
/// 한 번 받아 웹뷰 저장소에 둔다. 두 번째부터는 인터넷 없이도 열린다.
class Map3dScreen extends StatefulWidget {
  /// 지금 앱이 가진 자료([map3dData]). [revision]이 바뀌면 다시 불러 넘긴다.
  final Map<String, Object?> Function() data;
  final Listenable revision;

  /// 걸어서 가는 길([WalkNet.route]).
  final WalkRoute? Function(List<Offset> from, List<Offset> to) route;

  /// 열자마자 보여 줄 곳([map3dFocus]).
  final Map<String, Object?>? focus;
  final bool lite;

  /// 지도 탭에 끼웠을 때만 준다. 화면을 pop하는 대신 부르고, 건물 상세는 지도를
  /// 둔 채 [onOpen]으로 연다.
  final void Function(Map3dResult?)? onClose;
  final void Function(String buildingId)? onOpen;

  const Map3dScreen({
    super.key,
    required this.data,
    required this.revision,
    required this.route,
    this.focus,
    this.lite = false,
    this.onClose,
    this.onOpen,
  });

  static _Map3dScreenState? _live;

  /// 지도가 화면에 올라와 있다 / 다 받아서 그리고 있다.
  static bool get live => _live != null;
  static bool get ready => _live?._drawing ?? false;

  /// 톺아보기가 도는 동안. 브라우저에서는 iframe이 누름을 가로채서, 앱이 받아 옮겨 줘야 한다.
  static final guided = ValueNotifier(false);

  /// 톺아보기: 지도 안에서 [q]가 지금 있는 자리(앱 화면 기준). `#`·`.`·`[`로 시작하면
  /// CSS 선택자, 아니면 그 글자가 든 단추. 지도가 안 보이거나 없으면 null.
  static Future<Rect?> rectOf(String q) async => _live?._rectOf(q);

  /// 톺아보기: 고르고 찾던 것을 비우고 처음 모습으로.
  static void clear() => _live?._call({'t': 'home'});

  @override
  State<Map3dScreen> createState() => _Map3dScreenState();
}

class _Map3dScreenState extends State<Map3dScreen> with WidgetsBindingObserver {
  final _view = GlobalKey();
  Completer<Rect?>? _spot;
  WebViewController? _web;
  Map3dFrame? _frame; // 브라우저에서만
  bool _alive = false; // 지도가 hello를 보냈다
  bool _selected = false;
  bool _done = false;
  bool _broken = false;
  String? _sent;
  Timer? _watchdog;
  bool _drawing = false; // 다 받고 그리기 시작했다
  late final Map3dLocator _locator = Map3dLocator(send: _call, notice: _notice);

  static const _slow = '새 지도를 불러오지 못해 이전 지도로 열었어요.';
  static const _stopped = '새 지도가 멈춰 이전 지도로 열었어요.';

  /// 첫 응답까지, 그리고 받는 동안 다음 소식까지 기다리는 시간.
  static const _helloWait = Duration(seconds: 12);
  static const _loadWait = Duration(seconds: 30);

  /// [wait] 안에 지도에서 새 소식이 없으면 멈춘 것으로 보고 기존 3D로 돌아간다.
  void _watch(Duration wait) {
    _watchdog?.cancel();
    if (!_active || !_shown) return;
    _watchdog = Timer(wait, () {
      if (mounted && !_done) _close(const Map3dResult.fallback(_slow));
    });
  }

  bool _active = true; // 앱이 앞에 있다
  bool _shown = true; // 이 탭이 보이고 위에 덮인 창이 없다
  bool? _dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.revision.addListener(_sendData);
    Map3dScreen._live = this;
    Map3dScreen.guided.addListener(_syncTouch);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown =
        TickerMode.valuesOf(context).enabled && (ModalRoute.isCurrentOf(context) ?? true);
    if (_shown != shown) {
      _shown = shown;
      // 홈의 자취방에서 지도를 하나 더 열었다 닫으면 이 자리가 비어 있다.
      if (shown) Map3dScreen._live = this;
      _syncPause();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_dark == null) {
      _dark = dark;
      unawaited(_open(dark));
    } else if (_dark != dark) {
      _dark = dark;
      _call({'t': 'theme', 'dark': dark});
    }
  }

  @override
  void didUpdateWidget(Map3dScreen old) {
    super.didUpdateWidget(old);
    final f = widget.focus;
    if (f != null && !identical(f, old.focus)) _call(f);
  }

  @override
  void dispose() {
    if (identical(Map3dScreen._live, this)) Map3dScreen._live = null;
    Map3dScreen.guided.removeListener(_syncTouch);
    _watchdog?.cancel();
    _locator.dispose();
    _frame?.dispose();
    widget.revision.removeListener(_sendData);
    WidgetsBinding.instance.removeObserver(this);
    // 사용자가 그냥 닫은 것은 꺼진 게 아니다.
    if (!_broken) unawaited(Map3dGuard.survived());
    super.dispose();
  }

  Future<void> _open(bool dark) async {
    await Map3dGuard.opening();
    final page = (await rootBundle.loadString('assets/map3d/index.html')).replaceFirst(
      '<html lang="ko"',
      '<html lang="ko" data-theme="${dark ? 'dark' : 'light'}"${widget.lite ? ' data-lite="1"' : ''}',
    );
    if (!mounted) return;
    if (kIsWeb) {
      setState(
        () => _frame = Map3dFrame(
          html: page,
          baseUrl: kMap3dUrl,
          onMessage: (m) => _on(Map3dEvent.parse(m)),
        ),
      );
      _syncTouch();
      _watch(_helloWait);
      return;
    }
    final web = WebViewController();
    await web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await web.setBackgroundColor(const Color(0xFFCFE3E8));
    await web.addJavaScriptChannel('KnueMap', onMessageReceived: (m) => _on(Map3dEvent.parse(m.message)));
    await web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: _navigate,
        onWebResourceError: _onWebError,
      ),
    );
    if (kDebugMode) {
      await web.setOnConsoleMessage((m) => debugPrint('map3d: ${m.message}'));
    }
    if (!mounted) return;
    // 지도가 말을 걸기 전에 붙여 둔다. 늦으면 첫 자료가 갈 곳이 없어 사라진다.
    setState(() => _web = web);
    // 웹뷰가 너무 낡아 코드를 못 읽으면 아무 말도 오지 않는다. 기존 3D로 돌아간다.
    _watch(_helloWait);
    // 주소를 붙여 열어야 받은 파일이 그 주소의 저장소에 남고, 파일도 거기서 받는다.
    await web.loadHtmlString(page, baseUrl: kMap3dUrl);
  }

  /// 아이폰은 메모리가 모자라면 앱은 두고 지도만 끈다. 그대로 두면 빈 화면에 갇힌다.
  void _onWebError(WebResourceError e) {
    if (!mounted || _done) return;
    if (e.errorType == WebResourceErrorType.webContentProcessTerminated) {
      _broken = true;
      _close(const Map3dResult.fallback(_stopped));
    }
  }

  /// 전화는 앱이 걸고, 지도 밖 주소로는 나가지 않는다.
  NavigationDecision _navigate(NavigationRequest r) {
    final uri = Uri.tryParse(r.url);
    if (uri != null && uri.scheme == 'tel') {
      unawaited(launchUrl(uri));
      return NavigationDecision.prevent;
    }
    final own = r.url.startsWith(kMap3dUrl) || r.url == 'about:blank' || r.url.startsWith('data:');
    return own ? NavigationDecision.navigate : NavigationDecision.prevent;
  }

  void _on(Map3dEvent e) {
    if (!mounted || _done) return;
    switch (e.type) {
      case Map3dEventType.hello:
        _alive = true;
        // 브라우저는 탭을 옮겼다 오면 지도를 처음부터 다시 연다.
        _drawing = false;
        _selected = false;
        _sent = null;
        _watch(_loadWait);
        _sendData();
        if (widget.focus case final f?) _call(f);
        if (!_active || !_shown) _call({'t': 'pause', 'on': true});
      case Map3dEventType.loading:
        _watch(_loadWait);
        // 받는 동안 앱을 끄는 것은 폰이 못 버틴 게 아니다. 그리기 시작하면 다시 센다.
        if (!_drawing) unawaited(Map3dGuard.survived());
      case Map3dEventType.ready:
        _watchdog?.cancel();
        _drawing = true;
        unawaited(Map3dGuard.restart());
      case Map3dEventType.full:
        // 다 그린 뒤 잠깐 버티면 이 폰은 괜찮은 것으로 본다.
        Timer(const Duration(seconds: 5), () {
          if (!_broken) unawaited(Map3dGuard.survived());
        });
      case Map3dEventType.select:
        if (_selected != e.selected) setState(() => _selected = e.selected);
      case Map3dEventType.open:
        if (widget.onOpen case final open?) {
          open(e.buildingId!);
        } else {
          _close(Map3dResult.open(e.buildingId!));
        }
      case Map3dEventType.close:
        _close(null);
      case Map3dEventType.me:
        e.on ? unawaited(_locator.start(ask: e.ask)) : _locator.stop();
      case Map3dEventType.way:
        _call(map3dWay(e.way, widget.route(e.from, e.to)));
      case Map3dEventType.spot:
        if (!(_spot?.isCompleted ?? true)) _spot!.complete(e.spot);
      case Map3dEventType.fail:
        // 인터넷이 없거나 꺼 둔 것은 폰 탓이 아니다. 그리기가 멈춘 것만 남긴다.
        _broken = e.reason == 'lost';
        _close(
          Map3dResult.fallback(switch (e.reason) {
            'off' || 'fmt' => null,
            'lost' => _stopped,
            _ => _slow,
          }),
        );
      case Map3dEventType.other:
        break;
    }
  }

  void _close(Map3dResult? r) {
    _done = true;
    _watchdog?.cancel();
    _locator.dispose();
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    if (widget.onClose case final close?) {
      close(r);
      return;
    }
    // 이미 닫히는 중이면 그대로 둔다. 한 번 더 닫으면 아래 화면까지 닫힌다.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop(r);
  }

  /// 내 위치를 켜지 못한 까닭. 설정을 열 수 있으면 단추를 같이 보여 준다.
  void _notice(String text, [String? label, Future<void> Function()? action]) {
    if (!mounted || _done) return;
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        persist: false,
        action: label == null || action == null
            ? null
            : SnackBarAction(label: label, onPressed: () => unawaited(action())),
      ),
    );
  }

  void _call(Map<String, Object?> m) {
    if (!_alive) return;
    _frame?.send(jsonEncode(m));
    unawaited(_web?.runJavaScript(map3dCall(m)));
  }

  Future<Rect?> _rectOf(String q) async {
    if (!_alive || !_shown || !_active) return null;
    final answer = _spot = Completer<Rect?>();
    _call({'t': 'spot', 'q': q});
    final r = await answer.future.timeout(
      const Duration(seconds: 1),
      onTimeout: () => null,
    );
    final box = _view.currentContext?.findRenderObject();
    return r == null || box is! RenderBox
        ? null
        : r.shift(box.localToGlobal(Offset.zero));
  }

  void _sendData() {
    if (!_alive || !mounted) return;
    final data = widget.data();
    final js = map3dCall(data);
    if (js == _sent) return; // 색만 바뀐 것처럼 지도와 상관없는 변화
    _sent = js;
    _call(data);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 브라우저에서는 지도(iframe)를 누르기만 해도 앱 창이 inactive가 된다.
    final on =
        state == AppLifecycleState.resumed || (kIsWeb && state == AppLifecycleState.inactive);
    _active = on;
    // 권한 창이 덮은 것(inactive)은 나간 게 아니다. 정말 내려갔을 때만 GPS를 쉰다.
    _syncPause(gps: on || state != AppLifecycleState.inactive);
  }

  void _syncTouch() => _frame?.setInteractive(_shown && !Map3dScreen.guided.value);

  void _touch(PointerEvent e) {
    if (Map3dScreen.guided.value) _frame?.touch(e);
  }

  /// 안 보이는 동안 지도 그리기와 GPS를 쉰다.
  void _syncPause({bool gps = true}) {
    final on = _active && _shown;
    _call({'t': 'pause', 'on': !on});
    _syncTouch();
    if (gps) _locator.pause(!on);
    // 잠깐 나간 사이 받기가 느려진 것은 멈춘 게 아니다. 돌아온 때부터 다시 기다린다.
    if (_drawing || (_web == null && _frame == null)) return;
    on ? _watch(_loadWait) : _watchdog?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    final frame = _frame;
    final dark = _dark ?? false;
    return PopScope(
      // 무언가 골라 둔 상태면 뒤로가기는 고른 것부터 푼다.
      // 탭에 끼운 경우는 앱 루트의 뒤로가기와 겹쳐 둘 다 반응하므로 뺀다.
      canPop: widget.onClose != null || !_selected,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.onClose == null) _call({'t': 'back'});
      },
      child: Scaffold(
        // 탭에 끼우면 캠퍼스맵 막대 뒤로 이 색이 보인다. 어두운 화면에서 막대와
        // 같은 색이면 둥근 모서리가 묻히고 하늘과의 경계만 곧게 남는다.
        backgroundColor: dark && widget.onClose == null
            ? const Color(0xFF1C1C1E)
            : const Color(0xFFCFE3E8),
        body: SafeArea(
          bottom: false,
          child: KeyedSubtree(
            key: _view,
            child: frame != null
                ? Listener(
                    onPointerDown: _touch,
                    onPointerMove: _touch,
                    onPointerUp: _touch,
                    onPointerCancel: _touch,
                    child: frame.build(),
                  )
                : web == null
                ? const Center(child: CircularProgressIndicator())
                : WebViewWidget(controller: web),
          ),
        ),
      ),
    );
  }
}
