"""실제 앱에 보이는 교내 건물(에셋 + Firestore 개발자 수정)을 추적 씨앗으로 받아 적는다.

    python3 -I tool/retrace_fetch_seeds.py   # → tool/mapsrc/retrace_seed_live.json

앱은 에셋 건물에 개발자 수정(삭제·병합·외곽선)을 덮어 그린다. 교내 건물은 대부분
그렇게 고쳐져 있어서 에셋 윤곽만 새로 떠서는 화면이 안 바뀐다 — 화면에 보이는 건물
(합친 건물·직접 그린 건물 포함)을 씨앗으로 삼아 retrace_campus.dart가 한 번 더 뜬다.
읽기만 한다(공개 읽기 컬렉션). 규칙은 tool/bake_overrides.dart와 같다.
"""
import json
import urllib.parse
import urllib.request

PROJECT = 'knue-mate'
KEY = 'AIzaSyBRA5y_n7yZcthH8LWc7ivY2fn7O9lrHY4'  # bake_overrides.dart와 같은 공개 웹 키
ASSET = 'assets/housing/campus_traced.json'
ASSET_SEEDS = 'tool/mapsrc/retrace_seed.json'  # 고치기 전 에셋 윤곽(retrace_campus.dart가 적어 둔다)
OUT = 'tool/mapsrc/retrace_seed_live.json'


def plain(v):
    if 'arrayValue' in v:
        return [plain(x) for x in v['arrayValue'].get('values', [])]
    if 'mapValue' in v:
        return {k: plain(x) for k, x in v['mapValue'].get('fields', {}).items()}
    for k in ('stringValue', 'booleanValue', 'doubleValue'):
        if k in v:
            return v[k]
    if 'integerValue' in v:
        return int(v['integerValue'])
    return None


def fetch(collection):
    out, token = {}, None
    while True:
        q = {'pageSize': '300', 'key': KEY}
        if token:
            q['pageToken'] = token
        url = 'https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/%s?%s' % (
            PROJECT, collection, urllib.parse.urlencode(q))
        body = json.load(urllib.request.urlopen(url))
        for d in body.get('documents', []):
            out[d['name'].split('/')[-1]] = {k: plain(v) for k, v in d.get('fields', {}).items()}
        token = body.get('nextPageToken')
        if not token:
            return out


def ring_of(raw):
    pts = []
    for p in raw or []:
        if isinstance(p, dict) and 'x' in p and 'y' in p:
            pts.append([round(p['x'], 1), round(p['y'], 1)])
        elif isinstance(p, list) and len(p) >= 2:
            pts.append([round(p[0], 1), round(p[1], 1)])
    if len(pts) > 3 and pts[0] == pts[-1]:
        pts.pop()
    return pts if len(pts) >= 3 else None


def gone(o):
    return bool(o) and (o.get('isDeleted') is True or bool(o.get('mergedWith')))


def inside(pt, poly):
    x, y = pt
    hit = False
    for i in range(len(poly)):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % len(poly)]
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            hit = not hit
    return hit


def north_frame():
    url = 'https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/app_settings/housing_data?key=%s' % (
        PROJECT, KEY)
    v = json.load(urllib.request.urlopen(url))['fields'].get('northFrame', {})
    return int(v.get('integerValue', 1))


def main():
    # 에셋은 북쪽 구역을 제자리로 옮겼는데(northFrame 2) Firestore가 아직 옛 틀이면 씨앗이 어긋난다.
    if json.load(open(ASSET)).get('northFrame', 1) != north_frame():
        raise SystemExit('에셋과 Firestore의 북쪽 구역 틀이 다르다 — tool/fix_north_frame_firestore.py 머리말을 본다.')
    overrides = fetch('housing_building_overrides')
    custom = fetch('housing_custom_buildings')
    data = json.load(open(ASSET))
    before = json.load(open(ASSET_SEEDS))
    campus = [b for b in data['buildings'] if b.get('campus')]
    out = {}
    for b in campus:
        o = overrides.get(b['id'])
        if gone(o):
            continue
        name = (o or {}).get('name') or b.get('name') or ''
        out[b['id']] = {'name': name, 'ring': ring_of((o or {}).get('customRing')) or before[b['id']],
                        'parts': [b['id']]}
    # 합친 건물 → 거기 들어간 에셋 건물들. 손으로 고친 윤곽이 건물을 못 덮은 곳에서 길잡이가 된다.
    parts = {}
    for b in campus:
        o = overrides.get(b['id'])
        if o and o.get('mergedWith'):
            parts.setdefault(o['mergedWith'], []).append(b['id'])
    merged_campus = set(parts)
    for cid in sorted(custom):
        c, o = custom[cid], overrides.get(cid)
        if gone(o):
            continue
        ring = ring_of((o or {}).get('customRing')) or ring_of(c.get('ring'))
        if not ring:
            continue
        centre = (sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring))
        on_campus = c.get('isCampus') is True or cid in merged_campus or any(
            inside(centre, poly) for poly in data['outline'])
        if on_campus:
            out[cid] = {'name': (o or {}).get('name') or c.get('name') or '', 'ring': ring,
                        'parts': parts.get(cid, [])}
    with open(OUT, 'w') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    print('%s: 교내에 보이는 건물 %d동 (에셋 %d · 합치거나 그린 건물 %d)' % (
        OUT, len(out), sum(1 for k in out if k in before), sum(1 for k in out if k not in before)))


if __name__ == '__main__':
    main()
