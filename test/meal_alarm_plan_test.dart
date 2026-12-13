import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/meal_alarm_plan.dart';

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
}
