import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// 브라우저에서 3D 캠퍼스맵을 담는 iframe. webview_flutter는 웹을 지원하지 않는다.
///
/// 지도 화면은 폰과 같은 에셋이다. 앱과 말하는 통로(`window.KnueMap`)만 postMessage로 잇는다.
class Map3dFrame {
  final String _html;
  final void Function(String) _onMessage;
  web.HTMLIFrameElement? _frame;
  late final JSFunction _listener = _receive.toJS;

  Map3dFrame({
    required String html,
    required String baseUrl,
    required void Function(String) onMessage,
  }) : _html = html.replaceFirst('<head>', '<head>${_bridge(baseUrl)}'),
       _onMessage = onMessage {
    web.window.addEventListener('message', _listener);
  }

  /// `<base>`가 있어야 건물 파일을 앱 주소가 아니라 지도 주소에서 받는다.
  static String _bridge(String baseUrl) =>
      '<base href="$baseUrl"><script>'
      'window.KnueMap={postMessage:m=>parent.postMessage(m,location.ancestorOrigins?.[0]||"*")};'
      'addEventListener("message",e=>{if(e.source===parent)KNUE(JSON.parse(e.data))});'
      '</script>';

  void _receive(web.MessageEvent e) {
    // 다른 창·확장 프로그램이 보낸 말은 듣지 않는다.
    if (_frame == null || e.source != _frame!.contentWindow) return;
    final data = e.data;
    if (data.isA<JSString>()) _onMessage((data as JSString).toDart);
  }

  void send(String json) => _frame?.contentWindow?.postMessage(
    json.toJS,
    web.window.location.origin.toJS,
  );

  bool _interactive = true;

  /// 위에 앱 창이 덮이면 꺼 둔다. iframe은 덮여 있어도 누름을 가로챈다.
  void setInteractive(bool on) {
    _interactive = on; // iframe이 생기기 전에 불리기도 한다.
    _frame?.style.pointerEvents = on ? 'auto' : 'none';
  }

  web.Element? _pressed;
  Offset _pressedAt = Offset.zero;

  /// 톺아보기가 도는 동안은 누름이 iframe 대신 앱으로 온다. 그것을 지도에 그대로 옮긴다.
  void touch(PointerEvent e) {
    final at = e.localPosition;
    if (e is PointerDownEvent) {
      _pressedAt = at;
      _pressed = _frame?.contentDocument?.elementFromPoint(at.dx, at.dy);
    }
    final target = _pressed;
    if (target == null) return;
    target.dispatchEvent(
      web.PointerEvent(
        switch (e) {
          PointerDownEvent() => 'pointerdown',
          PointerMoveEvent() => 'pointermove',
          PointerUpEvent() => 'pointerup',
          _ => 'pointercancel',
        },
        web.PointerEventInit(
          bubbles: true,
          cancelable: true,
          clientX: at.dx.round(),
          clientY: at.dy.round(),
          pointerId: 1,
          isPrimary: true,
        ),
      ),
    );
    if (e is! PointerUpEvent && e is! PointerCancelEvent) return;
    _pressed = null;
    if (e is PointerUpEvent && (at - _pressedAt).distance < 8) {
      _frame?.focus(); // contentWindow.focus는 지도 페이지의 focus(m)에 가려진다.
      (target as web.HTMLElement)
        ..focus()
        ..click();
    }
  }

  void dispose() => web.window.removeEventListener('message', _listener);

  Widget build() => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      _frame = (element as web.HTMLIFrameElement)
        ..style.border = '0'
        ..style.width = '100%'
        ..style.height = '100%'
        ..srcdoc = _html.toJS;
      setInteractive(_interactive);
    },
  );
}
