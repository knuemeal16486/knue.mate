import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'map3d_data.dart';
import 'map3d_location.dart';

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

/// 이 기기에서 3D 캠퍼스맵을 쓸 수 있나. 웹뷰는 안드로이드·아이폰에만 있다.
bool get map3dSupported =>
    kMap3dUrl.isNotEmpty &&
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// 3D 캠퍼스맵. 화면(글자·코드)은 앱 에셋이고, 건물 모양은 [kMap3dUrl]에서 처음
/// 한 번 받아 웹뷰 저장소에 둔다. 두 번째부터는 인터넷 없이도 열린다.
class Map3dScreen extends StatefulWidget {
  /// 지금 앱이 가진 자료([map3dData]). [revision]이 바뀌면 다시 불러 넘긴다.
  final Map<String, Object?> Function() data;
  final Listenable revision;

  /// 열자마자 보여 줄 곳([map3dFocus]).
  final Map<String, Object?>? focus;
  final bool lite;

  const Map3dScreen({
    super.key,
    required this.data,
    required this.revision,
    this.focus,
    this.lite = false,
  });

  @override
  State<Map3dScreen> createState() => _Map3dScreenState();
}

class _Map3dScreenState extends State<Map3dScreen> with WidgetsBindingObserver {
  WebViewController? _web;
  bool _alive = false; // 지도가 hello를 보냈다
  bool _selected = false;
  bool _done = false;
  bool _broken = false;
  String? _sent;
  Timer? _watchdog;
  bool _drawing = false; // 다 받고 그리기 시작했다
  late final Map3dLocator _locator = Map3dLocator(send: _call, notice: _notice);

  static const _slow = '새 지도를 불러오지 못해 기본 3D로 열었어요.';
  static const _stopped = '새 지도가 멈춰 기본 3D로 열었어요.';

  /// 첫 응답까지, 그리고 받는 동안 다음 소식까지 기다리는 시간.
  static const _helloWait = Duration(seconds: 12);
  static const _loadWait = Duration(seconds: 30);

  /// [wait] 안에 지도에서 새 소식이 없으면 멈춘 것으로 보고 기존 3D로 돌아간다.
  void _watch(Duration wait) {
    _watchdog?.cancel();
    _watchdog = Timer(wait, () {
      if (mounted && !_done) _close(const Map3dResult.fallback(_slow));
    });
  }
  bool? _dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.revision.addListener(_sendData);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
  void dispose() {
    _watchdog?.cancel();
    _locator.dispose();
    widget.revision.removeListener(_sendData);
    WidgetsBinding.instance.removeObserver(this);
    // 사용자가 그냥 닫은 것은 꺼진 게 아니다.
    if (!_broken) unawaited(Map3dGuard.survived());
    super.dispose();
  }

  Future<void> _open(bool dark) async {
    await Map3dGuard.opening();
    final page = await rootBundle.loadString('assets/map3d/index.html');
    if (!mounted) return;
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
    await web.loadHtmlString(
      page.replaceFirst(
        '<html lang="ko"',
        '<html lang="ko" data-theme="${dark ? 'dark' : 'light'}"${widget.lite ? ' data-lite="1"' : ''}',
      ),
      baseUrl: kMap3dUrl,
    );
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
        _watch(_loadWait);
        _sendData();
        if (widget.focus case final f?) _call(f);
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
        _close(Map3dResult.open(e.buildingId!));
      case Map3dEventType.close:
        _close(null);
      case Map3dEventType.me:
        e.on ? unawaited(_locator.start(ask: e.ask)) : _locator.stop();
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
    if (_alive) unawaited(_web?.runJavaScript(map3dCall(m)));
  }

  void _sendData() {
    if (!_alive || !mounted || _web == null) return;
    final js = map3dCall(widget.data());
    if (js == _sent) return; // 색만 바뀐 것처럼 지도와 상관없는 변화
    _sent = js;
    unawaited(_web?.runJavaScript(js));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final on = state == AppLifecycleState.resumed;
    _call({'t': 'pause', 'on': !on});
    // 권한 창이 덮은 것(inactive)은 나간 게 아니다. 정말 내려갔을 때만 GPS를 쉰다.
    if (on) {
      _locator.pause(false);
    } else if (state != AppLifecycleState.inactive) {
      _locator.pause(true);
    }
    // 잠깐 나간 사이 받기가 느려진 것은 멈춘 게 아니다. 돌아온 때부터 다시 기다린다.
    if (_drawing || _web == null) return;
    on ? _watch(_loadWait) : _watchdog?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    final dark = _dark ?? false;
    return PopScope(
      // 무언가 골라 둔 상태면 뒤로가기는 고른 것부터 푼다.
      canPop: !_selected,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _call({'t': 'back'});
      },
      child: Scaffold(
        backgroundColor: dark ? const Color(0xFF1C1C1E) : const Color(0xFFCFE3E8),
        body: SafeArea(
          bottom: false,
          child: web == null
              ? const Center(child: CircularProgressIndicator())
              : WebViewWidget(controller: web),
        ),
      ),
    );
  }
}
