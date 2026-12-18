// 고해상도 캡처(tool/mapsrc/hires/, 저장소에 없음)를 월드 좌표에 맞춘다.
//
//   dart run tool/retrace_register.dart [파일 이름 일부]
//
// 기준은 예전 캡처 3장(core·north·south)의 학교용지 파란 바탕이다 — 에셋의
// 포장면·주차칸이 거기서 나왔으니, 같은 틀에 맞아야 새 건물이 길과 어긋나지 않는다.
// 배율·평행이동을 거칠게 → 잘게 찾아 `retrace_campus.dart`의 kHiShots에 적을 값을 찍는다.
import 'dart:io';
import 'retrace_lib.dart';

void main(List<String> args) {
  final old = OldBlue.load();
  final only0 = args.length > 1 ? OldBlue.kOwners.indexOf(args[1]) : 0; // 진단용: 그 옛 캡처에만 맞춘다
  for (final e in kHiScaleGuess.entries) {
    if (args.isNotEmpty && !e.key.contains(args[0])) continue;
    final shot = HiShot.load(e.key);
    final sw = Stopwatch()..start();
    // 1) 거칠게: 6m 격자, 전 범위
    var best = <double>[-1, 0, 0, 0];
    final cands = <List<double>>[];
    for (var k = -15; k <= 15; k++) {
      final s = e.value * (1 + k * 0.01);
      final wM = shot.w * s, hM = shot.h * s;
      var top = <double>[-1, 0, 0, 0];
      for (var ty = OldBlue.oy - hM * 0.3; ty + hM * 0.7 < OldBlue.oy + OldBlue.hM; ty += 6) {
        for (var tx = OldBlue.ox - wM * 0.3; tx + wM * 0.7 < OldBlue.ox + OldBlue.wM; tx += 6) {
          final sc = score(shot, old, s, tx, ty, 6, only: only0);
          if (sc > top[0]) top = [sc, s, tx, ty];
        }
      }
      cands.add(top);
      if (top[0] > best[0]) best = top;
    }
    cands.sort((a, b) => b[0].compareTo(a[0]));
    stdout.writeln(
      '${e.key} 거친 후보: '
      '${cands.take(3).map((c) => c.map((v) => v.toStringAsFixed(3)).join(" ")).join(" | ")}',
    );
    // 2) 잘게
    for (final st in const [
      // 격자, 이동 범위, 이동 간격, 배율 범위, 배율 간격
      [2.0, 8.0, 1.0, 0.012, 0.002],
      [1.0, 1.5, 0.25, 0.003, 0.0005],
      [0.5, 0.5, 0.125, 0.001, 0.0002],
    ]) {
      final c0 = List<double>.from(best);
      for (var ds = -st[3]; ds <= st[3] + 1e-9; ds += st[4]) {
        final s = c0[1] * (1 + ds);
        for (var dy = -st[1]; dy <= st[1] + 1e-9; dy += st[2]) {
          for (var dx = -st[1]; dx <= st[1] + 1e-9; dx += st[2]) {
            final sc = score(shot, old, s, c0[2] + dx, c0[3] + dy, st[0], only: only0);
            if (sc > best[0]) best = [sc, s, c0[2] + dx, c0[3] + dy];
          }
        }
      }
      best[0] = score(shot, old, best[1], best[2], best[3], st[0], only: only0);
    }
    stdout.writeln(
      "  '${e.key}': [${best[1].toStringAsFixed(5)}, "
      '${best[2].toStringAsFixed(2)}, ${best[3].toStringAsFixed(2)}],'
      '  // 일치 ${(best[0] * 100).toStringAsFixed(1)}%  ${sw.elapsed.inSeconds}s',
    );
    // 3) 옛 캡처마다 따로 — 캡처 사이가 몇 m 어긋나 있고 배율도 조금 다르다.
    for (var k = 1; k <= 3; k++) {
      var b = <double>[score(shot, old, best[1], best[2], best[3], 2, only: k), best[1], best[2], best[3]];
      if (b[0] <= 0) continue;
      for (final st in const [
        [2.0, 10.0, 1.0, 0.03, 0.003],
        [1.0, 1.5, 0.25, 0.004, 0.0005],
        [0.5, 0.5, 0.125, 0.001, 0.0002],
      ]) {
        final c0 = List<double>.from(b);
        b[0] = -1;
        // 배율을 바꾸면 캡처 한가운데가 제자리에 있도록 원점을 같이 옮긴다
        final cx = c0[2] + shot.w * c0[1] / 2, cy = c0[3] + shot.h * c0[1] / 2;
        for (var ds = -st[3]; ds <= st[3] + 1e-9; ds += st[4]) {
          final s = c0[1] * (1 + ds);
          final bx = cx - shot.w * s / 2, by = cy - shot.h * s / 2;
          for (var dy = -st[1]; dy <= st[1] + 1e-9; dy += st[2]) {
            for (var dx = -st[1]; dx <= st[1] + 1e-9; dx += st[2]) {
              final sc = score(shot, old, s, bx + dx, by + dy, st[0], only: k);
              if (sc > b[0]) b = [sc, s, bx + dx, by + dy];
            }
          }
        }
      }
      stdout.writeln(
        "    '${OldBlue.kOwners[k]}': [${b[1].toStringAsFixed(5)}, ${b[2].toStringAsFixed(2)}, "
        '${b[3].toStringAsFixed(2)}],  // 일치 ${(b[0] * 100).toStringAsFixed(1)}%',
      );
    }
  }
}

/// (배율, 원점)으로 놓았을 때 새 캡처와 옛 캡처의 파란 바탕이 일치하는 비율.
double score(HiShot shot, OldBlue old, double s, double tx, double ty, double c, {int only = 0}) {
  var agree = 0, n = 0, total = 0;
  final stepPx = c / s;
  for (var py = stepPx / 2; py < shot.h; py += stepPx) {
    final yi = py.toInt();
    final wy = ty + py * s;
    final oj = ((wy - OldBlue.oy) / OldBlue.res).toInt();
    for (var px = stepPx / 2; px < shot.w; px += stepPx) {
      final v = shot.cls[yi * shot.w + px.toInt()];
      if (v == kInvalid) continue;
      total++;
      if (oj < 0 || oj >= OldBlue.gh) continue;
      final oi = ((tx + px * s - OldBlue.ox) / OldBlue.res).toInt();
      if (oi < 0 || oi >= OldBlue.gw) continue;
      final o = old.bits[oj * OldBlue.gw + oi];
      if (o == 0) continue; // 옛 캡처가 안 덮은 곳
      if (only != 0 && old.owner[oj * OldBlue.gw + oi] != only) continue;
      n++;
      if ((v == kBlue) == (o == 2)) agree++;
    }
  }
  if (only != 0 ? n < 1500 * (1 / c) * (1 / c) : (n < total * 0.6 || n < 200)) return 0;
  return agree / n;
}
