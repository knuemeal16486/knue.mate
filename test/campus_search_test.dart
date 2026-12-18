import 'package:flutter/material.dart';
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
    await tester.tap(find.byIcon(Icons.search_rounded).first);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField).last, '자연관 302호');
    await tester.pump();
    expect(find.textContaining('자연과학관 302'), findsWidgets);
    expect(find.text('3층 · 지도에서 층 보기'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '종교관');
    await tester.pump();
    expect(find.text('종합교육관'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
