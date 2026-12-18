import 'dart:math' as math;
import 'dart:ui';

import '../../housing_iso.dart' show BaseBuilding, IsoProjection, buildingBaseZ;

// 건물 사이 구름다리(2026-12-19, 사용자가 알려 준 것). 층 보기에서 그 층을 고르면 층 카드에 건너편 건물·층이
// 뜨고(누르면 그리로 간다), 지도엔 두 건물 사이에 다리를 그린다. 좌표·색은 여기서 정하지 않는다 —
// 다리 도형만 만들고 HousingMapPainter가 칠한다.
//
// 땅이 비탈이라 이어진 두 층의 번호가 다를 수 있다(인문과학관 2층 = 종합교육관 1층).

/// 구름다리 하나. 건물 이름은 건물 안내 자료([BuildingData.name])의 이름이다.
class SkyBridge {
  final String a, b;
  final int aLevel, bLevel;
  const SkyBridge(this.a, this.aLevel, this.b, this.bLevel);
}

/// 다리를 더하려면 여기에 한 줄. 양쪽 건물·층이 건물 안내 자료에 있어야 한다(sky_bridges_test).
const kSkyBridges = [
  SkyBridge('인문과학관', 2, '종합교육관', 1),
  SkyBridge('융합과학관', 4, '자연과학관', 4),
];

/// 다리 건너편: 건물(안내 자료 이름)과 층.
class SkyBridgeLink {
  final String building;
  final int level;
  const SkyBridgeLink(this.building, this.level);

  @override
  bool operator ==(Object other) => other is SkyBridgeLink && other.building == building && other.level == level;

  @override
  int get hashCode => Object.hash(building, level);

  @override
  String toString() => '$building $level';
}

/// [building]의 [level]층에서 구름다리로 건너갈 수 있는 곳.
List<SkyBridgeLink> skyBridgeLinks(String building, int level, [List<SkyBridge> bridges = kSkyBridges]) => [
  for (final s in bridges)
    if (s.a == building && s.aLevel == level)
      SkyBridgeLink(s.b, s.bLevel)
    else if (s.b == building && s.bLevel == level)
      SkyBridgeLink(s.a, s.aLevel),
];

/// [building]에서 구름다리가 나가는 층들(층 줄에 표시한다).
Set<int> skyBridgeLevels(String building, [List<SkyBridge> bridges = kSkyBridges]) => {
  for (final s in bridges) ...[
    if (s.a == building) s.aLevel,
    if (s.b == building) s.bLevel,
  ],
};

typedef SkyBridgeSpan = ({Offset a, Offset b, BaseBuilding pieceA, BaseBuilding pieceB});

/// 두 건물(조각 여럿일 수 있다)의 윤곽에서 서로 가장 가까운 두 점(지도 좌표, 미터)과 그 점이 있는 조각.
SkyBridgeSpan? skyBridgeSpan(List<BaseBuilding> aPieces, List<BaseBuilding> bPieces) {
  SkyBridgeSpan? best;
  var bestD = double.infinity;
  for (final pa in aPieces) {
    for (final pb in bPieces) {
      final ra = pa.ring, rb = pb.ring;
      void consider(Offset p, Offset s0, Offset s1, bool pOnA) {
        final q = _closestOnSegment(p, s0, s1);
        final d = (p - q).distance;
        if (d < bestD) {
          bestD = d;
          best = pOnA ? (a: p, b: q, pieceA: pa, pieceB: pb) : (a: q, b: p, pieceA: pa, pieceB: pb);
        }
      }

      for (var i = 0; i < ra.length; i++) {
        for (var j = 0; j < rb.length; j++) {
          consider(ra[i], rb[j], rb[(j + 1) % rb.length], true);
          consider(rb[j], ra[i], ra[(i + 1) % ra.length], false);
        }
      }
    }
  }
  return best;
}

/// 지도에 놓인 건물 하나: 조각들과 자료의 지상 층수.
typedef SkyBridgeEnd = ({List<BaseBuilding> pieces, int above});

/// [building]의 [level]층에서 나가는 다리 도형들. [endOf]는 건물 안내 자료 이름 → 지도의 그 건물(없으면 null).
List<SkyBridgeShape> buildSkyBridges(
  String building,
  int level,
  IsoProjection p, {
  required SkyBridgeEnd? Function(String building) endOf,
  List<SkyBridge> bridges = kSkyBridges,
}) {
  final links = skyBridgeLinks(building, level, bridges);
  if (links.isEmpty) return const [];
  final here = endOf(building);
  if (here == null || here.pieces.isEmpty) return const [];
  final out = <SkyBridgeShape>[];
  for (final l in links) {
    final there = endOf(l.building);
    if (there == null || there.pieces.isEmpty) continue;
    final span = skyBridgeSpan(here.pieces, there.pieces);
    if (span == null) continue;
    // 보고 있는 층 높이로 수평하게 놓는다. 건너편 층 높이는 지도의 손 언덕 모델 때문에 실제와 어긋나기도 해서
    // (인문과학관 2층 5.4 ↔ 종합교육관 1층 3.2) 기울이면 가파른 비탈이 된다. 건너편 층은 그리지 않으니 어긋남이 안 보인다.
    final z = floorBottomZ(span.pieceA, p, level: level, above: here.above);
    out.add(buildSkyBridge(span.a, span.b, z, z, p, toward: span.pieceB.center - span.pieceA.center));
  }
  return out;
}

Offset _closestOnSegment(Offset p, Offset a, Offset b) {
  final d = b - a;
  final len2 = d.dx * d.dx + d.dy * d.dy;
  if (len2 == 0) return a;
  final t = (((p - a).dx * d.dx + (p - a).dy * d.dy) / len2).clamp(0.0, 1.0);
  return a + d * t;
}

/// [b]의 [level]층 바닥 높이(세계 z). 한 층 높이는 지도 높이를 자료의 지상 층수([above])로 나눈 값이다
/// (buildFloorFocus와 같은 규칙).
double floorBottomZ(BaseBuilding b, IsoProjection p, {required int level, required int above}) {
  final fh = p.heightOf(b) / math.max(1, above);
  final base = buildingBaseZ(b);
  return level > 0 ? base + fh * (level - 1) : base + fh * level;
}

/// 다리 도형(화면 좌표).
class SkyBridgeShape {
  /// 평면 시점: [deck]만 쓴다.
  final bool flat;

  /// 바닥·지붕·옆벽 두 개.
  final Path deck, roof, sides;

  /// 테두리(바닥·지붕 긴 변과 네 기둥).
  final Path edges;

  /// '구름다리' 이름표 자리(지붕 가운데, 평면이면 바닥 가운데).
  final Offset labelAt;

  const SkyBridgeShape({
    required this.flat,
    required this.deck,
    required this.roof,
    required this.sides,
    required this.edges,
    required this.labelAt,
  });
}

/// 다리 폭·높이(미터).
const kSkyBridgeWidth = 3.2, kSkyBridgeHeight = 3.0;

/// 다리의 최소 길이(미터). 두 건물이 거의 맞닿아 있으면(인문과학관·종합교육관) 모자란 만큼 양쪽 벽 안으로 들여
/// 다리가 보이게 한다. 틈이 이보다 길면 벽에서 벽까지만.
const kSkyBridgeMinLength = 5.0;

/// [a]·[b](지도 좌표)를 잇는 다리. 바닥 높이는 [za]에서 [zb]로 — 두 층 높이가 달라도 두 층 바닥에 닿는다.
/// [toward]는 a에서 b 쪽(두 점이 거의 겹칠 때 방향을 정한다 — 보통 두 건물 중심을 잇는 방향).
SkyBridgeShape buildSkyBridge(
  Offset a,
  Offset b,
  double za,
  double zb,
  IsoProjection p, {
  required Offset toward,
}) {
  var dir = b - a;
  if (dir.distance < 0.5) dir = toward;
  if (dir.distance == 0) dir = const Offset(1, 0);
  dir = dir / dir.distance;
  final n = Offset(-dir.dy, dir.dx) * (kSkyBridgeWidth / 2);
  final inset = math.max(0.0, (kSkyBridgeMinLength - (b - a).distance) / 2);
  final s = a - dir * inset, e = b + dir * inset;
  Offset at(Offset w, double z) => p.project(w.dx, w.dy, z);
  // 네 모서리: s 왼쪽·오른쪽, e 오른쪽·왼쪽.
  final corners = [s + n, s - n, e - n, e + n];
  final zs = [za, za, zb, zb];
  Path quad(List<Offset> pts) => Path()..addPolygon(pts, true);

  final bottom = [for (var i = 0; i < 4; i++) at(corners[i], zs[i])];
  final mid = (s + e) / 2;
  if (p.topDown) {
    return SkyBridgeShape(
      flat: true,
      deck: quad(bottom),
      roof: Path(),
      sides: Path(),
      edges: Path(),
      labelAt: at(mid, (za + zb) / 2),
    );
  }
  final top = [for (var i = 0; i < 4; i++) at(corners[i], zs[i] + kSkyBridgeHeight)];
  final sides = Path()
    ..addPolygon([bottom[0], bottom[3], top[3], top[0]], true) // 왼쪽 벽(s+n → e+n)
    ..addPolygon([bottom[1], bottom[2], top[2], top[1]], true); // 오른쪽 벽
  void line(Path path, Offset x, Offset y) => path
    ..moveTo(x.dx, x.dy)
    ..lineTo(y.dx, y.dy);
  final edges = Path();
  line(edges, bottom[0], bottom[3]);
  line(edges, bottom[1], bottom[2]);
  line(edges, top[0], top[3]);
  line(edges, top[1], top[2]);
  for (var i = 0; i < 4; i++) {
    line(edges, bottom[i], top[i]);
  }
  return SkyBridgeShape(
    flat: false,
    deck: quad(bottom),
    roof: quad(top),
    sides: sides,
    edges: edges,
    labelAt: at(mid, (za + zb) / 2 + kSkyBridgeHeight),
  );
}
