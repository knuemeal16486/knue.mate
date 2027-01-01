/// 걸어서 가는 가장 짧은 길. 순수 함수 — 화면·네트워크 없음.
///
/// 길은 지도에 그리는 것과 같은 자료다: OSM 도로·보행로·계단(`campus_roads.json`)과
/// 캡처에서 뽑은 샛길(`campus_traced.json`의 `paths`). 좌표는 앱 지도 월드(m).
library;

import 'dart:collection';
import 'dart:ui' show Offset;

/// OSM에 빠진 길 세 토막. 없으면 원룸촌까지 많게는 두 배로 돌아간다. 네이버
/// 캡처(`tool/mapsrc/core.jpg`)에서 교내 샛길이 원룸촌 경계까지 오고 마을 골목이
/// 바로 앞에서 끝나는 것, 교원빌라 골목이 월탄1길에 닿는 것을 보고 이었다(2027-01-01).
const List<List<Offset>> kWalkLinks = [
  // 청운길 쪽 샛길 끝 ↔ 월탄3길 끝(실제로 다니는 길, 사용자 확인)
  [Offset(202.2, -60.6), Offset(192.9, -40.6)],
  // 대학본부 쪽 샛길 ↔ 나무 계단(곧다, 사용자 확인) ↔ 자연빌·가온빌 사이 골목 ↔ 월탄3길.
  // 계단 자리는 3D 지도의 STAIR(assets/map3d/index.html)와 같다
  [Offset(177.2, 101.8), Offset(170, 96.2), Offset(141.9, 96.1), Offset(101, 98), Offset(106, 123)],
  // 월탄1길 ↔ 교원빌라 골목(실제로 다니는 길, 사용자 확인)
  [
    Offset(-20.6, -15.5), Offset(-18.2, -1.4), Offset(-23.8, 7.8), Offset(-39.2, 14), //
    Offset(-41.9, 19.2), Offset(-41.9, 54.3), Offset(-37.2, 60), Offset(-17.6, 60.5),
  ],
];

class WalkRoute {
  /// 출발점부터 도착점까지. 길 밖(건물 벽에서 길까지)은 곧은 선이다.
  final List<Offset> points;
  final double meters;
  const WalkRoute(this.points, this.meters);
}

/// 길에서 [gap]m 떨어진 [from]이 길의 [edge] 위 [t](0~1) 자리로 나온 것.
typedef _Reach = ({int edge, double t, double gap, Offset from, Offset on});

class WalkNet {
  final List<Offset> _nodes;
  final List<(int, int, double)> _edges;
  final List<List<(int, double)>> _next;

  /// 이어지지 않은 외딴 토막을 빼고 남은 길이의 비율.
  final double connected;

  WalkNet._(this._nodes, this._edges, this._next, this.connected);

  /// 길 밖으로 걷는 것은 조금 멀게 쳐서, 되도록 길을 따라가게 한다.
  static const double _offRoad = 1.5;

  /// 가까운 길에서 이만큼까지 더 먼 길도 나갈 곳으로 본다(건물 앞뒤의 길).
  static const double _alternatives = 25;

  /// 길에서 이보다 멀면 길을 찾지 않는다.
  static const double _tooFar = 200;

  /// 이만큼 가까우면 길로 돌아가지 않고 곧장 간다.
  static const double _direct = 30;

  /// [join]m 안에서 끊긴 길 끝은 이어진 것으로 본다. 샛길은 캡처에서 뽑아
  /// OSM 도로 가운데 선까지 닿지 않는다.
  factory WalkNet(Iterable<List<Offset>> lines, {double join = 8}) {
    final segs = <(int, Offset, Offset)>[];
    final ends = <(int, Offset)>[];
    var line = 0;
    for (final l in lines) {
      if (l.length < 2) continue;
      for (var i = 1; i < l.length; i++) {
        if (l[i] != l[i - 1]) segs.add((line, l[i - 1], l[i]));
      }
      ends
        ..add((line, l.first))
        ..add((line, l.last));
      line++;
    }
    final cuts = [for (final _ in segs) <double>[0, 1]];
    final joins = <(Offset, Offset)>[];
    Offset on(int s, double t) => Offset.lerp(segs[s].$2, segs[s].$3, t)!;

    // 서로 가로지르는 곳
    for (var i = 0; i < segs.length; i++) {
      final (_, a, b) = segs[i];
      for (var j = 0; j < i; j++) {
        final (_, c, d) = segs[j];
        if ((a.dx > b.dx ? a.dx : b.dx) < (c.dx < d.dx ? c.dx : d.dx) ||
            (c.dx > d.dx ? c.dx : d.dx) < (a.dx < b.dx ? a.dx : b.dx) ||
            (a.dy > b.dy ? a.dy : b.dy) < (c.dy < d.dy ? c.dy : d.dy) ||
            (c.dy > d.dy ? c.dy : d.dy) < (a.dy < b.dy ? a.dy : b.dy)) {
          continue;
        }
        final r = b - a, s = d - c, o = c - a;
        final det = r.dx * s.dy - r.dy * s.dx;
        if (det.abs() < 1e-9) continue;
        final u = (o.dx * s.dy - o.dy * s.dx) / det;
        final v = (o.dx * r.dy - o.dy * r.dx) / det;
        if (u < 0 || u > 1 || v < 0 || v > 1) continue;
        cuts[i].add(u);
        cuts[j].add(v);
        joins.add((on(i, u), on(j, v)));
      }
    }
    // 다른 길에 닿거나 닿을 듯 끝난 곳
    for (final (own, e) in ends) {
      final best = <int, (double, int, double)>{};
      for (var j = 0; j < segs.length; j++) {
        final (l, a, b) = segs[j];
        if (l == own) continue;
        final t = _foot(e, a, b), d = (on(j, t) - e).distance;
        if (d <= join && d < (best[l]?.$1 ?? double.infinity)) best[l] = (d, j, t);
      }
      for (final (_, j, t) in best.values) {
        cuts[j].add(t);
        joins.add((e, on(j, t)));
      }
    }

    final ids = <(int, int), int>{};
    final nodes = <Offset>[];
    int id(Offset p) => ids.putIfAbsent(((p.dx * 2).round(), (p.dy * 2).round()), () {
      nodes.add(p);
      return nodes.length - 1;
    });
    final edges = <(int, int, double)>[];
    void link(Offset p, Offset q) {
      final a = id(p), b = id(q);
      if (a != b) edges.add((a, b, (nodes[a] - nodes[b]).distance));
    }

    for (var s = 0; s < segs.length; s++) {
      final c = cuts[s]..sort();
      for (var i = 1; i < c.length; i++) {
        link(on(s, c[i - 1]), on(s, c[i]));
      }
    }
    for (final (p, q) in joins) {
      link(p, q);
    }

    // 가장 큰 덩어리만 남긴다. 외딴 토막에 붙으면 길이 없다고 나온다.
    final group = List<int>.generate(nodes.length, (i) => i);
    int root(int i) {
      while (group[i] != i) {
        i = group[i] = group[group[i]];
      }
      return i;
    }

    for (final (a, b, _) in edges) {
      group[root(a)] = root(b);
    }
    final size = <int, double>{};
    for (final (a, _, d) in edges) {
      size.update(root(a), (v) => v + d, ifAbsent: () => d);
    }
    final all = size.values.fold(0.0, (a, b) => a + b);
    final main = size.entries.fold<MapEntry<int, double>?>(
      null,
      (m, e) => m == null || e.value > m.value ? e : m,
    );
    final kept = [
      for (final e in edges)
        if (root(e.$1) == main?.key) e,
    ];
    final next = [for (final _ in nodes) <(int, double)>[]];
    for (final (a, b, d) in kept) {
      next[a].add((b, d));
      next[b].add((a, d));
    }
    return WalkNet._(nodes, kept, next, all == 0 ? 0 : main!.value / all);
  }

  /// [from]에서 [to]까지. 건물은 윤곽의 점을 여러 개 넘기면 가장 가까운 쪽으로
  /// 드나든다(출입구 자료가 없다). 길에서 너무 멀면 null.
  WalkRoute? route(List<Offset> from, List<Offset> to) {
    if (from.isEmpty || to.isEmpty) return null;
    var near = (from.first, to.first);
    for (final a in from) {
      for (final b in to) {
        if ((a - b).distance < (near.$1 - near.$2).distance) near = (a, b);
      }
    }
    final gap = (near.$1 - near.$2).distance;
    if (gap <= _direct) return WalkRoute([near.$1, near.$2], gap);

    final starts = _reach(from), goals = _reach(to);
    if (starts.isEmpty || goals.isEmpty) return null;
    final cost = List.filled(_nodes.length, double.infinity);
    final prev = List.filled(_nodes.length, -1); // 음수면 -1-출발 자리
    final queue = SplayTreeSet<(double, int)>((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    void relax(int n, double c, int via) {
      if (c >= cost[n]) return;
      queue.remove((cost[n], n));
      cost[n] = c;
      prev[n] = via;
      queue.add((c, n));
    }

    for (final (i, s) in starts.indexed) {
      final (a, b, d) = _edges[s.edge];
      relax(a, s.gap * _offRoad + s.t * d, -1 - i);
      relax(b, s.gap * _offRoad + (1 - s.t) * d, -1 - i);
    }
    while (queue.isNotEmpty) {
      final top = queue.first;
      queue.remove(top);
      for (final (n, d) in _next[top.$2]) {
        relax(n, top.$1 + d, top.$2);
      }
    }

    var best = double.infinity;
    late _Reach goal;
    _Reach? same;
    var last = -1;
    for (final g in goals) {
      final (a, b, d) = _edges[g.edge];
      for (final (n, along) in [(a, g.t * d), (b, (1 - g.t) * d)]) {
        final c = cost[n] + along + g.gap * _offRoad;
        if (c < best) (best, goal, same, last) = (c, g, null, n);
      }
      for (final s in starts) {
        if (s.edge != g.edge) continue;
        final c = (s.gap + g.gap) * _offRoad + (s.t - g.t).abs() * d;
        if (c < best) (best, goal, same, last) = (c, g, s, -1);
      }
    }
    if (best == double.infinity) return null;
    final back = [goal.from, goal.on];
    var start = same;
    while (start == null) {
      back.add(_nodes[last]);
      last = prev[last];
      if (last < 0) start = starts[-1 - last];
    }
    back
      ..add(start.on)
      ..add(start.from);
    final points = <Offset>[];
    var meters = 0.0;
    for (final p in back.reversed) {
      if (points.isNotEmpty) {
        final d = (p - points.last).distance;
        if (d < 0.05) continue;
        meters += d;
      }
      points.add(p);
    }
    return WalkRoute(points, meters);
  }

  List<_Reach> _reach(List<Offset> from) {
    final all = <_Reach>[];
    var least = double.infinity;
    for (var e = 0; e < _edges.length; e++) {
      final (i, j, _) = _edges[e];
      final a = _nodes[i], b = _nodes[j];
      _Reach? best;
      for (final p in from) {
        final t = _foot(p, a, b), q = Offset.lerp(a, b, t)!, d = (q - p).distance;
        if (d < (best?.gap ?? double.infinity)) {
          best = (edge: e, t: t, gap: d, from: p, on: q);
        }
      }
      all.add(best!);
      if (best.gap < least) least = best.gap;
    }
    if (least > _tooFar) return const [];
    return [
      for (final r in all)
        if (r.gap <= least + _alternatives) r,
    ];
  }

  /// 점 [p]에서 가장 가까운 선분 위 자리(0~1).
  static double _foot(Offset p, Offset a, Offset b) {
    final d = b - a, l = d.distanceSquared;
    if (l == 0) return 0;
    final q = p - a;
    return ((q.dx * d.dx + q.dy * d.dy) / l).clamp(0.0, 1.0);
  }
}
