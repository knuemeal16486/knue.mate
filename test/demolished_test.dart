import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/campus_greenery.dart' show pointInPolygon;
import 'package:knue_mate/features/map/demolished.dart';
import 'package:knue_mate/housing_iso.dart' show GroundBox;

void main() {
  test('헐린 건물 자리는 다정관 남쪽 옛 생활관 4동이다', () {
    expect(kDemolishedFootprints, hasLength(4));
    for (final f in kDemolishedFootprints) {
      var c = Offset.zero;
      for (final p in f) {
        c += p;
      }
      c = c / f.length.toDouble();
      // 다정관(460, -455) 남쪽, 대운동장(626, -259) 서쪽.
      expect(c.dy, inInclusiveRange(-400, -300));
      expect(c.dx, inInclusiveRange(420, 540));
      expect(pointInPolygon(c, f), isTrue);
    }
  });

  test('자리 안의 띠는 빼고, 가로질러 나간 띠는 남긴다', () {
    final f = [
      const Offset(0, 0),
      const Offset(40, 0),
      const Offset(40, 15),
      const Offset(0, 15),
    ];
    final inside = const GroundBox(Offset(20, 7), 20, 5, 0);
    final across = const GroundBox(Offset(20, 10), 30, 5, 1.5708);
    expect(
      isOnDemolished(inside.center, inside.corners, footprints: [f]),
      isTrue,
    );
    expect(
      isOnDemolished(across.center, across.corners, footprints: [f]),
      isFalse,
    );
  });

  test('에셋에서 옛 생활관 자리의 가짜 주차칸 10개만 빠진다', () {
    final tr =
        jsonDecode(File('assets/housing/campus_traced.json').readAsStringSync())
            as Map<String, dynamic>;
    final strips = [
      for (final c in tr['stallStrips'] as List)
        GroundBox.fromJson(c as Map<String, dynamic>),
    ];
    final gone = strips
        .where((b) => isOnDemolished(b.center, b.corners))
        .toList();
    expect(gone, hasLength(10));
    // 손으로 넣은 주차장(폭 4.8, 길이 28.5)은 남는다.
    expect(gone.where((b) => b.length > 28), isEmpty);
  });
}
