import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:knue_mate/academic_calendar.dart';
import 'package:knue_mate/calendar_screen.dart';
import 'package:knue_mate/notice_model.dart' show CalendarEvent;

void main() {
  testWidgets('CalendarScreen 렌더링 스모크', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ko_KR');
    await tester.pumpWidget(const MaterialApp(home: CalendarScreen()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('청람일정'), findsOneWidget);
    // initState의 학사일정 조회(앱 버전 읽기 제한 시간 2초 포함)를 흘려보내
    // "Timer is still pending" 오류가 나지 않게 한다.
    await tester.pump(const Duration(seconds: 15));
  });

  // 테스트의 HTTP는 늘 400이고 Firebase도 없다 — 어디서도 못 받는 상황이다.
  testWidgets('못 받으면 "없습니다"가 아니라 다시 시도를 보여 준다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ko_KR');
    await tester.pumpWidget(
      MaterialApp(home: CalendarScreen(initialDate: DateTime(2026, 10, 1))),
    );
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('이 달에는 등록된 학사일정이 없습니다'), findsNothing);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(await CalendarCache.load(2026), isNull, reason: '실패를 저장하지 않는다');
  });

  testWidgets('기기에 저장된 학사일정이 바뀌면 다시 그린다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ko_KR');
    CalendarEvent on(String title) => CalendarEvent(
      startDate: DateTime(2026, 10, 1),
      endDate: DateTime(2026, 10, 1),
      title: title,
    );
    await CalendarCache.save(2026, const []);
    await tester.pumpWidget(
      MaterialApp(home: CalendarScreen(initialDate: DateTime(2026, 10, 1))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    // 받아 봤는데 없는 달은 실패가 아니다.
    expect(find.text('이 달에는 등록된 학사일정이 없습니다'), findsOneWidget);
    expect(find.text('다시 시도'), findsNothing);

    await CalendarCache.save(2026, [on('2학기 중간고사')]);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2학기 중간고사'), findsWidgets);
  });
}
