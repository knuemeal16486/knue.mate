// 시간표 캡처의 글자 정리 — 기기 안 글자 인식(ML Kit)이 준 조각을 상자마다 이름·교수·강의실로 나눈다.
// 순수 Dart. 인식 자체는 capture_import_screen.dart가 한다.
//
// ML Kit의 "줄"은 나란히 붙은 두 요일 칸(또는 시각 숫자와 옆 칸)의 글자를 한 줄로 묶기도 해서, 줄째로 나누면
// 과목 이름이 엉뚱한 상자에 가거나 사라졌다. 그래서 단어(element)째로 나누고, 단어가 두 상자에 걸치면 글자(symbol)로
// 가른 뒤 상자 안에서 줄을 다시 짠다.
import 'dart:math' as math;

import 'capture_reader.dart';

/// 인식된 글자 조각(단어 하나)과 그 자리(사진 픽셀). [glyphs]는 그 단어의 글자들 — 단어가 두 상자에 걸쳤을 때 가른다.
class OcrPiece {
  final String text;
  final double left, top, right, bottom;
  final List<OcrPiece> glyphs;
  const OcrPiece(this.text, this.left, this.top, this.right, this.bottom, [this.glyphs = const []]);
  double get height => bottom - top;
}

/// 상자 안에서 다시 짠 한 줄과 그 자리(상자 좌표, 배율 적용 뒤).
class OcrRow {
  final String text;
  final double top, bottom;
  const OcrRow(this.text, this.top, this.bottom);
}

class BlockText {
  final String name, professor, room;
  const BlockText(this.name, this.professor, this.room);
}

/// 에브리타임 강의실 표기에 나오는 건물 이름(포털 표기). 화면이 건물 안내 자료의 이름을 더한다.
const kPortalBuildingNames = [
  '자연과학관', '교양학관', '종합교육관', '인문과학관', '융합과학관', '응용과학관', '교육연구관', '체육관', '음악관',
  '미술관', '도서관(호연관)', '호연관', '대학원', '제1학생회관', '제2학생회관', '교원문화관', '교육박물관',
];

class _Placed {
  final OcrPiece p;
  final int word; // 같은 단어에서 나온 글자는 띄어쓰지 않고 붙인다
  _Placed(this.p, this.word);
}

double _overlap(OcrPiece p, CaptureRect r, double s) {
  final w = math.min(p.right * s, r.right.toDouble()) - math.max(p.left * s, r.left.toDouble());
  final h = math.min(p.bottom * s, r.bottom.toDouble()) - math.max(p.top * s, r.top.toDouble());
  return w <= 0 || h <= 0 ? 0 : w * h;
}

int _argmax(List<double> xs) {
  var best = -1;
  for (var i = 0; i < xs.length; i++) {
    if (xs[i] > 0 && (best < 0 || xs[i] > xs[best])) best = i;
  }
  return best;
}

// 격자 세로 선을 글자로 읽은 것.
final _gridMark = RegExp(r'^[|｜丨ㅣ]+$');

/// 글자 조각을 [rects]에 나눠 담고, 네모마다 줄을 위에서 아래로 다시 짠다. [scale]은 네모 좌표 ÷ 글자 좌표
/// (사진을 줄여 읽었을 때). 어느 네모에도 닿지 않는 조각은 버린다.
List<List<OcrRow>> rowsByRect(List<OcrPiece> words, List<CaptureRect> rects, {double scale = 1}) {
  final placed = [for (final _ in rects) <_Placed>[]];
  for (var w = 0; w < words.length; w++) {
    final word = words[w];
    if (_gridMark.hasMatch(word.text.trim())) continue;
    final areas = [for (final r in rects) _overlap(word, r, scale)];
    final best = _argmax(areas);
    if (best < 0) continue;
    // 다른 네모에 글자 반 개의 1/4만큼이라도 걸치면 글자로 가른다.
    final sorted = [...areas]..sort();
    final second = sorted.length >= 2 ? sorted[sorted.length - 2] : 0.0;
    final glyphArea =
        (word.right - word.left) * (word.bottom - word.top) * scale * scale / math.max(1, word.text.length);
    if (second < glyphArea * 0.25 || word.glyphs.isEmpty) {
      placed[best].add(_Placed(word, w));
      continue;
    }
    for (final g in word.glyphs) {
      if (_gridMark.hasMatch(g.text.trim())) continue;
      final gb = _argmax([for (final r in rects) _overlap(g, r, scale)]);
      if (gb >= 0) placed[gb].add(_Placed(g, w));
    }
  }
  return [for (final ps in placed) _rows(ps, scale)];
}

List<OcrRow> _rows(List<_Placed> ps, double s) {
  ps.sort((a, b) => a.p.top.compareTo(b.p.top));
  final rows = <(List<_Placed>, double, double)>[]; // 조각들, 위, 아래
  for (final x in ps) {
    var hit = -1;
    for (var i = rows.length - 1; i >= 0; i--) {
      final shared = math.min(rows[i].$3, x.p.bottom) - math.max(rows[i].$2, x.p.top);
      final rowH = rows[i].$3 - rows[i].$2;
      if (shared >= math.min(rowH, x.p.height) * 0.5) {
        hit = i;
        break;
      }
    }
    if (hit < 0) {
      rows.add(([x], x.p.top, x.p.bottom));
    } else {
      final r = rows[hit];
      rows[hit] = ([...r.$1, x], math.min(r.$2, x.p.top), math.max(r.$3, x.p.bottom));
    }
  }
  rows.sort((a, b) => a.$2.compareTo(b.$2));
  return [
    for (final r in rows)
      OcrRow(_join(r.$1..sort((a, b) => a.p.left.compareTo(b.p.left))), r.$2 * s, r.$3 * s),
  ];
}

String _join(List<_Placed> ps) {
  final b = StringBuffer();
  for (var i = 0; i < ps.length; i++) {
    if (i > 0 && ps[i].word != ps[i - 1].word) b.write(' ');
    b.write(ps[i].p.text.trim());
  }
  return b.toString().trim();
}

/// 시각 칸 숫자로 첫 줄 시각(6~12시)을 고른다. [labels]의 k번째 = k번째 줄 시각 칸의 글자.
/// 줄마다 "숫자 − k"를 투표한다 — 한두 칸을 잘못 읽어도 나머지가 맞춘다. 오후는 1, 2…나 13, 14…로 적힌다.
int? firstHourFromLabels(List<List<String>> labels) {
  final votes = <int, int>{};
  final firstSeen = <int, int>{};
  for (var k = 0; k < labels.length; k++) {
    final t = labels[k].join(' ').replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp('[lI|]'), '1');
    final m = RegExp(r'\d{1,2}').firstMatch(t);
    if (m == null) continue;
    final n = int.parse(m[0]!);
    final firsts = <int>{
      if (n >= 6 && n <= 23) n - k,
      if (n >= 1 && n <= 11) n + 12 - k,
    }.where((f) => f >= 6 && f <= 12);
    for (final f in firsts) {
      votes[f] = (votes[f] ?? 0) + 1;
      firstSeen.putIfAbsent(f, () => k);
    }
  }
  if (votes.isEmpty) return null;
  final best = votes.keys.reduce((a, b) {
    if (votes[a] != votes[b]) return votes[a]! > votes[b]! ? a : b;
    return firstSeen[a]! <= firstSeen[b]! ? a : b;
  });
  return best;
}

/// 같은 색으로 붙어 한 상자로 읽힌 두 수업을 글자 묶음으로 가른다. 에브리타임 상자 글자는 늘 상자 맨 위부터
/// 빈틈없이 이어지므로, 상자 안에서 한 시간의 절반 넘게 비었다가 다시 글자가 시작하면 거기서 새 수업이다.
/// [rows]는 [reading].blocks와 같은 순서. 가른 뒤의 상자와 줄을 돌려준다.
(CaptureReading, List<List<OcrRow>>) splitBlocksByText(CaptureReading reading, List<List<OcrRow>> rows) {
  final unit = reading.hourLines.length >= 2
      ? (reading.hourLines.last - reading.hourLines.first) / (reading.hourLines.length - 1)
      : 60.0;
  final blocks = <CaptureBlock>[];
  final outRows = <List<OcrRow>>[];
  for (var i = 0; i < reading.blocks.length; i++) {
    var b = reading.blocks[i];
    var rs = i < rows.length ? rows[i] : const <OcrRow>[];
    while (true) {
      final cut = _textGap(rs, b, unit);
      if (cut == null) break;
      // 위 상자의 글자 위 여백만큼 올린 자리가 두 상자의 경계다.
      final pad = math.max(0.0, rs.first.top - b.rect.top);
      final y = (rs[cut].top - pad).round();
      final min = reading.offsetMinAt(y);
      if (min <= b.startOffsetMin || min >= b.endOffsetMin) break;
      blocks.add(CaptureBlock(
        weekday: b.weekday,
        startOffsetMin: b.startOffsetMin,
        endOffsetMin: min,
        rect: CaptureRect(b.rect.left, b.rect.top, b.rect.right, y),
        color: b.color,
      ));
      outRows.add(rs.sublist(0, cut));
      b = CaptureBlock(
        weekday: b.weekday,
        startOffsetMin: min,
        endOffsetMin: b.endOffsetMin,
        rect: CaptureRect(b.rect.left, y, b.rect.right, b.rect.bottom),
        color: b.color,
      );
      rs = rs.sublist(cut);
    }
    blocks.add(b);
    outRows.add(rs);
  }
  return (reading.withBlocks(blocks), outRows);
}

/// 글자 묶음 사이 큰 빈틈 뒤 첫 줄 번호. 없으면 null.
int? _textGap(List<OcrRow> rs, CaptureBlock b, double unit) {
  if (rs.length < 2) return null;
  final heights = [for (final r in rs) r.bottom - r.top]..sort();
  final lineH = heights[heights.length ~/ 2];
  for (var i = 1; i < rs.length; i++) {
    final gap = rs[i].top - rs[i - 1].bottom;
    // 새 수업은 글자가 두 글자 이상 있는 줄로 시작한다(테두리 잡음 한 점으로 가르지 않게).
    if (gap > math.max(unit * 0.5, lineH * 2.5) && rs[i].text.replaceAll(' ', '').length >= 2) return i;
  }
  return null;
}

final _roomPart = RegExp(r'-\s*\d'); // '교양학관-208-0', '-408-0'
final _roomTail = RegExp(r'^[\d\s-]+$'); // 줄에서 끊긴 꼬리 '0', '41-0'
final _personName = RegExp(r'^[가-힣]{2,4}$');
final _dashLike = RegExp(r'[‐‑‒–—―−ㅡ一~_]');
final _spacedRoom = RegExp(r'^([가-힣()]{3,})\s+(\d[\d\s]*)$'); // '자연과학곤 441 0'

/// 인식이 하이픈을 'ㅡ'·'—'·'~' 등으로 읽은 것을 되돌린다 — 숫자 옆이거나 줄 끝일 때만.
String _fixDashes(String l) {
  final s = l.trim();
  return s.replaceAllMapped(_dashLike, (m) {
    final before = s.substring(0, m.start).trimRight();
    final after = s.substring(m.end).trimLeft();
    final digitNear = (before.isNotEmpty && RegExp(r'\d$').hasMatch(before)) ||
        (after.isNotEmpty && RegExp(r'^\d').hasMatch(after));
    return before.isEmpty || after.isEmpty || digitNear ? '-' : m[0]!;
  });
}

/// 호실 숫자 자리에서 인식이 헷갈리는 글자(O → 0, l·I·| → 1).
String _digits(String s) => s.replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp('[lI|]'), '1');

// 건물 이름 조각 + 숫자를 글자로 읽은 번호('과A16-0'). 번호엔 하이픈이 있어야 한다.
final _glyphRoom = RegExp(r'^([가-힣()]+)\s*-?\s*([0-9OoIl|ASB]+(?:-[0-9OoIl|ASB]+)+)$');

/// 번호 자리의 글자를 숫자로(_digits에 더해 A → 4, S → 5, B → 8).
String _roomDigits(String s) =>
    _digits(s).replaceAll('A', '4').replaceAll('S', '5').replaceAll('B', '8');

String _plain(String s) => s.replaceAll(RegExp(r'\s'), '');

/// 에브리타임 상자 글자: 과목 이름(여러 줄일 수 있다) → 교수 → 강의실(포털 표기). 칸이 작으면 뒤가 잘린다.
/// [known]은 교육과정 과목 이름 — 띄어쓰기·로마 숫자가 흔들려도 같으면 그 이름을 쓰고, 한두 자모 틀렸으면 가장 가까운
/// 이름 하나로 맞춘다(아래 '비슷한 이름 맞추기').
/// [buildings]는 강의실 앞 건물 이름 — 줄바꿈으로 건물 이름이 끊긴 강의실('자연과' / '학관-441-0')을 잇고, 한 자모쯤
/// 틀린 건물 이름('자연과학곤')을 맞추는 데 쓴다.
BlockText parseBlockText(
  List<String> raw, {
  List<String> known = const [],
  List<String> buildings = kPortalBuildingNames,
}) {
  var lines = [
    for (final l in raw)
      if (_fixDashes(l.replaceAll(RegExp('[★☆]'), '')).isNotEmpty) _fixDashes(l.replaceAll(RegExp('[★☆]'), '')),
  ];
  final names = {for (final b in buildings) _plain(b)}.where((b) => b.isNotEmpty).toList()
    ..sort((a, b) => b.length - a.length);
  final bIdx = _indexOf(buildings), cIdx = _indexOf(known);

  // 하이픈을 못 읽어 띄어쓰기만 남은 강의실('자연과학관 441 0')은 하이픈으로 되돌린다. 건물 이름 오타도 맞춘다.
  lines = [
    for (final l in lines)
      () {
        String dashed(String n, String digits) => '$n-${digits.trim().replaceAll(RegExp(r'\s+'), '-')}';
        for (final n in names) {
          final m = RegExp('^${RegExp.escape(n)}\\s+(\\d[\\d\\s]*)\$').firstMatch(l);
          if (m != null) return dashed(n, m[1]!);
        }
        final m = _spacedRoom.firstMatch(l);
        final hit = m == null ? null : _closest(m[1]!, bIdx, _buildingBudget);
        if (hit != null) return dashed(_plain(hit.name), m![2]!);
        // 번호의 4를 A로 읽었거나 건물과 번호 사이 하이픈이 사라진 것('과A16-0' → '과-416-0').
        final g = _glyphRoom.firstMatch(l);
        if (g != null) {
          final tail = _roomDigits(g[2]!);
          final fixed = '${g[1]}-$tail';
          if (RegExp(r'^\d+(-\d+)+$').hasMatch(tail) && fixed != l) return fixed;
        }
        return l;
      }(),
  ];

  // 강의실: 하이픈 뒤 숫자가 처음 나오는 줄, 또는 하이픈으로 끝나고 다음 줄이 숫자로 시작하는 줄부터.
  var roomAt = -1;
  for (var i = 0; i < lines.length; i++) {
    if (_roomPart.hasMatch(lines[i]) ||
        (lines[i].endsWith('-') && i + 1 < lines.length && RegExp(r'^\d').hasMatch(_digits(lines[i + 1])))) {
      roomAt = i;
      break;
    }
  }
  var room = '';
  var head = lines;
  if (roomAt >= 0) {
    // 줄이 하이픈으로 시작하면 건물 이름은 윗줄이다.
    if (lines[roomAt].startsWith('-') && roomAt > 0) roomAt--;
    final parts = [lines[roomAt]];
    for (var i = roomAt + 1; i < lines.length; i++) {
      final d = _digits(lines[i]);
      if (_roomTail.hasMatch(d) || (i == roomAt + 1 && lines[i].startsWith('-'))) {
        parts.add(d);
      } else {
        break;
      }
    }
    room = parts.join().replaceAll(' ', '');
    while (room.endsWith('-')) {
      room = room.substring(0, room.length - 1);
    }
    head = lines.sublist(0, roomAt);
    // 건물 이름이 윗줄에서 시작했으면('자연과' / '학관-441-0', '도서관(호연' / '관)-408-0') 윗줄 꼬리를 끌어온다.
    final dash = room.indexOf('-');
    final building = dash < 0 ? room : room.substring(0, dash);
    for (var k = 1; k <= 2 && k <= head.length; k++) {
      final joined = _plain(head.sublist(head.length - k).join()) + building;
      var hit = names.firstWhere((n) => n.length > building.length && joined.endsWith(n), orElse: () => '');
      // 끊긴 자리 글자를 한 자모 틀리게 읽었으면('교양학' / '과-416-0' — 관을 과로) 끝 글자들을 건물 이름과 견준다.
      // 건물 조각이 이미 아는 이름이면 하지 않는다(교수 이름 + '교양학관-…'을 붙이지 않게).
      if (hit.isEmpty && !names.contains(building)) hit = _fuzzyTail(joined, building, names);
      if (hit.isEmpty) continue;
      final leftover = joined.substring(0, joined.length - hit.length);
      room = hit + room.substring(building.length);
      head = [...head.sublist(0, head.length - k), if (leftover.isNotEmpty) leftover];
      break;
    }
    // 건물 이름을 한두 자모 잘못 읽었으면('자연과학곤') 가장 가까운 건물로.
    final at = room.indexOf('-');
    final b = at < 0 ? room : room.substring(0, at);
    if (b.isNotEmpty && !names.contains(b)) {
      final hit = _closest(b, bIdx, _buildingBudget);
      if (hit != null) room = _plain(hit.name) + room.substring(b.length);
    }
    // 숫자 자리의 헷갈리는 글자를 고친다.
    final cut = room.indexOf('-');
    if (cut >= 0) room = room.substring(0, cut) + _digits(room.substring(cut));
  }
  // 교수: 이름 줄 뒤의 한글 2~4자. 강의실이 있거나 줄이 셋 이상일 때만 — '일반물리학/연습'의 '연습'을 교수로 읽지 않게.
  // 줄 전부가 아는 과목이면(오타 조금 포함) 끝줄도 이름이다 — 다만 끝줄을 뺀 쪽이 더 잘 맞으면 끝줄은 교수다.
  var professor = '';
  var nameLines = head;
  if (head.length >= 2 && _personName.hasMatch(_plain(head.last)) && (roomAt >= 0 || head.length >= 3)) {
    final whole = _closest(head.join(), cIdx, _courseBudget);
    final rest = _closest(head.sublist(0, head.length - 1).join(), cIdx, _courseBudget);
    final wholeIsName = whole != null && (whole.dist == 0 || rest == null || rest.dist > whole.dist);
    if (!wholeIsName) {
      professor = _plain(head.last);
      nameLines = head.sublist(0, head.length - 1);
    }
  }
  final joined = nameLines.join();
  var name = _closest(joined, cIdx, _courseBudget)?.name;
  // 교수·강의실이 안 보이면 칸이 작아 이름 끝이 잘렸을 수 있다.
  if (name == null && professor.isEmpty && room.isEmpty) name = _prefixMatch(joined, cIdx);
  return BlockText(name ?? joined, professor, room);
}

/// [joined]의 끝 글자들이 한 자모 차이로 맞는 건물 이름(세 글자 이상, 조각 [building]보다 긴 것). 하나뿐일 때만.
String _fuzzyTail(String joined, String building, List<String> names) {
  String? hit;
  for (final n in names) {
    if (n.length < 3 || n.length <= building.length || joined.length < n.length) continue;
    if (jamoDistance(joined.substring(joined.length - n.length), n) > 1) continue;
    if (hit != null && hit != n) return '';
    hit = n;
  }
  return hit ?? '';
}

// 비교용: 띄어쓰기·가운뎃점을 빼고, 로마 숫자를 글자로 풀고, 인식이 헷갈리는 I(Ⅰ·l·|·1·그리스 Ι·ㅣ)를 맞춘다.
String _norm(String s) {
  var t = s.replaceAll(RegExp(r'[\s·․ㆍ・‧.]'), '');
  for (final (r, a) in _roman) {
    t = t.replaceAll(r, a);
  }
  // 'ㅣ'(한글 모음 낱자)도 — 인식이 로마 숫자 I를 자주 그렇게 읽는다. 과목 이름에 낱자모가 나올 일은 없다.
  return t.replaceAll(RegExp('[Ⅰl|1Ιㅣ]'), 'I').toUpperCase();
}

const _roman = [
  ('Ⅹ', 'X'), ('Ⅸ', 'IX'), ('Ⅷ', 'VIII'), ('Ⅶ', 'VII'), ('Ⅵ', 'VI'), ('Ⅴ', 'V'), ('Ⅳ', 'IV'), ('Ⅲ', 'III'), ('Ⅱ', 'II'),
];

// ── 비슷한 이름 맞추기 ──
// 인식은 글자를 통째로 틀리기보다 받침·모음 하나를 틀린다(학→하, 관→곤, 육→욱). 그래서 한글을 자모(초성·중성·종성)로
// 풀어 고친 횟수를 센다 — '하'↔'학', '곤'↔'관'은 1. 교육과정 과목 이름은 서로 가까운 것이 많아서(기술교육론↔미술교육론 1,
// 초등과학교육론↔초등수학교육론 2) 가장 가까운 것이 하나뿐일 때만 맞추고, 로마 숫자·영문·숫자가 다르면 맞추지 않는다
// (음악전공실기Ⅳ↔Ⅴ). 두 글자 이하 이름은 똑같을 때만.

/// [s]의 한글 음절을 자모 코드(U+1100 초성·U+1161 중성·U+11A8 종성)로 푼다. 받침이 없으면 종성은 없다. 한글 음절이
/// 아닌 글자는 그대로.
List<int> hangulJamo(String s) {
  final out = <int>[];
  for (final r in s.runes) {
    if (r >= 0xAC00 && r <= 0xD7A3) {
      final i = r - 0xAC00;
      out
        ..add(0x1100 + i ~/ 588)
        ..add(0x1161 + i % 588 ~/ 28);
      if (i % 28 != 0) out.add(0x11A7 + i % 28);
    } else {
      out.add(r);
    }
  }
  return out;
}

/// 두 이름의 자모 편집 거리. 띄어쓰기·가운뎃점·로마 숫자 흔들림은 먼저 맞춘다('학'↔'하' 1, '과학'↔'수학' 2).
int jamoDistance(String a, String b) {
  final x = hangulJamo(_norm(a)), y = hangulJamo(_norm(b));
  return _editDistance(x, y, x.length + y.length);
}

/// 레벤슈타인 거리. [max]를 넘으면 더 세지 않고 max + 1.
int _editDistance(List<int> a, List<int> b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev = List<int>.generate(b.length + 1, (j) => j);
  var cur = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    cur[0] = i;
    var rowMin = i;
    for (var j = 1; j <= b.length; j++) {
      final v = math.min(math.min(prev[j], cur[j - 1]) + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return max + 1;
    final t = prev;
    prev = cur;
    cur = t;
  }
  return math.min(prev[b.length], max + 1);
}

class _Entry {
  final String name, key, marks;
  final List<int> jamo;
  final int syllables;
  _Entry._(this.name, this.key, this.marks, this.jamo, this.syllables);
  factory _Entry(String name) {
    final key = _norm(name);
    return _Entry._(
      name,
      key,
      key.replaceAll(RegExp(r'[^A-Z0-9]'), ''), // 로마 숫자·영문·숫자 — 이것이 다르면 다른 과목
      hangulJamo(key),
      RegExp('[가-힣]').allMatches(key).length,
    );
  }
}

typedef _Hit = ({String name, int dist});

/// 이름 목록을 한 번만 풀어 둔다(과목 1,500여 개 × 상자 20여 개).
class _NameIndex {
  final int size; // 만들 때의 목록 길이 — 목록이 바뀌면 다시 만든다
  final exact = <String, String>{};
  final entries = <_Entry>[]; // 정규화 이름이 같은 것은 하나만
  final memo = <String, _Hit?>{};
  _NameIndex(List<String> names) : size = names.length {
    for (final n in names) {
      final e = _Entry(n);
      if (e.key.isEmpty || exact.containsKey(e.key)) continue;
      exact[e.key] = n;
      entries.add(e);
    }
  }
}

final _indexes = Expando<_NameIndex>('capture_text 이름 목록');

_NameIndex _indexOf(List<String> names) {
  final have = _indexes[names];
  if (have != null && have.size == names.length) return have;
  return _indexes[names] = _NameIndex(names);
}

/// 과목 이름이 허용하는 자모 오차: 두 글자 이하는 0, 그 위로는 자모 7개마다 1(최소 1, 최대 4) — 다섯 글자 1, 여섯 글자 2.
/// 교육과정 이름끼리의 거리를 재 보면 7보다 느슨하게 잡을수록 맞는 이름이 있는 오타도 엉뚱한 과목으로 가기 쉽다.
int _courseBudget(_Entry q) => q.syllables <= 2 ? 0 : (q.jamo.length ~/ 7).clamp(1, 4);

/// 건물 이름은 짧고 목록이 작아서 빡빡하게: 네 글자까지 1, 다섯 글자부터 2.
int _buildingBudget(_Entry q) => q.syllables <= 2 ? 0 : (q.syllables >= 5 ? 2 : 1);

/// [raw]와 같은(정규화 뒤) 이름, 없으면 [budget] 안에서 가장 가까운 이름 — 가장 가까운 것이 둘 이상이면 null.
_Hit? _closest(String raw, _NameIndex idx, int Function(_Entry) budget) {
  if (raw.isEmpty || idx.entries.isEmpty) return null;
  final memoKey = '${budget == _buildingBudget ? 'b' : 'c'}|$raw';
  if (idx.memo.containsKey(memoKey)) return idx.memo[memoKey];
  if (idx.memo.length > 2000) idx.memo.clear();
  final q = _Entry(raw);
  _Hit? hit;
  final same = idx.exact[q.key];
  if (same != null) {
    hit = (name: same, dist: 0);
  } else {
    final max = budget(q);
    var best = max + 1;
    String? bestName;
    var tie = false;
    if (max > 0) {
      for (final c in idx.entries) {
        if (c.syllables <= 2 || c.marks != q.marks) continue;
        if ((c.jamo.length - q.jamo.length).abs() > best) continue;
        final d = _editDistance(q.jamo, c.jamo, best);
        if (d < best) {
          best = d;
          bestName = c.name;
          tie = false;
        } else if (d == best && bestName != null) {
          tie = true;
        }
      }
    }
    if (bestName != null && !tie) hit = (name: bestName, dist: best);
    if (hit == null && budget == _courseBudget && q.syllables >= 6) hit = _clearlyClosest(q, idx, max);
  }
  return idx.memo[memoKey] = hit;
}

/// 여섯 글자 넘는 과목 이름은 서로 멀어서, 허용 오차를 [budget] + 2까지 늘려도 가장 가까운 이름이 둘째보다 2 넘게
/// 가까우면 그것으로 맞춘다('조능수학!육방법론' → 초등수학교육방법론 4, 초등과학교육방법론 6). 로마 숫자·영문·숫자가
/// 다르면 여기서도 안 맞춘다.
_Hit? _clearlyClosest(_Entry q, _NameIndex idx, int budget) {
  final limit = budget + 2;
  var best = limit + 1, second = limit + 3;
  String? bestName;
  for (final c in idx.entries) {
    if (c.syllables < 6 || c.marks != q.marks) continue;
    if ((c.jamo.length - q.jamo.length).abs() > second) continue;
    final d = _editDistance(q.jamo, c.jamo, second);
    if (d < best) {
      second = best;
      best = d;
      bestName = c.name;
    } else if (d < second) {
      second = d;
    }
  }
  if (bestName == null || best > limit || second - best < 2) return null;
  return (name: bestName, dist: best);
}

/// 칸이 작아 뒤가 잘린 이름(다섯 글자 이상)을 그것으로 시작하는 이름 하나에 잇는다. 둘 이상이면 null.
String? _prefixMatch(String raw, _NameIndex idx) {
  final q = _Entry(raw);
  if (q.syllables < 5) return null;
  String? hit;
  for (final c in idx.entries) {
    if (c.key.length > q.key.length && c.key.startsWith(q.key)) {
      if (hit != null) return null;
      hit = c.name;
    }
  }
  return hit;
}

/// 인식한 두 과목 이름이 같은 과목인지(상자 여러 개를 한 과목으로 묶을 때). 정규화(띄어쓰기·가운뎃점·로마 숫자) 뒤
/// 같으면 같다. [known](교육과정 과목 이름)을 주면 둘 다 아는 이름에 맞춰 보고, 둘 다 맞으면 같은 이름일 때만 같다 —
/// 기술교육론↔미술교육론(자모 1)·초등과학교육론↔초등수학교육론(자모 2)은 다른 과목이다. 하나라도 안 맞으면 자모 거리로:
/// 이름 오차보다 빡빡하게 자모 10개마다 1(최소 1, 최대 3), 두 글자 이하·로마 숫자가 다르면 똑같아야 한다.
/// [known]이 없으면 자모 1개 차이 과목(기술↔미술)은 가리지 못하니 되도록 넘긴다.
bool sameCourseName(String a, String b, {List<String> known = const []}) {
  final x = _Entry(a), y = _Entry(b);
  if (x.key.isEmpty || y.key.isEmpty) return false;
  if (x.key == y.key) return true;
  if (known.isNotEmpty) {
    final idx = _indexOf(known);
    final hx = _closest(a, idx, _courseBudget), hy = _closest(b, idx, _courseBudget);
    if (hx != null && hy != null) return _norm(hx.name) == _norm(hy.name);
  }
  if (x.marks != y.marks || x.syllables <= 2 || y.syllables <= 2) return false;
  final max = (math.min(x.jamo.length, y.jamo.length) ~/ 10).clamp(1, 3);
  return _editDistance(x.jamo, y.jamo, max) <= max;
}
