import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/admin_auth_service.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/campus_building_info.dart';
import 'package:knue_mate/features/map/floor_levels_ui.dart';
import 'package:knue_mate/housing_iso.dart';
import 'package:knue_mate/housing_model.dart' show housingWorldToLonLat;
import 'package:knue_mate/housing_screen.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

BuildingData _info(String name, List<(dynamic, List<String>)> floors) =>
    BuildingData(
      name: name,
      shortName: name,
      description: '',
      // 좌표는 일부러 엉뚱한 곳 — 이름으로 이어져야 한다.
      position: const LatLng(0, 0),
      color: Colors.blue,
      floors: [for (final f in floors) FloorData(floor: f.$1, rooms: f.$2)],
    );

void main() {
  late List<BuildingData> saved;
  setUp(() => saved = kBuildings);
  tearDown(() => kBuildings = saved);

  // 위젯 테스트보다 **먼저** 둔다. 위젯 테스트가 가짜 시간 안에서 읽다 만 에셋이
  // rootBundle 캐시에 남아, 그 뒤에 읽으면 끝나지 않는다.
  test('실제 에셋: 층 자료가 있는 16동이 모두 지도 건물에 이어진다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final base = await CampusBase.load();
    final json = jsonDecode(
      File('assets/buildings/knue_buildings.json').readAsStringSync(),
    );
    final infos = [
      for (final b in json['buildings'] as List)
        _info(b['name'] as String, const []),
    ];
    expect(infos.length, 16);
    final linked = {
      for (final v in matchCampusInfo(base.buildings, infos).values) v.name,
    };
    expect(
      [
        for (final i in infos)
          if (!linked.contains(i.name)) i.name,
      ],
      isEmpty,
      reason: '지도 건물에 안 이어진 건물',
    );
  });

  testWidgets('건물을 고르면 층 줄, 층을 고르면 층 보기와 카드', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    AdminAuthService.isAdmin.value = false;
    tester.view.physicalSize = const Size(420, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    kBuildings = [
      _info('인문과학관', [
        ('4F', ['401 강의실']),
        ('3F', ['301 강의실', '305 세미나실']),
        ('2F', ['201 강의실']),
        ('1F', ['101 행정실']),
      ]),
      _info('교양학관', [
        ('2F', ['201 강의실']),
        ('1F', ['101 강의실']),
      ]),
    ];

    final focus = ValueNotifier<HousingFocusRequest?>(null);
    await tester.pumpWidget(
      MaterialApp(
        home: HousingScreen(campusMode: true, focusRequests: focus),
      ),
    );
    for (
      var i = 0;
      i < 40 && find.byType(InteractiveViewer).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 500));

    HousingMapPainter painter(HousingMapLayer layer) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<HousingMapPainter>()
        .firstWhere((p) => p.layer == layer);
    FloorRail rail() => tester.widget<FloorRail>(find.byType(FloorRail));

    // 아무것도 안 골랐을 땐 층 줄도 층 보기도 없다.
    expect(find.byType(FloorRail), findsNothing);
    expect(painter(HousingMapLayer.overlay).floorFocus, isNull);

    // 강의실 검색이 보낸 요청: 건물·층이 골라진 채로 열린다.
    focus.value = const HousingFocusRequest.room('인문과학관', '3F', '305 세미나실', 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(FloorRail), findsOneWidget);
    expect(rail().selected, 3);
    expect(rail().levels.above, 4);
    expect(find.text('인문과학관 3층'), findsOneWidget);
    expect(find.text('305 세미나실'), findsOneWidget);
    final over = painter(HousingMapLayer.overlay).floorFocus;
    expect(over, isNotNull);
    expect(over!.label, '인문과학관 3층');
    expect(over.ids, isNotEmpty);
    expect(over.shapes.length, over.ids.length);
    // 바닥 층과 이름표 층이 같은 객체를 받는다(한 번만 만든다).
    expect(
      identical(painter(HousingMapLayer.base).floorFocus, over),
      isTrue,
    );
    // 다시 그려도 새로 만들지 않는다 — 바닥 층이 매번 다시 그려지지 않게.
    await tester.pump();
    expect(identical(painter(HousingMapLayer.overlay).floorFocus, over), isTrue);

    // 다른 층 칸 → 그 층, 찾던 호실 강조는 풀린다.
    await tester.tap(find.widgetWithText(InkWell, '2'));
    await tester.pump();
    expect(rail().selected, 2);
    expect(find.text('인문과학관 2층'), findsOneWidget);
    expect(painter(HousingMapLayer.overlay).floorFocus!.label, '인문과학관 2층');
    expect(painter(HousingMapLayer.overlay).floorFocus!.ids, over.ids);

    // 같은 칸을 다시 누르면 풀린다. 층 줄은 남는다.
    await tester.tap(find.widgetWithText(InkWell, '2'));
    await tester.pump();
    expect(rail().selected, isNull);
    expect(find.text('인문과학관 2층'), findsNothing);
    expect(painter(HousingMapLayer.overlay).floorFocus, isNull);
    expect(painter(HousingMapLayer.base).floorFocus, isNull);

    // 카드의 X도 층만 푼다.
    await tester.tap(find.widgetWithText(InkWell, '4'));
    await tester.pump();
    expect(find.text('인문과학관 4층'), findsOneWidget);
    await tester.tap(find.byTooltip('층 보기 닫기'));
    await tester.pump();
    expect(find.text('인문과학관 4층'), findsNothing);
    expect(find.byType(FloorRail), findsOneWidget);
    expect(painter(HousingMapLayer.overlay).floorFocus, isNull);

    // 층을 고른 채 다른 건물로 가면 층이 풀리고 층 줄이 그 건물 것으로 바뀐다.
    await tester.tap(find.widgetWithText(InkWell, '4'));
    await tester.pump();
    focus.value = const HousingFocusRequest.building('교양학관', 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(painter(HousingMapLayer.overlay).floorFocus, isNull);
    expect(rail().levels.above, 2);
    expect(rail().selected, isNull);
    // 돌아와도 예전 층이 되살아나지 않는다.
    focus.value = const HousingFocusRequest.building('인문과학관', 3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(rail().levels.above, 4);
    expect(rail().selected, isNull);
    expect(painter(HousingMapLayer.overlay).floorFocus, isNull);

    // 자료에 없는 층으로 온 요청: 건물만 고르고 층은 고르지 않는다.
    focus.value = const HousingFocusRequest.room('교양학관', '옥상', null, 4);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(rail().levels.above, 2);
    expect(rail().selected, isNull);

    // 지도에 없는 건물: 좌표로 옮기고 알린다. 좌표는 일부러 화면에서 인문과학관
    // 몸통 한가운데에 떨어지는 자리 — 그 자리의 다른 건물이 대신 골라지면 안 된다.
    final base = painter(HousingMapLayer.base);
    final inmun = base.buildings
        .firstWhere((b) => b.building.officialName == '인문과학관')
        .building;
    final proj = base.projection!;
    final mid = proj.project(
      inmun.center.dx,
      inmun.center.dy,
      buildingBaseZ(inmun) + proj.heightOf(inmun) / 2,
    );
    final (lon, lat) = housingWorldToLonLat(proj.unproject(mid.dx, mid.dy));
    focus.value = HousingFocusRequest.room(
      '없는 건물',
      '2F',
      null,
      5,
      lat: lat,
      lon: lon,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('지도에서 건물을 찾지 못했어요'), findsOneWidget);
    expect(painter(HousingMapLayer.overlay).floorFocus, isNull);
    // 못 찾았다고 해 놓고 그 자리의 다른 건물을 고르지 않는다.
    expect(find.byType(FloorRail), findsNothing);

    expect(tester.takeException(), isNull);
  });
}
