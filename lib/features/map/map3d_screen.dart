import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'map3d_data.dart';

/// 3D 캠퍼스맵을 닫은 까닭. [openBuildingId]면 앱의 건물 상세를 열고,
/// [fallback]이면 기존 3D 둘러보기를 대신 연다.
class Map3dResult {
  final String? openBuildingId;
  final bool fallback;
  const Map3dResult.open(String id) : openBuildingId = id, fallback = false;
  const Map3dResult.fallback() : openBuildingId = null, fallback = true;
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

  /// 그리기가 멈췄다 — 이번 것을 꺼진 것으로 친 채 둔다.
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
      NavigationDelegate(onNavigationRequest: _navigate),
    );
    if (kDebugMode) {
      await web.setOnConsoleMessage((m) => debugPrint('map3d: ${m.message}'));
    }
    // 웹뷰가 너무 낡아 코드를 못 읽으면 아무 말도 오지 않는다. 기존 3D로 돌아간다.
    _watchdog = Timer(const Duration(seconds: 12), () {
      if (mounted && !_alive && !_done) _close(const Map3dResult.fallback());
    });
    // 주소를 붙여 열어야 받은 파일이 그 주소의 저장소에 남고, 파일도 거기서 받는다.
    await web.loadHtmlString(
      page.replaceFirst(
        '<html lang="ko"',
        '<html lang="ko" data-theme="${dark ? 'dark' : 'light'}"${widget.lite ? ' data-lite="1"' : ''}',
      ),
      baseUrl: kMap3dUrl,
    );
    if (mounted) setState(() => _web = web);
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
        _sendData();
        if (widget.focus case final f?) _call(f);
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
      case Map3dEventType.fail:
        // 인터넷이 없거나 꺼 둔 것은 폰 탓이 아니다. 그리기가 멈춘 것만 남긴다.
        _broken = e.reason == 'lost';
        _close(const Map3dResult.fallback());
      case Map3dEventType.ready:
      case Map3dEventType.other:
        break;
    }
  }

  void _close(Map3dResult? r) {
    _done = true;
    Navigator.of(context).pop(r);
  }

  void _call(Map<String, Object?> m) {
    if (_alive) unawaited(_web?.runJavaScript(map3dCall(m)));
  }

  void _sendData() {
    if (!_alive || !mounted) return;
    final js = map3dCall(widget.data());
    if (js == _sent) return; // 색만 바뀐 것처럼 지도와 상관없는 변화
    _sent = js;
    unawaited(_web?.runJavaScript(js));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _call({'t': 'pause', 'on': state != AppLifecycleState.resumed});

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
