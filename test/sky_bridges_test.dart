import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/features/map/building_levels.dart';
import 'package:knue_mate/features/map/floor_levels_ui.dart';
import 'package:knue_mate/features/map/sky_bridges.dart';
import 'package:knue_mate/housing_iso.dart';
import 'package:latlong2/latlong.dart' show LatLng;

BaseBuilding _box(String id, double x0, double y0, double x1, double y1, {int floors = 4}) => BaseBuilding(
  id: id,
  floors: floors,
  ring: [Offset(x0, y0), Offset(x1, y0), Offset(x1, y1), Offset(x0, y1)],
);

Rect _bounds(Path p) => p.getBounds();

void main() {
  group('구름다리 표', () {
    test('양쪽 건물·층이 건물 안내 자료에 있다', () {
      final json = jsonDecode(File('assets/buildings/knue_buildings.json').readAsStringSync());
      final infos = {
        for (final b in json['buildings'] as List)
          b['name'] as String: BuildingData(
            name: b['name'] as String,
            shortName: b['name'] as String,
            description: '',
            position: const LatLng(0, 0),
            color: Colors.grey,
            floors: [for (final f in b['floors'] as List) FloorData(floor: f['floor'], rooms: const [])],
          ),
      };
      for (final s in kSkyBridges) {
        for (final (name, level) in [(s.a, s.aLevel), (s.b, s.bLevel)]) {
          final info = infos[name];
          expect(info, isNotNull, reason: name);
          expect(buildingLevels(info!)!.byNumber(level), isNotNull, reason: '$name $level층');
        }
      }
    });

    test('어느 쪽에서 봐도 건너편이 나온다', () {
      expect(skyBridgeLinks('인문과학관', 2), [const SkyBridgeLink('종합교육관', 1)]);
      expect(skyBridgeLinks('종합교육관', 1), [const SkyBridgeLink('인문과학관', 2)]);
      expect(skyBridgeLinks('융합과학관', 4), [const SkyBridgeLink('자연과학관', 4)]);
      expect(skyBridgeLinks('자연과학관', 4), [const SkyBridgeLink('융합과학관', 4)]);
      expect(skyBridgeLinks('인문과학관', 1), isEmpty);
      expect(skyBridgeLinks('종합교육관', 2), isEmpty);
      expect(skyBridgeLevels('인문과학관'), {2});
      expect(skyBridgeLevels('음악관'), isEmpty);
    });
  });

  group('다리 자리·모양', () {
    final a = _box('a', 0, 0, 20, 10);
    final b = _box('b', 26, 2, 40, 12);

    test('두 윤곽에서 가장 가까운 두 점', () {
      final s = skyBridgeSpan([a], [b])!;
      expect((s.a - s.b).distance, closeTo(6, 1e-9));
      expect(s.a.dx, 20);
      expect(s.b.dx, 26);
      expect(identical(s.pieceA, a) && identical(s.pieceB, b), isTrue);
    });

    test('조각이 여럿이면 가장 가까운 조각에서', () {
      final far = _box('far', -50, 0, -40, 10);
      final s = skyBridgeSpan([far, a], [b])!;
      expect(identical(s.pieceA, a), isTrue);
    });

    test('틈이 짧으면 양쪽 벽 안으로 들여 최소 길이를 채운다', () {
      final p = IsoProjection(scale: 1, topDown: true);
      // 맞닿은 두 건물: 틈 0 → 방향은 중심 쪽, 길이 5m.
      final touching = buildSkyBridge(const Offset(20, 5), const Offset(20, 5), 0, 0, p, toward: const Offset(1, 0));
      final w = _bounds(touching.deck);
      final unit = (p.project(1, 0, 0) - p.project(0, 0, 0)).distance;
      expect(touching.flat, isTrue);
      expect(w.width / unit, closeTo(kSkyBridgeMinLength, 0.01));
      expect(w.height / unit, closeTo(kSkyBridgeWidth, 0.01));
      // 틈이 최소 길이보다 길면 벽에서 벽까지만.
      final long = buildSkyBridge(const Offset(20, 5), const Offset(28, 5), 0, 0, p, toward: const Offset(1, 0));
      expect(_bounds(long.deck).width / unit, closeTo(8, 0.01));
    });

    test('입체 시점에선 바닥·지붕·옆벽·테두리가 다 있고, 이름표는 지붕 위', () {
      final p = IsoProjection(scale: 2);
      final s = buildSkyBridge(const Offset(20, 5), const Offset(26, 5), 6, 6, p, toward: const Offset(1, 0));
      expect(s.flat, isFalse);
      for (final path in [s.deck, s.roof, s.sides, s.edges]) {
        expect(_bounds(path).isEmpty, isFalse);
      }
      // 화면 위쪽이 높은 곳이다.
      expect(s.labelAt.dy, lessThan(_bounds(s.deck).center.dy));
    });

    test('보고 있는 층 높이로 수평하게 놓는다', () {
      final p = IsoProjection(scale: 1);
      final ends = {'인문과학관': (pieces: [a], above: 4), '종합교육관': (pieces: [b], above: 7)};
      final shapes = buildSkyBridges('인문과학관', 2, p, endOf: (n) => ends[n]);
      expect(shapes, hasLength(1));
      final z = floorBottomZ(a, p, level: 2, above: 4);
      final span = skyBridgeSpan([a], [b])!;
      final level = buildSkyBridge(span.a, span.b, z, z, p, toward: b.center - a.center);
      expect(_bounds(shapes.single.deck), _bounds(level.deck));
      // 다리 없는 층·지도에 없는 건너편 건물은 빈 목록.
      expect(buildSkyBridges('인문과학관', 3, p, endOf: (n) => ends[n]), isEmpty);
      expect(buildSkyBridges('인문과학관', 2, p, endOf: (n) => n == '인문과학관' ? ends[n] : null), isEmpty);
    });

    test('층 바닥 높이는 층 보기와 같은 규칙(지도 높이 ÷ 자료 지상 층수)', () {
      final p = IsoProjection(scale: 1);
      final tall = _box('t', 0, 0, 10, 10, floors: 8);
      final base = buildingBaseZ(tall), fh = p.heightOf(tall) / 4;
      expect(floorBottomZ(tall, p, level: 1, above: 4), closeTo(base, 1e-9));
      expect(floorBottomZ(tall, p, level: 3, above: 4), closeTo(base + fh * 2, 1e-9));
      expect(floorBottomZ(tall, p, level: -1, above: 4), closeTo(base - fh, 1e-9));
    });
  });

  group('화면', () {
    Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
    );

    testWidgets('층 카드에 구름다리 줄이 뜨고, 누르면 건너편을 알린다', (tester) async {
      final taps = <SkyBridgeLink>[];
      await tester.pumpWidget(
        host(
          FloorLevelCard(
            buildingName: '인문과학관',
            level: const Level(2, [LevelSection(null, ['201 강의실'])]),
            onClose: () {},
            onOpenBuilding: () {},
            isDark: false,
            maxHeight: 300,
            links: const [SkyBridgeLink('종합교육관', 1)],
            onTapLink: taps.add,
          ),
        ),
      );
      expect(find.text('구름다리'), findsOneWidget);
      expect(find.text('종합교육관 1층'), findsOneWidget);
      expect(tester.getSize(find.ancestor(of: find.text('종합교육관 1층'), matching: find.byType(InkWell)).first).height,
          greaterThanOrEqualTo(44));
      await tester.tap(find.text('종합교육관 1층'));
      expect(taps, [const SkyBridgeLink('종합교육관', 1)]);
    });

    testWidgets('다리 없는 층 카드엔 구름다리 줄이 없다', (tester) async {
      await tester.pumpWidget(
        host(
          FloorLevelCard(
            buildingName: '인문과학관',
            level: const Level(3, []),
            onClose: () {},
            onOpenBuilding: () {},
            isDark: true,
            maxHeight: 300,
          ),
        ),
      );
      expect(find.text('구름다리'), findsNothing);
    });

    testWidgets('층 줄은 다리가 나가는 층을 낭독에 알린다', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          SizedBox(
            height: 300,
            child: FloorRail(
              levels: BuildingLevels(3, 0, [for (var n = 3; n >= 1; n--) Level(n, const [])]),
              selected: 2,
              onTap: (_) {},
              isDark: false,
              bridged: const {2},
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('2층, 구름다리'), findsOneWidget);
      expect(find.bySemanticsLabel('3층'), findsOneWidget);
      handle.dispose();
    });
  });
}
