// 지도 화면의 층 줄·층 카드 배치를 그려 본다. 테스트가 아니다.
//
//   flutter test test/floor_screen_preview.dart   # → build/floor_screen_*.png
//
// 실제 HousingScreen(캠퍼스 모드)에 강의실 요청을 보내 찍는다. 왼쪽 라이트, 오른쪽 다크(390×844).
// 지도 그림만 볼 땐 test/floor_focus_preview.dart가 빠르다.
// google_fonts 예외로 "실패"가 찍혀도 PNG는 나온다. 이름이 _test로 끝나지 않아 전체 실행에는 끼지 않는다.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/admin_auth_service.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/housing_screen.dart';
import 'package:knue_mate/ui_utils.dart' show KnueTokens;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('층 줄·층 카드 화면 PNG', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.runAsync(() async {
      // 한글 글꼴: 맥 또는 윈도우. 없으면 글씨가 네모로 나온다.
      final f = [
        '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
        'C:/Windows/Fonts/malgun.ttf',
      ].map(File.new).where((f) => f.existsSync()).firstOrNull;
      if (f != null) {
        final bytes = Uint8List.fromList(f.readAsBytesSync());
        for (final family in {'KR', 'Roboto', 'NotoSansKR', KnueTokens.fontFamily}) {
          if (family == null) continue;
          final loader = FontLoader(family)
            ..addFont(Future.value(ByteData.view(bytes.buffer)));
          await loader.load();
        }
      }
      // 아이콘 글꼴(구름다리 줄의 화살표 등).
      final icons = File(
        '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      );
      if (icons.existsSync()) {
        final loader = FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.view(Uint8List.fromList(icons.readAsBytesSync()).buffer)));
        await loader.load();
      }
    });
    SharedPreferences.setMockInitialValues({});
    AdminAuthService.isAdmin.value = false;
    tester.view.physicalSize = const Size(780, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final json = jsonDecode(
      File('assets/buildings/knue_buildings.json').readAsStringSync(),
    );
    final saved = kBuildings;
    addTearDown(() => kBuildings = saved);
    kBuildings = [
      for (final b in json['buildings'] as List)
        BuildingData(
          name: b['name'] as String,
          shortName: b['name'] as String,
          description: '',
          position: const LatLng(0, 0),
          color: Colors.blue,
          floors: [
            for (final f in b['floors'] as List)
              FloorData(
                floor: f['floor'],
                rooms: [
                  for (final fac in f['facilities'] as List)
                    '${fac['room'] ?? ''} ${fac['name'] ?? ''}'.trim(),
                ],
              ),
          ],
        ),
    ];

    final focus = ValueNotifier<HousingFocusRequest?>(null);
    final key = GlobalKey();
    // 화면은 MediaQuery의 크기로 폰인지 가리고 건물을 가운데에 놓는다 — 칸마다
    // 폰 크기(390×844)를 알려 준다.
    Widget pane(Brightness b) => SizedBox(
      width: 390,
      height: 844,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: b, fontFamily: 'KR'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(size: const Size(390, 844)),
          child: child!,
        ),
        home: HousingScreen(campusMode: true, focusRequests: focus),
      ),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Row(children: [pane(Brightness.light), pane(Brightness.dark)]),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    for (
      var i = 0;
      i < 40 && find.byType(InteractiveViewer).evaluate().length < 2;
      i++
    ) {
      await settle();
    }

    var seq = 0;
    Future<void> capture(String name) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = (await tester.runAsync(
        () => boundary.toImage(pixelRatio: 1),
      ))!;
      final bytes = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      Directory('build').createSync(recursive: true);
      File(
        'build/floor_screen_$name.png',
      ).writeAsBytesSync(bytes.buffer.asUint8List());
      stdout.writeln('build/floor_screen_$name.png');
    }

    Future<void> shoot(String name, HousingFocusRequest Function(int) r) async {
      focus.value = r(++seq);
      await settle();
      await capture(name);
    }

    String roomOf(String building, String floor, int index) => kBuildings
        .firstWhere((b) => b.name == building)
        .floors
        .firstWhere((f) => f.floor == floor)
        .rooms[index];

    await shoot('rail_only', (s) => HousingFocusRequest.building('인문과학관', s));
    await shoot(
      'inmun_3F',
      (s) => HousingFocusRequest.room(
        '인문과학관',
        '3F',
        roomOf('인문과학관', '3F', 30),
        s,
      ),
    );
    await shoot(
      'dajeong_B1',
      (s) => HousingFocusRequest.room('다정관', 'B1', null, s),
    );
    await shoot(
      'music_2F',
      (s) => HousingFocusRequest.room('음악관', '후관 2F', null, s),
    );
    await shoot(
      'jagwan_1F_empty',
      (s) => HousingFocusRequest.room('자연과학관', '1F', null, s),
    );
    // 구름다리: 층 줄의 점, 카드의 '구름다리 → 종합교육관 1층' 줄, 지도의 다리. 줄을 누르면 건너편 층으로 간다.
    await shoot(
      'bridge_inmun_2F',
      (s) => HousingFocusRequest.room('인문과학관', '2F', null, s),
    );
    await tester.tap(find.text('종합교육관 1층').first); // 라이트·다크 두 화면 중 하나
    await settle();
    await capture('bridge_after_tap');
    stdout.writeln('건너간 카드: ${find.text('종합교육관 1층').evaluate().length}개, 돌아갈 줄: ${find.text('인문과학관 2층').evaluate().length}개');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
