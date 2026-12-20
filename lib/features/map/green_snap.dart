// 손으로 그린 녹지 구역(kCampusGreenZones)을 캡처의 땅 블록에 맞춘다.
//
// 녹지 구역은 위성사진을 보고 대강 그린 다각형이라, 가장자리가 길·마당으로
// 둘러싸인 맨땅 블록(포장면의 구멍, `pavementHoles`) 한가운데를 곧은 선으로
// 가로질렀다. 블록의 반은 초록, 반은 바탕색으로 갈려서 녹지가 몇 m 밀려 보였다.
//
// 블록마다 구역이 덮는 비율을 재서, 한 종류가 절반 넘게 덮으면 블록 전체를 그
// 종류로 칠하고, 아니면 그 블록에서는 녹지를 뺀다. 그러면 녹지 가장자리가 늘
// 포장면 가장자리(캡처의 반듯한 선)와 겹친다. 포장면 바깥의 큰 숲은 그대로다.
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../../campus_greenery.dart'
    show CampusGreenKind, CampusGreenZone, pointInPolygon;

/// 블록을 한 종류로 칠하는 최소 비율.
const double kGreenBlockCover = 0.5;

/// 녹지 구역과 블록을 맞춘 결과.
///
/// - [cuts]: 녹지 구역이 걸친 블록 전부 — 원래 구역에서 이만큼 판다.
/// - [blocks]: 그중 한 종류가 절반 넘게 덮은 블록 — 통째로 그 종류로 칠한다.
typedef GreenSnap = ({
  List<List<Offset>> cuts,
  List<CampusGreenZone> blocks,
});

const GreenSnap kNoGreenSnap = (cuts: [], blocks: []);

Rect _bounds(List<Offset> r) {
  var l = double.infinity, t = double.infinity;
  var rr = -double.infinity, b = -double.infinity;
  for (final p in r) {
    l = math.min(l, p.dx);
    t = math.min(t, p.dy);
    rr = math.max(rr, p.dx);
    b = math.max(b, p.dy);
  }
  return Rect.fromLTRB(l, t, rr, b);
}

/// [zones]를 [holes](포장면 구멍 = 맨땅 블록)에 맞춘다.
///
/// 블록 안에 격자 점을 찍어(블록마다 400점 안팎) 어느 구역에 드는지 센다.
GreenSnap snapGreenZonesToBlocks(
  List<CampusGreenZone> zones,
  List<List<Offset>> holes, {
  double cover = kGreenBlockCover,
}) {
  final zoneBounds = [for (final z in zones) _bounds(z.ring)];
  final cuts = <List<Offset>>[];
  final blocks = <CampusGreenZone>[];
  for (final h in holes) {
    if (h.length < 3) continue;
    final hb = _bounds(h);
    final near = [
      for (var i = 0; i < zones.length; i++)
        if (zoneBounds[i].overlaps(hb)) i,
    ];
    if (near.isEmpty) continue;
    final step = math.max(1.0, math.sqrt(hb.width * hb.height) / 20);
    var total = 0;
    var hit = 0;
    final byKind = <CampusGreenKind, int>{};
    for (var y = hb.top + step / 2; y < hb.bottom; y += step) {
      for (var x = hb.left + step / 2; x < hb.right; x += step) {
        final p = Offset(x, y);
        if (!pointInPolygon(p, h)) continue;
        total++;
        for (final i in near) {
          if (zoneBounds[i].contains(p) && pointInPolygon(p, zones[i].ring)) {
            hit++;
            byKind[zones[i].kind] = (byKind[zones[i].kind] ?? 0) + 1;
            break;
          }
        }
      }
    }
    if (total == 0 || hit == 0) continue;
    cuts.add(h);
    CampusGreenKind? best;
    var bestN = 0;
    for (final e in byKind.entries) {
      if (e.value > bestN) {
        best = e.key;
        bestN = e.value;
      }
    }
    if (best != null && bestN >= total * cover) {
      blocks.add(CampusGreenZone('블록', best, h));
    }
  }
  return (cuts: cuts, blocks: blocks);
}

/// 맞춘 뒤에도 녹지 위인지 — 판 블록 안이면 그 블록이 칠해질 때만.
bool onSnappedGreen(Offset p, GreenSnap snap) {
  for (final c in snap.cuts) {
    if (pointInPolygon(p, c)) {
      return snap.blocks.any((b) => identical(b.ring, c));
    }
  }
  return true;
}
