import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/admin_auth_service.dart';
import 'package:knue_mate/housing_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 검색 결과와 아래 카드(시세·전화)가 늘 같은 건물이어야 한다.
// 지도 에셋 로딩은 파일마다 한 번만 제대로 돈다 — 한 테스트 안에서 차례로 본다.
void main() {
  testWidgets('두 번째 결과를 누르면 카드도 그 건물이고, 결과가 없으면 카드가 사라진다', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    AdminAuthService.isAdmin.value = false;
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HousingScreen()));
    for (var i = 0; i < 40 && find.byType(InteractiveViewer).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 500));

    // '드림빌라 A동'·'B동' …처럼 이름이 다른 여러 건물이 나온다.
    await tester.enterText(find.byType(TextField), '드림빌라');
    await tester.pump();
    final tiles = find.byType(ListTile);
    expect(tiles.evaluate().length, greaterThan(1));
    String nameAt(int i) => tester
        .widget<Text>(
          find.descendant(of: tiles.at(i), matching: find.byType(Text)).first,
        )
        .data!;
    final first = nameAt(0), second = nameAt(1);
    expect(second, isNot(first));

    // 상세보기 › 글자를 눌러도 줄 전체가 눌린다.
    await tester.tap(tiles.at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // 상세 창을 닫으면 아래에 카드가 남는다.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('상세보기'), findsOneWidget);
    expect(find.text(second), findsOneWidget);
    expect(find.text(first), findsNothing);

    // 맞는 곳이 없으면 앞 건물 카드를 남기지 않고 없다고 알린다.
    await tester.enterText(find.byType(TextField), '없는이름쀍');
    await tester.pump();
    expect(find.text('검색 결과가 없어요'), findsOneWidget);
    expect(find.text('상세보기'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    tester.takeException(); // 이름표용 google_fonts가 테스트에서 남기는 예외 — 무관
  });
}
