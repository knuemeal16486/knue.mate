// 새해 업데이트 점검(2026-12-31)에서 고친 것들.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_timetable_data.dart';
import 'package:knue_mate/day_watch.dart';
import 'package:knue_mate/features/map/facility_hours.dart';
import 'package:knue_mate/housing_service.dart';
import 'package:knue_mate/korean_holidays.dart';
import 'package:knue_mate/meal_alarm_plan.dart';
import 'package:knue_mate/schedule_model.dart';

import '../tool/check_release.dart';

void main() {
  test('출시 빌드 확인: 빠진 것만 짚고, 값은 말하지 않는다', () {
    const url = 'https://a.dev/map3d/2/';
    expect(
      releaseProblems(env: 'BUS_API_KEY=a\nBUS_ROUTE_API_KEY=b\n', map3dUrl: url, androidSigning: true),
      isEmpty,
    );
    final bad = releaseProblems(
      env: 'BUS_API_KEY=\r\nVWORLD_API_KEY=secret',
      map3dUrl: '',
      androidSigning: false,
    );
    expect(bad, hasLength(4));
    expect(bad.join(), isNot(contains('secret')));
  });

  test('출시 빌드 확인: 세종 노선 열쇠가 없는 것은 알리기만 하고 빌드를 막지 않는다', () {
    const env = 'BUS_API_KEY=a\nBUS_ROUTE_API_KEY=\n';
    expect(releaseProblems(env: env, map3dUrl: 'https://a.dev/map3d/2/', androidSigning: null), isEmpty);
    expect(releaseNotes(env).single, contains('세종'));
    expect(releaseNotes('BUS_ROUTE_API_KEY=b'), isEmpty);
  });

  test('공휴일: 해마다 같은 날과 그해 연휴·대체공휴일', () {
    expect(isKoreanHoliday(DateTime(2027, 1, 1, 9)), isTrue);
    expect(isKoreanHoliday(DateTime(2027, 2, 9)), isTrue); // 설날 대체
    expect(isKoreanHoliday(DateTime(2027, 9, 14)), isTrue); // 추석 연휴
    expect(isKoreanHoliday(DateTime(2027, 6, 7)), isFalse); // 현충일은 대체 없음
    expect(isKoreanHoliday(DateTime(2027, 3, 2)), isFalse);
  });

  test('편의시설: 공휴일·방학에는 영업 중이라고 잘라 말하지 않는다', () {
    const cafe = FacilityHours([HourRange.hm(9, 0, 18, 0)]);
    const bank = FacilityHours([HourRange.hm(9, 0, 16, 0)], byWeekday: kWeekendClosed);
    final newYear = DateTime(2027, 1, 1, 10); // 금요일
    expect(facilityStatus(bank, newYear, vacation: false).isOpen, isFalse);
    final s = facilityStatus(cafe, newYear, vacation: false);
    expect(s.unusual, '공휴일');
    expect(facilityStatusLabel(s, newYear), isNot(contains('영업 중')));
    final day = DateTime(2027, 1, 6, 10);
    expect(facilityStatus(cafe, day, vacation: true).unusual, '방학');
    expect(facilityStatus(cafe, day, vacation: false).unusual, isNull);
    expect(facilityStatus(const FacilityHours.allDay(), newYear, vacation: true).unusual, isNull);
  });

  test('제보 번호: 번호 모양만 뽑고 광고·엉뚱한 숫자는 버린다', () {
    expect(reportedPhones(['010-1234-5678 (사장님), 043-231-1234']), ['010-1234-5678', '043-231-1234']);
    expect(reportedPhones(['+82-10-8212-3456']), ['010-8212-3456']);
    expect(reportedPhones(['010 8212 3456']), ['010 8212 3456']);
    expect(reportedPhones(['최저가! 12345678901 https://ad.example']), isEmpty);
  });

  test('아이폰: 화면을 켠 동안에만 위치를 쓴다', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, isNot(contains('<string>location</string>')));
    expect(plist, isNot(contains('백그라운드에서도')));
  });

  test('예약 알림을 띄우는 수신기가 등록돼 있다(없으면 아무 알림도 안 울린다)', () {
    final xml = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      xml,
      contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"'),
    );
    expect(xml, contains('android:name=".AlarmBootReceiver"'));
  });

  test('식단 알림을 끄면 예약한 번호를 모두 지운다', () {
    expect(kMealAlarmIds, containsAll([1, 6, kMealWeekAlarmIdBase]));
    expect(kMealAlarmIds, contains(kMealWeekAlarmIdBase + kMealWeekAlarmIdCount - 1));
    expect(kMealAlarmIds.toSet().length, 6 + kMealWeekAlarmIdCount);
    expect(kMealAlarmIds.every((id) => id < 1000), isTrue, reason: '버스 알람 번호와 겹치면 안 된다');
  });

  group('날짜 바뀜', () {
    test('다음 날 0시 1초까지 남은 시간(연말 포함)', () {
      expect(untilNextDay(DateTime(2026, 12, 31, 23, 59, 59)), const Duration(seconds: 2));
      expect(untilNextDay(DateTime(2027, 1, 1)), const Duration(hours: 24, seconds: 1));
    });

    testWidgets('날이 바뀌면 알리고, 같은 날이면 조용하다', (tester) async {
      DayWatch.check(DateTime(2026, 12, 31, 22));
      var fired = 0;
      void onDay() => fired++;
      DayWatch.today.addListener(onDay);
      DayWatch.check(DateTime(2026, 12, 31, 23));
      expect(fired, 0);
      DayWatch.check(DateTime(2027, 1, 1, 8));
      expect(fired, 1);
      expect(DayWatch.today.value, DateTime(2027));
      DayWatch.today.removeListener(onDay);
      DayWatch.stop();
    });
  });

  test('홈 D-Day는 다가오는 것이 먼저, 지난 것은 뒤', () {
    DdayItem d(String t, int m, int day) =>
        DdayItem(id: t, title: t, date: DateTime(2026, m, day));
    final got = homeDdays([
      d('한참 지남', 9, 1),
      d('어제', 11, 11),
      d('다음 주', 11, 19),
      d('내일', 11, 13),
    ], DateTime(2026, 11, 12, 15));
    expect([for (final x in got) x.title], ['내일', '다음 주', '어제']);
  });

  test('첫차는 시간표에서 찾는다', () {
    expect(BusTimetableData.firstBusOf(['513', '514', '518'], DateTime(2026, 11, 12)), '05:30');
    expect(BusTimetableData.firstBusOf(['500'], DateTime(2026, 11, 12)), isNull);
  });
}
