import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/floor_focus.dart';
import 'package:knue_mate/housing_iso.dart';

const _a = BaseBuilding(
  id: 'a',
  floors: 4,
  isCampus: true,
  ring: [Offset(0, 0), Offset(20, 0), Offset(20, 20), Offset(0, 20)],
);
const _c = BaseBuilding(
  id: 'c',
  floors: 2,
  ring: [Offset(40, 0), Offset(60, 0), Offset(60, 20), Offset(40, 20)],
);
const _proj = IsoProjection(scale: 3);
const _size = Size(300, 300);

FloorFocusPaint _focus(Set<String> ids, {int level = 3, bool topDown = false}) {
  final p = topDown ? const IsoProjection(scale: 3, topDown: true) : _proj;
  return FloorFocusPaint(
    ids: ids,
    shapes: [buildFloorFocus(_a, p, level: level, above: 4, below: 1)],
    // 이름표 글씨는 테스트에 없는 글꼴(google_fonts)을 불러서 뺀다 — 그림 확인은
    // test/floor_focus_preview.dart로 한다.
    label: '',
  );
}

HousingMapPainter _painter(
  HousingMapLayer layer,
  FloorFocusPaint? focus, {
  bool isDark = false,
}) => HousingMapPainter(
  layer: layer,
  buildings: layoutBuildings([_a, _c], _proj, showLabels: false),
  roads: CombinedRoads.empty,
  terrain: IsoTerrain.empty,
  isDark: isDark,
  origin: const Offset(150, 150),
  floorFocus: focus,
);

void main() {
  test('층 보기가 그대로면 다시 그리지 않는다', () {
    final f = _focus({'a'});
    for (final layer in HousingMapLayer.values) {
      final old = _painter(layer, f);
      // buildings는 매번 새 목록이라 같은 것을 넘겨 층 보기만 비교한다.
      final next = HousingMapPainter(
        layer: layer,
        buildings: old.buildings,
        roads: old.roads,
        terrain: old.terrain,
        isDark: false,
        origin: old.origin,
        floorFocus: f,
      );
      expect(next.shouldRepaint(old), isFalse, reason: '$layer');
    }
  });

  HousingMapPainter same(HousingMapPainter old, FloorFocusPaint? f) =>
      HousingMapPainter(
        layer: old.layer,
        buildings: old.buildings,
        roads: old.roads,
        terrain: old.terrain,
        isDark: false,
        origin: old.origin,
        floorFocus: f,
      );

  test('이름표 층은 층이 바뀌면 다시 그린다', () {
    final old = _painter(HousingMapLayer.overlay, _focus({'a'}, level: 3));
    expect(same(old, _focus({'a'}, level: 2)).shouldRepaint(old), isTrue);
    expect(same(old, null).shouldRepaint(old), isTrue);
  });

  test('바닥 층은 건너뛸 건물이 같으면 층이 바뀌어도 다시 그리지 않는다', () {
    final old = _painter(HousingMapLayer.base, _focus({'a'}, level: 3));
    expect(same(old, _focus({'a'}, level: 2)).shouldRepaint(old), isFalse);
    expect(same(old, _focus({'c'})).shouldRepaint(old), isTrue);
    expect(same(old, null).shouldRepaint(old), isTrue);
  });

  testWidgets('바닥 층은 그 건물을 빼고, 이름표 층은 층 보기를 그린다', (tester) async {
    Future<Uint8List> pixels(HousingMapPainter p) async {
      final rec = ui.PictureRecorder();
      p.paint(Canvas(rec), _size);
      final img = await rec.endRecording().toImage(300, 300);
      return (await img.toByteData())!.buffer.asUint8List();
    }

    final got = await tester.runAsync(
      () async => (
        await pixels(_painter(HousingMapLayer.base, null)),
        await pixels(_painter(HousingMapLayer.base, _focus({'a'}))),
        await pixels(_painter(HousingMapLayer.base, _focus({'zzz'}))),
        await pixels(_painter(HousingMapLayer.overlay, null)),
        await pixels(_painter(HousingMapLayer.overlay, _focus({'a'}))),
        await pixels(_painter(HousingMapLayer.overlay, _focus({'a'}, level: 1))),
        await pixels(
          _painter(HousingMapLayer.overlay, _focus({'a'}), isDark: true),
        ),
        await pixels(
          _painter(HousingMapLayer.overlay, _focus({'a'}, topDown: true)),
        ),
      ),
    );
    final (base, baseSkip, baseOther, over, overFocus, overLow, overDark, flat) =
        got!;
    expect(baseSkip, isNot(equals(base)), reason: '건물이 빠져야 한다');
    expect(baseOther, equals(base), reason: '다른 id면 그대로');
    expect(over.every((v) => v == 0), isTrue, reason: '층 보기가 없으면 빈 층');
    expect(overFocus.any((v) => v != 0), isTrue);
    expect(overLow, isNot(equals(overFocus)), reason: '층마다 그림이 다르다');
    expect(overDark, isNot(equals(overFocus)), reason: '다크는 유령 색이 다르다');
    expect(flat.any((v) => v != 0), isTrue);
    // 청록(0xFF00897B)이 실제로 칠해졌다 — 뒤 띠는 불투명이다.
    var teal = false;
    for (var i = 0; i < overFocus.length; i += 4) {
      if (overFocus[i] == 0x00 &&
          overFocus[i + 1] == 0x89 &&
          overFocus[i + 2] == 0x7B &&
          overFocus[i + 3] == 0xFF) {
        teal = true;
        break;
      }
    }
    expect(teal, isTrue, reason: '층 띠 색');
  });
}
