import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/review_prompt.dart';

void main() {
  bool ask({
    String v = '1.7.0',
    bool first = false,
    int days = 3,
    bool asked = false,
  }) =>
      shouldAskForReview(
        appVersion: v,
        firstLaunch: first,
        mealViewDays: days,
        alreadyAsked: asked,
      );

  test('조건이 다 맞으면 묻는다', () => expect(ask(), isTrue));
  test('1.7.0 미만이면 안 묻는다', () => expect(ask(v: '1.6.8'), isFalse));
  test('첫 실행이면 안 묻는다', () => expect(ask(first: true), isFalse));
  test('식단 본 날이 3일 미만이면 안 묻는다', () => expect(ask(days: 2), isFalse));
  test('평생 한 번', () => expect(ask(asked: true), isFalse));

  test('버전 비교', () {
    expect(isVersionAtLeast('1.7.0', '1.7.0'), isTrue);
    expect(isVersionAtLeast('1.10.0', '1.7.0'), isTrue);
    expect(isVersionAtLeast('2.0', '1.7.0'), isTrue);
    expect(isVersionAtLeast('1.6.9', '1.7.0'), isFalse);
    expect(isVersionAtLeast('1.7.0+115', '1.7.0'), isTrue);
    expect(isVersionAtLeast('abc', '1.7.0'), isFalse);
  });

  group('addViewDay', () {
    test('같은 날은 한 번만', () {
      final d1 = addViewDay(const [], DateTime(2027, 1, 10, 8));
      final d2 = addViewDay(d1, DateTime(2027, 1, 10, 19));
      expect(d2, ['2027-01-10']);
    });
    test('서로 다른 날이 쌓이고 최근 7개만 남는다', () {
      var days = <String>[];
      for (var i = 1; i <= 9; i++) {
        days = addViewDay(days, DateTime(2027, 1, i));
      }
      expect(days.length, 7);
      expect(days.first, '2027-01-03');
      expect(days.last, '2027-01-09');
    });
  });
}
