import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/meal_alarm_plan.dart';
import 'package:knue_mate/meal_favorites.dart' show MealDay;

// 식단 알림 시각이 운영 시간과 맞는지 고정한다: 시작 알림은 운영 시작, 마감 임박은 운영 종료 10분 전.
void main() {
  int minutesOf(String hhmm) {
    final p = hhmm.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  for (final source in MealSource.values) {
    group('${source.name} 식당', () {
      final plan = mealAlarmPlan(source);

      test('ID는 1~6 중에서 겹치지 않는다', () {
        final ids = plan.map((s) => s.id).toList();
        expect(ids.toSet().length, ids.length);
        expect(ids.every((id) => id >= 1 && id <= 6), isTrue);
      });

      test('끼니마다 시작·마감 알림이 운영 시간과 맞는다', () {
        for (final type in MealType.values) {
          final range = mealTimeRangeFor(type, source);
          final alarms = plan
              .where((s) => s.title.contains(type.label))
              .toList();
          if (range == null) {
            expect(alarms, isEmpty, reason: '${type.label}은 운영 안 함');
            continue;
          }
          final parts = range.split('~').map((e) => e.trim()).toList();
          final start = minutesOf(parts[0]);
          final end = minutesOf(parts[1]);
          expect(alarms, hasLength(2), reason: type.label);
          final opening = alarms.firstWhere((s) => !s.title.contains('마감'));
          final closing = alarms.firstWhere((s) => s.title.contains('마감'));
          expect(
            opening.hour * 60 + opening.minute,
            start,
            reason: '${type.label} 시작',
          );
          expect(
            closing.hour * 60 + closing.minute,
            end - 10,
            reason: '${type.label} 마감 10분 전',
          );
        }
      });

      test('문구에 식당 이름이 들어간다', () {
        for (final s in plan) {
          expect(s.title.startsWith(source.shortLabel), isTrue);
        }
      });
    });
  }

  test('교직원 식당은 조식 알림이 없다', () {
    expect(
      mealAlarmPlan(MealSource.b).any((s) => s.title.contains('아침')),
      isFalse,
    );
  });

  group('날짜별 예약(메뉴가 있는 끼니만)', () {
    final mon = DateTime(2026, 12, 14);
    MealDay d(int i, Map<String, dynamic>? meals) =>
        (source: MealSource.a, date: mon.add(Duration(days: i)), meals: meals);

    test('메뉴 없는 끼니는 알림이 없고, 시작 알림에는 메뉴가 붙는다', () {
      final out = mealAlarmOccurrences(
        source: MealSource.a,
        now: DateTime(2026, 12, 13),
        days: [
          d(0, {
            'lunch': ['비빔밥', '미역국'],
            'dinner': <String>[],
          }),
          d(1, {'lunch': <String>[]}), // 받았는데 메뉴가 없는 날
        ],
      );
      expect(out.map((o) => o.at), [
        DateTime(2026, 12, 14, 11, 30), // 점심 시작
        DateTime(2026, 12, 14, 13, 20), // 점심 마감 임박
      ]);
      expect(out.first.body, contains('오늘 메뉴: 비빔밥, 미역국'));
      expect(out.last.body, isNot(contains('오늘 메뉴')));
    });

    test('아직 못 받은 평일은 메뉴 없이 시각만 알린다. 주말·공휴일·방학은 뺀다', () {
      List<DateTime> days(DateTime from) => [
        for (final o in mealAlarmOccurrences(
          source: MealSource.b,
          now: from,
          days: [
            for (var i = 0; i < 7; i++)
              (source: MealSource.b, date: from.add(Duration(days: i)), meals: null),
          ],
        ))
          if (o.title.contains('점심 시작')) o.at,
      ];
      // 2027-04-29(목)~5/5(수): 노동절(토), 대체공휴일(5/3 월), 어린이날(수)을 뺀다.
      expect(days(DateTime(2027, 4, 29)), [
        DateTime(2027, 4, 29, 11),
        DateTime(2027, 4, 30, 11),
        DateTime(2027, 5, 4, 11),
      ]);
      expect(days(DateTime(2027, 1, 4)), isEmpty); // 겨울방학

      final first = mealAlarmOccurrences(
        source: MealSource.b,
        now: DateTime(2027, 4, 29),
        days: [(source: MealSource.b, date: DateTime(2027, 4, 29), meals: null)],
      ).first;
      expect(first.body, contains('메뉴는 앱에서'));
      expect(first.body, isNot(contains('오늘 메뉴')));
    });

    test('지난 시각은 뺀다', () {
      final out = mealAlarmOccurrences(
        source: MealSource.a,
        now: DateTime(2026, 12, 14, 12),
        days: [
          d(0, {
            'lunch': ['A'],
            'dinner': ['B'],
          }),
        ],
      );
      expect(
        out.every((o) => o.at.isAfter(DateTime(2026, 12, 14, 12))),
        isTrue,
      );
      expect(out, hasLength(3)); // 점심 마감(13:20)·저녁 시작·마감
    });

    test('ID는 300번대에서 겹치지 않고, 7일을 넘기지 않는다', () {
      final days = [
        for (var i = 0; i < 9; i++)
          d(i, {
            'lunch': ['A'],
            'dinner': ['B'],
            'breakfast': ['C'],
          }),
      ];
      final out = mealAlarmOccurrences(
        source: MealSource.a,
        now: DateTime(2026, 12, 13),
        days: days,
      );
      final ids = out.map((o) => o.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(
        ids.every(
          (id) =>
              id >= kMealWeekAlarmIdBase &&
              id < kMealWeekAlarmIdBase + kMealWeekAlarmIdCount,
        ),
        isTrue,
      );
      expect(out.map((o) => o.at.day).toSet(), hasLength(7));
    });

    test('교직원 식당 조식은 메뉴가 있어도 예약하지 않는다', () {
      final out = mealAlarmOccurrences(
        source: MealSource.b,
        now: DateTime(2026, 12, 13),
        days: [
          (
            source: MealSource.b,
            date: mon,
            meals: {
              'breakfast': ['죽'],
              'lunch': ['비빔밥'],
            },
          ),
        ],
      );
      expect(out.every((o) => !o.title.contains('아침')), isTrue);
      expect(out.first.at, DateTime(2026, 12, 14, 11));
    });
  });

  test('알림 다시 짜기는 겹쳐 돌지 않고, 도는 중에 또 부르면 끝난 뒤 한 번만 더 돈다', () async {
    var running = 0;
    var most = 0;
    var runs = 0;
    final replan = oneAtATime(() async {
      runs++;
      most = running + 1 > most ? running + 1 : most;
      running++;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      running--;
      if (runs == 1) throw StateError('한 번 실패해도 다음은 돈다');
    });
    replan();
    replan();
    replan();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect((runs, most), (2, 1));
    replan();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runs, 3);
  });
}
