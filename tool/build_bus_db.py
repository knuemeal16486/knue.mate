#!/usr/bin/env python3
"""청주 버스 CSV 두 개(공공데이터포털, CP949) → 앱용 정적 버스 DB(JSON).

사용:
  python3 tool/build_bus_db.py "<노선별 노드 현황 CSV>" "<버스정보시스템 CSV>" [--out assets/bus/cheongju_db.json]

결과 형식(schema 1):
  routes: [{id, no, label, seq}]   seq = 정류장 인덱스 목록(CSV 순번 순서)
  stops:  [{id, name, no?, lat, lon, routes}]   no = 표지판의 정류장 번호, routes = routes 인덱스 목록

주의:
- 노선별 노드 CSV에는 정류장 말고 도로 지점(교차로·건물 표지)이 절반 가까이 섞여 있다.
  정류장 ID는 12자, 도로 지점은 13자다(공식 노선 10개의 정류장 848칸과 순서까지 같다 —
  test/bus_static_db_test.dart가 고정한다). 도로 지점을 넣으면 검색에서 버스가 안 서는 곳이 나온다.
- 번호는 버스정보시스템 CSV에서 좌표가 같은 것으로 붙인다(이름은 바뀐 곳이 있다). 몇 곳은 못 찾는다.
- CSV에는 노선 방향(upDownCd)이 없다. 노선 하나의 순번은
  양방향이 이어진 한 줄이라 방향은 여기서 나누지 않는다(방향은 API 또는 스냅샷).
- 결정적이다: 같은 입력이면 같은 출력(정렬 고정, 공백 없는 JSON).
"""
import argparse
import csv
import json
import re
import sys
from collections import OrderedDict

HEADER_ROUTE = "국가대중교통정보센터(TAGO)노선(ID)"
HEADER_NO = "노선 번호"
HEADER_SEQ = "지점 순번"
HEADER_NODE = "국가대중교통정보센터(TAGO)지점(ID)"
HEADER_NAME = "명칭"
HEADER_LON = "경도(x좌표)"
HEADER_LAT = "위도(Y좌표)"

# 명백히 틀린 좌표만 거른다(청주 북부 36.86, 동부 127.66까지 실데이터에 있다).
BBOX = (127.0, 127.9, 36.2, 37.0)
CITY_CODE = 33010
AS_OF = "2026-11-18"
STOP_ID_LEN = 12
SAME_SPOT = 0.00001  # 약 1m


def normalize_route_no(raw):
    """'B3 단축' → ('B3', '단축'). 숫자·영문 노선 번호만 남긴다."""
    text = raw.strip()
    m = re.match(r"^(\S+)\s*(.*)$", text)
    if not m:
        raise ValueError(f"빈 노선 번호: {raw!r}")
    return m.group(1), m.group(2)


def load_numbers(csv_path):
    """버스정보시스템 CSV → [(번호, 이름, 경도, 위도)]."""
    with open(csv_path, encoding="cp949", newline="") as f:
        return [
            (r["서비스ID"].strip(), r["정류소명"].strip(), float(r["좌표(X)"]), float(r["좌표(Y)"]))
            for r in csv.DictReader(f)
        ]


def number_of(stop, numbers):
    """같은 자리의 번호. 한 자리에 둘이면 이름이 같은 것, 그래도 못 가리면 None."""
    near = [n for n in numbers if abs(n[2] - stop["lon"]) < SAME_SPOT and abs(n[3] - stop["lat"]) < SAME_SPOT]
    if len(near) > 1:
        near = [n for n in near if n[1] == stop["name"]]
    return near[0][0] if len(near) == 1 else None


def build(csv_path, numbers_path):
    numbers = load_numbers(numbers_path)
    routes = OrderedDict()  # routeId → dict
    stops = OrderedDict()   # nodeId → dict
    with open(csv_path, encoding="cp949", newline="") as f:
        for row in csv.DictReader(f):
            rid = row[HEADER_ROUTE].strip()
            no, _variant = normalize_route_no(row[HEADER_NO])  # 단축 등은 label에 원문 그대로
            nid = row[HEADER_NODE].strip()
            if len(nid) != STOP_ID_LEN:
                continue
            name = row[HEADER_NAME].strip()
            lon = float(row[HEADER_LON])
            lat = float(row[HEADER_LAT])
            if not (BBOX[0] <= lon <= BBOX[1] and BBOX[2] <= lat <= BBOX[3]):
                raise ValueError(f"청주 밖 좌표: {nid} {name} {lon},{lat}")
            seq = int(row[HEADER_SEQ])

            if rid not in routes:
                routes[rid] = {"id": rid, "no": no, "label": row[HEADER_NO].strip(), "rows": []}
            elif routes[rid]["no"] != no:
                raise ValueError(f"같은 노선 ID에 다른 번호: {rid} {routes[rid]['no']} / {no}")
            routes[rid]["rows"].append((seq, nid))

            if nid not in stops:
                stop = {"id": nid, "name": name, "lat": lat, "lon": lon, "routes": []}
                no = number_of(stop, numbers)
                stops[nid] = {"id": nid, "name": name, **({"no": no} if no else {}), "lat": lat, "lon": lon, "routes": []}
            elif stops[nid]["name"] != name:
                raise ValueError(f"같은 정류장 ID에 다른 이름: {nid} {stops[nid]['name']} / {name}")

    route_list = []
    route_index = {}
    for i, (rid, r) in enumerate(routes.items()):
        route_index[rid] = i
        ordered = [nid for _, nid in sorted(r["rows"], key=lambda t: t[0])]
        route_list.append({"id": rid, "no": r["no"], "label": r["label"], "seq": ordered})

    stop_index = {}
    stop_list = []
    for i, (nid, s) in enumerate(stops.items()):
        stop_index[nid] = i
        stop_list.append(s)
    for rl in route_list:
        for nid in rl["seq"]:
            s = stop_list[stop_index[nid]]
            ri = route_index[rl["id"]]
            if ri not in s["routes"]:
                s["routes"].append(ri)

    # seq 값을 정류장 인덱스로 바꾼다(크기 줄이기)
    for rl in route_list:
        rl["seq"] = [stop_index[nid] for nid in rl["seq"]]
    for s in stop_list:
        s["routes"].sort()

    return {
        "schema": 1,
        "asOf": AS_OF,
        "cityCode": CITY_CODE,
        "routes": [{"id": r["id"], "no": r["no"], "label": r["label"], "seq": r["seq"]} for r in route_list],
        "stops": stop_list,
    }


def self_check(db):
    """최소 검증: 정류장마다 노선 1개 이상, 노선 순번이 정류장을 가리킨다."""
    assert db["routes"], "노선이 없다"
    for r in db["routes"]:
        assert r["seq"], f"빈 순번 {r['id']}"
        for si in r["seq"]:
            assert 0 <= si < len(db["stops"]), f"정류장 인덱스 범위 밖 {r['id']}"
    for s in db["stops"]:
        assert s["routes"], f"노선 없는 정류장 {s['id']}"


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("csv_path")
    ap.add_argument("numbers_path")
    ap.add_argument("--out", default="assets/bus/cheongju_db.json")
    args = ap.parse_args(argv)

    db = build(args.csv_path, args.numbers_path)
    self_check(db)
    text = json.dumps(db, ensure_ascii=False, separators=(",", ":"))
    with open(args.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    numbered = sum("no" in s for s in db["stops"])
    print(f"노선 {len(db['routes'])}개 · 정류장 {len(db['stops'])}개(번호 {numbered}개) · {len(text.encode('utf-8'))} bytes → {args.out}")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
