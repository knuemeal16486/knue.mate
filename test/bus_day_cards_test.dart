// 막차 카드·버스 없는 화면(2026-12-16). 360px 폭과 큰 글씨에서도 넘치지 않는지 본다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_last_bus.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/features/bus/bus_day_cards.dart';
import 'package:knue_mate/meal_week_grid.dart';

Future<void> _pump(WidgetTester tester, Widget child, {double scale = 1}) async {
  tester.view.physicalSize = const Size(360, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(360, 1200),
        textScaler: TextScaler.linear(scale),
      ),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
}

const _accent = Color(0xFF2563EB);

void main() {
  testWidgets('막차 카드 — 들어오기가 먼저, 누르면 나가기로 바뀐다', (tester) async {
    await _pump(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: LastBusCard(
          now: DateTime(2026, 12, 16, 21, 40),
          isDark: false,
          accent: _accent,
        ),
      ),
    );
    expect(find.text('고속버스터미널 22:33쯤'), findsOneWidget);
    expect(find.text('이미 출발'), findsOneWidget);

    await tester.tap(find.text('학교에서 나가기'));
    await tester.pumpAndSettle();
    expect(find.text('고속버스터미널 22:33쯤'), findsNothing);
    expect(find.text('22:50'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('버스가 끝난 밤 — 내일 첫차와 종', (tester) async {
    final tapped = <String>[];
    var opened = 0;
    await _pump(
      tester,
      BusIdleSection(
        plan: busIdlePlan(DateTime(2026, 12, 16, 23, 5)),
        isDark: true,
        accent: _accent,
        onOpenTimetable: () => opened++,
        onTapAlarm: (b) => tapped.add('${b.line.route} ${b.time}'),
        hasAlarm: (b) => b.line.route == '518',
      ),
    );
    expect(find.text('오늘 나가는 버스는 끝났어요'), findsOneWidget);
    expect(find.text('내일 첫차는 05:30에 출발하는 514번이에요.'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);

    await tester.tap(find.byTooltip('514번 05:30 알람'));
    await tester.tap(find.text('시간표 전체 보기'));
    expect(tapped, ['514 05:30']);
    expect(opened, 1);
  });

  testWidgets('낮에 버스가 없을 때 — 다음 차, 종은 없다', (tester) async {
    await _pump(
      tester,
      BusIdleSection(
        plan: busIdlePlan(DateTime(2026, 12, 16, 14, 40)),
        isDark: false,
        accent: _accent,
        onOpenTimetable: () {},
        onTapAlarm: (_) {},
        hasAlarm: (_) => false,
      ),
    );
    expect(find.text('가장 빠른 차는 10분 뒤 913번이에요.'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('글자를 1.3배로 키워도 막차 카드가 넘치지 않는다', (tester) async {
    await _pump(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: LastBusCard(
          now: DateTime(2026, 12, 16, 21, 10),
          isDark: false,
          accent: _accent,
        ),
      ),
      scale: 1.3,
    );
    await tester.tap(find.text('학교에서 나가기'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('식단이 없는 주', () {
    final today = DateTime(2026, 12, 16);

    test('앞으로 올 주와 지난 주는 글이 다르다', () {
      expect(emptyWeekText(DateTime(2026, 12, 21), today).title, '다음 주 식단은 아직 없어요');
      expect(emptyWeekText(DateTime(2026, 12, 14), today).title, '이번 주 식단은 아직 없어요');
      expect(emptyWeekText(DateTime(2026, 12, 7), today).title, '지난주 식단이 없어요');
    });

    testWidgets('건네줄 곳이 있을 때만 버튼', (tester) async {
      var tapped = 0;
      await _pump(
        tester,
        MealWeekEmpty(
          weekMonday: DateTime(2026, 12, 21),
          today: today,
          color: _accent,
          actions: [('${MealSource.b.label} 보기', () => tapped++)],
        ),
      );
      await tester.tap(find.text('교직원 식당 보기'));
      expect(tapped, 1);

      await _pump(
        tester,
        MealWeekEmpty(
          weekMonday: DateTime(2026, 12, 21),
          today: today,
          color: _accent,
        ),
      );
      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
