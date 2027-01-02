import 'package:flutter/widgets.dart';

/// 웹이 아닌 곳의 빈 자리. 폰은 webview_flutter를 쓴다(map3d_frame_web.dart 참고).
class Map3dFrame {
  Map3dFrame({
    required String html,
    required String baseUrl,
    required void Function(String) onMessage,
  });

  void send(String json) {}
  void setInteractive(bool on) {}
  void touch(PointerEvent e) {}
  void dispose() {}
  Widget build() => const SizedBox.shrink();
}
