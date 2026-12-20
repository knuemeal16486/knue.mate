// 학사 길잡이 화면을 라이트·다크로 그려 본다.
//
//   flutter test test/academic_preview.dart   # → build/academic_preview_*.png
//
// 한글 글꼴은 KNUE_FONT_DIR(NotoSansKR_*.ttf)이나 macOS AppleGothic에서 읽는다.
// 이름이 _test로 끝나지 않아 `flutter test` 전체 실행에는 끼지 않는다.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_guide_screen.dart';
import 'package:knue_mate/academic_store.dart';
import 'package:knue_mate/notice_model.dart';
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
  testWidgets('학사 길잡이 PNG', (tester) async {
    await tester.runAsync(_loadFonts);
    final bundle = await tester.runAsync(() => loadAcademicAssets(rootBundle));
    SharedPreferences.setMockInitialValues({
      kAcademicProfileKey: jsonEncode(
        const AcademicProfile(
          admissionYear: 2026,
          deptId: 'korean',
          transfer: true,
          doubleDeptId: 'english',
        ).toJson(),
      ),
      kAcademicInputKey: jsonEncode({
        'earned': {'교양>청람인성': 3, '교양>청람탐구': 18, '전공>교과내용>기본': 12},
        'checkValues': {'firstAid': 1, 'gpaTotal': 3.4},
        'semestersLeft': 4,
      }),
    });
    tester.view.physicalSize = const Size(780, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    Widget pane(Brightness b) => SizedBox(
      width: 390,
      height: 844,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: b, fontFamily: 'KR'),
        home: AcademicGuideScreen(
          previewBundle: bundle,
          previewNow: DateTime(2026, 12, 12),
          previewEvents: [
            CalendarEvent(
              startDate: DateTime(2026, 12, 14),
              endDate: DateTime(2026, 12, 19),
              title: '2학기 기말고사',
            ),
            CalendarEvent(
              startDate: DateTime(2026, 12, 22),
              endDate: DateTime(2027, 1, 13),
              title: '겨울 계절학기',
            ),
          ],
          chatTypingDelay: const Duration(milliseconds: 1),
        ),
      ),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Row(children: [pane(Brightness.light), pane(Brightness.dark)]),
        ),
      ),
    );
    await tester.pumpAndSettle();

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
        'build/academic_preview_$name.png',
      ).writeAsBytesSync(bytes.buffer.asUint8List());
    }

    for (final s in AcademicSection.values) {
      final labels = find.text(s.label);
      for (var i = 0; i < labels.evaluate().length; i++) {
        await tester.tap(labels.at(i), warnIfMissed: false);
      }
      await tester.pumpAndSettle();
      await shoot(s.name);
    }

    // 찾아보기 → 질문 버튼 → 대화 화면.
    for (final l in find.text('찾아보기').evaluate().toList()) {
      await tester.tap(find.byWidget(l.widget).first, warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    final asks = find.text('이번 학기 몇 학점까지 신청해?');
    for (var i = 0; i < asks.evaluate().length; i++) {
      await tester.ensureVisible(asks.at(i));
      await tester.pumpAndSettle();
      await tester.tap(asks.at(i), warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    await shoot('chat');
    for (var i = 0; i < 2; i++) {
      final back = find.byType(BackButton);
      if (back.evaluate().isEmpty) break;
      await tester.tap(back.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    // 내 학사 → 학기별 과목(편입 26학번 → 지금 3학년 2학기), 1학년 2학기도.
    // 한쪽을 열면 그쪽 홈이 가려져 찾는 수가 준다 — 남은 첫 번째를 두 번 누른다.
    for (var i = 0; i < 2; i++) {
      final row = find.byKey(const ValueKey('open-semesters'));
      if (row.evaluate().isEmpty) break;
      await tester.ensureVisible(row.first);
      await tester.pumpAndSettle();
      await tester.tap(row.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    await shoot('semesters');
    final s12 = find.byKey(const ValueKey('sem-1-2'));
    for (var i = 0; i < s12.evaluate().length; i++) {
      await tester.tap(s12.at(i), warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    await shoot('semesters_12');
    for (var i = 0; i < 2; i++) {
      final back = find.byType(BackButton);
      if (back.evaluate().isEmpty) break;
      await tester.tap(back.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    // 졸업요건 → 기준표·학과 규칙.
    for (final l in find.text('졸업요건').evaluate().toList()) {
      await tester.tap(find.byWidget(l.widget).first, warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      final row = find.byKey(const ValueKey('open-requirements'));
      if (row.evaluate().isEmpty) break;
      await tester.ensureVisible(row.first);
      await tester.pumpAndSettle();
      await tester.tap(row.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    await shoot('table');
    for (var i = 0; i < 2; i++) {
      final back = find.byType(BackButton);
      if (back.evaluate().isEmpty) break;
      await tester.tap(back.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    // 졸업요건 → 남은 학기 설계.
    for (final l in find.text('졸업요건').evaluate().toList()) {
      await tester.tap(find.byWidget(l.widget).first, warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      final card = find.byKey(const ValueKey('open-plan'));
      if (card.evaluate().isEmpty) break;
      await tester.ensureVisible(card.first);
      await tester.pumpAndSettle();
      await tester.tap(card.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    await shoot('plan');
    for (var i = 0; i < 2; i++) {
      final back = find.byType(BackButton);
      if (back.evaluate().isEmpty) break;
      await tester.tap(back.first, warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    // 앱바의 학적 줄을 누르면 뜨는 수정 시트.
    final rows = find.textContaining('26학번');
    for (var i = 0; i < rows.evaluate().length; i++) {
      await tester.tap(rows.at(i), warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    await shoot('profile');
  });
}
