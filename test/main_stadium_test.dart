import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/campus_greenery.dart';

/// 대운동장 레인·축구장은 코드 상수로 긋는다. 에셋의 트랙(캡처)을 옮기면 상수도
/// 같이 옮겨야 한다 — 2026-12-18 북쪽 구역 이사 때 빠져서 (10, 13)m 밀려 보였다.
void main() {
  test('대운동장 상수가 에셋 트랙과 맞는다', () {
    final j = jsonDecode(File('assets/housing/campus_traced.json').readAsStringSync())
        as Map<String, dynamic>;
    double area(List r) {
      var a = 0.0;
      for (var i = 0; i < r.length; i++) {
        final p = r[i] as List, q = r[(i + 1) % r.length] as List;
        a += (p[0] as num) * (q[1] as num) - (q[0] as num) * (p[1] as num);
      }
      return a.abs() / 2;
    }

    final track = (j['facilities'] as List).firstWhere((r) => area(r as List) > 11000) as List;
    final pts = [for (final p in track) ((p as List)[0] as num, p[1] as num)];
    final cx = pts.map((p) => p.$1).reduce((a, b) => a + b) / pts.length;
    final cy = pts.map((p) => p.$2).reduce((a, b) => a + b) / pts.length;
    expect(cx, closeTo(kMainStadiumCenter.dx, 1.5));
    expect(cy, closeTo(kMainStadiumCenter.dy, 1.5));

    // 트랙 상자(긴 변 방향 = kMainStadiumAngle)의 반폭 = 바깥 반지름.
    final c = math.cos(kMainStadiumAngle), s = math.sin(kMainStadiumAngle);
    var maxU = 0.0, maxV = 0.0;
    for (final (x, y) in pts) {
      final dx = x - cx, dy = y - cy;
      maxU = math.max(maxU, (dx * c + dy * s).abs());
      maxV = math.max(maxV, (-dx * s + dy * c).abs());
    }
    final outerR = maxV;
    expect(maxU - outerR, closeTo(kMainStadiumHalfStraight, 1.5));
    for (final r in kMainStadiumLaneRadii) {
      expect(r, lessThan(outerR));
    }
    // 축구장은 안쪽 잔디(레인 첫 줄 안) 안에 든다.
    expect(kMainStadiumPitchWidth / 2, lessThan(kMainStadiumLaneRadii.first));
    expect(kMainStadiumPitchLength / 2,
        lessThan(kMainStadiumHalfStraight + kMainStadiumLaneRadii.first));
  });
}
