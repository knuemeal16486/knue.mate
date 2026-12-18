// retrace_register.dart · retrace_campus.dart가 같이 쓰는 것.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

const kHiDir = 'tool/mapsrc/hires';

/// 캡처의 눈금 막대로 어림한 배율(m/px). 등록이 ±15% 안에서 다시 찾는다.
const kHiScaleGuess = <String, double>{
  'h1_south.png': 0.262,
  'h2_core.png': 0.215,
  'h3_northcore.png': 0.215,
  'h4_nw.png': 0.215,
  'h5_north.png': 0.215,
  'h6_hamin.png': 0.137,
  'h7_west.png': 0.215,
  'h8_dorm.jpg': 0.128,
};

const kInvalid = 0, kOther = 1, kBlue = 2, kFill = 3, kLine = 4, kPave = 5, kText = 6;

/// 고해상도 캡처 한 장을 픽셀마다 분류해 둔 것.
///
/// 아이패드 네이버지도 앱의 색(웹 캡처와 다르다):
///   216,226,239  학교용지 바탕
///   245,247,250  건물·운동시설 채움
///   230,236,243  건물 외곽선·지붕 칸막이 선
///   248,247,244  포장면   249,249,249  도로
class HiShot {
  final int w, h;
  final Uint8List cls;
  HiShot(this.w, this.h, this.cls);

  static HiShot load(String name) {
    final im = img.decodeImage(File('$kHiDir/$name').readAsBytesSync())!;
    final w = im.width, h = im.height;
    final cls = Uint8List(w * h);
    final jpg = name.endsWith('.jpg');
    final k = w / 2000; // 화면 요소 자리는 2000px 폭 기준으로 적는다
    for (var y = 0; y < h; y++) {
      final dy = y / k;
      for (var x = 0; x < w; x++) {
        final dx = x / k;
        // 검색창·분류 칩, 오른쪽 단추, 아래 탭·로고·눈금
        if (dy < 135 || (dx > 1890 && dy < 360) || (dx < 700 && dy > 1375) || (dx > 1810 && dy > 1385)) {
          continue;
        }
        final p = im.getPixel(x, y);
        final r = p.r.toInt(), g = p.g.toInt(), b = p.b.toInt();
        if (r > 180 && g < 120 && b < 120) continue; // 손으로 그린 빨간 표시
        final t = jpg ? 5 : 3;
        if ((r - 216).abs() <= t + 2 && (g - 226).abs() <= t + 2 && (b - 239).abs() <= t + 2) {
          cls[y * w + x] = kBlue;
        } else if ((r - 245).abs() <= t && (g - 247).abs() <= t && (b - 250).abs() <= t && b - r >= 2) {
          cls[y * w + x] = kFill;
        } else if ((r - 230).abs() <= t + 1 && (g - 236).abs() <= t + 1 && (b - 243).abs() <= t + 1) {
          cls[y * w + x] = kLine;
        } else if (r >= 243 && g >= 243 && b >= 240 && (r - b).abs() <= 6) {
          cls[y * w + x] = kPave; // 포장면·도로(밝은 무채색)
        } else {
          // 이름표 글씨(짙은 남색)·아이콘(주황 등)은 따로 적는다 — 잔디(212,227,194)는 아니다
          cls[y * w + x] = r < 200 || b < 170 ? kText : kOther;
        }
      }
    }
    if (jpg) _eraseNearRed(im, cls);
    return HiShot(w, h, cls);
  }

  /// 빨간 표시는 JPEG에서 둘레로 번진다 — 둘레 6px도 못 쓰는 자리로 친다.
  static void _eraseNearRed(img.Image im, Uint8List cls) {
    final w = im.width, h = im.height;
    final red = <int>[];
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = im.getPixel(x, y);
        if (p.r > 180 && p.g < 150 && p.b < 150 && p.r - p.g > 60) red.add(y * w + x);
      }
    }
    for (final i in red) {
      final x = i % w, y = i ~/ w;
      for (var yy = math.max(0, y - 6); yy <= math.min(h - 1, y + 6); yy++) {
        for (var xx = math.max(0, x - 6); xx <= math.min(w - 1, x + 6); xx++) {
          cls[yy * w + xx] = kInvalid;
        }
      }
    }
  }
}

/// 옛 캡처 3장을 합친 파란 바탕(0.5m 격자). 0 = 안 덮음, 1 = 다른 색, 2 = 파란 바탕.
/// 겹치는 곳은 trace_map과 같이 **더 안쪽으로 찍힌 캡처**가 이긴다.
class OldBlue {
  static const res = 0.5, ox = -320.0, oy = -752.0;
  static const gw = 2604, gh = 2912;
  static const wM = gw * res, hM = gh * res;
  final Uint8List bits;

  /// 그 칸을 가져간 캡처(1 core · 2 north · 3 south). 캡처끼리 몇 m 어긋나 있어서
  /// 새 캡처는 **옛 캡처마다 따로** 맞춘다.
  final Uint8List owner;
  static const kOwners = ['', 'core', 'north', 'south'];
  OldBlue(this.bits, this.owner);

  static OldBlue load() {
    // trace_map.dart의 kShots와 같은 값. north만 배율이 다르다(2026-12-18에 바로잡음).
    const shots = {
      'core.jpg': [-201.2, -215.0, 9, 0.619],
      'north.png': [-309.75, -742.75, 9, 0.67925],
      'south.png': [-116.8, 163.5, 9, 0.619],
    };
    final bits = Uint8List(gw * gh);
    final owner = Uint8List(gw * gh);
    final best = Uint16List(gw * gh);
    shots.forEach((f, c) {
      final id = kOwners.indexOf(f.split('.').first);
      final im = img.decodeImage(File('tool/mapsrc/$f').readAsBytesSync())!;
      for (var j = 0; j < gh; j++) {
        final py = ((oy + j * res - c[1]) / c[3]).round();
        if (py < 0 || py >= im.height) continue;
        for (var i = 0; i < gw; i++) {
          final px = ((ox + i * res - c[0]) / c[3]).round();
          if (px < 0 || px >= im.width) continue;
          final sc = math.min(math.min(px, im.width - 1 - px), math.min(py, im.height - 1 - py)) + 1;
          if (sc <= best[j * gw + i]) continue;
          best[j * gw + i] = sc;
          final p = im.getPixel(px, py);
          final t = c[2].toInt();
          final blue =
              (p.r.toInt() - 212).abs() <= t && (p.g.toInt() - 224).abs() <= t && (p.b.toInt() - 240).abs() <= t;
          bits[j * gw + i] = blue ? 2 : 1;
          owner[j * gw + i] = id;
        }
      }
    });
    return OldBlue(bits, owner);
  }
}
