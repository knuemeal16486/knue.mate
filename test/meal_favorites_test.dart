import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/meal_favorites.dart';
import 'package:knue_mate/meal_favorites_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> day({
  List<String> b = const [],
  List<String> l = const [],
  List<String> d = const [],
}) => {'breakfast': b, 'lunch': l, 'dinner': d};

void main() {
  final mon = DateTime(2026, 12, 14);

  testWidgets('이번 주에 안 나오는 메뉴도 고른 것은 창에 남아 있어 풀 수 있다', (tester) async {
    SharedPreferences.setMockInitialValues({
      kMealFavoritesKey: ['돈까스'],
    });
    MealCache.clearMemory();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMealFavoritesSheet(context),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('이번 주 식단이 아직 없어요'), findsOneWidget);
    final tile = find.widgetWithText(CheckboxListTile, '돈까스');
    expect(tester.widget<CheckboxListTile>(tile).value, isTrue);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(await MealFavorites.load(), isEmpty);
    expect(tile, findsOneWidget); // 잘못 눌렀으면 되돌릴 수 있게 남는다
  });

  test('메뉴 이름은 공백을 다듬어 비교한다', () {
    expect(normalizeMenu('  돈까스   정식 '), '돈까스 정식');
    expect(normalizeMenu('   '), '');
  });

  test('끼니 키는 영문·한글·Firestore 키 모두 읽는다', () {
    expect(
      menusOf({
        'lunch': ['A'],
      }, MealType.lunch),
      ['A'],
    );
    expect(
      menusOf({
        '점심': ['B'],
      }, MealType.lunch),
      ['B'],
    );
    expect(
      menusOf({
        '중식': ['C'],
      }, MealType.lunch),
      ['C'],
    );
    expect(menusOf(null, MealType.lunch), isEmpty);
    expect(menusOf({'lunch': 'x'}, MealType.lunch), isEmpty);
  });

  test('주간 메뉴 목록은 중복 없이 가나다순', () {
    final days = [
      (
        source: MealSource.a,
        date: mon,
        meals: day(l: ['돈까스', '라면'], d: ['돈까스']),
      ),
      (source: MealSource.b, date: mon, meals: day(l: ['비빔밥'])),
      (
        source: MealSource.b,
        date: mon.add(const Duration(days: 1)),
        meals: null,
      ),
    ];
    expect(distinctMenus(days), ['돈까스', '라면', '비빔밥']);
  });

  group('알림 시각', () {
    test('끼니 시작 30분 전, 지난 시각은 뺀다', () {
      final now = DateTime(2026, 12, 14, 9);
      final days = [
        (
          source: MealSource.a,
          date: mon,
          meals: day(b: ['돈까스'], l: ['돈까스'], d: ['돈까스']),
        ),
      ];
      final hits = favoriteHits(days: days, favorites: {'돈까스'}, now: now);
      // 아침 07:00은 이미 지났다. 점심 11:00, 저녁 17:00만 남는다.
      expect(hits.map((h) => h.type), [MealType.lunch, MealType.dinner]);
      expect(hits.first.at, DateTime(2026, 12, 14, 11));
      expect(hits.last.at, DateTime(2026, 12, 14, 17));
    });

    test('교직원 식당 점심은 11:00 시작이라 10:30에 알린다', () {
      final now = DateTime(2026, 12, 14, 8);
      final hits = favoriteHits(
        days: [
          (source: MealSource.b, date: mon, meals: day(l: ['비빔밥'])),
        ],
        favorites: {'비빔밥'},
        now: now,
      );
      expect(hits.single.at, DateTime(2026, 12, 14, 10, 30));
    });

    test('교직원 식당 조식은 운영하지 않아 알림이 없다', () {
      final hits = favoriteHits(
        days: [
          (source: MealSource.b, date: mon, meals: day(b: ['죽'])),
        ],
        favorites: {'죽'},
        now: DateTime(2026, 12, 13),
      );
      expect(hits, isEmpty);
    });
  });

  test('고른 메뉴가 없거나 메뉴 이름이 달라도 맞춘다', () {
    final days = [
      (source: MealSource.a, date: mon, meals: day(l: ['돈까스  정식', '라면'])),
    ];
    final now = DateTime(2026, 12, 13);
    expect(
      favoriteHits(days: days, favorites: {'돈까스 정식'}, now: now),
      hasLength(1),
    );
    expect(favoriteHits(days: days, favorites: {'  '}, now: now), isEmpty);
    expect(favoriteHits(days: days, favorites: {'짜장'}, now: now), isEmpty);
  });

  test('같은 끼니에 같은 메뉴는 한 번만, 개수는 상한까지', () {
    final now = DateTime(2026, 12, 13);
    final days = [
      (source: MealSource.a, date: mon, meals: day(l: ['돈까스', '돈까스'])),
    ];
    expect(
      favoriteHits(days: days, favorites: {'돈까스'}, now: now),
      hasLength(1),
    );

    final many = [
      for (var i = 0; i < 80; i++)
        (
          source: MealSource.a,
          date: mon.add(Duration(days: i)),
          meals: day(l: ['돈까스']),
        ),
    ];
    expect(
      favoriteHits(days: many, favorites: {'돈까스'}, now: now, max: 5),
      hasLength(5),
    );
  });
}
