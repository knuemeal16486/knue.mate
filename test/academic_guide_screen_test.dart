import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_guide_screen.dart';
import 'package:knue_mate/academic_store.dart';
import 'package:knue_mate/academic_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AcademicBundle bundle;

  setUpAll(() async {
    bundle = await loadAcademicAssets(rootBundle);
  });

  Future<void> pumpScreen(WidgetTester tester, {bool profile = true}) async {
    SharedPreferences.setMockInitialValues({
      if (profile)
        kAcademicProfileKey: jsonEncode(
          const AcademicProfile(
            admissionYear: 2026,
            deptId: 'korean',
            transfer: false,
          ).toJson(),
        ),
    });
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: AcademicGuideScreen(previewBundle: bundle)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSection(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('shows disclaimer', (tester) async {
    await pumpScreen(tester);
    expect(find.textContaining('학교 공식 안내가 아닙니다'), findsOneWidget);
    expect(find.textContaining('최종 확인은 학과 사무실·학사관리과에서 하세요'), findsOneWidget);
  });

  testWidgets('asks profile first', (tester) async {
    await pumpScreen(tester, profile: false);
    expect(find.text('입학년도'), findsOneWidget);
  });

  testWidgets('older admission year shows no data yet', (tester) async {
    await pumpScreen(tester, profile: false);
    await tester.tap(find.text('2021 이전'));
    await tester.pumpAndSettle();
    expect(find.textContaining('아직 자료가 없어요'), findsOneWidget);
  });

  testWidgets('calculator updates remaining', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '학점 계산');
    expect(find.text('135학점'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('earned:교양>청람탐구')), '14');
    await tester.pump();
    expect(find.text('121학점'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    final saved = await AcademicRepository.readInput();
    expect(saved.earned['교양>청람탐구'], 14);
  });

  testWidgets('topic cite opens article', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '알아 둘 것');
    await tester.tap(find.textContaining('학칙 제55조').first);
    await tester.pumpAndSettle();
    expect(find.text('제55조 수강 신청 학점'), findsOneWidget);
  });

  testWidgets('search finds article', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '규정');
    await tester.enterText(find.byType(TextField).first, '수강신청');
    await tester.pumpAndSettle();
    expect(find.textContaining('제55조'), findsWidgets);
  });

  testWidgets('no 졸업 가능 wording', (tester) async {
    await pumpScreen(tester);
    for (final s in ['졸업요건', '학점 계산', '알아 둘 것', '규정']) {
      await openSection(tester, s);
      expect(find.textContaining('졸업 가능'), findsNothing);
      expect(find.textContaining('졸업가능'), findsNothing);
    }
  });

  test('mail subject format', () {
    final u = academicMailUri('졸업요건', year: 2026, dept: '국어교육과');
    expect(u.scheme, 'mailto');
    expect(
      Uri.decodeComponent(u.query.replaceFirst('subject=', '')),
      '[학사 길잡이] 졸업요건 2026 국어교육과',
    );
  });
}
