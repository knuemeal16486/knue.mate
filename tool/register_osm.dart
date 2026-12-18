// 옛 캡처(core·north·south)를 OSM 도로에 맞춰 배율·위치를 잰다.
//
//   dart run tool/register_osm.dart [파일 이름 일부]
//
// trace_map은 세 장이 같은 배율(0.619 m/px)이라고 보고 위치만 맞췄다. north.png는
// 실제로 다른 배율이라 북쪽 구역이 통째로 줄어들어 있었다(2026-12-18). 여기서는 배율도
// 풀어 놓고, 앱이 그리는 OSM 도로 중심선이 캡처의 길(포장면·흰 도로) 위에 가장 많이
// 얹히는 값을 찾는다. 길 옆 12m는 길이 아니어야 점수가 오른다 — 광장처럼 넓은
// 포장면에 아무 선이나 얹히는 걸 막는다.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

const kGuess = <String, List<double>>{
  // 배율, tx, ty (trace_map의 예전 값)
  'core.jpg': [0.619, -201.2, -215.0],
  'north.png': [0.619, -236.5, -712.5],
  'south.png': [0.619, -116.8, 163.5],
};

class Shot {
  final int w, h;
  final Uint8List road;
  Shot(this.w, this.h, this.road);

  static Shot load(String f) {
    final im = img.decodeImage(File('tool/mapsrc/$f').readAsBytesSync())!;
    final road = Uint8List(im.width * im.height);
    for (var y = 0; y < im.height; y++) {
      for (var x = 0; x < im.width; x++) {
        final p = im.getPixel(x, y);
        final r = p.r.toInt(), g = p.g.toInt(), b = p.b.toInt();
        final white = r >= 253 && g >= 253 && b >= 253; // 부지 밖 도로
        final pave = (r - 249).abs() <= 3 && (g - 247).abs() <= 3 && (b - 244).abs() <= 3 && r - b >= 3; // 부지 안 포장면
        if (white || pave) road[y * im.width + x] = 1;
      }
    }
    return Shot(im.width, im.height, road);
  }

  bool at(double px, double py) {
    final x = px.round(), y = py.round();
    return x >= 0 && y >= 0 && x < w && y < h && road[y * w + x] == 1;
  }

  bool inside(double px, double py) => px >= 0 && py >= 0 && px < w && py < h;
}

/// 도로 중심선 위의 점과, 그 양옆 12m 점. [x, y, nx, ny]
List<List<double>> roadSamples() {
  final roads = (jsonDecode(File('assets/housing/campus_roads.json').readAsStringSync())['roads'] as List);
  final out = <List<double>>[];
  for (final r in roads) {
    if (r['k'] == 'walk') continue; // 산책로는 캡처에 길로 안 찍힌 곳이 많다
    final pts = [
      for (final p in r['pts'] as List) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
    ];
    for (var i = 0; i + 1 < pts.length; i++) {
      final dx = pts[i + 1][0] - pts[i][0], dy = pts[i + 1][1] - pts[i][1];
      final len = math.sqrt(dx * dx + dy * dy);
      if (len < 1) continue;
      for (var d = 0.0; d < len; d += 4) {
        out.add([pts[i][0] + dx * d / len, pts[i][1] + dy * d / len, -dy / len, dx / len]);
      }
    }
  }
  return out;
}

double score(Shot s, List<List<double>> pts, double k, double tx, double ty) {
  var n = 0, on = 0, off = 0;
  for (final p in pts) {
    final px = (p[0] - tx) / k, py = (p[1] - ty) / k;
    if (!s.inside(px, py)) continue;
    n++;
    if (s.at(px, py)) on++;
    if (s.at((p[0] + p[2] * 12 - tx) / k, (p[1] + p[3] * 12 - ty) / k)) off++;
    if (s.at((p[0] - p[2] * 12 - tx) / k, (p[1] - p[3] * 12 - ty) / k)) off++;
  }
  return n < 200 ? -1 : (on - off * 0.5) / n;
}

void main(List<String> args) {
  final pts = roadSamples();
  for (final e in kGuess.entries) {
    if (args.isNotEmpty && !e.key.contains(args[0])) continue;
    final s = Shot.load(e.key);
    final g = e.value;
    final was = score(s, pts, g[0], g[1], g[2]);
    var best = [-1.0, 0.0, 0.0, 0.0];
    // 거칠게: 배율 0.5%씩, 위치 3m씩 ±90m
    for (var k = g[0] * 0.88; k <= g[0] * 1.16; k += g[0] * 0.005) {
      for (var ty = g[2] - 90; ty <= g[2] + 90; ty += 3) {
        for (var tx = g[1] - 90; tx <= g[1] + 90; tx += 3) {
          final sc = score(s, pts, k, tx, ty);
          if (sc > best[0]) best = [sc, k, tx, ty];
        }
      }
    }
    // 잘게: 배율 0.05%, 위치 0.5m
    final c = best;
    for (var k = c[1] - g[0] * 0.006; k <= c[1] + g[0] * 0.006; k += g[0] * 0.0005) {
      for (var ty = c[3] - 4; ty <= c[3] + 4; ty += 0.5) {
        for (var tx = c[2] - 4; tx <= c[2] + 4; tx += 0.5) {
          final sc = score(s, pts, k, tx, ty);
          if (sc > best[0]) best = [sc, k, tx, ty];
        }
      }
    }
    print('${e.key}: 예전 값 점수 ${was.toStringAsFixed(3)} → '
        '배율 ${best[1].toStringAsFixed(4)} tx ${best[2].toStringAsFixed(1)} ty ${best[3].toStringAsFixed(1)} '
        '점수 ${best[0].toStringAsFixed(3)}  (배율비 ${(best[1] / g[0]).toStringAsFixed(4)})');
  }
}
