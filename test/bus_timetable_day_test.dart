// 시간표 탭의 "오늘 시간표인지"(2026-11-12). 평일 밤에 휴일 시간표를 열면
// 지나간 버스 표시 때문에 전부 "출발함"이 되던 것을 막는다.
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_model.dart';

void main() {
  final wed = DateTime(2026, 11, 11, 23);
  final sat = DateTime(2026, 11, 14, 23);

  test('평일엔 평일 시간표만 오늘 것', () {
    expect(isTodaysTimetable(route: '513', viewingHoliday: false, now: wed), isTrue);
    expect(isTodaysTimetable(route: '513', viewingHoliday: true, now: wed), isFalse);
  });

  test('토요일엔 휴일 시간표가 오늘 것', () {
    expect(isTodaysTimetable(route: '513', viewingHoliday: true, now: sat), isTrue);
    expect(isTodaysTimetable(route: '513', viewingHoliday: false, now: sat), isFalse);
  });

  test('913은 요일 구분이 없다', () {
    expect(isTodaysTimetable(route: '913', viewingHoliday: true, now: wed), isTrue);
  });

  group('알람이 울릴 날', () {
    DateTime? day(DateTime now, {required bool holiday, String route = '513'}) =>
        busAlarmDay(route: route, viewingHoliday: holiday, now: now);

    test('다른 날 시간표면 그 시간표가 다니는 다음 날이다', () {
      expect(day(DateTime(2027, 1, 8, 14), holiday: true), DateTime(2027, 1, 9)); // 금 → 토
      expect(day(DateTime(2027, 1, 10, 20), holiday: false), DateTime(2027, 1, 11)); // 일 → 월
    });

    test('평일 공휴일도 휴일 시간표 날이다', () {
      expect(day(DateTime(2027, 1, 1, 9), holiday: true), isNull); // 신정(금) 당일
      expect(day(DateTime(2026, 12, 24, 22), holiday: true), DateTime(2026, 12, 25)); // 성탄 전날
      expect(day(DateTime(2027, 2, 6, 12), holiday: false), DateTime(2027, 2, 10)); // 설 연휴를 건너뛴다
    });

    test('오늘 시간표와 요일 구분 없는 913은 오늘이다', () {
      expect(day(DateTime(2027, 1, 8, 14), holiday: false), isNull);
      expect(day(DateTime(2027, 1, 9, 14), holiday: true), isNull);
      expect(day(DateTime(2027, 1, 8, 14), holiday: true, route: '913'), isNull);
    });

    test('확인 문구에 오늘이 아니면 날을 적는다', () {
      final sat = DateTime(2027, 1, 9, 8, 40);
      expect(busAlarmDayLabel(sat, DateTime(2027, 1, 9, 7)), '');
      expect(busAlarmDayLabel(sat, DateTime(2027, 1, 8, 14)), '내일 ');
      expect(busAlarmDayLabel(sat, DateTime(2027, 1, 6, 9)), '토요일 ');
    });
  });
}
