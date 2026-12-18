# 교내 시설 "지금 열렸나" Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 캠퍼스맵 장소 탭의 시설 목록과 시설 상세에 "영업 중·곧 닫음·닫힘·24시간" 상태와 "지금 연 곳만" 필터를 넣는다.

**Architecture:** 운영 시간을 글자 대신 구조(`FacilityHours`)로 적고, 순수 함수 `facilityStatus`가 지금 시각으로 상태를 낸다. 기존 `MapFacility.detail` 글자는 그 구조에서 만들어 낸다. 화면은 계산 결과를 칩으로 그리기만 한다.

**Tech Stack:** Flutter/Dart, 새 의존성 없음.

**Spec:** `docs/superpowers/specs/2026-12-18-facility-open-now-design.md`

## Global Constraints

- 네트워크·Firestore·학교 서버 요청을 하나도 늘리지 않는다. 방학 여부는 기기에 저장된 학사일정(`CalendarCache.load`)만 읽는다.
- 운영 시간이 없는 시설(`hours == null`)에는 칩을 붙이지 않는다. 필터를 켜면 그 시설은 빠진다.
- 로직은 화면 밖 순수 함수 + 테스트(이 저장소 관행).
- 13곳의 값은 지금 적힌 것을 그대로 옮긴다(값을 바꾸지 않는다).
- 색 칠한 상자 바로 안에 `ListTile`을 두지 않는다(CLAUDE.md).
- 끝낼 때 확인 절차 셋을 전부 돌린다: `flutter analyze lib test` → `flutter test` → `flutter build apk --debug`.
- 홈 카드, 원격 덮어쓰기, 공휴일 판정은 만들지 않는다.

## Review Focus

1. **닫는 시각 정각** — 18:00에 닫는 곳을 18:00에 보면 "닫힘"이어야 한다(구간은 `[여는 시각, 닫는 시각)`). → Task 1 테스트.
2. **주말을 건너는 다음 여는 시각** — 주말 휴무 시설을 금요일 저녁에 보면 "닫힘 · 월 09:00". → Task 1 테스트.
3. **자정 넘김** — 월요일 18:00~02:00인 곳을 화요일 01:00에 보면 아직 영업 중이고 02:00에 닫는다. → Task 1 테스트.
4. **앞으로 7일 동안 한 번도 안 여는 시설**(방학 내내 휴무) — 멈추거나 죽지 않고 "닫힘"만. → Task 1 테스트.
5. **필터를 켰는데 연 곳이 없음 / 관리자가 추가한 시설(`hours` 없음)** — 빈 목록 대신 안내 글, 관리자 시설의 `detail` 글자는 예전 그대로. → Task 2·3 테스트.

---

### Task 1: 운영 시간 구조와 상태 계산 (순수 함수)

**Files:**
- Create: `lib/features/map/facility_hours.dart`
- Modify: `lib/academic_calendar.dart` (`academicPhaseOf` 아래에 `isVacationOn` 추가)
- Test: `test/facility_hours_test.dart`

**Interfaces:**
- Consumes: `isWinterVacation(DateTime)`·`AcademicPhase`(`lib/constants.dart`), `academicPhaseOf(List<CalendarEvent>, DateTime)`(`lib/academic_calendar.dart`).
- Produces (`facility_hours.dart`, Flutter import 없이 순수 Dart):

```dart
/// 하루 안의 한 구간. 분 단위(자정부터). closeMin <= openMin이면 자정을 넘긴다.
class HourRange {
  final int openMin, closeMin;
  const HourRange(this.openMin, this.closeMin);
  const HourRange.hm(int oh, int om, int ch, int cm);
}

class FacilityHours {
  final List<HourRange> base;                 // 평소 모든 요일
  final Map<int, List<HourRange>> byWeekday;  // DateTime.weekday → 그 요일만 다른 값. [] = 휴무
  final FacilityHours? vacation;              // 방학 값. null이면 학기 값을 쓴다
  final bool allDay;                          // 24시간
  final String? note;                         // '무인' 같은 붙임말
  const FacilityHours(this.base, {this.byWeekday = const {}, this.vacation, this.note});
  const FacilityHours.allDay({this.note});
  List<HourRange> rangesOn(int weekday);      // byWeekday[weekday] ?? base
}

const Map<int, List<HourRange>> kWeekendClosed = {DateTime.saturday: [], DateTime.sunday: []};
const Duration kFacilityClosingSoon = Duration(minutes: 30);

enum FacilityOpenState { open, closingSoon, closed, allDay }

class FacilityStatus {
  final FacilityOpenState state;
  final DateTime? changesAt;  // 열려 있으면 닫는 시각, 닫혀 있으면 다음 여는 시각(7일 안에 없으면 null)
  bool get isOpen;            // closed가 아니면 true
}

FacilityStatus facilityStatus(FacilityHours hours, DateTime now, {required bool vacation});
String facilityStatusLabel(FacilityStatus status, DateTime now);
String facilityHoursText(FacilityHours hours, {bool vacation = false});
```

- Produces (`academic_calendar.dart`): `bool isVacationOn(List<CalendarEvent> events, DateTime now)` — `isWinterVacation(now) || academicPhaseOf(events, now) == AcademicPhase.summerVacation`.

- [ ] **Step 1: 실패하는 테스트를 쓴다** — `test/facility_hours_test.dart`

날짜 기준: 2026-12-14 = 월, 12-18 = 금, 12-19 = 토, 12-20 = 일, 12-21 = 월.

```dart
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
```

- [ ] **Step 2: 돌려서 실패를 확인한다**

Run: `flutter test test/facility_hours_test.dart`
Expected: 컴파일 실패(`facility_hours.dart` 없음).

- [ ] **Step 3: `lib/features/map/facility_hours.dart`를 위 Interfaces대로 구현한다**

`facilityStatus`: 방학이고 `vacation != null`이면 그 값으로 바꿔 계산한다. 어제 요일의 자정 넘김 구간을 먼저 보고, 그다음 오늘 구간, 없으면 오늘 남은 구간부터 7일 뒤까지 가장 이른 여는 시각을 찾는다. 요일 한 글자는 `'월화수목금토일'[weekday - 1]`.

- [ ] **Step 4: `isVacationOn`을 `lib/academic_calendar.dart`의 `academicPhaseOf` 아래에 더한다**

- [ ] **Step 5: 테스트가 통과하는지 확인한다**

Run: `flutter test test/facility_hours_test.dart`
Expected: All tests passed.

- [ ] **Step 6: 커밋**

```bash
git add lib/features/map/facility_hours.dart lib/academic_calendar.dart test/facility_hours_test.dart
git commit -m "feat(map): 시설 운영 시간 구조와 지금 상태 계산"
```

---

### Task 2: 13곳의 시간을 구조로 옮긴다

**Files:**
- Modify: `lib/features/map/campus_facilities_data.dart` (`MapFacility` 클래스, `kFacilities` 앞 13개 항목 — 지금 155~232줄)
- Test: `test/facility_data_test.dart`

**Interfaces:**
- Consumes: Task 1의 `FacilityHours`·`HourRange`·`kWeekendClosed`·`facilityHoursText`.
- Produces: `MapFacility.hours`(`FacilityHours?`), `MapFacility.detail`(getter — `hours`가 있으면 `facilityHoursText(hours!)`, 없으면 생성자에 넘긴 글자), `MapFacility.detailFor({required bool vacation})`(방학 값까지 반영한 글자, `hours`가 없으면 `detail`).

- [ ] **Step 1: 실패하는 테스트를 쓴다** — `test/facility_data_test.dart`

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/campus_facilities_data.dart';
import 'package:latlong2/latlong.dart';

void main() {
  // 구조로 옮기기 전 글자. 값이 바뀌면 여기서 걸린다.
  const before = {
    '연수원 공감 ': '09:00~18:00',
    '도서관 공감': '08:00~20:00',
    '브리드 커피': '09:00~18:00',
    'CU 학생회관': '24시간 무인',
    'CU 다정관': '24시간 무인',
    '교원대 우체국': '09:00~18:00 (주말 휴무)',
    '학생회관 식당': '11:00~14:00 / 17:00~19:00',
    '교내 서점': '09:00~18:00 (주말 휴무)',
    '기숙사 식당': '07:00~19:00',
    '농협은행 교원대출장소': '09:00~16:00 (주말 휴무)',
    'CU 뉴교원대원룸점': '24시간',
    'CU 한국교원대점': '24시간',
    '셀프빨래방': '24시간 무인',
  };

  test('13곳은 구조를 갖고, detail 글자는 옮기기 전과 같다', () {
    for (final e in before.entries) {
      final f = kFacilities.firstWhere((f) => f.name == e.key);
      expect(f.hours, isNotNull, reason: e.key);
      expect(f.detail, e.value, reason: e.key);
    }
  });

  test('구조가 있는 시설은 정확히 13곳이다', () {
    expect(kFacilities.where((f) => f.hours != null).length, 13);
  });

  test('시간 구조가 없는 시설(관리자 추가 등)은 넘긴 글자를 그대로 보인다', () {
    const f = MapFacility(
      name: '임시',
      type: FacilityType.cafe,
      position: LatLng(0, 0),
      detail: '점심에만',
    );
    expect(f.hours, isNull);
    expect(f.detail, '점심에만');
    expect(f.detailFor(vacation: true), '점심에만');
  });
}
```

- [ ] **Step 2: 돌려서 실패를 확인한다**

Run: `flutter test test/facility_data_test.dart`
Expected: 컴파일 실패(`hours`·`detailFor` 없음).

- [ ] **Step 3: `MapFacility`를 고친다**

`const MapFacility({required this.name, required this.type, required this.position, String? detail, this.hours, this.adminId}) : _detail = detail;` — `detail`은 getter가 된다. `MapFacility(` 생성자를 부르는 다른 곳(`grep -rn "MapFacility(" lib`)이 그대로 컴파일되는지 본다.

- [ ] **Step 4: 13개 항목의 `detail:`을 `hours:`로 바꾼다**

| 시설 | hours |
| --- | --- |
| 연수원 공감, 브리드 커피 | `FacilityHours([HourRange.hm(9, 0, 18, 0)])` |
| 도서관 공감 | `FacilityHours([HourRange.hm(8, 0, 20, 0)])` |
| CU 학생회관, CU 다정관, 셀프빨래방 | `FacilityHours.allDay(note: '무인')` |
| 교원대 우체국, 교내 서점 | `FacilityHours([HourRange.hm(9, 0, 18, 0)], byWeekday: kWeekendClosed)` |
| 학생회관 식당 | `FacilityHours([HourRange.hm(11, 0, 14, 0), HourRange.hm(17, 0, 19, 0)])` |
| 기숙사 식당 | `FacilityHours([HourRange.hm(7, 0, 19, 0)])` |
| 농협은행 교원대출장소 | `FacilityHours([HourRange.hm(9, 0, 16, 0)], byWeekday: kWeekendClosed)` |
| CU 뉴교원대원룸점, CU 한국교원대점 | `FacilityHours.allDay()` |

- [ ] **Step 5: 테스트가 통과하는지 확인한다**

Run: `flutter test test/facility_data_test.dart test/facility_hours_test.dart && flutter analyze lib test`
Expected: All tests passed. No issues found(기존 info는 그대로).

- [ ] **Step 6: 커밋**

```bash
git add lib/features/map/campus_facilities_data.dart test/facility_data_test.dart
git commit -m "feat(map): 시설 13곳의 운영 시간을 구조로 옮김"
```

---

### Task 3: 장소 탭 칩·필터·상세 카드

**Files:**
- Create: `lib/features/map/facility_status_chip.dart`
- Modify: `lib/campus_map_screen.dart` — `_buildFacilityTab`(660줄~), `_showFacilityDetail`의 운영 시간 카드(2217줄~), `initState`/`dispose`(204줄~)
- Modify: `CLAUDE.md` — "## 탭 수명" 절 앞에 짧은 절 하나
- Test: `test/facility_status_chip_test.dart`

**Interfaces:**
- Consumes: Task 1의 `facilityStatus`·`facilityStatusLabel`·`FacilityStatus`·`FacilityOpenState`·`isVacationOn`, Task 2의 `MapFacility.hours`·`detailFor`, 기존 `CalendarCache.load(int academicYear)`·`academicYearOf(int year, int month)`, `KnueTokens.warm(isDark)`·`KnueTokens.caption(isDark)`(`lib/ui_utils.dart`).
- Produces:
  - `class FacilityStatusChip extends StatelessWidget` — `const FacilityStatusChip({super.key, required FacilityStatus status, required DateTime now, required bool isDark})`. 동그란 점 + `facilityStatusLabel` 글자 한 줄(넘치면 말줄임). 점 색: 영업 중·24시간 = 초록(`0xFF2E7D32`, 어두운 모드 `0xFF81C784`), 곧 닫음 = `KnueTokens.warm`, 닫힘 = `KnueTokens.caption`. 글자 크기 12.
  - `List<(int, MapFacility)> openNowFacilities(List<(int, MapFacility)> items, DateTime now, {required bool vacation})` — 같은 파일의 순수 함수. `hours`가 있고 지금 `isOpen`인 것만, 순서는 그대로.

- [ ] **Step 1: 실패하는 테스트를 쓴다** — `test/facility_status_chip_test.dart`

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/campus_facilities_data.dart';
import 'package:knue_mate/features/map/facility_hours.dart';
import 'package:knue_mate/features/map/facility_status_chip.dart';
import 'package:latlong2/latlong.dart';

MapFacility _f(String name, {FacilityHours? hours, String? detail}) => MapFacility(
      name: name,
      type: FacilityType.cafe,
      position: const LatLng(0, 0),
      hours: hours,
      detail: detail,
    );

void main() {
  final monday10 = DateTime(2026, 12, 14, 10, 0);

  test('openNowFacilities: 지금 연 곳만, 시간 모르는 곳은 뺀다', () {
    final items = [
      (0, _f('연 곳', hours: const FacilityHours([HourRange.hm(9, 0, 18, 0)]))),
      (1, _f('닫은 곳', hours: const FacilityHours([HourRange.hm(12, 0, 18, 0)]))),
      (2, _f('모르는 곳', detail: '점심에만')),
      (3, _f('24시간', hours: const FacilityHours.allDay())),
    ];
    final out = openNowFacilities(items, monday10, vacation: false);
    expect(out.map((e) => e.$1), [0, 3]);
    expect(openNowFacilities(items, DateTime(2026, 12, 14, 3, 0), vacation: false).map((e) => e.$1), [3]);
  });

  testWidgets('칩은 좁은 폭에서도 넘치지 않고 글자를 보여 준다', (tester) async {
    const hours = FacilityHours([HourRange.hm(9, 0, 18, 0)], byWeekday: kWeekendClosed);
    final now = DateTime(2026, 12, 18, 20, 0);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 90,
            child: Row(children: [
              Flexible(
                child: FacilityStatusChip(
                  status: facilityStatus(hours, now, vacation: false),
                  now: now,
                  isDark: false,
                ),
              ),
            ]),
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('닫힘 · 월 09:00'), findsOneWidget);
  });
}
```

- [ ] **Step 2: 돌려서 실패를 확인한다**

Run: `flutter test test/facility_status_chip_test.dart`
Expected: 컴파일 실패(`facility_status_chip.dart` 없음).

- [ ] **Step 3: `lib/features/map/facility_status_chip.dart`를 Interfaces대로 구현한다**

- [ ] **Step 4: 테스트가 통과하는지 확인한다**

Run: `flutter test test/facility_status_chip_test.dart`
Expected: All tests passed.

- [ ] **Step 5: `lib/campus_map_screen.dart`에 붙인다**

- 상태 변수: `bool _openNowOnly = false;`(저장하지 않는다), `bool _vacation = false;`, `Timer? _minuteTick;`.
- `initState`: `CalendarCache.load(academicYearOf(now.year, now.month))`를 읽어 `mounted`면 `_vacation = isVacationOn(events, now)`로 둔다(캐시가 없으면 `isVacationOn(const [], now)`). `_minuteTick = Timer.periodic(const Duration(seconds: 30), …)` — 콜백은 `mounted && TickerMode.of(context)`일 때만 `setState(() {})`. `dispose`에서 `cancel`.
- `_buildFacilityTab`:
  - `visibleFacilities`를 만든 뒤 `_openNowOnly`면 `openNowFacilities(visibleFacilities, DateTime.now(), vacation: _vacation)`로 바꾼다.
  - 머리 줄의 `Spacer()`와 '편집' 사이에 '지금 연 곳' 토글을 넣는다. '편집'과 같은 알약 모양(가로 10·세로 4, 반지름 20, 글자 11·w600), 꺼짐 = `primary` 10% 바탕에 `primary` 글자, 켜짐 = `primary` 바탕에 흰 글자. 토글과 '편집' 사이 8. 머리 줄이 좁아 넘치지 않게 '부속시설 목록' 글자를 `Flexible`(말줄임)로 감싼다.
  - 필터가 켜졌고 결과가 비면 목록 자리에 가운데 정렬 글 `지금 연 곳이 없어요`(글자 13, 흐린 색).
  - 목록 줄의 둘째 줄(`f.type.label`)을 `Row`로 바꾼다: 종류 글자, 그리고 `f.hours != null`이면 8 띄우고 `Flexible(child: FacilityStatusChip(…))`.
- `_showFacilityDetail`의 운영 시간 카드: `f.detail!` 자리에 `f.detailFor(vacation: _vacation)`. `f.hours != null`이면 카드 안 시간 글자 위에 `FacilityStatusChip`을, 카드 아래에 흐린 글자(11) `운영 시간은 바뀔 수 있어요`를 둔다. 카드 `Row`의 시간 글자는 `Expanded`로 감싸 긴 글자가 넘치지 않게 한다.

- [ ] **Step 6: CLAUDE.md에 적는다** — "## 탭 수명" 절 바로 앞에:

```markdown
## 시설 "지금 열렸나" (2026-12-18)

캠퍼스맵 장소 탭의 시설 13곳은 운영 시간을 구조(`FacilityHours`, `lib/features/map/facility_hours.dart`)로 적고,
`facilityStatus`가 지금 시각으로 영업 중·곧 닫음(30분 안)·닫힘·24시간을 낸다. 목록 칩·"지금 연 곳" 필터·시설 상세가 쓴다.
`MapFacility.detail` 글자는 그 구조에서 만들어진다 — 시간을 고칠 땐 `hours`만 고친다(`test/facility_data_test.dart`의 글자도).
방학 값(`vacation`)이 있으면 방학에 그 값을 쓴다: 겨울은 날짜 규칙(`isWinterVacation`), 여름은 기기에 저장된 학사일정
(`isVacationOn`). 새 요청은 없다. **공휴일은 모른다** — 주말 휴무 시설이 공휴일에 "영업 중"으로 뜬다.
⚠️ 13곳의 값은 예전 글자를 그대로 옮긴 것이고 출처를 모른다(기숙사 식당 07:00~19:00 등). 사용자가 실제 시간(학기/방학)을 확인해 주기로 했다.
시간을 모르는 시설에는 칩을 붙이지 않는다.
```

- [ ] **Step 7: 확인 절차를 전부 돌린다**

Run: `flutter analyze lib test && flutter test && flutter build apk --debug`
Expected: error·warning 0, 테스트 전부 통과(map_preview·bus_preview의 google_fonts "실패"는 CLAUDE.md에 적힌 대로 무시), APK 빌드 성공.

- [ ] **Step 8: 커밋**

```bash
git add lib/features/map/facility_status_chip.dart lib/campus_map_screen.dart test/facility_status_chip_test.dart CLAUDE.md
git commit -m "feat(map): 장소 탭에 지금 영업 상태 칩과 '지금 연 곳' 필터"
```
