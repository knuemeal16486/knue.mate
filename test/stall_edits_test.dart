import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/stall_edits.dart';
import 'package:knue_mate/housing_iso.dart';

void main() {
  const a = GroundBox(Offset(0, 0), 20, 5, 0);
  const b = GroundBox(Offset(100, 50), 30, 5, 1.0);

  group('StallEdit 문서', () {
    test('추가·숨김을 왕복한다', () {
      final add = StallEdit.add('st_1', const GroundBox(Offset(1.234, -5.678), 22.111, 4.8, 0.123456));
      final back = StallEdit.fromMap('st_1', add.toFirestore())!;
      expect(back.added!.center.dx, closeTo(1.23, 1e-9));
      expect(back.added!.length, closeTo(22.11, 1e-9));
      expect(back.added!.angle, closeTo(0.1235, 1e-9));
      expect(back.hiddenAt, isNull);

      final hide = StallEdit.fromMap('st_2', StallEdit.hide('st_2', const Offset(3, 4)).toFirestore())!;
      expect(hide.hiddenAt, const Offset(3, 4));
      expect(hide.added, isNull);
    });

    test('위치 표시·망가진 값은 null', () {
      expect(StallEdit.fromMap('lm', {'kind': 'busStop', 'lon': 127.0, 'lat': 36.6}), isNull);
      expect(StallEdit.fromMap('x', {'kind': 'stallHide'}), isNull);
      expect(StallEdit.fromMap('x', {'kind': 'stallHide', 'c': [1]}), isNull);
      expect(StallEdit.fromMap('x', {'kind': 'stallAdd', 'c': [1, 2], 'l': 10, 'w': 5}), isNull);
      expect(StallEdit.fromMap('x', {'kind': 'stallAdd', 'c': [1, 2], 'l': 999, 'w': 5, 'a': 0}), isNull);
      expect(StallEdit.fromMap('x', {'kind': 'stallAdd', 'c': [1, 2], 'l': 10, 'w': 0, 'a': 0}), isNull);
    });
  });

  group('applyStallEdits', () {
    test('수정이 없으면 같은 목록', () {
      final asset = [a, b];
      expect(identical(applyStallEdits(asset, const []), asset), isTrue);
    });

    test('숨김은 가까운 에셋 띠만 빼고, 추가는 뒤에 붙인다', () {
      const added = GroundBox(Offset(-50, 0), 12, 5, 0);
      final out = applyStallEdits([a, b], [
        StallEdit.hide('h', const Offset(100.8, 50.9)), // b에서 1.2m
        StallEdit.hide('far', const Offset(10, 10)), // 아무것도 아님
        StallEdit.add('n', added),
      ]);
      expect(out, [a, added]);
    });
  });

  group('stallFromLine', () {
    test('두 점의 가운데·길이·각도', () {
      final box = stallFromLine(const Offset(0, 0), const Offset(0, 20))!;
      expect(box.center, const Offset(0, 10));
      expect(box.length, 20);
      expect(box.width, kStallDefaultWidth);
      expect(box.angle, closeTo(math.pi / 2, 1e-9));
    });

    test('방향은 -π/2..π/2로 맞춘다', () {
      final box = stallFromLine(const Offset(10, 0), const Offset(-10, 1))!;
      expect(box.angle.abs() <= math.pi / 2, isTrue);
      expect(box.angle, closeTo(-math.atan2(1, 20), 1e-9));
    });

    test('너무 짧거나 길면 null', () {
      expect(stallFromLine(Offset.zero, const Offset(3, 0)), isNull);
      expect(stallFromLine(Offset.zero, const Offset(500, 0)), isNull);
    });
  });

  group('stallStripAt', () {
    test('띠 안·여유 안을 찾고 밖이면 null', () {
      expect(stallStripAt([a, b], const Offset(5, 1)), 0);
      expect(stallStripAt([a, b], const Offset(5, 3.8)), 0); // 폭 2.5 + 여유 1.5
      expect(stallStripAt([a, b], const Offset(5, 4.2)), isNull);
      expect(stallStripAt([a, b], b.center), 1);
    });

    test('겹치면 중심선에 가까운 띠', () {
      const upper = GroundBox(Offset(0, 4), 20, 5, 0);
      expect(stallStripAt([a, upper], const Offset(0, 1.5)), 0);
      expect(stallStripAt([a, upper], const Offset(0, 2.5)), 1);
    });
  });

  test('addedEditOf는 추가한 띠만 찾는다', () {
    final e = StallEdit.add('n', const GroundBox(Offset(-50, 0), 12, 5, 0));
    expect(addedEditOf([e], e.added!), e);
    expect(addedEditOf([e], a), isNull);
  });

  test('바닥 사본은 띠와 통로만 바꾼다', () {
    const traced = TracedGround(stallStrips: [a], courts: [b]);
    const strips = [
      GroundBox(Offset(0, 0), 20, 5, 0),
      GroundBox(Offset(0, 11), 20, 5, 0), // 마주 보는 줄 → 통로가 생긴다
    ];
    final t = const BaseTerrain(traced: traced).withTraced(traced.withStallStrips(strips));
    expect(t.traced.stallStrips, strips);
    expect(t.traced.courts, [b]);
    final aisles = groundStallAisles(strips);
    expect(aisles, isNotEmpty);
    expect(t.traced.stallAisles.map((x) => x.center), aisles.map((x) => x.center));
  });
}
