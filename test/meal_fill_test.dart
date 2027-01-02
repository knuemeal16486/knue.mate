// 식단을 하루만 받아 둔 기기에서도 알림과 위젯이 다음 날로 이어지는지 고정한다.
// 학교에서 받으면 한 주가 들어오지만 공용 문서는 하루씩이라, 나머지 날은 따로 채운다.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/meal_api.dart' show dietMondayOf, dietYmd;
import 'package:knue_mate/meal_favorites.dart';
import 'package:knue_mate/meal_widget.dart';
import 'package:knue_mate/offline_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> lunch(List<String> menus) => {
  'meals': {'breakfast': <String>[], 'lunch': menus, 'dinner': <String>[]},
};

/// [day]가 든 주의 응답. 그날 점심에만 메뉴가 있다.
String weekXml(DateTime day, String menu, {String name = '사도교육원식당'}) {
  final mon = dietMondayOf(day);
  return '''<rss version="2.0"><channel><period>
<StartDate><![CDATA[ ${dietYmd(mon)} ]]></StartDate>
<EndDate><![CDATA[ ${dietYmd(mon.add(const Duration(days: 6)))} ]]></EndDate></period>
<item><siteSe><![CDATA[ $name ]]></siteSe><stdde><![CDATA[ ${dietYmd(day)} ]]></stdde>
<mornDiet><![CDATA[ 조식 : 정보 없음 ]]></mornDiet><lunchDiet><![CDATA[ 중식 : $menu ]]></lunchDiet>
<dinnrDiet><![CDATA[ 석식 : 정보 없음 ]]></dinnrDiet></item></channel></rss>''';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MealCache.clearMemory();
    RefreshThrottle.reset();
    FirestoreHealth.reportSuccess();
  });

  test('채울 날은 오늘부터 이번 주 일요일까지, 일요일에는 다음 주까지', () {
    // 2027-03-10은 수요일.
    expect(mealFillDays(DateTime(2027, 3, 10, 12)), [
      for (var d = 10; d <= 14; d++) DateTime(2027, 3, d),
    ]);
    expect(mealFillDays(DateTime(2027, 3, 14, 12)), [
      for (var d = 14; d <= 21; d++) DateTime(2027, 3, d),
    ]);
  });

  test('오늘 것만 받아 둔 기기는 그 주의 나머지 날을 공용 문서에서 채운다', () async {
    final wed = DateTime(2027, 3, 10, 12);
    await MealCache.save(DateTime(2027, 3, 10), MealSource.a, lunch(['비빔밥']));
    final asked = <int>[];
    Future<Map<String, dynamic>?> read(DateTime d, MealSource s) async {
      asked.add(d.day);
      return d.weekday <= 5
          ? {
              ...lunch(['돈까스 ${d.day}']),
              'lastUpdated': 'x',
            }
          : null;
    }

    await fillUpcomingMeals(MealSource.a, now: wed, read: read);
    expect(asked, [11, 12, 13, 14]); // 받아 둔 오늘은 다시 읽지 않는다
    expect(
      await MealCache.load(DateTime(2027, 3, 12), MealSource.a),
      lunch(['돈까스 12']),
    );
    expect(await MealCache.load(DateTime(2027, 3, 13), MealSource.a), isNull);

    // 메뉴가 없는 주말은 문서가 없어 늘 빈다. 켤 때마다 다시 읽지 않는다.
    asked.clear();
    await fillUpcomingMeals(MealSource.a, now: wed, read: read);
    expect(asked, isEmpty);
  });

  test('교직원식당은 주말에 쉬므로 주말 문서를 찾지 않는다', () async {
    final asked = <int>[];
    await fillUpcomingMeals(
      MealSource.b,
      now: DateTime(2027, 3, 10, 12),
      read: (d, _) async {
        asked.add(d.day);
        return null;
      },
    );
    expect(asked, [10, 11, 12]);
  });

  group('좋아하는 메뉴는 두 식당을 다 본다', () {
    final day = getWidgetTargetDate(MealSource.b);
    late int asked;

    /// 공용 문서가 없는 기기에서 불러 본다(학교 응답은 흉내).
    Future<void> run() => http.runWithClient(
      loadFavoriteMeals,
      () => MockClient((_) async {
        asked++;
        return http.Response.bytes(
          utf8.encode(weekXml(day, '돈까스', name: '교직원식당')),
          200,
        );
      }),
    );

    setUp(() => asked = 0);

    test('고른 메뉴가 있으면 안 받은 식당도 한 번 받아 둔다', () async {
      SharedPreferences.setMockInitialValues({
        kMealFavoritesKey: ['돈까스'],
      });
      await MealCache.save(
        getWidgetTargetDate(MealSource.a),
        MealSource.a,
        lunch(['비빔밥']),
      );
      await run();
      expect(asked, 1);
      expect(mealHasMenu(await MealCache.load(day, MealSource.b)), isTrue);
      await run(); // 받아 두었으면 학교에 다시 묻지 않는다
      expect(asked, 1);
    });

    test('고른 메뉴가 없으면 아무것도 받지 않는다', () async {
      await run();
      expect(asked, 0);
    });
  });

  test('채우는 중에 또 부르면 같은 것을 기다린다(알림을 짜기 전에 다 들어오게)', () async {
    final wed = DateTime(2027, 3, 10, 12);
    Future<Map<String, dynamic>?> slow(DateTime d, MealSource s) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return lunch(['돈까스']);
    }

    final first = fillUpcomingMeals(MealSource.a, now: wed, read: slow);
    await fillUpcomingMeals(MealSource.a, now: wed, read: slow);
    expect(
      await MealCache.load(DateTime(2027, 3, 11), MealSource.a),
      lunch(['돈까스']),
    );
    await first;
  });

  group('주간 표에서 다시 물어볼 날', () {
    final mon = DateTime(2027, 3, 8);
    final week = [for (var i = 0; i < 7; i++) mon.add(Duration(days: i))];

    test('메뉴가 올라오기 전에 받아 빈 채로 둔 평일은 다시 묻는다. 주말은 아니다', () {
      final empty = {for (final d in week) d: lunch([])};
      expect(
        mealWeekMissingDays(week, empty, DateTime(2027, 3, 7)),
        week.take(5),
      );
    });

    test('지난 날과 메뉴가 있는 날은 묻지 않고, 안 받은 날은 주말도 묻는다', () {
      final byDate = {
        for (final d in week.take(5)) d: lunch(d.day == 11 ? ['비빔밥'] : []),
      };
      expect(mealWeekMissingDays(week, byDate, DateTime(2027, 3, 10, 9)), [
        week[2],
        week[4],
        week[5],
        week[6],
      ]);
    });
  });

  test('아이폰은 위젯과 나눠 쓰는 자리(App Group)를 먼저 정해야 식단을 넣을 수 있다', () async {
    // 백그라운드 작업은 main()을 거치지 않아, 여기서 정하지 않으면 플러그인이 저장을 거절한다.
    const channel = MethodChannel('home_widget');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? group;
    final saved = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'setAppGroupId') group = args!['groupId'] as String;
      if (call.method == 'saveWidgetData') {
        if (group == null) throw PlatformException(code: '-7');
        saved.add(args!['id'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await pushMealWidgetWeek();
    expect(group, 'group.knue.meal');
    expect(saved, [kMealWeekJsonKey]);
  });

  test('받아 둔 것이 비었으면 위젯 갱신은 새로 받을 때까지 기다린다', () async {
    final day = getWidgetTargetDate(MealSource.a);
    await MealCache.save(day, MealSource.a, lunch([]));
    final client = MockClient((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return http.Response.bytes(utf8.encode(weekXml(day, '비빔밥')), 200);
    });
    final hasMenu = await http.runWithClient(
      () => refreshMealWidgetNow(MealSource.a),
      () => client,
    );
    expect(hasMenu, isTrue);
  });
}
