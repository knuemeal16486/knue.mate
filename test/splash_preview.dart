// 시작 화면을 날짜를 넣어 실제 위젯으로 그려 본다(에뮬레이터 없이).
//
//   flutter test test/splash_preview.dart                        # 할로윈 → build/splash_preview/{light,dark}/NNN.png
//   SPLASH_DAY=2026-12-25 flutter test test/splash_preview.dart
//   ffmpeg -framerate 60 -i build/splash_preview/light/%03d.png -pix_fmt yuv420p light.mp4
//
// SPLASH_FPS(기본 60)·SPLASH_THEME(light·dark 중 하나만)·SPLASH_SIZE(기본 390x844)도 고를 수 있다.
// 이름이 _test로 끝나지 않아 `flutter test` 전체 실행에는 끼지 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/splash/season_splash.dart';

void main() {
  final env = Platform.environment;
  final day = DateTime.parse(env['SPLASH_DAY'] ?? '2027-10-31');
  final fps = int.parse(env['SPLASH_FPS'] ?? '60');
  final [w, h] = (env['SPLASH_SIZE'] ?? '390x844').split('x');
  const ratio = 2.0;

  for (final theme in Brightness.values) {
    if ((env['SPLASH_THEME'] ?? theme.name) != theme.name) continue;
    testWidgets('시작 화면 PNG (${theme.name})', (tester) async {
      tester.view
        ..physicalSize = Size(double.parse(w), double.parse(h)) * ratio
        ..devicePixelRatio = ratio;
      tester.platformDispatcher.platformBrightnessTestValue = theme;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      addTearDown(tester.view.reset);
      final out = Directory('build/splash_preview/${theme.name}');
      if (out.existsSync()) out.deleteSync(recursive: true);
      out.createSync(recursive: true);

      final key = GlobalKey();
      var done = false;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: theme),
            home: SeasonSplash(
              now: day,
              onDone: () => done = true,
              child: const Scaffold(),
            ),
          ),
        ),
      );
      for (var f = 0; f < fps * 8 && !done; f++) {
        // 다음 장을 푸는 일은 진짜 시간으로 돌아간다.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 6)),
        );
        await tester.pump(Duration(microseconds: 1000000 ~/ fps));
        await tester.runAsync(() async {
          final box =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await box.toImage(pixelRatio: ratio);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '${out.path}/${'$f'.padLeft(3, '0')}.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
