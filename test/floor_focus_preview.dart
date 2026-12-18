// 건물 층 보기(유리 건물 + 층 쟁반 + 지하 상자)를 그려 본다. 테스트가 아니다.
//
//   flutter test test/floor_focus_preview.dart   # → build/floor_focus_*.png
//
// 앱의 HousingMapPainter에 층 보기(floorFocus)를 넘겨 그대로 그린다. 왼쪽 라이트, 오른쪽 다크.
// 화면처럼 2.2배 확대한 상태다(선 굵기·이름표가 확대에도 같은 크기인지 본다).
// google_fonts 예외로 "실패"가 찍혀도 PNG는 나온다. 이름이 _test로 끝나지 않아 전체 실행에는 끼지 않는다.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/campus_building_info.dart';
import 'package:knue_mate/features/map/building_levels.dart';
import 'package:knue_mate/features/map/floor_focus.dart';
import 'package:knue_mate/features/map/sky_bridges.dart';
import 'package:knue_mate/housing_iso.dart';
import 'package:knue_mate/housing_service.dart';
import 'package:knue_mate/ui_utils.dart' show KnueTokens;
import 'package:latlong2/latlong.dart';

const _w = 560.0, _h = 560.0, _zoom = 2.2;

/// 앱(`loadBuildingData`)이 에셋에서 읽는 것과 같은 층 자료. 좌표는 건물 이름으로 잇는 데 안 쓰인다.
List<BuildingData> _infos() {
  final json = jsonDecode(
    File('assets/buildings/knue_buildings.json').readAsStringSync(),
  );
  return [
    for (final b in json['buildings'] as List)
      BuildingData(
        name: b['name'] as String,
        shortName: b['name'] as String,
        description: '',
        position: const LatLng(0, 0),
        color: Colors.grey,
        floors: [
          for (final f in b['floors'] as List)
            FloorData(floor: f['floor'], rooms: const []),
        ],
      ),
  ];
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('층 보기 미리보기 PNG', (tester) async {
    final loaded = await tester.runAsync(() async {
      // 지도 이름표의 글꼴 이름으로 맥의 한글 글꼴을 올려 글씨가 네모로 안 나오게 한다.
      final f = [
        '/System/Library/Fonts/Supplemental/AppleGothic.ttf',
        'C:/Windows/Fonts/malgun.ttf',
      ].map(File.new).where((f) => f.existsSync()).firstOrNull ?? File('');
      final family = KnueTokens.fontFamily;
      if (f.existsSync() && family != null) {
        final loader = FontLoader(family)
          ..addFont(
            Future.value(
              ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer),
            ),
          );
        await loader.load();
      }
      return (await CampusBase.load(), await CampusBase.loadOsmRoads());
    });
    final (base, osm) = loaded!;
    final style = housingMapStyle(base.buildings);
    final infos = _infos();
    final linked = matchCampusInfo(base.buildings, infos);

    Future<void> shoot(
      String out,
      String name,
      int level, {
      double rotation = 0,
      bool topDown = false,
    }) async {
      final levels = buildingLevels(infos.firstWhere((b) => b.name == name))!;
      final proj = IsoProjection(
        scale: 2.2,
        rotation: rotation,
        topDown: topDown,
      );
      final pieces = [
        for (final b in base.buildings)
          if (linked[b.id]?.name == name) b,
      ]..sort((a, b) => proj.depthKey(a).compareTo(proj.depthKey(b)));
      stdout.writeln(
        '$name: 조각 ${pieces.length}개, 지도 층수 ${[for (final b in pieces) b.floors]}, '
        '자료 지상 ${levels.above} 지하 ${levels.below}',
      );
      final focus = FloorFocusPaint(
        ids: {for (final b in pieces) b.id},
        shapes: [
          for (final b in pieces)
            buildFloorFocus(
              b,
              proj,
              level: level,
              above: levels.above,
              below: levels.below,
            ),
        ],
        label: '$name ${levels.byNumber(level)!.label}',
        bridges: buildSkyBridges(
          name,
          level,
          proj,
          endOf: (n) {
            final info = infos.where((b) => b.name == n).firstOrNull;
            final lv = info == null ? null : buildingLevels(info);
            if (lv == null) return null;
            return (pieces: [for (final b in base.buildings) if (linked[b.id]?.name == n) b], above: lv.above);
          },
        ),
      );
      for (final l in skyBridgeLinks(name, level)) {
        final info = infos.firstWhere((b) => b.name == l.building);
        final there = [for (final b in base.buildings) if (linked[b.id]?.name == l.building) b];
        final span = skyBridgeSpan(pieces, there);
        if (span == null) continue;
        final za = floorBottomZ(span.pieceA, proj, level: level, above: levels.above);
        final zb = floorBottomZ(span.pieceB, proj, level: l.level, above: buildingLevels(info)!.above);
        stdout.writeln(
          '  다리 → ${l.building} ${l.level}층: 틈 ${(span.a - span.b).distance.toStringAsFixed(1)}m, '
          '바닥 높이 ${za.toStringAsFixed(1)} → ${zb.toStringAsFixed(1)}',
        );
      }
      final blds = layoutBuildings(
        base.buildings,
        proj,
        oneRoomIds: style.oneRoomIds,
        zoneColors: style.zoneColors,
        displayNames: style.displayNames,
      );
      final c =
          pieces.map((b) => b.center).reduce((a, b) => a + b) /
          pieces.length.toDouble();
      final mid = proj.project(
        c.dx,
        c.dy,
        buildingBaseZ(pieces.first) + proj.heightOf(pieces.first) / 2,
      );
      // 화면의 InteractiveViewer처럼 캔버스를 통째로 확대한다.
      final view = TransformationController(
        Matrix4.diagonal3Values(_zoom, _zoom, 1),
      );
      final origin = const Offset(_w / 2 / _zoom, _h / 2 / _zoom) - mid;

      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      for (final (i, isDark) in [false, true].indexed) {
        canvas.save();
        canvas.translate(_w * i, 0);
        canvas.clipRect(Offset.zero & const Size(_w, _h));
        canvas.drawRect(
          Offset.zero & const Size(_w, _h),
          Paint()..color = mapBackgroundColor(isDark),
        );
        canvas.scale(_zoom);
        for (final layer in [HousingMapLayer.base, HousingMapLayer.overlay]) {
          HousingMapPainter(
            layer: layer,
            buildings: blds,
            roads: projectRoads(base.roads, proj),
            terrain: projectTerrain(base.terrain, proj),
            landuse: projectLandUse(base.landuse, proj),
            osmRoads: projectOsmRoads(osm, proj),
            isDark: isDark,
            origin: origin,
            projection: proj,
            view: view,
            floorFocus: focus,
          ).paint(canvas, const Size(_w, _h));
        }
        canvas.restore();
      }
      final pic = rec.endRecording();
      await tester.runAsync(() async {
        final img = await pic.toImage((_w * 2).round(), _h.round());
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      });
      stdout.writeln(out);
    }

    Directory('build').createSync(recursive: true);
    await shoot('build/floor_focus_bridge_inmun_2F.png', '인문과학관', 2);
    await shoot('build/floor_focus_bridge_jonggyo_1F.png', '종합교육관', 1);
    await shoot('build/floor_focus_bridge_yunghap_4F.png', '융합과학관', 4);
    await shoot('build/floor_focus_bridge_yunghap_4F_rot45.png', '융합과학관', 4, rotation: math.pi / 4);
    await shoot('build/floor_focus_bridge_yunghap_4F_flat.png', '융합과학관', 4, topDown: true);
    await shoot('build/floor_focus_inmun_3F.png', '인문과학관', 3);
    await shoot('build/floor_focus_inmun_4F.png', '인문과학관', 4);
    await shoot('build/floor_focus_dajeong_7F.png', '다정관', 7);
    await shoot('build/floor_focus_dajeong_B1.png', '다정관', -1);
    await shoot('build/floor_focus_music_2F.png', '음악관', 2);
    await shoot(
      'build/floor_focus_inmun_3F_rot45.png',
      '인문과학관',
      3,
      rotation: math.pi / 4,
    );
    await shoot(
      'build/floor_focus_inmun_3F_flat.png',
      '인문과학관',
      3,
      topDown: true,
    );
  }, timeout: const Timeout(Duration(minutes: 4)));
}
