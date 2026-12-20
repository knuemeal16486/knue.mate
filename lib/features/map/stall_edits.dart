import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../../housing_iso.dart' show GroundBox;

// 개발자 모드에서 고치는 주차칸 사다리 띠(2026-12-20).
//
// 에셋의 띠(`stallStrips`, 캡처에서 자동으로 뽑은 226개)는 그대로 두고, 고친 것만
// Firestore `housing_landmarks`에 문서 하나씩 쌓는다:
//   - 추가: {kind: 'stallAdd', c: [x, y], l, w, a}   — 새 띠(월드 좌표, m·라디안)
//   - 숨김: {kind: 'stallHide', c: [x, y]}            — 그 자리 에셋 띠를 안 그린다
// 위치 표시와 같은 컬렉션이라 보안 규칙·판 번호·학생 기기 읽기 경로를 그대로 탄다.
// 옛 버전은 모르는 kind를 건너뛰므로(HousingLandmark.fromMap) 깨지지 않는다.

/// 주차칸 띠 수정 한 건.
class StallEdit {
  final String id;

  /// 추가한 띠. null이면 숨김.
  final GroundBox? added;

  /// 숨길 에셋 띠의 중심.
  final Offset? hiddenAt;

  const StallEdit.add(this.id, GroundBox box)
      : added = box,
        hiddenAt = null;

  const StallEdit.hide(this.id, Offset at)
      : added = null,
        hiddenAt = at;

  static const String addKind = 'stallAdd';
  static const String hideKind = 'stallHide';

  /// Firestore 문서 → 수정. 모르는 kind나 망가진 값이면 null. 순수 함수 — 테스트 대상.
  static StallEdit? fromMap(String id, Map<String, dynamic> d) {
    final c = d['c'];
    if (c is! List || c.length != 2 || c[0] is! num || c[1] is! num) return null;
    final at = Offset((c[0] as num).toDouble(), (c[1] as num).toDouble());
    if (!at.dx.isFinite || !at.dy.isFinite) return null;
    switch (d['kind']) {
      case hideKind:
        return StallEdit.hide(id, at);
      case addKind:
        final l = d['l'], w = d['w'], a = d['a'];
        if (l is! num || w is! num || a is! num) return null;
        if (l <= 0 || w <= 0 || l > kStallMaxLength || w > kStallMaxWidth) {
          return null;
        }
        return StallEdit.add(
          id,
          GroundBox(at, l.toDouble(), w.toDouble(), a.toDouble()),
        );
    }
    return null;
  }

  Map<String, dynamic> toFirestore() {
    final b = added;
    if (b == null) {
      return {
        'kind': hideKind,
        'c': [_r2(hiddenAt!.dx), _r2(hiddenAt!.dy)],
      };
    }
    return {
      'kind': addKind,
      'c': [_r2(b.center.dx), _r2(b.center.dy)],
      'l': _r2(b.length),
      'w': _r2(b.width),
      'a': (b.angle * 10000).roundToDouble() / 10000,
    };
  }

  static double _r2(double v) => (v * 100).roundToDouble() / 100;
}

/// 띠 하나의 최대 길이·폭(m). 잘못 찍어 지도를 덮는 띠를 막는다.
const double kStallMaxLength = 200;
const double kStallMaxWidth = 20;

/// 새 띠의 기본 폭(m) — 주차칸 한 줄 깊이. 에셋 띠는 4.8~6.2m다.
const double kStallDefaultWidth = 5.0;

/// 너무 짧은 띠는 만들지 않는다(가로대 2.5m 간격이라 두 칸은 돼야 보인다).
const double kStallMinLength = 5.0;

/// 숨김 문서의 중심과 에셋 띠의 중심이 이만큼 안이면 같은 띠로 본다(m).
/// 에셋을 다시 뽑아 띠가 조금 움직여도 숨김이 이어지게 넉넉히 둔다.
const double kStallHideMatch = 1.5;

/// 에셋 띠에 수정을 입힌 결과. 숨긴 자리의 에셋 띠를 빼고 추가한 띠를 붙인다.
/// 순수 함수 — 테스트 대상.
List<GroundBox> applyStallEdits(List<GroundBox> asset, List<StallEdit> edits) {
  if (edits.isEmpty) return asset;
  final hidden = [
    for (final e in edits)
      if (e.hiddenAt case final at?) at,
  ];
  return [
    for (final b in asset)
      if (!hidden.any((h) => (h - b.center).distance <= kStallHideMatch)) b,
    for (final e in edits)
      if (e.added case final b?) b,
  ];
}

/// 두 점을 잇는 띠(가운데 선 = a→b). 너무 짧으면 null. 순수 함수 — 테스트 대상.
GroundBox? stallFromLine(Offset a, Offset b, {double width = kStallDefaultWidth}) {
  final d = b - a;
  final len = d.distance;
  if (len < kStallMinLength || len > kStallMaxLength) return null;
  var ang = math.atan2(d.dy, d.dx);
  // 에셋과 같이 -π/2..π/2로 맞춘다(띠는 앞뒤가 없다).
  if (ang > math.pi / 2) ang -= math.pi;
  if (ang < -math.pi / 2) ang += math.pi;
  return GroundBox((a + b) / 2, len, width, ang);
}

/// [world]를 덮는 띠 중 가장 가까운 것의 번호. 없으면 null. 순수 함수 — 테스트 대상.
///
/// 손가락으로 누르므로 [margin]m만큼 넉넉히 본다. 여럿이 걸리면 중심선(긴 변
/// 방향 축)에 가장 가까운 것.
int? stallStripAt(List<GroundBox> strips, Offset world, {double margin = 1.5}) {
  int? best;
  var bestD = double.infinity;
  for (var i = 0; i < strips.length; i++) {
    final b = strips[i];
    if (!b.contains(world, margin: margin)) continue;
    final c = math.cos(b.angle), s = math.sin(b.angle);
    final dx = world.dx - b.center.dx, dy = world.dy - b.center.dy;
    final v = (-dx * s + dy * c).abs();
    if (v < bestD) {
      bestD = v;
      best = i;
    }
  }
  return best;
}

/// [box]가 추가한 띠라면 그 수정 문서. 에셋 띠면 null. 순수 함수 — 테스트 대상.
StallEdit? addedEditOf(List<StallEdit> edits, GroundBox box) {
  for (final e in edits) {
    final b = e.added;
    if (b != null &&
        (b.center - box.center).distance < 0.01 &&
        (b.length - box.length).abs() < 0.01 &&
        (b.angle - box.angle).abs() < 1e-6) {
      return e;
    }
  }
  return null;
}
