import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/analytics.dart';
import 'package:knue_mate/constants.dart';

void main() {
  test('탭마다 화면 이름이 다르고 Analytics 이름 규칙을 지킨다', () {
    final names = AppTab.values.map(analyticsScreenName).toList();
    expect(names.toSet().length, AppTab.values.length);
    // 영문자로 시작, 영문자·숫자·밑줄만, 40자 이하.
    final valid = RegExp(r'^[a-z][a-z0-9_]{0,39}$');
    for (final name in names) {
      expect(valid.hasMatch(name), isTrue, reason: name);
    }
  });

  test('화면 이름은 고정이다 — 바꾸면 집계가 끊긴다', () {
    expect(analyticsScreenName(AppTab.home), 'tab_home');
    expect(analyticsScreenName(AppTab.meal), 'tab_meal');
    expect(analyticsScreenName(AppTab.bus), 'tab_bus');
    expect(analyticsScreenName(AppTab.run), 'tab_run');
    expect(analyticsScreenName(AppTab.map), 'tab_map');
    expect(analyticsScreenName(AppTab.settings), 'tab_settings');
  });

  test('Firebase가 안 떠 있으면 조용히 넘어간다', () async {
    await AppAnalytics.initialize();
    AppAnalytics.logTab(AppTab.meal);
  });

  group('세션당 1회', () {
    test('처음만 true', () {
      final seen = <String>{};
      expect(firstTimeThisSession(seen, 'a'), isTrue);
      expect(firstTimeThisSession(seen, 'a'), isFalse);
      expect(firstTimeThisSession(seen, 'b'), isTrue);
    });

    test('meal_view는 식당·날짜 단위다(끼니·시각은 무시)', () {
      final morning = DateTime(2026, 12, 11, 8);
      final evening = DateTime(2026, 12, 11, 18);
      expect(mealViewKey(MealSource.a, morning),
          mealViewKey(MealSource.a, evening));
      expect(mealViewKey(MealSource.a, morning),
          isNot(mealViewKey(MealSource.b, morning)));
      expect(mealViewKey(MealSource.a, morning),
          isNot(mealViewKey(MealSource.a, DateTime(2026, 12, 12, 8))));
    });
  });

  test('파라미터 값은 고정이다 — 바꾸면 집계가 끊긴다', () {
    expect(analyticsCafeteria(MealSource.a), 'dorm');
    expect(analyticsCafeteria(MealSource.b), 'staff');
    expect(MealType.values.map((t) => t.stdKey),
        ['breakfast', 'lunch', 'dinner']);
    expect(analyticsBoardGroup('DEPT'), 'dept');
    expect(analyticsBoardGroup(' '), 'unknown');
  });

  test('이벤트도 Firebase가 안 떠 있으면 조용히 넘어간다', () {
    AppAnalytics.logMealView(MealSource.a, MealType.lunch, DateTime(2026));
    AppAnalytics.logBusAlarmSet('513');
    AppAnalytics.logNoticeOpen('MAIN');
    AppAnalytics.logHousingReport('price');
    AppAnalytics.logSponsorImpression('s1', 'home');
    AppAnalytics.logSponsorClick('s1', 'home');
  });
}
