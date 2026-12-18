// 캠퍼스맵 장소 탭의 부속시설 목록(영업 상태 칩·"지금 연 곳" 필터·시설 상세)을 그려 본다.
//
//   flutter test test/facility_preview.dart   # → build/facility_preview_*.png
//
// 왼쪽 360px 라이트, 오른쪽 390px 다크. 상태는 **돌리는 시각 기준**이다(화면이 DateTime.now()를 쓴다).
// 한글 글꼴은 KNUE_FONT_DIR(NotoSansKR_*.ttf)이나 macOS AppleGothic에서 읽는다.
// 이름이 _test로 끝나지 않아 `flutter test` 전체 실행에는 끼지 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/admin_auth_service.dart';
import 'package:knue_mate/campus_map_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadFonts() async {
  final dir = Platform.environment['KNUE_FONT_DIR'];
  final files = <File>[
    if (dir != null) File('$dir/NotoSansKR_400Regular.ttf'),
    File('/System/Library/Fonts/Supplemental/AppleGothic.ttf'),
  ].where((f) => f.existsSync()).toList();
  if (files.isEmpty) return;
  final loader = FontLoader('KR');
  for (final f in files) {
    loader.addFont(
      Future.value(
        ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer),
      ),
    );
  }
  await loader.load();
}

void main() {
  testWidgets('부속시설 목록 PNG', (tester) async {
    await tester.runAsync(_loadFonts);
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    AdminAuthService.isAdmin.value = false;
    tester.view.physicalSize = const Size(750, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    Widget pane(Brightness b, double width) => SizedBox(
      width: width,
      height: 844,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: b, fontFamily: 'KR'),
        home: const CampusMapScreen(),
      ),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Row(
            children: [pane(Brightness.light, 360), pane(Brightness.dark, 390)],
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tapAll(String text) async {
      for (final e in find.text(text).evaluate().toList()) {
        await tester.tap(find.byWidget(e.widget), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle();
    }

    Future<void> shoot(String name) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = (await tester.runAsync(
        () => boundary.toImage(pixelRatio: 1),
      ))!;
      final bytes = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      Directory('build').createSync(recursive: true);
      File(
        'build/facility_preview_$name.png',
      ).writeAsBytesSync(bytes.buffer.asUint8List());
    }

    await settle();
    await tapAll('장소');
    await tapAll('부속시설');
    await shoot('list');

    await tapAll('지금 연 곳');
    await shoot('open_now');
    await tapAll('지금 연 곳');

    await tapAll('도서관 공감');
    await shoot('detail');

    // 30초 타이머가 남지 않게 화면을 내린다.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
