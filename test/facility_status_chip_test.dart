import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/campus_map_screen.dart' show CampusMapScreen;
import 'package:knue_mate/day_watch.dart';
import 'package:knue_mate/features/map/campus_facilities_data.dart';
import 'package:knue_mate/features/map/facility_hours.dart';
import 'package:knue_mate/features/map/facility_status_chip.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

MapFacility _f(String name, {FacilityHours? hours, String? detail}) =>
    MapFacility(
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
    expect(
      openNowFacilities(
        items,
        DateTime(2026, 12, 14, 3, 0),
        vacation: false,
      ).map((e) => e.$1),
      [3],
    );
  });

  testWidgets('MinuteRebuilder는 30초마다 자기 밑만 다시 그리고, 내려가면 타이머를 끈다', (
    tester,
  ) async {
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MinuteRebuilder(
          builder: (_) {
            builds++;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(builds, 1);
    await tester.pump(const Duration(seconds: 29));
    expect(builds, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(builds, 2);
    // 가려진 화면(TickerMode 꺼짐)에서는 다시 그리지 않는다.
    await tester.pumpWidget(
      MaterialApp(
        home: TickerMode(
          enabled: false,
          child: MinuteRebuilder(
            builder: (_) {
              builds++;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final before = builds;
    await tester.pump(const Duration(seconds: 61));
    expect(builds, before);
    // 타이머가 남아 있으면 테스트가 "Timer is still pending"으로 실패한다.
    await tester.pumpWidget(const SizedBox());
  });

  // 앱을 켜 둔 채 개강하면 장소 탭이 계속 '방학이라 다를 수 있어요'라고 했다.
  testWidgets('켜 둔 채 방학이 끝나면 시설 목록도 바뀐다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final first = kFacilities.first, today = DayWatch.today.value;
    addTearDown(() {
      kFacilities.first = first;
      DayWatch.today.value = today;
    });
    // 언제 돌려도 열려 있게.
    const hours = FacilityHours([HourRange(0, 24 * 60)]);
    kFacilities.first = _f('늘 여는 곳', hours: hours);
    String label({required bool vacation}) {
      final now = DateTime.now();
      return facilityStatusLabel(
        facilityStatus(hours, now, vacation: vacation),
        now,
      );
    }

    DayWatch.today.value = DateTime(2027, 2, 28);
    await tester.pumpWidget(const MaterialApp(home: CampusMapScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('장소'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('부속시설'));
    await tester.pumpAndSettle();
    expect(find.text(label(vacation: true)), findsOneWidget);

    DayWatch.today.value = DateTime(2027, 3, 2);
    await tester.pumpAndSettle();
    expect(find.text(label(vacation: false)), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('칩은 좁은 폭에서도 넘치지 않고 글자를 보여 준다', (tester) async {
    const hours = FacilityHours([
      HourRange.hm(9, 0, 18, 0),
    ], byWeekday: kWeekendClosed);
    final now = DateTime(2026, 12, 18, 20, 0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 90,
              child: Row(
                children: [
                  Flexible(
                    child: FacilityStatusChip(
                      status: facilityStatus(hours, now, vacation: false),
                      now: now,
                      isDark: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('닫힘 · 월 09:00'), findsOneWidget);
  });
}
