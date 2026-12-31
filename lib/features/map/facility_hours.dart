/// 시설 운영 시간과 "지금 열렸나" 계산. 순수 Dart — 화면·네트워크 없음.
library;

import '../../korean_holidays.dart';

/// 하루 안의 한 구간. 분 단위(자정부터). closeMin <= openMin이면 자정을 넘긴다.
class HourRange {
  final int openMin, closeMin;
  const HourRange(this.openMin, this.closeMin);
  const HourRange.hm(int oh, int om, int ch, int cm)
    : openMin = oh * 60 + om,
      closeMin = ch * 60 + cm;
}

class FacilityHours {
  /// 평소 모든 요일.
  final List<HourRange> base;

  /// `DateTime.weekday` → 그 요일만 다른 값. 빈 목록 = 휴무.
  final Map<int, List<HourRange>> byWeekday;

  /// 방학 값. null이면 방학에도 학기 값을 쓴다.
  final FacilityHours? vacation;

  final bool allDay;

  /// '무인' 같은 붙임말.
  final String? note;

  const FacilityHours(
    this.base, {
    this.byWeekday = const {},
    this.vacation,
    this.note,
  }) : allDay = false;

  const FacilityHours.allDay({this.note})
    : base = const [],
      byWeekday = const {},
      vacation = null,
      allDay = true;

  List<HourRange> rangesOn(int weekday) => byWeekday[weekday] ?? base;

  /// 그날의 시간. 공휴일은 일요일과 같다고 본다(주말에 쉬는 곳은 공휴일에도 쉰다).
  List<HourRange> rangesOnDay(DateTime day) =>
      rangesOn(isKoreanHoliday(day) ? DateTime.sunday : day.weekday);
}

const Map<int, List<HourRange>> kWeekendClosed = {
  DateTime.saturday: [],
  DateTime.sunday: [],
};

/// 닫기 전 이만큼 남으면 "곧 닫음".
const Duration kFacilityClosingSoon = Duration(minutes: 30);

enum FacilityOpenState { open, closingSoon, closed, allDay }

class FacilityStatus {
  final FacilityOpenState state;

  /// 열려 있으면 닫는 시각, 닫혀 있으면 다음 여는 시각(7일 안에 없으면 null).
  final DateTime? changesAt;

  /// 평소와 다를 수 있는 날이면 그 까닭('공휴일'·'방학'). 자료는 학기 중 시간뿐이라,
  /// 이런 날에 "영업 중"이라고 잘라 말하면 닫힌 곳에 가게 된다.
  final String? unusual;

  const FacilityStatus(this.state, this.changesAt, {this.unusual});

  bool get isOpen => state != FacilityOpenState.closed;
}

FacilityHours _effective(FacilityHours hours, bool vacation) =>
    vacation ? (hours.vacation ?? hours) : hours;

/// 시설 13곳의 시간은 예전 글자를 옮긴 것이라 출처를 모른다(2026-12-18). 사용자가 실제 시간을
/// 확인해 주면 이 문구를 '운영 시간은 바뀔 수 있어요' 정도로 되돌린다.
const kFacilityHoursCaveat = '운영 시간은 아직 확인 중이에요 — 실제와 다를 수 있어요';

/// 자료에 없는 날인지: 공휴일이거나, 방학인데 방학 시간을 모르는 곳. 24시간은 해당 없음.
String? facilityUnusualDay(
  FacilityHours hours,
  DateTime now, {
  required bool vacation,
}) {
  if (_effective(hours, vacation).allDay) return null;
  if (isKoreanHoliday(now)) return '공휴일';
  return vacation && hours.vacation == null ? '방학' : null;
}

/// 구간은 `[여는 시각, 닫는 시각)` — 닫는 시각 정각은 닫힘이다.
FacilityStatus facilityStatus(
  FacilityHours hours,
  DateTime now, {
  required bool vacation,
}) {
  final h = _effective(hours, vacation);
  if (h.allDay) return const FacilityStatus(FacilityOpenState.allDay, null);

  final unusual = facilityUnusualDay(hours, now, vacation: vacation);
  DateTime? nextOpen;
  // 어제(자정을 넘긴 구간)부터 7일 뒤까지.
  for (var d = -1; d <= 7; d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    for (final r in h.rangesOnDay(day)) {
      final open = DateTime(day.year, day.month, day.day, 0, r.openMin);
      final close = DateTime(
        day.year,
        day.month,
        day.day + (r.closeMin <= r.openMin ? 1 : 0),
        0,
        r.closeMin,
      );
      if (!now.isBefore(open) && now.isBefore(close)) {
        final soon = close.difference(now) <= kFacilityClosingSoon;
        return FacilityStatus(
          soon ? FacilityOpenState.closingSoon : FacilityOpenState.open,
          close,
          unusual: unusual,
        );
      }
      if (open.isAfter(now) && (nextOpen == null || open.isBefore(nextOpen))) {
        nextOpen = open;
      }
    }
  }
  return FacilityStatus(FacilityOpenState.closed, nextOpen);
}

String _two(int n) => n.toString().padLeft(2, '0');
String _hm(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
const _kWeekdayNames = '월화수목금토일';

String facilityStatusLabel(FacilityStatus status, DateTime now) {
  final t = status.changesAt;
  final at = t == null ? '' : _hm(t.hour * 60 + t.minute);
  switch (status.state) {
    case FacilityOpenState.allDay:
      return '24시간';
    case FacilityOpenState.open:
      return status.unusual == null
          ? '영업 중 · $at까지'
          : '평소 $at까지 · ${status.unusual}이라 다를 수 있어요';
    case FacilityOpenState.closingSoon:
      return status.unusual == null
          ? '곧 닫음 · $at까지'
          : '평소 $at까지 · ${status.unusual}이라 다를 수 있어요';
    case FacilityOpenState.closed:
      if (t == null) return '닫힘';
      // 달력 날짜 차이 — 서머타임이 있는 지역에서도 하루를 24시간으로 세지 않게 UTC로 센다.
      final days = DateTime.utc(
        t.year,
        t.month,
        t.day,
      ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
      if (days == 0) return '닫힘 · $at에 열어요';
      if (days == 1) return '닫힘 · 내일 $at';
      return '닫힘 · ${_kWeekdayNames[t.weekday - 1]} $at';
  }
}

String _rangesText(List<HourRange> ranges) => ranges.isEmpty
    ? '휴무'
    : ranges.map((r) => '${_hm(r.openMin)}~${_hm(r.closeMin)}').join(' / ');

/// 운영 시간을 한 줄 글자로. 예: `09:00~18:00 (주말 휴무)`.
String facilityHoursText(FacilityHours hours, {bool vacation = false}) {
  final h = _effective(hours, vacation);
  final note = h.note == null ? '' : ' ${h.note}';
  if (h.allDay) return '24시간$note';

  final base = _rangesText(h.base);
  final days = h.byWeekday.keys.toList()..sort();
  if (days.isEmpty) return '$base$note';
  final weekendClosed =
      days.length == 2 &&
      days[0] == DateTime.saturday &&
      days[1] == DateTime.sunday &&
      h.byWeekday.values.every((r) => r.isEmpty);
  if (weekendClosed) return '$base (주말 휴무)$note';
  final each = days
      .map((d) => '${_kWeekdayNames[d - 1]} ${_rangesText(h.byWeekday[d]!)}')
      .join(', ');
  return '$base ($each)$note';
}
