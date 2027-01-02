import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:knue_mate/constants.dart' show MealCache;
import 'package:knue_mate/features/home/greeting_text.dart';
import 'package:knue_mate/home_screen.dart';

void main() {
  // 아침에 켜 둔 앱을 저녁에 다시 열면 아침 기온과 눈이 그대로였다.
  test('돌아왔을 때 마지막으로 다 불러온 지 30분이 지났으면 날씨·공지도 다시 받는다', () {
    final at = DateTime(2027, 1, 4, 8);
    bool after(Duration d) => homeNeedsFullRefresh(at, at.add(d));
    expect(after(const Duration(hours: 9)), isTrue);
    expect(after(const Duration(minutes: 20)), isFalse);
    // 20분마다 돌아와도 두 번째에는 받는다.
    expect(after(const Duration(minutes: 40)), isTrue);
  });

  testWidgets('HomeScreen 렌더링 스모크', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ko_KR');
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(GreetingText), findsOneWidget);
    // initState의 네트워크 조회(공지 크롤링 재시도 타이머 포함)를 모두 흘려보내
    // 테스트 종료 시 "Timer is still pending" 오류가 나지 않도록 한다.
    await tester.pump(const Duration(seconds: 30));
  });

  // 테스트의 네트워크는 늘 실패한다. 없는 것과 못 받은 것을 구별한다.
  testWidgets('식단을 못 받으면 없다고 하지 않고 못 불러왔다고 한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    MealCache.clearMemory();
    await initializeDateFormatting('ko_KR');
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.text('등록된 식단 없음'), findsNothing);
    expect(find.text('불러오기 실패 · 당겨서 새로고침'), findsOneWidget);
  });
}
