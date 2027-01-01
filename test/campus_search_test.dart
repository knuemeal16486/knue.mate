import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/admin_auth_service.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/campus_map_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 캠퍼스맵 통합 검색: 약칭·"자연관 302호"(실제 건물 안내 자료로).
void main() {
  testWidgets('약칭과 강의실 검색', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    AdminAuthService.isAdmin.value = false;
    await tester.runAsync(loadBuildingData);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: CampusMapScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    // 접근성 트리에서 검색 누르기가 화면 전체로 번지지 않는다.
    final semantics = tester.ensureSemantics();
    await tester.pump();
    final button = tester.getSemantics(find.bySemanticsLabel('검색').first);
    expect(button.rect.width, lessThan(60));
    expect(button.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();
    await tester.tap(find.byIcon(Icons.search_rounded).first);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField).last, '자연관 302호');
    await tester.pump();
    expect(find.textContaining('자연과학관 302'), findsWidgets);
    expect(find.text('3층 · 지도에서 층 보기'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '종교관');
    await tester.pump();
    expect(find.text('종합교육관'), findsWidgets);

    // 결과를 8개에서 자르지 않고, 키보드 위쪽 안에서 스크롤한다.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.enterText(find.byType(TextField).last, '관');
    await tester.pump();
    final list = find.byWidgetPredicate(
      (w) =>
          w is ListView &&
          w.keyboardDismissBehavior == ScrollViewKeyboardDismissBehavior.onDrag,
    );
    expect(list, findsOneWidget);
    // 구분선까지 세면 2n-1개다.
    expect(
      tester.widget<ListView>(list).childrenDelegate.estimatedChildCount,
      greaterThan(8 * 2 - 1),
    );
    expect(tester.getRect(list).bottom, lessThanOrEqualTo(844 - 300));
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    expect(scrollable.position.pixels, greaterThan(0));
    tester.view.viewInsets = FakeViewPadding.zero;

    // 이름이 긴 시설도 상세 시트 제목이 화면을 넘지 않는다.
    const longName = '탑연삼거리 버스정류장 (조치원 방면)';
    await tester.enterText(find.byType(TextField).last, longName);
    await tester.pump();
    await tester.tap(find.widgetWithText(ListTile, longName));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 500));
    // 지도 이름표에도 같은 글자가 있을 수 있어 시트 안에서만 찾는다.
    final title = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(longName),
    );
    expect(title, findsOneWidget);
    expect(tester.getRect(title).right, lessThanOrEqualTo(390 - 32));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
