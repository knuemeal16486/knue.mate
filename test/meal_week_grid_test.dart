import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/meal_screen.dart';
import 'package:knue_mate/meal_week_grid.dart';
import 'package:knue_mate/offline_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<MealWeekRow> _sampleWeekRows({bool includeWeekendMeals = false}) {
  final mon = DateTime(2026, 12, 14);
  return [
    for (var i = 0; i < 7; i++)
      MealWeekRow(
        date: mon.add(Duration(days: i)),
        meals: {
          MealType.breakfast: i < 5 ? ['토스트', '우유'] : const [],
          MealType.lunch: i < 5 || includeWeekendMeals
              ? ['돈까스', '우동', '단무지', '배추김치', '요구르트', '사과', '옥수수스프']
              : const [],
          MealType.dinner: i < 5 || includeWeekendMeals
              ? ['제육볶음', '된장찌개']
              : const [],
        },
      ),
  ];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MealCache.clearMemory();
    RefreshThrottle.reset();
    FirestoreHealth.reportSuccess();
    defaultSourceNotifier.value = MealSource.a;
  });

  tearDown(() {
    MealCache.clearMemory();
    defaultSourceNotifier.value = MealSource.a;
  });

  test('cachedWeekHasMenu는 받아 둔 그 주·그 식당 식단만 본다', () async {
    expect(await cachedWeekHasMenu(MealSource.a, DateTime(2026, 12, 16)), isFalse);
    await MealCache.save(DateTime(2026, 12, 18), MealSource.a, {
      'meals': {'lunch': ['돈까스']},
    });
    expect(await cachedWeekHasMenu(MealSource.a, DateTime(2026, 12, 16)), isTrue);
    expect(await cachedWeekHasMenu(MealSource.b, DateTime(2026, 12, 16)), isFalse);
    expect(await cachedWeekHasMenu(MealSource.a, DateTime(2026, 12, 21)), isFalse);
  });

  group('주간 식단 순수 함수', () {
    test('visibleMealTypesFor는 식당별 운영 끼니만 반환한다', () {
      expect(visibleMealTypesFor(MealSource.a), [
        MealType.breakfast,
        MealType.lunch,
        MealType.dinner,
      ]);
      expect(visibleMealTypesFor(MealSource.b), [
        MealType.lunch,
        MealType.dinner,
      ]);
    });

    test('visibleWeekRows는 교직원식당의 빈 토·일 행만 숨긴다', () {
      final emptyWeekend = _sampleWeekRows(includeWeekendMeals: false);
      expect(visibleWeekRows(emptyWeekend, MealSource.a), hasLength(7));
      expect(visibleWeekRows(emptyWeekend, MealSource.b), hasLength(5));

      final withWeekend = _sampleWeekRows(includeWeekendMeals: true);
      expect(visibleWeekRows(withWeekend, MealSource.b), hasLength(7));
    });

    test('weekRangeLabel과 weekOffsetBadge', () {
      final mon = DateTime(2026, 12, 14);
      expect(weekRangeLabel(mon), '12.14(월) ~ 12.20(일)');
      expect(weekOffsetBadge(mon, DateTime(2026, 12, 16)), '이번 주');
      expect(weekOffsetBadge(mon.subtract(const Duration(days: 7)), mon), '지난주');
      expect(weekOffsetBadge(mon.add(const Duration(days: 7)), mon), '다음 주');
      expect(
        weekOffsetBadge(mon.subtract(const Duration(days: 14)), mon),
        '2주 전',
      );
      expect(weekOffsetBadge(mon.add(const Duration(days: 14)), mon), '2주 후');
    });
  });

  group('MealCache.peek', () {
    test('저장 후 동기적으로 즉시 읽고 clearMemory 후 null을 반환한다', () async {
      final d = DateTime(2026, 12, 14);
      expect(MealCache.peek(d, MealSource.a), isNull);

      const data = {
        'meals': {
          'breakfast': ['토스트'],
          'lunch': ['돈까스'],
          'dinner': ['제육볶음'],
        },
      };
      await MealCache.save(d, MealSource.a, data);
      expect(MealCache.peek(d, MealSource.a), data);

      MealCache.clearMemory();
      expect(MealCache.peek(d, MealSource.a), isNull);
    });
  });

  group('MealWeekGrid 위젯', () {
    testWidgets('교직원식당은 아침/운영 안 함 열과 빈 토·일 행을 그리지 않는다', (tester) async {
      final rows = _sampleWeekRows(includeWeekendMeals: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MealWeekGrid(
                rows: rows,
                source: MealSource.b,
                today: DateTime(2026, 12, 14),
                selectedDate: DateTime(2026, 12, 14),
                onTapDate: (_) {},
                color: Colors.blue,
              ),
            ),
          ),
        ),
      );

      expect(find.text('운영 안 함'), findsNothing);
      expect(find.text('아침'), findsNothing);
      expect(find.text('점심'), findsOneWidget);
      expect(find.text('저녁'), findsOneWidget);
      expect(find.text('토'), findsNothing);
      expect(find.text('일'), findsNothing);
    });

    testWidgets('표 모드는 +N 요약을 보여 주고, 끼니 필터 모드는 전체 메뉴를 생략 없이 보여 준다', (
      tester,
    ) async {
      final rows = _sampleWeekRows();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MealWeekGrid(
                rows: rows,
                source: MealSource.a,
                today: DateTime(2026, 12, 14),
                selectedDate: DateTime(2026, 12, 14),
                onTapDate: (_) {},
                color: Colors.blue,
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('+2'), findsWidgets);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MealWeekGrid(
                rows: rows,
                source: MealSource.a,
                today: DateTime(2026, 12, 14),
                selectedDate: DateTime(2026, 12, 14),
                filterType: MealType.lunch,
                onTapDate: (_) {},
                color: Colors.blue,
              ),
            ),
          ),
        ),
      );

      expect(find.text('사과'), findsWidgets);
      expect(find.text('옥수수스프'), findsWidgets);
      expect(find.textContaining('+2'), findsNothing);
    });

    testWidgets('셀을 탭하면 onTapMeal(날짜, 끼니)이 호출된다', (tester) async {
      DateTime? tappedDate;
      MealType? tappedType;
      final rows = _sampleWeekRows();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MealWeekGrid(
                rows: rows,
                source: MealSource.a,
                today: DateTime(2026, 12, 14),
                selectedDate: DateTime(2026, 12, 14),
                onTapDate: (_) {},
                onTapMeal: (d, t) {
                  tappedDate = d;
                  tappedType = t;
                },
                color: Colors.blue,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.textContaining('제육볶음').first);
      expect(tappedDate, DateTime(2026, 12, 14));
      expect(tappedType, MealType.dinner);
    });
  });

  group('청람밥상 오늘/주간/월간 전환 및 즉시 로드', () {
    testWidgets('캐시된 오늘 식단은 스켈레톤 없이 바로 표시되고 revision 갱신도 즉시 반영된다', (
      tester,
    ) async {
      final now = DateTime.now();
      await MealCache.save(now, MealSource.a, const {
        'meals': {
          'breakfast': ['초기아침'],
          'lunch': ['초기점심'],
          'dinner': ['초기저녁'],
        },
      });

      await tester.pumpWidget(
        const MaterialApp(home: TodayMealPage()),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final expected = switch (mealTabDefaultType(MealSource.a, now)) {
        MealType.breakfast => '초기아침',
        MealType.lunch => '초기점심',
        MealType.dinner => '초기저녁',
      };
      expect(find.text(expected), findsOneWidget);

      await MealCache.save(now, MealSource.a, const {
        'meals': {
          'breakfast': ['갱신아침'],
          'lunch': ['갱신점심'],
          'dinner': ['갱신저녁'],
        },
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final updated = switch (mealTabDefaultType(MealSource.a, now)) {
        MealType.breakfast => '갱신아침',
        MealType.lunch => '갱신점심',
        MealType.dinner => '갱신저녁',
      };
      expect(find.text(updated), findsOneWidget);
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('MealTabPage가 오늘/주간/월간 3페이지로 분리되어 360px에서도 오버플로 없이 전환된다', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.now();
      await MealCache.save(now, MealSource.a, const {
        'meals': {
          'breakfast': ['아침메뉴'],
          'lunch': ['점심메뉴'],
          'dinner': ['저녁메뉴'],
        },
      });

      await tester.pumpWidget(
        const MaterialApp(home: MealTabPage()),
      );
      await tester.pump();

      expect(find.text('청람밥상'), findsOneWidget);
      expect(find.text('오늘'), findsOneWidget);
      expect(find.text('주간'), findsOneWidget);
      expect(find.text('월간'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('주간').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('주간 식단'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('월간').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('월간 식단'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 15));
    });
  });
}
