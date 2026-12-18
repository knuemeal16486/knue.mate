// 교내 건물 윤곽을 고해상도 캡처(약 0.14~0.26 m/px)에서 다시 뜬다.
//
//   python3 -I tool/retrace_fetch_seeds.py       # 화면에 보이는 건물(개발자 수정 반영)을 씨앗으로 받는다
//   dart run tool/retrace_campus.dart            # 바뀔 내용 + build/retrace/*.png (눈으로 확인)
//   dart run tool/retrace_campus.dart --write    # assets/housing/campus_traced.json의 ring만 바꾼다
//
// 예전 윤곽은 0.619 m/px 캡처에서 떠서 뭉개져 있었다. 여기서는 **윤곽(ring)만** 바꾼다 —
// id·이름·층수·용도는 그대로다(build_index를 못 돌리는 동안의 방법, CLAUDE.md).
// 캡처는 tool/mapsrc/hires/에 두고 저장소에는 올리지 않는다(사용자 위치가 찍혀 있다).
//
// 두 번 뜬다. 앱은 에셋 건물에 Firestore 개발자 수정(삭제·병합·외곽선)을 덮어 그리고,
// 교내 건물은 대부분 그렇게 고쳐져 있기 때문이다:
//  - asset: 에셋의 교내 건물(고치기 전 윤곽이 씨앗) → 에셋에 쓴다.
//  - live : 화면에 보이는 건물(합친 건물·직접 그린 건물 포함) → build/retrace/live_rings.json.
//           이걸 Firestore의 customRing에 넣어야 앱 화면이 바뀐다(이 도구는 Firestore에 안 쓴다).
//  두 쪽에 다 있는 건물은 live 결과를 에셋에도 쓴다(에셋과 수정이 같은 모양이 되게).
//
// 한 건물을 뜨는 법:
//  1. 옛 윤곽의 중심이 속한 옛 캡처(core·north·south)에 맞춘 좌표로 새 캡처를 읽는다.
//     옛 캡처끼리 어긋나 있어서(north는 배율부터 다르다) 그 틀을 따라야 둘레 포장면과 맞는다.
//  2. 네이버는 건물을 칸막이 선으로 나눈 여러 칸으로 그린다. 칸마다 **옛 윤곽 안에 절반 넘게
//     든 칸**만 그 건물로 친다 — 옆 동·운동시설 칸은 선 하나 사이로 붙어 있어도 안 딸려 온다.
//  3. 칸들을 합쳐 선·이름표 글씨 자리를 메우고 외곽을 딴 뒤 직각으로 세운다.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'map_trace_lib.dart';
import 'retrace_lib.dart';

/// `retrace_register.dart`가 낸 값. 옛 캡처 → [배율 m/px, 원점 x, 원점 y].
const kHiShots = <String, Map<String, List<double>>>{
  'h1_south.png': {
    'core': [0.26153, 112.32, 94.83],
    'south': [0.26137, 112.79, 96.37],
  },
  'h2_core.png': {
    'core': [0.22719, 159.28, -135.19],
    'south': [0.22706, 159.85, -133.68],
  },
  'h3_northcore.png': {
    'core': [0.22694, 182.75, -340.22],
  },
  'h4_nw.png': {
    'core': [0.22713, -66.16, -407.74],
  },
  'h5_north.png': {
    'north': [0.22710, -142.09, -634.90],
  },
  'h6_hamin.png': {
    'north': [0.15029, -108.61, -814.79],
  },
  'h7_west.png': {
    'core': [0.19030, -48.73, -55.71],
    'south': [0.18999, -48.19, -53.64],
  },
  'h8_dorm.jpg': {
    'north': [0.15998, 274.90, -572.32],
  },
};

/// 네이버가 칸막이 없이 이어 그린 두 동. 이어진 칸이 큰 건물 넓이의 1/3이 안 돼 위 규칙에
/// 안 걸리므로 이름으로 적는다 — 이 칸은 옛 윤곽의 경계로 나눈다. 규칙을 모든 건물로 넓히면
/// 옛 경계가 어긋나 있던 체육관·제2체육관이 지붕 선 대신 옛 경계로 갈린다.
const kJoined = <String>{
  '4371039030100140001024995', // 호연관
  't185_13', // 미래도서관
};

/// 손대지 않는 건물(사용자 지시, 2026-12-18): 다감관은 네이버에 아직 주차장으로 나오고,
/// 그 남쪽 옛 생활관 구역은 무시한다.
const kKeep = <String>{
  't515_-513', // 다감관
  'merged_1795881144503', // 다감관(개발자 모드에서 그린 것)
  '4371039031200210001058614', // 다감관 A동
  '4371039031100370001058616', // 다감관 B동
};

const _asset = 'assets/housing/campus_traced.json';
const _seeds = 'tool/mapsrc/retrace_seed.json';
const _liveSeeds = 'tool/mapsrc/retrace_seed_live.json';
const _liveOut = 'build/retrace/live_rings.json';

void main(List<String> args) {
  final write = args.contains('--write');
  final text = File(_asset).readAsStringSync();
  final data = jsonDecode(text) as Map<String, dynamic>;
  final blds = (data['buildings'] as List).cast<Map<String, dynamic>>();
  final campus = [
    for (final b in blds)
      if (b['campus'] == true) b,
  ];
  List<Pt> ringOf(Map<String, dynamic> b) => [
    for (final p in b['ring'] as List) Pt((p[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];
  // 씨앗 = 고치기 전 윤곽. 처음 돌릴 때 적어 두고 그 뒤로는 늘 그 파일에서 읽는다 —
  // 에셋의 (이미 새로 뜬) 윤곽을 씨앗으로 쓰면 돌릴 때마다 결과가 조금씩 달라진다.
  final seedFile = File(_seeds);
  if (!seedFile.existsSync()) {
    seedFile.writeAsStringSync(jsonEncode({for (final b in campus) b['id'] as String: b['ring']}));
    stdout.writeln('$_seeds 에 씨앗(지금 윤곽)을 적어 둠');
  }
  List<Pt> pts(Object? raw) => [for (final p in raw as List) Pt((p[0] as num).toDouble(), (p[1] as num).toDouble())];
  final seedJson = jsonDecode(seedFile.readAsStringSync()) as Map<String, dynamic>;
  final assetRings = {
    for (final b in campus) b['id'] as String: seedJson.containsKey(b['id']) ? pts(seedJson[b['id']]) : ringOf(b),
  };
  final assetNames = {for (final b in campus) b['id'] as String: (b['name'] ?? '(이름 없음)') as String};

  final old = OldBlue.load();
  String ownerOf(List<Pt> r) {
    final cx = r.fold(0.0, (a, p) => a + p.x) / r.length, cy = r.fold(0.0, (a, p) => a + p.y) / r.length;
    return OldBlue.kOwners[old.owner[((cy - OldBlue.oy) / OldBlue.res).toInt() * OldBlue.gw +
        ((cx - OldBlue.ox) / OldBlue.res).toInt()]];
  }

  Directory('build/retrace').createSync(recursive: true);
  final fromAsset = _trace('asset', assetRings, assetNames, ownerOf);
  var fromLive = <String, List<Pt>>{};
  final liveNames = <String, String>{};
  if (File(_liveSeeds).existsSync()) {
    final live = jsonDecode(File(_liveSeeds).readAsStringSync()) as Map<String, dynamic>;
    for (final e in live.entries) {
      liveNames[e.key] = (e.value as Map)['name'] as String;
    }
    fromLive = _trace(
      'live',
      {for (final e in live.entries) e.key: pts((e.value as Map)['ring'])},
      liveNames,
      ownerOf,
      extra: assetRings,
      extraTarget: {
        for (final e in live.entries)
          for (final part in ((e.value as Map)['parts'] as List? ?? const [])) part as String: e.key,
      },
    );
    File(_liveOut).writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert({
        for (final e in fromLive.entries)
          e.key: {
            'name': liveNames[e.key],
            'ring': [
              for (final p in e.value) {'x': _r1n(p.x), 'y': _r1n(p.y)},
            ],
          },
      }),
    );
    stdout.writeln('$_liveOut — 화면에 보이는 건물 ${fromLive.length}동의 새 윤곽(Firestore customRing에 넣을 값)');
  } else {
    stdout.writeln('$_liveSeeds 가 없어 에셋 건물만 떴다(retrace_fetch_seeds.py)');
  }
  final result = {
    ...fromAsset,
    for (final e in fromLive.entries)
      if (assetRings.containsKey(e.key)) e.key: e.value,
  };
  if (!write) return;
  var out = text;
  for (final e in result.entries) {
    final ring = e.value.map((p) => '[${_r1(p.x)},${_r1(p.y)}]').join(',');
    final re = RegExp('("id":"${RegExp.escape(e.key)}"[^{}]*?"ring":)\\[\\[.*?\\]\\]');
    if (re.allMatches(out).length != 1) {
      throw StateError('${e.key}: ring을 못 찾음');
    }
    out = out.replaceFirstMapped(re, (m) => '${m[1]}[$ring]');
  }
  File(_asset).writeAsStringSync(out);
  stdout.writeln('$_asset 에 씀');
}

/// 씨앗 윤곽 [rings]의 건물을 캡처마다 뜬다. 표를 찍고 겹침 그림(build/retrace/[tag]_*.png)을 낸다.
Map<String, List<Pt>> _trace(
  String tag,
  Map<String, List<Pt>> rings,
  Map<String, String> names,
  String Function(List<Pt>) ownerOf, {
  Map<String, List<Pt>> extra = const {},
  Map<String, String> extraTarget = const {},
}) {
  final owners = {for (final e in rings.entries) e.key: ownerOf(e.value)};
  final ids = rings.keys.toList();
  final result = <String, List<Pt>>{};
  final usedShot = <String, String>{};
  final usedScale = <String, double>{};
  final note = <String, String>{};

  for (final f in kHiShots.keys) {
    final shot = HiShot.load(f);
    final W = shot.w, H = shot.h;
    // 이름표 글씨·아이콘과 그 둘레 흰 테(5px). 건물 가장자리에 걸친 글씨는 구멍이 아니라
    // 패인 자국으로 남는데, 그 밑이 어떤 모양인지는 알 수 없다 — 아래 _dropTextNotches가 편다.
    final textZone = () {
      final m = Mask(W, H);
      for (var i = 0; i < W * H; i++) {
        if (shot.cls[i] == kText) m.bits[i] = 1;
      }
      return dilate(fillHoles(m), 5);
    }();
    for (final owner in kHiShots[f]!.keys) {
      final t = kHiShots[f]![owner]!, s = t[0];
      // 1) 옛 윤곽(1.5m 넉넉히)이 덮는 자리 — 픽셀마다 건물 번호
      final idx = Uint8List(W * H);
      final idx0 = Uint8List(W * H); // 넉넉히 넓히지 않은 옛 윤곽
      final tot = Int32List(ids.length + 1);
      final dil = (1.5 / s).round();
      // 윤곽 하나를 이 캡처의 픽셀에 찍는다: (픽셀, 윤곽 안인지 — 아니면 넓힌 테두리)
      void stamp(List<Pt> r, void Function(int, bool) put) {
        final bx0 = ((r.map((p) => p.x).reduce(math.min) - t[1]) / s).floor() - dil - 2;
        final by0 = ((r.map((p) => p.y).reduce(math.min) - t[2]) / s).floor() - dil - 2;
        final bx1 = ((r.map((p) => p.x).reduce(math.max) - t[1]) / s).ceil() + dil + 2;
        final by1 = ((r.map((p) => p.y).reduce(math.max) - t[2]) / s).ceil() + dil + 2;
        if (bx1 < 0 || by1 < 0 || bx0 >= W || by0 >= H) return;
        final w = bx1 - bx0 + 1, h = by1 - by0 + 1;
        final m0 = rasterize(
          [
            [
              for (final p in r) [p.x, p.y],
            ],
          ],
          w,
          h,
          t[1] + bx0 * s,
          t[2] + by0 * s,
          s,
        );
        final m = dilate(m0, dil);
        for (var y = math.max(0, by0); y <= math.min(H - 1, by1); y++) {
          for (var x = math.max(0, bx0); x <= math.min(W - 1, bx1); x++) {
            final c = (y - by0) * w + x - bx0;
            if (m.bits[c] != 0) put(y * W + x, m0.bits[c] != 0);
          }
        }
      }

      for (var i = 0; i < ids.length; i++) {
        if (owners[ids[i]] != owner) continue;
        stamp(rings[ids[i]]!, (p, core) {
          if (core) {
            tot[i + 1]++;
            if (idx0[p] == 0) idx0[p] = i + 1;
          }
          if (idx[p] == 0) idx[p] = i + 1;
        });
      }
      // 보조 씨앗(에셋의 옛 윤곽): 건물 자리인지만 알려 준다. 손으로 그린 윤곽이 건물을
      // 절반도 못 덮은 곳(종합교육관)에서도 그 칸이 건물인 줄 알게 한다.
      final ext = Uint8List(W * H);
      final extIds = extra.keys.toList();
      for (var i = 0; i < extIds.length; i++) {
        final r = extra[extIds[i]]!;
        if (ownerOf(r) == owner) {
          stamp(r, (p, _) {
            if (ext[p] == 0) ext[p] = i + 1;
          });
        }
      }
      // 2) 칸 = 채움색의 이어진 덩어리(선이 가른다). 옛 윤곽들 안에 절반 넘게 든 칸만,
      //    가장 많이 겹친 건물이 가져간다.
      final fill = Mask(W, H);
      for (var i = 0; i < W * H; i++) {
        if (shot.cls[i] == kFill) fill.bits[i] = 1;
      }
      final secs = label4(fill);
      final nb = ids.length + 1;
      final cnt = Int32List((secs.count + 1) * nb);
      final ne = extIds.length + 1;
      final extCnt = Int32List((secs.count + 1) * ne);
      final uni = Int32List(secs.count + 1); // 씨앗이든 보조 씨앗이든 덮인 픽셀
      for (var i = 0; i < W * H; i++) {
        final l = secs.labels[i];
        if (l == 0) continue;
        if (idx[i] != 0) cnt[l * nb + idx[i]]++;
        if (ext[i] != 0) extCnt[l * ne + ext[i]]++;
        if (idx[i] != 0 || ext[i] != 0) uni[l]++;
      }
      // 옛 윤곽은 두 동인데 네이버는 칸막이 없이 한 칸으로 그린 곳(교양학관 남쪽 끝 등)이 있다.
      // 한 칸에 옛 건물 둘 이상이 제 넓이의 1/3 넘게(kJoined 건물은 그 칸의 1/4 넘게) 들어
      // 있으면, 그 칸은 픽셀마다
      // 가까운 옛 윤곽의 건물이 가져간다(아래 5의 넓히기가 칸 안에서 나눈다).
      const kSplit = 255;
      final claims = <int, List<int>>{};
      final assign = Uint8List(secs.count + 1);
      for (var l = 1; l <= secs.count; l++) {
        var sum = 0, bi = 0;
        for (var k = 1; k < nb; k++) {
          sum += cnt[l * nb + k];
          if (cnt[l * nb + k] > cnt[l * nb + bi]) bi = k;
        }
        if (secs.area[l - 1] < 12 || uni[l] * 2 < secs.area[l - 1]) continue; // 씨앗(보조 포함) 안에 절반 넘게
        if (sum * 10 < secs.area[l - 1]) {
          // 제 씨앗이 칸의 1/10도 못 덮었다 — 그 자리 에셋 건물이 들어간(합쳐진) 건물이 가져간다
          var be = 0;
          for (var k = 1; k < ne; k++) {
            if (extCnt[l * ne + k] > extCnt[l * ne + be]) be = k;
          }
          final target = be == 0 ? -1 : ids.indexOf(extraTarget[extIds[be - 1]] ?? '');
          if (target >= 0 && owners[ids[target]] == owner) assign[l] = target + 1;
          continue;
        }
        assign[l] = bi;
        final c = [
          for (var k = 1; k < nb; k++)
            if (cnt[l * nb + k] > 200 &&
                (cnt[l * nb + k] * 3 >= tot[k] ||
                    (kJoined.contains(ids[k - 1]) && cnt[l * nb + k] * 4 >= secs.area[l - 1])))
              k,
        ];
        if (c.length >= 2) {
          assign[l] = kSplit;
          claims[l] = c;
        }
      }
      // 3) 칸 사이의 선·이름표 글씨(4px까지)는 가까운 칸의 건물이 가져간다
      final lab = Uint8List(W * H);
      final seed = Mask(W, H);
      final q = <int>[];
      void grow(Mask domain) {
        for (var head = 0; head < q.length; head++) {
          final p = q[head], x = p % W, y = p ~/ W;
          void probe(int nx, int ny) {
            if (nx < 0 || ny < 0 || nx >= W || ny >= H) return;
            final i = ny * W + nx;
            if (domain.bits[i] == 0 || lab[i] != 0) return;
            lab[i] = lab[p];
            q.add(i);
          }

          probe(x + 1, y);
          probe(x - 1, y);
          probe(x, y + 1);
          probe(x, y - 1);
        }
        q.clear();
      }

      // 나눠 갖는 칸: 옛 윤곽 안쪽이 씨앗, 칸 안에서만 넓힌다
      final splitDom = Mask(W, H);
      for (var i = 0; i < W * H; i++) {
        final l = secs.labels[i];
        if (assign[l] != kSplit) continue;
        splitDom.bits[i] = 1;
        if (claims[l]!.contains(idx0[i])) {
          lab[i] = idx0[i];
          q.add(i);
        }
      }
      grow(splitDom);
      for (var i = 0; i < W * H; i++) {
        final a = assign[secs.labels[i]];
        if (a != 0 && a != kSplit) lab[i] = a;
        if (lab[i] != 0) {
          seed.bits[i] = 1;
          q.add(i);
        }
      }
      final domain = closeM(seed, 4);
      // 건물 위에 얹힌 큰 글씨·아이콘은 4px로 안 메워져 구멍으로 남는다. 두 건물 경계에 걸친
      // 구멍은 건물별 구멍 메우기로도 안 닫히니 여기서 메운다 — 단 바탕·포장면이 절반 넘는
      // 구멍(여러 동이 둘러싼 안뜰)은 그대로 둔다.
      final filled = fillHoles(domain);
      final holeMask = Mask(W, H);
      for (var i = 0; i < W * H; i++) {
        if (filled.bits[i] != 0 && domain.bits[i] == 0) holeMask.bits[i] = 1;
      }
      final holes = label4(holeMask);
      final open = Int32List(holes.count + 1);
      for (var i = 0; i < W * H; i++) {
        final l = holes.labels[i];
        if (l != 0 && (shot.cls[i] == kBlue || shot.cls[i] == kPave)) open[l]++;
      }
      for (var i = 0; i < W * H; i++) {
        final l = holes.labels[i];
        if (l != 0 && open[l] * 2 < holes.area[l - 1]) domain.bits[i] = 1;
      }
      grow(domain);
      // 제 건물 본체에서 떨어져 옆 건물에 붙어 있는 조각은 옆 건물에 넘긴다
      // (옛 윤곽이 두 동의 경계를 실제 틈과 다르게 그었던 곳 — 학생회관).
      {
        final all = Mask(W, H);
        for (var i = 0; i < W * H; i++) {
          if (lab[i] != 0) all.bits[i] = 1;
        }
        final own = Uint8List(W * H); // 같은 건물끼리만 이어진 덩어리를 찾으려고 건물마다 따로 센다
        for (var i = 0; i < ids.length; i++) {
          final m = Mask(W, H);
          var any = false;
          for (var p = 0; p < W * H; p++) {
            if (lab[p] == i + 1) {
              m.bits[p] = 1;
              any = true;
            }
          }
          if (!any) continue;
          final c = label4(m);
          if (c.count < 2) continue;
          var bi = 0;
          for (var k = 1; k < c.count; k++) {
            if (c.area[k] > c.area[bi]) bi = k;
          }
          final nbr = [for (var k = 0; k < c.count; k++) <int, int>{}];
          for (var p = 0; p < W * H; p++) {
            final l = c.labels[p];
            if (l == 0 || l == bi + 1) continue;
            final x = p % W, y = p ~/ W;
            for (final d in const [
              [1, 0],
              [-1, 0],
              [0, 1],
              [0, -1],
            ]) {
              final nx = x + d[0], ny = y + d[1];
              if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
              final o = lab[ny * W + nx];
              if (o != 0 && o != i + 1) {
                nbr[l - 1][o] = (nbr[l - 1][o] ?? 0) + 1;
              }
            }
          }
          for (var p = 0; p < W * H; p++) {
            final l = c.labels[p];
            if (l == 0 || l == bi + 1 || nbr[l - 1].isEmpty) continue;
            final e = nbr[l - 1].entries.reduce((a, b) => a.value >= b.value ? a : b);
            own[p] = e.key;
          }
        }
        for (var p = 0; p < W * H; p++) {
          if (own[p] != 0) lab[p] = own[p];
        }
      }
      final bb = [
        for (final _ in ids) [W, H, -1, -1],
      ];
      for (var i = 0; i < W * H; i++) {
        if (lab[i] == 0) continue;
        final b = bb[lab[i] - 1], x = i % W, y = i ~/ W;
        if (x < b[0]) b[0] = x;
        if (y < b[1]) b[1] = y;
        if (x > b[2]) b[2] = x;
        if (y > b[3]) b[3] = y;
      }
      // 4) 건물마다 외곽을 딴다
      for (var i = 0; i < ids.length; i++) {
        final id = ids[i];
        if (owners[id] != owner || kKeep.contains(id)) continue;
        if (usedScale.containsKey(id) && usedScale[id]! <= s) {
          continue; // 더 잘게 찍힌 캡처가 이미 떴다
        }
        final ring = rings[id]!;
        // 옛 윤곽 둘레 8m와 새 덩어리가 모두 온전히 찍혀 있어야 한다
        const pad = 8.0;
        var x0 = ((ring.map((p) => p.x).reduce(math.min) - pad - t[1]) / s).floor();
        var y0 = ((ring.map((p) => p.y).reduce(math.min) - pad - t[2]) / s).floor();
        var x1 = ((ring.map((p) => p.x).reduce(math.max) + pad - t[1]) / s).ceil();
        var y1 = ((ring.map((p) => p.y).reduce(math.max) + pad - t[2]) / s).ceil();
        if (x0 < 0 || y0 < 0 || x1 >= W || y1 >= H) continue;
        final b = bb[i];
        if (b[2] < 0) {
          note[id] ??= '그대로 둠 — 새 캡처($f)에 그 자리 건물이 없다';
          continue;
        }
        x0 = math.min(x0, b[0] - 6);
        y0 = math.min(y0, b[1] - 6);
        x1 = math.max(x1, b[2] + 6);
        y1 = math.max(y1, b[3] + 6);
        if (x0 < 0 || y0 < 0 || x1 >= W || y1 >= H) continue;
        final w = x1 - x0 + 1, h = y1 - y0 + 1;
        final mine = Mask(w, h);
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            if (lab[(y0 + y) * W + x0 + x] == i + 1) mine.bits[y * w + x] = 1;
          }
        }
        // 덩어리 둘레 6px 안에 못 쓰는 자리(화면 단추·손으로 그린 표시)가 있으면 이 캡처로는 안 뜬다
        final near = dilate(mine, 6);
        var bad = false;
        for (var y = 0; y < h && !bad; y++) {
          for (var x = 0; x < w; x++) {
            if (near.bits[y * w + x] != 0 && shot.cls[(y0 + y) * W + x0 + x] == kInvalid) {
              bad = true;
              break;
            }
          }
        }
        if (bad) continue;
        // 가는 조각(3px ≈ 0.6m 폭)은 떼어 내고, 가장 큰 덩어리를 건물로 본다. 옛 윤곽이 한 동으로
        // 묶은 건물을 네이버가 좁은 틈으로 띄워 그린 곳(음악관 본관·콘서트홀)은 틈을 메워 잇는다.
        var body = fillHoles(mine);
        var comp = label4(body);
        int biggest(Labeling c) {
          var bi = 0;
          for (var k = 1; k < c.count; k++) {
            if (c.area[k] > c.area[bi]) bi = k;
          }
          return bi;
        }

        int lostOf(Labeling c) {
          final bi = biggest(c);
          var lost = 0;
          for (var k = 0; k < c.count; k++) {
            if (k != bi) lost += c.area[k];
          }
          return lost;
        }

        var bridged = 0;
        for (final r in const [6, 9, 12, 16]) {
          if (lostOf(comp) * 20 <= comp.area[biggest(comp)]) break;
          body = fillHoles(closeM(mine, r));
          comp = label4(body);
          bridged = r;
        }
        // 그래도 떨어져 있는 큰 조각(개발자 모드에서 두 동을 한 건물로 합친 곳 — 국제연수관)은
        // 가장 가까운 두 점을 2m 폭 목으로 잇는다. 15m 넘게 떨어졌으면 버린다.
        var lost = 0, necks = 0;
        final bi = biggest(comp);
        body = Mask(w, h);
        for (var p = 0; p < w * h; p++) {
          if (comp.labels[p] == bi + 1) body.bits[p] = 1;
        }
        List<int> edgeOf(bool Function(int) on) => [
          for (var p = 0; p < w * h; p++)
            if (on(p) &&
                (p % w == 0 ||
                    p % w == w - 1 ||
                    p < w ||
                    p >= w * (h - 1) ||
                    !on(p - 1) ||
                    !on(p + 1) ||
                    !on(p - w) ||
                    !on(p + w)))
              p,
        ];
        final others = [
          for (var k = 0; k < comp.count; k++)
            if (k != bi) k,
        ]..sort((a, b) => comp.area[b] - comp.area[a]);
        for (final k in others) {
          if (comp.area[k] * 20 < comp.area[bi]) continue; // 부스러기
          final ea = edgeOf((p) => body.bits[p] != 0), eb = edgeOf((p) => comp.labels[p] == k + 1);
          var best = 1 << 60, pa = 0, pb = 0;
          for (final a in ea) {
            final ax = a % w, ay = a ~/ w;
            for (final b in eb) {
              final dx = ax - b % w, dy = ay - b ~/ w, d = dx * dx + dy * dy;
              if (d < best) {
                best = d;
                pa = a;
                pb = b;
              }
            }
          }
          if (math.sqrt(best) * s > 15) {
            lost += comp.area[k];
            continue;
          }
          final rr = math.max(2, (1.0 / s).round()), steps = math.sqrt(best).ceil() + 1;
          for (var i = 0; i <= steps; i++) {
            final cx = (pa % w + (pb % w - pa % w) * i / steps).round();
            final cy = (pa ~/ w + (pb ~/ w - pa ~/ w) * i / steps).round();
            for (var y = math.max(0, cy - rr); y <= math.min(h - 1, cy + rr); y++) {
              for (var x = math.max(0, cx - rr); x <= math.min(w - 1, cx + rr); x++) {
                body.bits[y * w + x] = 1;
              }
            }
          }
          for (var p = 0; p < w * h; p++) {
            if (comp.labels[p] == k + 1) body.bits[p] = 1;
          }
          necks++;
        }
        // 가는 조각(3px)을 떼어 낸다 — 다만 그러다 큰 덩어리가 갈라지면(가는 통로로 이어진 두 동) 두지 않는다
        final opened = label4(openM(body, 3));
        if (lostOf(opened) * 20 <= opened.area[biggest(opened)]) {
          final oi = biggest(opened);
          body = Mask(w, h);
          for (var p = 0; p < w * h; p++) {
            if (opened.labels[p] == oi + 1) body.bits[p] = 1;
          }
        }
        body = dilate(body, 1); // 외곽선 반 두께
        final wx0 = t[1] + x0 * s, wy0 = t[2] + y0 * s;
        final traced = simplify([
          for (final p in contour(body)) Pt(wx0 + (p[0] + 0.5) * s, wy0 + (p[1] + 0.5) * s),
        ], 0.35);
        bool inText(double wx, double wy) {
          final x = ((wx - t[1]) / s).floor(), y = ((wy - t[2]) / s).floor();
          return x >= 0 && y >= 0 && x < W && y < H && textZone.bits[y * W + x] != 0;
        }

        final raw = _dropTextNotches(traced, inText, wx0, wy0, w, h, s);
        final side = math.sqrt(polyArea(raw).abs());
        var poly = deSpike(regularize(raw, snapDeg: 14, minEdge: (side * 0.035).clamp(0.9, 1.8), maxAreaDrift: 0.05));
        // 세운 것이 원래 모양에서 벗어나면(둥근 건물·비스듬한 날개) 세우지 않은 것을 쓴다
        final fit = _iou(poly, raw, wx0, wy0, w, h, s);
        final squared = poly.length >= 4 && fit >= 0.955;
        // 그럴 땐 조금 더 세게 펴서(0.8m) 래스터 계단·둥근 귀만 없앤다
        if (!squared) poly = deSpike(simplify(raw, 0.8));
        result[id] = poly = _dropSlivers(poly);
        usedShot[id] = '$f/$owner';
        usedScale[id] = s;
        note[id] =
            '${f.split('_').first}/$owner  '
            '${polyArea(ring).abs().round()}→${polyArea(poly).abs().round()}㎡  '
            '꼭짓점 ${ring.length}→${poly.length}  옛 윤곽과 겹침 ${(_iou(poly, ring, wx0, wy0, w, h, s) * 100).round()}%'
            '${squared ? '' : '  (직각화 안 함 ${(fit * 100).round()}%)'}'
            '${raw.length < traced.length ? '  글씨 자국 ${traced.length - raw.length}점 폄' : ''}'
            '${bridged > 0 ? '  틈 ${(bridged * 2 * s).toStringAsFixed(1)}m까지 이음' : ''}'
            '${necks > 0 ? '  떨어진 동 $necks곳을 목으로 이음' : ''}'
            '${lost > 0 ? '  ⚠ 15m 넘게 떨어진 조각 ${(lost * s * s).round()}㎡ 버림' : ''}';
      }
    }
  }
  for (final id in ids) {
    stdout.writeln(
      '${names[id]!.padRight(12)} '
      '${kKeep.contains(id) ? '그대로 둠(지시)' : note[id] ?? '그대로 둠 — 온전히 찍힌 캡처가 없다(${owners[id]})'}',
    );
  }

  // 눈으로 확인: 캡처 위에 옛 윤곽(빨강)·새 윤곽(초록)
  for (final f in kHiShots.keys) {
    final mine = [
      for (final e in usedShot.entries)
        if (e.value.startsWith('$f/')) e.key,
    ];
    if (mine.isEmpty) continue;
    final im = img.decodeImage(File('$kHiDir/$f').readAsBytesSync())!.convert(numChannels: 3);
    for (final id in mine) {
      final t = kHiShots[f]![owners[id]]!;
      void draw(List<Pt> r, img.Color c, int th) {
        for (var i = 0; i < r.length; i++) {
          final a = r[i], b = r[(i + 1) % r.length];
          img.drawLine(
            im,
            x1: ((a.x - t[1]) / t[0]).round(),
            y1: ((a.y - t[2]) / t[0]).round(),
            x2: ((b.x - t[1]) / t[0]).round(),
            y2: ((b.y - t[2]) / t[0]).round(),
            color: c,
            thickness: th,
          );
        }
      }

      draw(rings[id]!, img.ColorRgb8(235, 60, 60), 1);
      draw(result[id]!, img.ColorRgb8(0, 150, 70), 2);
    }
    File('build/retrace/${tag}_${f.split('.').first}.png').writeAsBytesSync(img.encodePng(im));
  }

  stdout.writeln('[$tag] ${result.length}동 새로 뜸 / ${ids.length}동\n');
  return result;
}

double _r1n(double v) => (v * 10).roundToDouble() / 10;

String _r1(double v) => ((v * 10).roundToDouble() / 10).toString();

/// 이름표 글씨가 건물 가장자리에 걸치면 글씨 모양대로 패이거나 가는 틈이 난다. 글씨 자리에
/// 놓인 꼭짓점 묶음을 빼고 양옆을 곧게 이었을 때 **달라지는 넓이가 거의 다 글씨 자리**면
/// (글씨에 가려 모르는 곳만 바뀌면) 뺀다. 글씨 옆의 진짜 모서리는 빼면 건물 채움이 바뀌므로 남는다.
List<Pt> _dropTextNotches(
  List<Pt> poly,
  bool Function(double, double) inText,
  double wx0,
  double wy0,
  int w,
  int h,
  double s,
) {
  var cur = poly;
  for (var pass = 0; pass < 60; pass++) {
    final n = cur.length;
    final flag = [for (final p in cur) inText(p.x, p.y)];
    if (!flag.contains(true) || !flag.contains(false)) return cur;
    var changed = false;
    final start = flag.indexOf(false);
    for (var k = 0; k < n && !changed; k++) {
      final i = (start + k) % n;
      if (!flag[i]) continue;
      var len = 1;
      while (flag[(i + len) % n]) {
        len++;
      }
      final drop = {for (var j = 0; j < len; j++) (i + j) % n};
      final cand = [
        for (var j = 0; j < n; j++)
          if (!drop.contains(j)) cur[j],
      ];
      k += len - 1;
      if (cand.length < 4) continue;
      final ma = rasterize(
        [
          [
            for (final p in cur) [p.x, p.y],
          ],
        ],
        w,
        h,
        wx0,
        wy0,
        s,
      );
      final mb = rasterize(
        [
          [
            for (final p in cand) [p.x, p.y],
          ],
        ],
        w,
        h,
        wx0,
        wy0,
        s,
      );
      var diff = 0, onText = 0;
      for (var p = 0; p < w * h; p++) {
        if ((ma.bits[p] != 0) == (mb.bits[p] != 0)) continue;
        diff++;
        if (inText(wx0 + (p % w + 0.5) * s, wy0 + (p ~/ w + 0.5) * s)) onText++;
      }
      if (diff > 0 && onText * 100 >= diff * 85) {
        cur = cand;
        changed = true;
      }
    }
    if (!changed) return cur;
  }
  return cur;
}

/// 나갔다가 제자리로 돌아오는 가는 가시(폭 1.2m 안)를 뺀다 — 글씨 자국을 펴거나 직각으로
/// 세우다 생긴다. 짧은 변 양옆의 두 변이 서로 거꾸로 달리면 그 짧은 변의 두 점을 뺀다.
List<Pt> _dropSlivers(List<Pt> poly) {
  var pts = poly;
  for (var pass = 0; pass < 40 && pts.length > 5; pass++) {
    final n = pts.length;
    var cut = -1;
    for (var i = 0; i < n && cut < 0; i++) {
      final a = pts[(i - 1 + n) % n], b = pts[i], c = pts[(i + 1) % n], d = pts[(i + 2) % n];
      final bc = math.sqrt((c.x - b.x) * (c.x - b.x) + (c.y - b.y) * (c.y - b.y));
      if (bc > 1.2) continue;
      final ux = b.x - a.x, uy = b.y - a.y, vx = d.x - c.x, vy = d.y - c.y;
      final lu = math.sqrt(ux * ux + uy * uy), lv = math.sqrt(vx * vx + vy * vy);
      if (lu < 1e-9 || lv < 1e-9) continue;
      if ((ux * vx + uy * vy) / (lu * lv) < -0.9) cut = i; // 155° 넘게 되돌아간다
    }
    if (cut < 0) break;
    final skip = {cut, (cut + 1) % n};
    pts = [
      for (var i = 0; i < n; i++)
        if (!skip.contains(i)) pts[i],
    ];
  }
  return deSpike(pts, maxTurn: 150); // 150° 넘게 꺾이는 모서리는 건물에 없다 — 가시다
}

/// 두 다각형이 겹치는 비율(교집합 ÷ 합집합), 오린 창 격자에서 잰다.
double _iou(List<Pt> a, List<Pt> b, double wx0, double wy0, int w, int h, double s) {
  final ma = rasterize(
    [
      [
        for (final p in a) [p.x, p.y],
      ],
    ],
    w,
    h,
    wx0,
    wy0,
    s,
  );
  final mb = rasterize(
    [
      [
        for (final p in b) [p.x, p.y],
      ],
    ],
    w,
    h,
    wx0,
    wy0,
    s,
  );
  var inter = 0, uni = 0;
  for (var i = 0; i < w * h; i++) {
    final x = ma.bits[i] != 0, y = mb.bits[i] != 0;
    if (x && y) inter++;
    if (x || y) uni++;
  }
  return uni == 0 ? 0 : inter / uni;
}
