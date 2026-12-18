import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/floor_focus.dart';
import 'package:knue_mate/housing_iso.dart';

const _square = [Offset(0, 0), Offset(10, 0), Offset(10, 10), Offset(0, 10)];

BaseBuilding _b({List<Offset> ring = _square, int floors = 4}) =>
    BaseBuilding(id: 't', floors: floors, ring: ring);

FloorFocusShape _shape(
  int level, {
  double rotation = 0,
  int above = 4,
  int below = 0,
  bool topDown = false,
  List<Offset> ring = _square,
}) => buildFloorFocus(
  _b(ring: ring),
  IsoProjection(scale: 2, rotation: rotation, topDown: topDown),
  level: level,
  above: above,
  below: below,
);

void main() {
  final b = _b();
  const p = IsoProjection(scale: 2);
  final baseZ = buildingBaseZ(b);
  final h = p.heightOf(b);

  test('지상 3층의 바닥·천장 높이', () {
    final s = _shape(3);
    expect(s.z0, closeTo(baseZ + h * 2 / 4, 1e-9));
    expect(s.z1, closeTo(baseZ + h * 3 / 4, 1e-9));
    expect(s.flat, isFalse);
  });

  test('지하 1층은 땅 바로 아래 한 층', () {
    final s = _shape(-1, below: 1);
    expect(s.z1, closeTo(baseZ, 1e-9));
    expect(s.z0, closeTo(baseZ - h / 4, 1e-9));
    expect(s.underEdges.computeMetrics(), isNotEmpty);
    expect(s.underPlate.getBounds().isEmpty, isFalse);
  });

  test('지하가 없으면 땅속 상자를 만들지 않는다', () {
    final s = _shape(2);
    expect(s.underEdges.computeMetrics(), isEmpty);
    expect(s.underPlate.getBounds().isEmpty, isTrue);
    expect(s.underFront.getBounds().isEmpty, isTrue);
  });

  test('네모 건물은 어느 쪽에서 봐도 앞벽이 둘', () {
    expect(_shape(2).frontWalls, 2);
    expect(_shape(2, rotation: math.pi).frontWalls, 2);
    expect(_shape(2, rotation: math.pi / 6).frontWalls, 2);
    expect(_shape(2, rotation: -math.pi / 2).frontWalls, 2);
    // 45°에서는 두 벽이 시선과 나란하다 — 적어도 하나는 앞벽이다.
    expect(_shape(2, rotation: math.pi / 4).frontWalls, inInclusiveRange(1, 3));
  });

  test('윤곽이 어느 쪽으로 감겨도 앞벽이 같다', () {
    final reversed = _square.reversed.toList();
    for (final r in [0.0, math.pi / 6, math.pi, 2.0]) {
      final a = _shape(2, rotation: r);
      final c = _shape(2, rotation: r, ring: reversed);
      expect(c.frontWalls, a.frontWalls, reason: '회전 $r');
      expect(
        c.bandFront.getBounds().center.dy,
        closeTo(a.bandFront.getBounds().center.dy, 1e-6),
        reason: '회전 $r',
      );
    }
  });

  test('앞벽 띠는 뒤벽 띠보다 화면 아래쪽(보는 쪽)에 있다', () {
    for (final r in [0.0, math.pi / 6, math.pi, 4.0]) {
      final s = _shape(2, rotation: r);
      expect(
        s.bandFront.getBounds().center.dy,
        greaterThan(s.bandBack.getBounds().center.dy),
        reason: '회전 $r',
      );
    }
  });

  test('높은 층일수록 화면에서 위에 있다', () {
    expect(
      _shape(3).plate.getBounds().center.dy,
      lessThan(_shape(1).plate.getBounds().center.dy),
    );
    expect(
      _shape(-1, below: 1).plate.getBounds().center.dy,
      greaterThan(_shape(1, below: 1).plate.getBounds().center.dy),
    );
  });

  test('범위를 벗어난 층은 가장 가까운 층으로', () {
    expect(_shape(99).z0, closeTo(_shape(4).z0, 1e-9));
    expect(_shape(-5).z0, closeTo(_shape(1).z0, 1e-9));
    expect(_shape(0).z0, closeTo(_shape(1).z0, 1e-9));
    expect(_shape(-9, below: 2).z0, closeTo(_shape(-2, below: 2).z0, 1e-9));
  });

  test('층 경계선은 지상 층수 - 1줄씩 앞벽마다', () {
    final s = _shape(2);
    final metrics = s.floorLines.computeMetrics().length;
    expect(metrics, s.frontWalls * 3);
    expect(_shape(1, above: 1).floorLines.computeMetrics().length, 0);
  });

  test('평면 시점은 바닥 윤곽만 낸다', () {
    final s = _shape(3, topDown: true);
    expect(s.flat, isTrue);
    expect(s.plate.getBounds().isEmpty, isFalse);
    expect(s.ghostBack.getBounds().isEmpty, isTrue);
    expect(s.bandFront.getBounds().isEmpty, isTrue);
    expect(s.labelBounds, s.plate.getBounds());
  });

  test('이름표 자리는 그 층 천장 — 높은 건물에서도 층 바로 위', () {
    final low = _shape(1), high = _shape(4);
    expect(low.labelBounds, low.ceiling.getBounds());
    expect(high.labelBounds.top, lessThan(low.labelBounds.top));
    expect(low.labelBounds.top, greaterThan(low.roof.getBounds().top));
  });
}
