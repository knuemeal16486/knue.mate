import 'dart:math' as math;
import 'dart:ui';

import '../../housing_iso.dart' show BaseBuilding, IsoProjection, buildingBaseZ;
import 'sky_bridges.dart' show SkyBridgeShape;

// 건물 층 보기의 도형. 건물을 유리처럼 비우고, 고른 층만 앞이 트인 쟁반으로 낸다.
// 여기선 좌표만 만든다 — 색·굵기는 HousingMapPainter가 정한다.

/// 층 보기의 강조색(청록). 지도의 층 쟁반·이름표와 화면의 층 줄·층 카드가 같이 쓴다.
const kFloorFocusColor = Color(0xFF00897B);

/// 한 건물 조각의 층 보기 도형. 좌표는 [IsoProjection.project]가 낸 화면 좌표다.
class FloorFocusShape {
  /// 평면 시점: [plate](바닥 윤곽)만 쓴다.
  final bool flat;

  /// 그 층의 바닥·천장 높이(세계 z).
  final double z0, z1;

  /// 보는 쪽을 향한 벽 수.
  final int frontWalls;

  /// 뒤벽(지상 전체 높이).
  final Path ghostBack;

  /// 앞벽에서 그 층 띠를 뺀 부분.
  final Path ghostFront;

  /// 앞벽 테두리.
  final Path edges;
  final Path roof;

  /// 그 층 바닥 윤곽. 2단계(방 배치)가 방을 얹을 자리다.
  final Path plate;

  /// 그 층 천장 윤곽.
  final Path ceiling;

  /// 그 층 높이의 뒤벽·앞벽 띠.
  final Path bandBack, bandFront;

  /// 앞벽의 층 경계선(지상 1..above-1층 위).
  final Path floorLines;

  /// 땅속 상자. 지하층이 없으면 비어 있다.
  final Path underPlate, underFront;

  /// 땅속 상자의 모서리 — 점선으로 긋는다.
  final Path underEdges;

  /// 이름표를 띄울 자리: 그 층 천장 윤곽의 범위. 지붕 위에 띄우면 높은 건물에서
  /// 이름표가 층과 멀어지고 화면 위쪽 검색창·칩에 가린다.
  Rect get labelBounds => (flat ? plate : ceiling).getBounds();

  const FloorFocusShape({
    required this.flat,
    required this.z0,
    required this.z1,
    required this.frontWalls,
    required this.ghostBack,
    required this.ghostFront,
    required this.edges,
    required this.roof,
    required this.plate,
    required this.ceiling,
    required this.bandBack,
    required this.bandFront,
    required this.floorLines,
    required this.underPlate,
    required this.underFront,
    required this.underEdges,
  });
}

/// painter에 넘기는 묶음. 화면이 한 번 만들어 두 painter에 같은 객체를 준다.
class FloorFocusPaint {
  /// 평소 차례에서 건너뛸 건물 id(같은 건물의 모든 조각).
  final Set<String> ids;
  final List<FloorFocusShape> shapes;

  /// 이름표 글자. 예: '인문과학관 3층'.
  final String label;

  /// 그 층에서 나가는 구름다리(sky_bridges.dart).
  final List<SkyBridgeShape> bridges;
  const FloorFocusPaint({
    required this.ids,
    required this.shapes,
    required this.label,
    this.bridges = const [],
  });
}

/// [b]의 [level]층(지상 1.., 지하 -1..) 보기 도형. 한 층 높이는 지도 높이를 지상
/// 층수([above])로 나눈 값이라, 지도의 층수가 실제와 달라도 건물 높이 안에서 맞는다.
/// 범위를 벗어난 [level]은 가장 가까운 층으로 본다.
FloorFocusShape buildFloorFocus(
  BaseBuilding b,
  IsoProjection p, {
  required int level,
  required int above,
  required int below,
}) {
  final floors = math.max(1, above);
  final under = math.max(0, below);
  var lv = level.clamp(-under, floors);
  if (lv == 0) lv = 1;

  final baseZ = buildingBaseZ(b);
  final h = p.heightOf(b);
  final fh = h / floors;
  final top = baseZ + h;
  final bottom = baseZ - fh * under;
  final z0 = lv > 0 ? baseZ + fh * (lv - 1) : baseZ + fh * lv;
  final z1 = z0 + fh;

  final ring = b.ring;
  final n = ring.length;
  Offset at(int i, double z) => p.project(ring[i].dx, ring[i].dy, z);
  Path plateAt(double z) =>
      Path()..addPolygon([for (var i = 0; i < n; i++) at(i, z)], true);

  // 윤곽이 감긴 방향으로 바깥 법선을 정하고, 지도 회전을 적용해 보는 쪽(화면 아래)을
  // 향한 벽을 앞벽으로 친다.
  var area = 0.0;
  for (var i = 0; i < n; i++) {
    final a = ring[i], c = ring[(i + 1) % n];
    area += a.dx * c.dy - c.dx * a.dy;
  }
  final sign = area >= 0 ? 1.0 : -1.0;
  final cosR = math.cos(p.rotation), sinR = math.sin(p.rotation);
  final front = <bool>[
    for (var i = 0; i < n; i++)
      () {
        final a = ring[i], c = ring[(i + 1) % n];
        final nx = (c.dy - a.dy) * sign, ny = -(c.dx - a.dx) * sign;
        return (nx * cosR - ny * sinR) + (nx * sinR + ny * cosR) > 0;
      }(),
  ];
  final frontCount = front.where((f) => f).length;

  if (p.topDown) {
    final empty = Path();
    return FloorFocusShape(
      flat: true,
      z0: z0,
      z1: z1,
      frontWalls: frontCount,
      ghostBack: empty,
      ghostFront: empty,
      edges: empty,
      roof: empty,
      plate: plateAt(0),
      ceiling: empty,
      bandBack: empty,
      bandFront: empty,
      floorLines: empty,
      underPlate: empty,
      underFront: empty,
      underEdges: empty,
    );
  }

  final ghostBack = Path(), ghostFront = Path(), edges = Path();
  final bandBack = Path(), bandFront = Path(), floorLines = Path();
  final underFront = Path(), underEdges = Path();
  final dashedPosts = <int>{};
  void line(Path path, Offset a, Offset c) => path
    ..moveTo(a.dx, a.dy)
    ..lineTo(c.dx, c.dy);
  void wall(Path path, int i, double za, double zb) {
    final j = (i + 1) % n;
    path.addPolygon([at(i, zb), at(j, zb), at(j, za), at(i, za)], true);
  }

  for (var i = 0; i < n; i++) {
    final j = (i + 1) % n;
    if (!front[i]) {
      wall(ghostBack, i, baseZ, top);
      wall(bandBack, i, z0, z1);
      continue;
    }
    wall(bandFront, i, z0, z1);
    wall(edges, i, baseZ, top);
    if (lv > 0) {
      if (z0 > baseZ) wall(ghostFront, i, baseZ, z0);
      if (z1 < top) wall(ghostFront, i, z1, top);
    } else {
      wall(ghostFront, i, baseZ, top);
    }
    for (var k = 1; k < floors; k++) {
      final z = baseZ + fh * k;
      line(floorLines, at(i, z), at(j, z));
    }
    if (under > 0) {
      wall(underFront, i, bottom, baseZ);
      line(underEdges, at(i, bottom), at(j, bottom));
      for (final v in [i, j]) {
        if (dashedPosts.add(v)) line(underEdges, at(v, bottom), at(v, baseZ));
      }
    }
  }

  return FloorFocusShape(
    flat: false,
    z0: z0,
    z1: z1,
    frontWalls: frontCount,
    ghostBack: ghostBack,
    ghostFront: ghostFront,
    edges: edges,
    roof: plateAt(top),
    plate: plateAt(z0),
    ceiling: plateAt(z1),
    bandBack: bandBack,
    bandFront: bandFront,
    floorLines: floorLines,
    underPlate: under > 0 ? plateAt(bottom) : Path(),
    underFront: underFront,
    underEdges: underEdges,
  );
}
