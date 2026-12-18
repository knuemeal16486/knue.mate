"""북쪽 구역을 제자리로 옮긴다(한 번 쓰는 이사 도구, 2026-12-18).

옛 north.png를 0.619 m/px로 놓았던 탓에 북쪽 구역이 (516, -402)를 중심으로 8.9% 줄어
있었다(실제 0.67925 m/px — tool/trace_map.dart 머리말). 바닥 층은 고친 배율로 다시 뜬
결과에서 가져오고, 다시 만들 수 없는 것(교내 건물·손으로 넣은 트랙·주차 띠)은 좌표만 옮긴다.

    cp assets/housing/campus_traced.json /tmp/asset_before.json
    dart run tool/trace_map.dart && dart run tool/build_index.dart   # 에셋을 덮어쓴다
    cp assets/housing/campus_traced.json /tmp/rebuilt.json
    git checkout assets/housing/campus_traced.json                   # 되돌린 뒤
    python3 -I tool/fix_north_frame.py /tmp/rebuilt.json [--write]

build_index 결과를 통째로 쓰지 않는 까닭은 CLAUDE.md "지도 데이터 다시 만들기" — 교내 건물의
이름·용도와 다시 뜬 외곽선이 사라진다. 그래서 건물은 지금 에셋 것을 두고 좌표만 옮긴다.
이미 옮긴 에셋에 또 돌리면 건물이 한 번 더 옮겨지므로, 표식(`northFrame: 2`)이 있으면 멈춘다.
"""
import io
import json
import re
import sys

ASSET = 'assets/housing/campus_traced.json'
SEEDS = 'tool/mapsrc/retrace_seed.json'  # 고해상도로 다시 뜨기 전 교내 건물 윤곽(옛 틀)

# 다시 뜬 결과에서 통째로 가져오는 키(캡처에서 나온 바닥 층).
GROUND = ['pavementFull', 'pavement', 'courts', 'stallStrips', 'paths', 'crosswalks', 'greens',
          'greensOutside', 'outline', 'facilities', 'parking', 'parkingStalls', 'fieldLines',
          'pois', 'major', 'water']

OLD = {'core': (-201.2, -215.0, 1793, 843), 'north': (-236.5, -712.5, 1611, 842),
       'south': (-116.8, 163.5, 1759, 839)}
OLD_SCALE = 0.619
NEW_NORTH = (0.67925, -309.75, -742.75)


def owner(x, y):
    """옛 틀에서 그 자리를 가져간 캡처 — 테두리에서 가장 먼 캡처가 이긴다(trace_map과 같은 규칙)."""
    best, who = 0, None
    for name, (tx, ty, w, h) in OLD.items():
        px, py = round((x - tx) / OLD_SCALE), round((y - ty) / OLD_SCALE)
        if 0 <= px < w and 0 <= py < h:
            score = min(px, w - 1 - px, py, h - 1 - py) + 1
            if score > best:
                best, who = score, name
    return who


def fix(p):
    """옛 틀의 north 좌표 → 제자리."""
    tx, ty = OLD['north'][0], OLD['north'][1]
    s, nx, ny = NEW_NORTH
    return [round((p[0] - tx) / OLD_SCALE * s + nx, 2), round((p[1] - ty) / OLD_SCALE * s + ny, 2)]


def centroid(ring):
    return sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring)


def span(text, key):
    k = '"%s":' % key
    i = text.index(k) + len(k)
    while text[i].isspace():
        i += 1
    opener = text[i]
    closer = {'{': '}', '[': ']'}[opener]
    depth, j = 0, i
    while True:
        if text[j] == opener:
            depth += 1
        elif text[j] == closer:
            depth -= 1
            if depth == 0:
                return i, j + 1
        j += 1


def dumps(v):
    return json.dumps(v, ensure_ascii=False, separators=(',', ':'))


def nearest(items, target):
    def d(v):
        c = centroid(v)
        return (c[0] - target[0]) ** 2 + (c[1] - target[1]) ** 2
    i = min(range(len(items)), key=lambda k: d(items[k]))
    return i, d(items[i]) ** 0.5


def main():
    rebuilt_path = [a for a in sys.argv[1:] if not a.startswith('--')][0]
    text = io.open(ASSET, encoding='utf-8', newline='').read()
    asset = json.loads(text)
    if asset.get('northFrame') == 2:
        sys.exit('이미 옮긴 에셋이다(northFrame 2).')
    rebuilt_text = io.open(rebuilt_path, encoding='utf-8', newline='').read()
    rebuilt = json.loads(rebuilt_text)
    seeds = json.load(open(SEEDS))

    # 1) 손으로 넣은 것. 다시 뜬 결과에는 없으니 옮겨서 다시 넣는다.
    #    · 대운동장 트랙(facilities)과 그 안 잔디(greens) — 매끈한 50각형.
    #    · 주차 띠 7개 — 길이가 딱 떨어지는 값(26.0·22.0·18.0)이고 폭 4.8.
    hand_track = [v for v in asset['facilities'] if len(v) == 50]
    hand_field = [v for v in asset['greens'] if len(v) == 50]
    assert len(hand_track) == 1 and len(hand_field) == 1, '손으로 넣은 트랙·잔디를 못 찾았다'
    hand_strips = [s for s in asset['stallStrips'] if s['w'] == 4.8 and s['l'] in (26.0, 22.0, 18.0)]
    assert len(hand_strips) == 7, '손으로 넣은 주차 띠가 7개가 아니다: %d' % len(hand_strips)

    facilities = rebuilt['facilities']
    track = [fix(p) for p in hand_track[0]]
    i, dist = nearest(facilities, centroid(track))
    assert dist < 40, '다시 뜬 결과에서 대운동장을 못 찾았다(%.0fm)' % dist
    facilities[i] = track

    greens, outside = rebuilt['greens'], rebuilt['greensOutside']
    field = [fix(p) for p in hand_field[0]]
    i, dist = nearest(greens, centroid(field))
    assert dist < 40 and not outside[i], '다시 뜬 결과에서 대운동장 잔디를 못 찾았다(%.0fm)' % dist
    greens[i] = field

    strips = rebuilt['stallStrips']
    added = 0
    for s in hand_strips:
        s = dict(s)
        if owner(*s['c']) == 'north':
            s['c'] = fix(s['c'])
            s['l'] = round(s['l'] * NEW_NORTH[0] / OLD_SCALE, 1)
        # 제자리를 찾은 새 추적이 같은 띠를 잡았으면 겹쳐 넣지 않는다
        if all((t['c'][0] - s['c'][0]) ** 2 + (t['c'][1] - s['c'][1]) ** 2 > 36 for t in strips):
            strips.append(s)
            added += 1

    # 2) 바닥 층을 옮긴다.
    replaced = {'facilities': dumps(facilities), 'greens': dumps(greens), 'stallStrips': dumps(strips)}
    for key in GROUND:
        if key in replaced:
            value = replaced[key]
        else:
            a, b = span(rebuilt_text, key)
            value = rebuilt_text[a:b]
        a, b = span(text, key)
        text = text[:a] + value + text[b:]

    # 3) 교내 건물: 옛 틀에서 north 캡처가 가져간 자리의 건물만 옮긴다. 어느 틀에서 떴는지는
    #    다시 뜨기 전 윤곽(씨앗)의 무게중심으로 정한다 — retrace_campus.dart와 같은 규칙.
    moved = []
    for b in asset['buildings']:
        if not b.get('campus'):
            continue
        seed = seeds.get(b['id'], b['ring'])
        if owner(*centroid(seed)) != 'north':
            continue
        ring = dumps([fix(p) for p in b['ring']])
        pat = re.compile(r'("id":"%s"[^{}]*?"ring":)\[\[.*?\]\]' % re.escape(b['id']))
        text, n = pat.subn(lambda m: m.group(1) + ring, text, count=1)
        assert n == 1, b['id']
        moved.append(b.get('name') or b['id'])

    # 4) 표식
    body = text.rstrip()
    text = body[:-1] + ',"northFrame":2}' + text[len(body):]

    after = json.loads(text)
    for key in asset:
        if key not in GROUND and key != 'buildings':
            assert asset[key] == after[key], '%s가 바뀌었다' % key
    for x, y in zip(asset['buildings'], after['buildings']):
        assert {k: v for k, v in x.items() if k != 'ring'} == {k: v for k, v in y.items() if k != 'ring'}
        assert x.get('campus') or x['ring'] == y['ring'], '교외 건물이 바뀌었다: %s' % x['id']
    print('바닥 층 %d개 키를 다시 뜬 것으로 바꿈 · 손 트랙·잔디 다시 넣음 · 손 주차 띠 %d/7' % (len(GROUND), added))
    print('옮긴 교내 건물 %d동: %s' % (len(moved), ', '.join(moved)))
    if '--write' in sys.argv:
        io.open(ASSET, 'w', encoding='utf-8', newline='').write(text)
        print('→ %s (%d KB)' % (ASSET, len(text) // 1024))
    else:
        print('보기만 했다. 쓰려면 --write')


main()
