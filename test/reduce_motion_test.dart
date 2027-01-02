import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/motion/knue_motion.dart';

// 바인딩은 한 파일에 하나뿐이라 testWidgets와 섞지 않는다.
void main() {
  test("'동작 줄이기'를 켜도 움직임이 20배 빨라지지 않는다", () {
    debugSemanticsDisableAnimations = true;
    addTearDown(() => debugSemanticsDisableAnimations = null);
    expect(KnueBinding().disableAnimations, isFalse);
  });

  test('앱과 3D 지도가 기기의 설정을 따르지 않는다', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('KnueBinding();'));
    expect(main, contains('IgnoreReduceMotion('));
    expect(
      File('assets/map3d/index.html').readAsStringSync(),
      isNot(contains('prefers-reduced-motion')),
    );
  });
}
