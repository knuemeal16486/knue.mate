// 시간표 캡처(에브리타임식 주간 격자) 읽기 — 픽셀만 보고 요일·시각·상자를 찾는다(글자는 capture_text.dart). 순수 Dart.
//
// 읽는 것: 요일 칸(세로 회색 선), 시간 줄(왼쪽 시각 칸의 가로 회색 선), 색칠된 수업 상자.
// 못 읽는 것: 글자(과목 이름·강의실·시각 숫자) — 기기 글자 인식이 채우고(capture_text.dart) 사람이 확인한다.
// 같은 색(또는 아주 비슷한 옅은 색)으로 바로 붙은 두 수업은 한 상자로 읽힌다 — 글자 묶음으로 다시 가른다
// (splitBlocksByText).
import 'dart:math' as math;
import 'dart:typed_data';

import '../../building_data.dart';
import '../map/place_query.dart';
import 'timetable_model.dart';

/// 사진 속 네모(픽셀).
class CaptureRect {
  final int left, top, right, bottom;
  const CaptureRect(this.left, this.top, this.right, this.bottom);
  int get width => right - left;
  int get height => bottom - top;
  @override
  String toString() => 'CaptureRect($left, $top, $right, $bottom)';
}

/// 읽은 수업 상자 하나. 시각은 첫 줄 위 선부터 센 분(첫 줄 시각을 더해야 실제 시각).
class CaptureBlock {
  final int weekday; // 1(월)..7(일)
  final int startOffsetMin;
  final int endOffsetMin;
  final CaptureRect rect;
  final int color; // 0xFFRRGGBB
  const CaptureBlock({
    required this.weekday,
    required this.startOffsetMin,
    required this.endOffsetMin,
    required this.rect,
    required this.color,
  });
}

class CaptureReading {
  final int dayCount;

  /// 첫 줄의 시각 칸 — 화면이 이 부분을 잘라 보여 주고 사람이 숫자를 읽는다.
  final CaptureRect firstLabel;
  final int rows;
  final List<CaptureBlock> blocks;

  /// 시간 줄의 y(위에서부터, rows + 1개).
  final List<int> hourLines;
  const CaptureReading({
    required this.dayCount,
    required this.firstLabel,
    required this.rows,
    required this.blocks,
    required this.hourLines,
  });

  /// 줄마다의 시각 칸(k번째 = 첫 줄 시각 + k시의 숫자 자리).
  List<CaptureRect> get labelRows => [
    for (var k = 0; k + 1 < hourLines.length; k++)
      CaptureRect(firstLabel.left, hourLines[k], firstLabel.right, hourLines[k + 1]),
  ];

  /// 사진의 y를 첫 줄부터 센 분으로(5분 단위, 시간 줄 근처는 정각).
  int offsetMinAt(num y) => _toMin(hourLines, y);

  CaptureReading withBlocks(List<CaptureBlock> blocks) =>
      CaptureReading(dayCount: dayCount, firstLabel: firstLabel, rows: rows, blocks: blocks, hourLines: hourLines);
}

// 가장 가까운 시간 줄에 붙이고(테두리 몇 픽셀은 정각으로), 아니면 그 줄 사이를 5분 단위로 나눈다.
int _toMin(List<int> chain, num y) {
  var k = 0;
  while (k < chain.length - 2 && chain[k + 1] <= y) {
    k++;
  }
  final span = chain[k + 1] - chain[k];
  final f = (y - chain[k]) / span;
  if (f.abs() <= 0.1) return k * 60;
  if ((f - 1).abs() <= 0.1) return (k + 1) * 60;
  return k * 60 + (f * 60 / 5).round() * 5;
}

// 픽셀 종류. 에브리타임은 흰 바탕·옅은 회색 선이고, 상자는 테마에 따라 두 가지다:
// 아주 옅은 색 상자 + 짙은 회색 글자, 또는 진한 색 상자(#F08878 연어색·#E8C060 노랑) + 흰 글자.
const _white = 0, _line = 1, _tint = 2, _other = 3;

int _kind(int r, int g, int b) {
  final hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b));
  if (lo >= 246) return _white;
  // 옅은 상자 색(#F2E7E7 — 채도 11). JPEG 잡음을 견디도록 기준을 낮게 둔다.
  if (hi - lo <= 5 && hi >= 185 && hi <= 245) return _line;
  if (hi - lo >= 6 && lo >= 140) return _tint;
  // 진한 상자 색. 예전엔 이걸 상자로 안 봐서 흰 글자 둘레의 옅은 테두리만 상자로 잡혀,
  // 상자가 글자 줄마다 띠로 잘렸다(2026-12-19 사용자 캡처). 짙은 회색 글자는 채도가 낮아 여기 안 든다.
  if (hi - lo >= 30 && hi >= 90) return _tint;
  return _other;
}

/// 붙어 있는 값끼리 묶어 가운데 값을 낸다(두세 픽셀 두께의 선 → 한 줄).
List<int> _centers(List<int> xs, {int gap = 2}) {
  final out = <int>[];
  var start = -1, prev = -1;
  for (final x in xs) {
    if (start < 0) {
      start = prev = x;
    } else if (x - prev <= gap) {
      prev = x;
    } else {
      out.add((start + prev) ~/ 2);
      start = prev = x;
    }
  }
  if (start >= 0) out.add((start + prev) ~/ 2);
  return out;
}

/// [rgba]는 width×height×4 바이트(RGBA 순서). 시간표 격자를 못 찾으면 null.
CaptureReading? readTimetableCapture(int width, int height, Uint8List rgba) {
  if (width < 100 || height < 100 || rgba.length < width * height * 4) return null;
  int kindAt(int x, int y) {
    final i = (y * width + x) * 4;
    return _kind(rgba[i], rgba[i + 1], rgba[i + 2]);
  }

  // 1. 세로 선: 회색 픽셀이 다른 x보다 훨씬 많은 x. 왼쪽 칸에 수업이 있으면 그 상자가 선을 덮고,
  // 전체 화면 캡처는 격자가 사진의 일부라서 높이 대비 비율로는 못 잡는다. 가로 시간 줄은 모든 x에
  // 똑같이 더해지므로 가운데 값의 4배를 넘는 x만 남긴다.
  final counts = List<int>.filled(width, 0);
  for (var x = 0; x < width; x++) {
    var n = 0;
    for (var y = 0; y < height; y += 2) {
      if (kindAt(x, y) == _line) n++;
    }
    counts[x] = n;
  }
  final sorted = [...counts]..sort();
  final need = math.max(sorted[width ~/ 2] * 4, height * 0.03);
  final vx = [for (var x = 0; x < width; x++) if (counts[x] > need) x];
  final vLines = _centers(vx);
  if (vLines.length < 2) return null;

  // 2. 칸 나누기: 가장 넓은 칸의 70% 이상이 요일 칸. 오른쪽 끝에 선이 없으면 사진 끝까지.
  final bounds = [...vLines];
  var widest = 0;
  for (var i = 1; i < bounds.length; i++) {
    widest = math.max(widest, bounds[i] - bounds[i - 1]);
  }
  if (width - 1 - bounds.last >= widest * 0.7) bounds.add(width - 1);
  final days = <(int, int)>[];
  for (var i = 1; i < bounds.length; i++) {
    if (bounds[i] - bounds[i - 1] >= widest * 0.7) days.add((bounds[i - 1], bounds[i]));
  }
  if (days.length < 5 || days.length > 7) return null;
  // 상자 안을 훑을 자리가 없을 만큼 좁은 칸은 시간표가 아니다(촘촘한 줄무늬 그림).
  if (days.any((d) => d.$2 - d.$1 < 16)) return null;
  // 시각 칸: 첫 요일 칸 왼쪽.
  final labelRight = days.first.$1;
  final labelLeft = vLines.where((x) => x < labelRight - 4).fold<int>(0, (a, x) => math.max(a, x));
  if (labelRight - labelLeft < 8) return null;

  // 3. 가로 선: 시각 칸을 60% 넘게 가로지르는 y. 수업 상자가 요일 칸의 선을 덮어도 시각 칸엔 남는다.
  final hy = <int>[];
  final l0 = labelLeft + 3, l1 = labelRight - 3;
  for (var y = 0; y < height; y++) {
    var n = 0;
    for (var x = l0; x < l1; x++) {
      if (kindAt(x, y) == _line) n++;
    }
    if (n > (l1 - l0) * 0.6) hy.add(y);
  }
  final hLines = _centers(hy);
  if (hLines.length < 4) return null;
  // 같은 간격으로 이어진 가장 긴 사슬이 시간 줄이다(머리 줄·아래 빈 줄은 간격이 달라 빠진다).
  final diffs = [for (var i = 1; i < hLines.length; i++) hLines[i] - hLines[i - 1]]..sort();
  final rowH = diffs[diffs.length ~/ 2];
  if (rowH < 12) return null;
  var chain = <int>[];
  for (var i = 0; i < hLines.length; i++) {
    final c = [hLines[i]];
    for (var j = i + 1; j < hLines.length; j++) {
      final d = hLines[j] - c.last;
      if ((d - rowH).abs() <= rowH * 0.15) {
        c.add(hLines[j]);
      } else if (d > rowH * 1.15) {
        break;
      }
    }
    if (c.length > chain.length) chain = c;
  }
  if (chain.length < 4) return null;
  final top = chain.first, bottom = chain.last;
  final unit = (bottom - top) / (chain.length - 1); // 한 시간의 픽셀

  int toMin(num y) => _toMin(chain, y);

  // 4. 요일 칸마다 위에서 아래로 훑어 같은 색이 이어지는 구간을 상자로 잡는다.
  final blocks = <CaptureBlock>[];
  for (var d = 0; d < days.length; d++) {
    final x0 = days[d].$1 + 4, x1 = days[d].$2 - 4;
    int? runStart, runEnd;
    final colors = <int>[];
    // 색이 바뀐 줄들. 4줄 넘게 이어져야 다른 상자로 본다 — 글자 줄 하나에 색이 튀어도 끊지 않는다.
    final pending = <(int, int)>[];
    void close() {
      if (runStart != null && runEnd! - runStart! >= unit * 0.25) {
        blocks.add(
          CaptureBlock(
            weekday: d + 1,
            startOffsetMin: toMin(runStart!),
            endOffsetMin: toMin(runEnd! + 1),
            rect: CaptureRect(days[d].$1 + 1, runStart!, days[d].$2, runEnd! + 1),
            color: colors[colors.length ~/ 2],
          ),
        );
      }
      runStart = runEnd = null;
      colors.clear();
      pending.clear();
    }

    for (var y = top + 1; y < bottom; y++) {
      // 흰색과 상자 색만 센다 — 글자와 글자 가장자리(회색으로 읽힌다)는 뺀다. 굵은 과목 이름 줄에서도
      // 글자 사이 바탕은 상자 색이다. 줄의 색은 가장 많은 색(가장자리 픽셀에 끌려가지 않는다).
      final buckets = <int, List<int>>{}; // 거친 색 → [개수, r합, g합, b합]
      var tint = 0, background = 0, samples = 0;
      for (var x = x0; x < x1; x += 2) {
        samples++;
        final i = (y * width + x) * 4;
        final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
        final k = _kind(r, g, b);
        if (k == _other || k == _line) continue;
        background++;
        if (k != _tint) continue;
        tint++;
        final acc = buckets[((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)] ??= [0, 0, 0, 0];
        acc[0]++;
        acc[1] += r;
        acc[2] += g;
        acc[3] += b;
      }
      // 흰 글자 줄은 흰색이 많아도 상자 색이 30% 넘게 남는다 — 상자 밖 흰 바탕과 가른다.
      if (tint == 0 || tint < samples * 0.15 || (tint < background * 0.6 && tint < samples * 0.3)) {
        // 거의 글자뿐인 줄(좁은 칸을 꽉 채운 굵은 과목 이름)은 상자 안으로 보고 잇는다 — 한 시간의 40%까지.
        final white = background - tint;
        if (runEnd != null && white < samples * 0.1 && background < samples * 0.5 && y - runEnd! <= unit * 0.4) {
          continue;
        }
        // 진한 상자의 굵은 흰 글자 줄: 흰색이 대부분이어도 글자 사이로 상자 색이 비친다.
        if (runEnd != null && tint >= samples * 0.08 && y - runEnd! <= unit * 0.4) continue;
        // 그 밖엔 3픽셀까지만 이어 본다.
        if (runEnd != null && y - runEnd! > 3) close();
        continue;
      }
      // 가장 많은 거친 색과 그 이웃 칸(채널마다 ±1칸)을 평균한다 — 칸 경계에서 색이 튀지 않게.
      final key = buckets.entries.reduce((a, b) => a.value[0] >= b.value[0] ? a : b).key;
      var n = 0, sr = 0, sg = 0, sb = 0;
      for (var dr = -1; dr <= 1; dr++) {
        for (var dg = -1; dg <= 1; dg++) {
          for (var db = -1; db <= 1; db++) {
            final acc = buckets[key + (dr << 10) + (dg << 5) + db];
            if (acc == null) continue;
            n += acc[0];
            sr += acc[1];
            sg += acc[2];
            sb += acc[3];
          }
        }
      }
      final c = 0xFF000000 | ((sr ~/ n) << 16) | ((sg ~/ n) << 8) | (sb ~/ n);
      // 지금까지 줄들의 가운데 색과 비교한다 — 맨 윗줄(테두리라 조금 진하다)에 끌려가지 않고,
      // 두 상자 사이의 테두리 색을 징검다리 삼아 옆 상자로 번지지도 않는다.
      // 흰 글자 둘레(상자 색과 흰색이 섞인 색)가 줄의 가장 많은 색이 되어도 같은 상자다 — 굵은 글자 줄에서 그렇다.
      if (colors.isNotEmpty && _isWhiteMix(colors[colors.length ~/ 2], c)) {
        pending.clear();
        runEnd = y;
        continue;
      }
      if (colors.isNotEmpty && _colorGap(colors[colors.length ~/ 2], c) > 10) {
        pending.add((y, c));
        if (pending.length < 4) continue;
        final next = [...pending];
        runEnd = next.first.$1 - 1;
        close();
        runStart = next.first.$1;
        colors.addAll(next.map((e) => e.$2));
        runEnd = y;
        continue;
      }
      pending.clear();
      runStart ??= y;
      colors.add(c);
      runEnd = y;
    }
    close();
  }

  // 글자 줄 때문에 한 상자가 둘로 갈라진 것을 다시 붙인다: 같은 요일, 6픽셀 안, 거의 같은 색(채널 차 6 이하).
  final merged = <CaptureBlock>[];
  for (final b in blocks) {
    final p = merged.isEmpty ? null : merged.last;
    if (p != null && p.weekday == b.weekday && b.rect.top - p.rect.bottom <= 6 && _colorGap(p.color, b.color) <= 6) {
      merged[merged.length - 1] = CaptureBlock(
        weekday: p.weekday,
        startOffsetMin: p.startOffsetMin,
        endOffsetMin: b.endOffsetMin,
        rect: CaptureRect(p.rect.left, p.rect.top, b.rect.right, b.rect.bottom),
        color: p.color,
      );
    } else {
      merged.add(b);
    }
  }

  return CaptureReading(
    dayCount: days.length,
    firstLabel: CaptureRect(labelLeft, top, labelRight, (top + unit).round()),
    rows: chain.length - 1,
    blocks: merged,
    hourLines: chain,
  );
}

/// [c]가 [base]를 흰색 쪽으로 섞은 색인지(채널마다 섞인 비율이 거의 같다). 진한 상자의 흰 글자 테두리.
bool _isWhiteMix(int base, int c) {
  final ts = <double>[];
  for (final sh in const [16, 8, 0]) {
    final b = (base >> sh) & 0xFF, v = (c >> sh) & 0xFF;
    if (255 - b < 24) continue; // 이미 거의 흰 채널은 비율을 알 수 없다
    ts.add((v - b) / (255 - b));
  }
  if (ts.length < 2) return false;
  final lo = ts.reduce(math.min), hi = ts.reduce(math.max);
  return lo >= 0.1 && hi <= 0.95 && hi - lo <= 0.15;
}

/// 두 색의 채널별 차이 중 가장 큰 값.
int _colorGap(int a, int b) => [
  for (final sh in const [16, 8, 0]) (((a >> sh) & 0xFF) - ((b >> sh) & 0xFF)).abs(),
].reduce(math.max);

/// 가져오기 화면에서 사람이 채운 한 상자.
class CaptureEntry {
  final CaptureBlock block;
  final String name;
  final String room;
  final String professor;
  const CaptureEntry(this.block, this.name, this.room, [this.professor = '']);
}

/// 이름이 같은 상자끼리 한 과목으로 묶는다. 이름이 빈 상자와 일요일(앱 시간표에 없음)은 뺀다.
/// 강의실 글자는 '자연과학관-441-0'·'자연관 302'처럼 적으면 건물·층을 찾아 둔다.
List<TimetableCourse> coursesFromCapture(
  List<CaptureEntry> entries, {
  required int firstHour,
  required List<BuildingData> buildings,
  required Set<int> usedColors,
  required String Function(int i) newId,
}) {
  final groups = <String, List<ClassSlot>>{};
  final professors = <String, String>{}; // 과목마다 처음 적힌 교수
  for (final e in entries) {
    final name = e.name.trim();
    if (name.isEmpty || e.block.weekday > 6) continue;
    final room = e.room.trim();
    final hit = room.isEmpty ? null : parseRoomQuery(room, buildings).firstOrNull;
    final slot = ClassSlot(
      weekday: e.block.weekday,
      startMin: firstHour * 60 + e.block.startOffsetMin,
      endMin: firstHour * 60 + e.block.endOffsetMin,
      buildingName: hit?.building.name,
      floor: hit?.floor ?? (room.isEmpty ? null : floorFromRoom(room)),
      room: room.isEmpty ? null : (hit?.room ?? room),
    );
    if (!slot.isValid) continue;
    (groups[name] ??= []).add(slot);
    final prof = e.professor.trim();
    if (prof.isNotEmpty) professors.putIfAbsent(name, () => prof);
  }
  // 새 과목의 색: 쓰지 않은 색부터, 다 쓰면 차례로(TimetableStore.nextColorIndex와 같은 규칙).
  final free = [for (var c = 0; c < 8; c++) if (!usedColors.contains(c)) c];
  var i = 0;
  return [
    for (final g in groups.entries)
      TimetableCourse(
        id: newId(i),
        name: g.key,
        professor: professors[g.key],
        colorIndex: i < free.length ? free[i++] : (usedColors.length + i++) % 8,
        slots: g.value..sort((a, b) => a.weekday != b.weekday ? a.weekday - b.weekday : a.startMin - b.startMin),
      ),
  ];
}
