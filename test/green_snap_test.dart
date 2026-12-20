import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/campus_greenery.dart';
import 'package:knue_mate/features/map/green_snap.dart';

List<Offset> rect(double l, double t, double r, double b) =>
    [Offset(l, t), Offset(r, t), Offset(r, b), Offset(l, b)];

void main() {
  final block = rect(0, 0, 100, 50);

  test('절반 넘게 덮인 블록은 통째로 그 종류가 된다', () {
    final snap = snapGreenZonesToBlocks([
      CampusGreenZone('숲', CampusGreenKind.pineForest, rect(-20, -20, 70, 80)),
    ], [block]);
    expect(snap.cuts, [block]);
    expect(snap.blocks.single.kind, CampusGreenKind.pineForest);
    expect(onSnappedGreen(const Offset(90, 25), snap), isTrue);
  });

  test('조금만 걸친 블록에서는 녹지를 뺀다', () {
    final snap = snapGreenZonesToBlocks([
      CampusGreenZone('잔디', CampusGreenKind.lawn, rect(-20, -20, 30, 80)),
    ], [block]);
    expect(snap.cuts, [block]);
    expect(snap.blocks, isEmpty);
    expect(onSnappedGreen(const Offset(10, 25), snap), isFalse);
    // 블록 밖(포장면 바깥의 큰 숲 자리)은 그대로다.
    expect(onSnappedGreen(const Offset(-10, 25), snap), isTrue);
  });

  test('가장 많이 덮은 종류를 고른다', () {
    final snap = snapGreenZonesToBlocks([
      CampusGreenZone('잔디', CampusGreenKind.lawn, rect(-1, -1, 20, 51)),
      CampusGreenZone('숲', CampusGreenKind.woodland, rect(20, -1, 101, 51)),
    ], [block]);
    expect(snap.blocks.single.kind, CampusGreenKind.woodland);
  });

  test('녹지가 닿지 않는 블록은 건드리지 않는다', () {
    final snap = snapGreenZonesToBlocks([
      CampusGreenZone('숲', CampusGreenKind.pineForest, rect(200, 200, 300, 300)),
    ], [block]);
    expect(snap.cuts, isEmpty);
    expect(snap.blocks, isEmpty);
  });
}
