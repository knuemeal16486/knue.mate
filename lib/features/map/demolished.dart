// 헐린 건물 자리 — 캡처(네이버 지도)에는 아직 남아 있는 건물의 바닥 자국을 지운다.
//
// 바닥 층(`pavementFull`·`stallStrips`)은 캡처에서 뜨므로, 헐린 건물이 캡처에
// 남아 있으면 그 자리가 포장면(크림색)과 가짜 주차칸으로 그려진다. 에셋을 고치면
// `trace_map` → `merge_ground_layers.py`로 다시 만들 때 되살아나므로, 여기 적어
// 두고 읽을 때·그릴 때 뺀다.
//
// 다정관 남쪽 옛 생활관 4동(2026-12-20, 사용자 확인 — "공사했는데 네이버 지도에는
// 반영이 안 됐다"). 윤곽은 north.png의 건물 색을 떠서 2.7m쯤 넓힌 것이다(가장자리에 남는 포장 띠까지)(월드 미터,
// 북쪽 구역 새 틀).
import 'dart:ui' show Offset;

import '../../campus_greenery.dart' show pointInPolygon;

const List<List<Offset>> kDemolishedFootprints = [
  // 오른쪽 위
  [
    Offset(476.1, -386.5),
    Offset(474.8, -384.4),
    Offset(475.1, -371.3),
    Offset(477.7, -369.2),
    Offset(484.8, -369.2),
    Offset(493.1, -374.7),
    Offset(502.5, -373.3),
    Offset(511.6, -378.5),
    Offset(525.8, -388.5),
    Offset(526.3, -395.5),
    Offset(521.1, -402.7),
    Offset(514.3, -403.1),
    Offset(504.4, -397.2),
    Offset(501.1, -399.0),
    Offset(494.1, -398.8),
  ],
  // 오른쪽 아래
  [
    Offset(503.0, -337.9),
    Offset(507.5, -331.5),
    Offset(514.7, -331.2),
    Offset(533.1, -343.5),
    Offset(534.5, -345.8),
    Offset(534.3, -353.9),
    Offset(544.6, -361.6),
    Offset(544.6, -368.6),
    Offset(541.2, -373.8),
    Offset(538.5, -375.9),
    Offset(532.2, -375.7),
    Offset(511.6, -361.6),
    Offset(510.2, -359.5),
    Offset(510.0, -351.9),
    Offset(502.2, -345.7),
  ],
  // 왼쪽 위
  [
    Offset(419.7, -338.9),
    Offset(418.4, -336.8),
    Offset(419.0, -330.1),
    Offset(423.7, -326.5),
    Offset(430.2, -326.4),
    Offset(455.9, -343.1),
    Offset(459.0, -346.6),
    Offset(459.5, -353.5),
    Offset(472.4, -362.5),
    Offset(472.7, -368.7),
    Offset(470.9, -374.1),
    Offset(468.9, -375.2),
    Offset(462.9, -375.1),
    Offset(445.4, -363.9),
    Offset(437.2, -357.8),
    Offset(436.4, -350.3),
  ],
  // 왼쪽 아래
  [
    Offset(441.1, -301.2),
    Offset(442.9, -296.8),
    Offset(450.2, -296.6),
    Offset(465.1, -306.6),
    Offset(474.9, -306.5),
    Offset(497.2, -321.9),
    Offset(497.4, -335.3),
    Offset(489.9, -336.5),
    Offset(476.2, -327.7),
    Offset(467.2, -327.9),
    Offset(441.0, -309.9),
  ],
];

/// 주차칸 띠 하나가 헐린 건물 자리에서 잘못 읽은 것인지.
///
/// 가운데가 자리 안이고 네 모서리 중 셋 이상이 자리 안(1.5m 여유)이면 건물의
/// 칸막이 선을 주차칸으로 읽은 것이다. 자리를 가로질러 밖으로 뻗은 띠(손으로 넣은
/// 주차장)는 남긴다.
bool isOnDemolished(
  Offset center,
  List<Offset> corners, {
  List<List<Offset>> footprints = kDemolishedFootprints,
}) {
  for (final f in footprints) {
    if (!pointInPolygon(center, f)) continue;
    var inside = 0;
    for (final c in corners) {
      if (pointInPolygon(c, f) || _nearRing(c, f, 1.5)) inside++;
    }
    if (inside >= 3) return true;
  }
  return false;
}

bool _nearRing(Offset p, List<Offset> ring, double d) {
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[j], b = ring[i];
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    var t = len2 == 0
        ? 0.0
        : ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
    t = t.clamp(0.0, 1.0);
    if ((p - (a + ab * t)).distance <= d) return true;
  }
  return false;
}
