"""북쪽 구역 이사 — Firestore 개발자 수정 쪽 계획을 만든다(읽기만 한다).

    python3 -I tool/fix_north_frame_firestore.py          # → build/retrace/north_move.json
    node tool/retrace_push_rings.js build/retrace/north_move.json [--write]   # 승인 뒤에만

에셋의 북쪽 구역은 tool/fix_north_frame.py가 옮겼다. 개발자 모드에서 그리거나 고해상도로
다시 떠 넣은 교내 건물 외곽선은 Firestore에 **옛 틀 좌표로** 들어 있어서, 같은 식으로
옮겨야 새 에셋의 바닥과 맞는다. 옮기는 것은 교내 건물 중 옛 틀에서 north 캡처가 가져간
자리에 있는 것뿐이다 — 교외 건물은 지적도(제자리) 기준으로 그린 것이라 두고,
위치 표시(housing_landmarks)는 위도·경도라 상관없다.

⚠️ 에셋은 앱 버전을 따라가고 Firestore는 모든 버전이 같이 본다. 새 에셋이 든 버전이
스토어에 올라온 뒤에 실행한다. 그 전에 실행하면 옛 버전에서, 늦게 실행하면 새 버전에서
북쪽 교내 건물이 바닥과 10~50m 어긋나 보인다. 두 번 돌리면 한 번 더 옮겨지므로
`app_settings/housing_data`의 northFrame이 2면 멈춘다(쓰는 도구가 같이 적는다).
"""
import importlib.util
import json
import os
import urllib.request


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


seeds = load('tool/retrace_fetch_seeds.py', 'seeds')
OUT = 'build/retrace/north_move.json'
OLD = {'core': (-201.2, -215.0, 1793, 843), 'north': (-236.5, -712.5, 1611, 842),
       'south': (-116.8, 163.5, 1759, 839)}
OLD_SCALE = 0.619
NEW_NORTH = (0.67925, -309.75, -742.75)


def owner(x, y):
    best, who = 0, None
    for name, (tx, ty, w, h) in OLD.items():
        px, py = round((x - tx) / OLD_SCALE), round((y - ty) / OLD_SCALE)
        if 0 <= px < w and 0 <= py < h:
            score = min(px, w - 1 - px, py, h - 1 - py) + 1
            if score > best:
                best, who = score, name
    return who


def fix(p):
    tx, ty = OLD['north'][0], OLD['north'][1]
    s, nx, ny = NEW_NORTH
    return [round((p[0] - tx) / OLD_SCALE * s + nx, 2), round((p[1] - ty) / OLD_SCALE * s + ny, 2)]


def centre(ring):
    return sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring)


def raw_ring(raw):
    """Firestore 값 그대로(반올림 없이). 닫힌 고리 처리는 하지 않는다."""
    out = []
    for p in raw or []:
        if isinstance(p, dict) and 'x' in p and 'y' in p:
            out.append([p['x'], p['y']])
        elif isinstance(p, list) and len(p) >= 2:
            out.append([p[0], p[1]])
    return out if len(out) >= 3 else None


def main():
    flag = json.load(urllib.request.urlopen(
        'https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/app_settings/housing_data?key=%s'
        % (seeds.PROJECT, seeds.KEY)))['fields'].get('northFrame', {})
    if flag.get('integerValue') == '2':
        raise SystemExit('이미 옮겼다(housing_data.northFrame 2).')
    overrides = seeds.fetch('housing_building_overrides')
    custom = seeds.fetch('housing_custom_buildings')
    asset = json.load(open(seeds.ASSET))
    if asset.get('northFrame') != 2:
        raise SystemExit('에셋을 먼저 옮긴다(tool/fix_north_frame.py).')
    campus_ids = {b['id'] for b in asset['buildings'] if b.get('campus')}
    merged_campus = {o['mergedWith'] for i, o in overrides.items() if i in campus_ids and o.get('mergedWith')}

    def custom_on_campus(cid, ring):
        # 교내 표시가 없는 추가 건물은 (옮긴 뒤 자리가) 새 부지 윤곽 안인지로 본다
        cx, cy = centre(ring)
        spot = fix([cx, cy]) if owner(cx, cy) == 'north' else [cx, cy]
        return custom[cid].get('isCampus') is True or cid in merged_campus or any(
            seeds.inside(spot, poly) for poly in asset['outline'])

    moves = []
    for bid, o in sorted(overrides.items()):
        ring = raw_ring(o.get('customRing'))
        if not ring or seeds.gone(o):
            continue
        if bid in campus_ids:
            on_campus = True
        elif bid in custom:
            on_campus = custom_on_campus(bid, ring)
        else:
            on_campus = False  # 교외 건물(지적도 기준)
        if on_campus and owner(*centre(ring)) == 'north':
            moves.append({'doc': 'housing_building_overrides/' + bid, 'field': 'customRing',
                          'name': o.get('name') or '', 'ring': [fix(p) for p in ring]})
    for cid, c in sorted(custom.items()):
        o = overrides.get(cid) or {}
        ring = raw_ring(c.get('ring'))
        if not ring or seeds.gone(o):
            continue
        # override에 customRing이 있어도 옮긴다 — 그 값이 지워지면 이 윤곽이 다시 보인다
        if custom_on_campus(cid, ring) and owner(*centre(ring)) == 'north':
            moves.append({'doc': 'housing_custom_buildings/' + cid, 'field': 'ring',
                          'name': o.get('name') or c.get('name') or '', 'ring': [fix(p) for p in ring]})

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w') as f:
        json.dump({'northFrame': 2, 'moves': moves}, f, ensure_ascii=False, separators=(',', ':'))
    for m in moves:
        print('  %-44s %s' % (m['doc'], m['name']))
    print('%s: 옮길 외곽선 %d개 (건물 수정 %d · 추가 건물 %d)' % (
        OUT, len(moves), sum(m['field'] == 'customRing' for m in moves), sum(m['field'] == 'ring' for m in moves)))


if __name__ == '__main__':
    main()
