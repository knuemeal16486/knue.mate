// 시간표 캡처: 같은 색 상자끼리 과목 이름·교수를 나눠 쓴다. 순수 Dart.
//
// 에브리타임은 과목마다 색이 하나라 주 2회 수업은 같은 색 상자 둘이다. 글자 인식은 한쪽을 잘 읽고 다른 쪽은
// 틀리거나 못 읽기도 해서, 잘 읽은 상자로 같은 색 형제를 고친다.
// - 강의실은 나누지 않는다 — 같은 과목도 요일마다 강의실이 다르다.
// - 한 색에 뚜렷이 다른 이름이 둘 있으면 색 묶음이 틀린 것(색이 모자라 돌려 쓴 경우 등)이라 그 묶음은 손대지 않는다.
// - 잘린 이름('일반물리학' / '일반물리학실험')도 다른 이름으로 본다 — 실제로 둘 다 있는 과목이다.
import 'dart:math' as math;

import 'capture_reader.dart';
import 'capture_text.dart';

/// 같은 색으로 볼 채널 차(세 채널 중 가장 큰 차). 읽기가 한 상자 안에서 이어 붙이는 기준(6)과 같다.
/// 상자 색은 줄 색들의 가운데 값이라 JPEG 잡음은 채널마다 1~3 남는다. 시험 그림의 다른 과목 색끼리는
/// 가장 가까운 것이 13(#DEE8F6·#DBF1E9)이고, 읽기도 10을 넘으면 다른 상자로 가른다.
const kSameCourseColorGap = 6;

/// 색이 같은 상자 묶음(번호). 묶음의 모든 상자와 [kSameCourseColorGap] 안이어야 들어간다 —
/// 비슷한 색을 징검다리 삼아 다른 과목 색으로 번지지 않게. 색을 모르는 상자(알파 0)는 혼자 둔다.
List<List<int>> captureColorGroups(List<CaptureBlock> blocks) {
  final groups = <List<int>>[];
  for (var i = 0; i < blocks.length; i++) {
    final c = blocks[i].color;
    if ((c >>> 24) == 0) {
      groups.add([i]);
      continue;
    }
    List<int>? best;
    var bestGap = kSameCourseColorGap + 1;
    for (final g in groups) {
      if ((blocks[g.first].color >>> 24) == 0) continue;
      final gap = g.map((j) => _colorGap(blocks[j].color, c)).reduce(math.max);
      if (gap < bestGap) {
        best = g;
        bestGap = gap;
      }
    }
    if (best != null) {
      best.add(i);
    } else {
      groups.add([i]);
    }
  }
  return groups;
}

/// [texts]는 [blocks]와 같은 차례. 같은 색 상자끼리 이름·교수를 맞춘 새 목록을 준다(길이는 [texts]와 같다).
/// [known]은 교육과정 과목 이름 — 띄어쓰기만 다르고 같으면 그 이름이 먼저다.
/// [sameName]은 철자가 조금 틀려도 같은 이름인지(기본: 띄어쓰기만 빼고 같음). 교수 이름에도 쓴다.
List<BlockText> shareByColor(
  List<CaptureBlock> blocks,
  List<BlockText> texts, {
  List<String> known = const [],
  bool Function(String a, String b)? sameName,
}) {
  final out = [...texts];
  final n = math.min(blocks.length, texts.length);
  bool same(String a, String b) => _plain(a) == _plain(b) || (sameName?.call(a, b) ?? false);
  for (final g in captureColorGroups(blocks.sublist(0, n))) {
    if (g.length < 2) continue;
    final names = _share([for (final i in g) texts[i].name], same, known);
    if (names == null) continue; // 다른 과목이 섞였다 — 교수도 건드리지 않는다
    final profs = _share([for (final i in g) texts[i].professor], same, const []);
    for (var k = 0; k < g.length; k++) {
      final t = texts[g[k]];
      out[g[k]] = BlockText(names[k], profs?[k] ?? t.professor, t.room);
    }
  }
  return out;
}

/// 한 묶음의 값들을 맞춘다. 뚜렷이 다른 값이 둘 이상이면 null.
/// 고르는 차례: 아는 이름과 같은 것 → 같은 철자가 가장 많은 것 → 깔끔한 것(이상한 글자 적고, 한글 많고, 긴 것).
/// 빈 값·쓰레기 값은 고른 값으로 채우고, 같은 이름인데 철자만 다른 값은 고른 값으로 바꾼다.
List<String>? _share(List<String> vals, bool Function(String, String) same, List<String> known) {
  final knownBy = {for (final k in known) _plain(k): k};
  bool isKnown(String v) => knownBy.containsKey(_plain(v));
  final clean = [
    for (final v in vals)
      if (v.trim().isNotEmpty && (isKnown(v) || !_garbage(v))) v.trim(),
  ];
  // 서로 모두 같은 이름인 것끼리 묶는다(하나라도 다르면 따로) — 비슷한 이름을 사슬로 잇지 않는다.
  final clusters = <List<String>>[];
  for (final v in clean) {
    final hit = clusters.where((c) => c.every((w) => same(v, w))).firstOrNull;
    if (hit != null) {
      hit.add(v);
    } else {
      clusters.add([v]);
    }
  }
  if (clusters.length > 1) return null;
  if (clusters.isEmpty) return [...vals];
  final cands = clusters.single;
  int support(String v) => cands.where((w) => _plain(w) == _plain(v)).length;
  var best = cands.first;
  for (final v in cands.skip(1)) {
    final a = (isKnown(v) ? 1 : 0, support(v), -_odd(v), _hangul(v), _plain(v).length);
    final b = (isKnown(best) ? 1 : 0, support(best), -_odd(best), _hangul(best), _plain(best).length);
    if (_beats(a, b)) best = v;
  }
  final pick = knownBy[_plain(best)] ?? best;
  return [
    for (final v in vals)
      if (v.trim().isEmpty || (!isKnown(v) && _garbage(v)) || same(pick, v)) pick else v,
  ];
}

bool _beats((int, int, int, int, int) a, (int, int, int, int, int) b) {
  for (final (x, y) in [(a.$1, b.$1), (a.$2, b.$2), (a.$3, b.$3), (a.$4, b.$4), (a.$5, b.$5)]) {
    if (x != y) return x > y;
  }
  return false; // 같으면 먼저 나온 것
}

final _hangulSyllable = RegExp('[가-힣]');
// 과목 이름에 나올 만한 글자 밖의 것 — 낱자모(ㄱ·ㅣ), 기호 등. 인식이 흔들린 흔적이다.
final _oddChar = RegExp(r'[^가-힣A-Za-z0-9Ⅰ-Ⅻ\s()·,&/:+\-]');

int _hangul(String s) => _hangulSyllable.allMatches(s).length;
int _odd(String s) => _oddChar.allMatches(s).length;

/// 쓰레기 값: 한 글자 이하이거나 한글이 절반이 안 된다.
bool _garbage(String s) {
  final p = _plain(s);
  return p.length <= 1 || _hangul(p) * 2 < p.length;
}

String _plain(String s) => s.replaceAll(RegExp(r'\s'), '');

int _colorGap(int a, int b) => [
  for (final sh in const [16, 8, 0]) (((a >> sh) & 0xFF) - ((b >> sh) & 0xFF)).abs(),
].reduce(math.max);
