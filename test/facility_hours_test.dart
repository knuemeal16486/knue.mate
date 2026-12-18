import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_calendar.dart';
import 'package:knue_mate/features/map/facility_hours.dart';

void main() {
  const cafe = FacilityHours([HourRange.hm(9, 0, 18, 0)]);
  const post = FacilityHours([HourRange.hm(9, 0, 18, 0)], byWeekday: kWeekendClosed);
  const diner = FacilityHours([HourRange.hm(11, 0, 14, 0), HourRange.hm(17, 0, 19, 0)]);
  const pub = FacilityHours([HourRange.hm(18, 0, 2, 0)]);
  FacilityStatus at(FacilityHours h, DateTime t, {bool vacation = false}) =>
      facilityStatus(h, t, vacation: vacation);
  String label(FacilityHours h, DateTime t) => facilityStatusLabel(at(h, t), t);

  group('facilityStatus', () {
    test('여는 시각 정각은 영업 중, 닫는 시각 정각은 닫힘', () {
      expect(at(cafe, DateTime(2026, 12, 14, 9, 0)).state, FacilityOpenState.open);
      expect(at(cafe, DateTime(2026, 12, 14, 8, 59)).state, FacilityOpenState.closed);
      expect(at(cafe, DateTime(2026, 12, 14, 18, 0)).state, FacilityOpenState.closed);
    });
    test('닫기 30분 전부터 곧 닫음', () {
      expect(at(cafe, DateTime(2026, 12, 14, 17, 29)).state, FacilityOpenState.open);
      final s = at(cafe, DateTime(2026, 12, 14, 17, 30));
      expect(s.state, FacilityOpenState.closingSoon);
      expect(s.changesAt, DateTime(2026, 12, 14, 18, 0));
    });
    test('구간 사이에는 닫힘, 다음 구간이 여는 시각', () {
      final s = at(diner, DateTime(2026, 12, 14, 15, 0));
      expect(s.state, FacilityOpenState.closed);
      expect(s.changesAt, DateTime(2026, 12, 14, 17, 0));
    });
    test('주말 휴무는 금요일 저녁에 월요일 아침을 가리킨다', () {
      final s = at(post, DateTime(2026, 12, 18, 18, 1));
      expect(s.state, FacilityOpenState.closed);
      expect(s.changesAt, DateTime(2026, 12, 21, 9, 0));
      expect(at(post, DateTime(2026, 12, 19, 12, 0)).state, FacilityOpenState.closed);
    });
    test('자정을 넘기는 구간은 다음 날 새벽에도 영업 중', () {
      final s = at(pub, DateTime(2026, 12, 15, 1, 0));
      expect(s.state, FacilityOpenState.open);
      expect(s.changesAt, DateTime(2026, 12, 15, 2, 0));
      expect(at(pub, DateTime(2026, 12, 15, 2, 0)).state, FacilityOpenState.closed);
      expect(at(pub, DateTime(2026, 12, 15, 23, 0)).changesAt, DateTime(2026, 12, 16, 2, 0));
    });
    test('24시간', () {
      final s = at(const FacilityHours.allDay(note: '무인'), DateTime(2026, 12, 20, 3, 0));
      expect(s.state, FacilityOpenState.allDay);
      expect(s.isOpen, isTrue);
      expect(s.changesAt, isNull);
    });
    test('방학 값이 있으면 방학에 그 값을, 없으면 학기 값을 쓴다', () {
      const h = FacilityHours([HourRange.hm(9, 0, 18, 0)],
          vacation: FacilityHours([HourRange.hm(10, 0, 15, 0)]));
      final t = DateTime(2026, 12, 14, 16, 0);
      expect(at(h, t).state, FacilityOpenState.open);
      expect(at(h, t, vacation: true).state, FacilityOpenState.closed);
      expect(at(cafe, t, vacation: true).state, FacilityOpenState.open);
    });
    test('7일 안에 한 번도 안 열면 다음 시각 없이 닫힘', () {
      const h = FacilityHours([HourRange.hm(9, 0, 18, 0)], vacation: FacilityHours([]));
      final s = at(h, DateTime(2026, 12, 14, 10, 0), vacation: true);
      expect(s.state, FacilityOpenState.closed);
      expect(s.changesAt, isNull);
    });
  });

  group('facilityStatusLabel', () {
    test('상태마다 정해진 글자', () {
      expect(label(cafe, DateTime(2026, 12, 14, 10, 0)), '영업 중 · 18:00까지');
      expect(label(cafe, DateTime(2026, 12, 14, 17, 40)), '곧 닫음 · 18:00까지');
      expect(label(cafe, DateTime(2026, 12, 14, 8, 0)), '닫힘 · 09:00에 열어요');
      expect(label(cafe, DateTime(2026, 12, 14, 20, 0)), '닫힘 · 내일 09:00');
      expect(label(post, DateTime(2026, 12, 18, 20, 0)), '닫힘 · 월 09:00');
      expect(label(pub, DateTime(2026, 12, 14, 23, 0)), '영업 중 · 02:00까지');
      expect(label(const FacilityHours.allDay(), DateTime(2026, 12, 14, 3, 0)), '24시간');
      expect(label(const FacilityHours([]), DateTime(2026, 12, 14, 3, 0)), '닫힘');
    });
  });

  group('facilityHoursText', () {
    test('예전 detail 글자와 같은 모양', () {
      expect(facilityHoursText(cafe), '09:00~18:00');
      expect(facilityHoursText(post), '09:00~18:00 (주말 휴무)');
      expect(facilityHoursText(diner), '11:00~14:00 / 17:00~19:00');
      expect(facilityHoursText(const FacilityHours.allDay()), '24시간');
      expect(facilityHoursText(const FacilityHours.allDay(note: '무인')), '24시간 무인');
    });
    test('주말 휴무가 아닌 요일별 값은 괄호 안에 요일마다', () {
      const h = FacilityHours([HourRange.hm(9, 0, 18, 0)], byWeekday: {
        DateTime.saturday: [HourRange.hm(10, 0, 14, 0)],
        DateTime.sunday: [],
      });
      expect(facilityHoursText(h), '09:00~18:00 (토 10:00~14:00, 일 휴무)');
    });
    test('방학이면 방학 값의 글자', () {
      const h = FacilityHours([HourRange.hm(9, 0, 18, 0)],
          vacation: FacilityHours([HourRange.hm(10, 0, 15, 0)]));
      expect(facilityHoursText(h, vacation: true), '10:00~15:00');
      expect(facilityHoursText(h), '09:00~18:00');
    });
  });

  group('isVacationOn', () {
    test('겨울방학 날짜 규칙을 따르고, 일정이 없는 학기 중은 방학이 아니다', () {
      expect(isVacationOn(const [], DateTime(2027, 1, 15)), isTrue);
      expect(isVacationOn(const [], DateTime(2026, 10, 15)), isFalse);
    });
  });
}
