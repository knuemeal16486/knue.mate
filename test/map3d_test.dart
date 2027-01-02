import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/campus_building_info.dart' show matchCampusInfo;
import 'package:knue_mate/campus_map_screen.dart' show facilityFocusRequest;
import 'package:knue_mate/features/map/campus_facilities_data.dart';
import 'package:knue_mate/features/map/map3d_data.dart';
import 'package:knue_mate/features/map/map3d_screen.dart';
import 'package:knue_mate/features/map/place_query.dart';
import 'package:knue_mate/features/map/walk_route.dart';
import 'package:knue_mate/housing_iso.dart';
import 'package:knue_mate/housing_model.dart';
import 'package:knue_mate/housing_screen.dart' show HousingFocusRequest, focusFlies;
import 'package:knue_mate/housing_service.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

BaseBuilding _b(String id, {String? name, int floors = 4, bool campus = false}) => BaseBuilding(
  id: id,
  floors: floors,
  officialName: name,
  road: '월탄3길',
  buildingNo: '40-14',
  isCampus: campus,
  ring: const [Offset(0, 0), Offset(12.34, 0), Offset(12.34, 10), Offset(0, 10)],
);

HousingReport _r({int deposit = 100, int rent = 30, int? fee, HousingRoomType? type, String? phone}) => HousingReport(
  buildingId: 'a',
  deposit: deposit,
  monthlyRent: rent,
  maintenanceFee: fee,
  roomType: type,
  features: const ['풀옵션'],
  contactPhone: phone,
  reportedAt: DateTime(2026, 10, 3),
);

Map<String, Object?> _housing(List<HousingReport> reports, {HousingBuildingOverride? edit}) => map3dHousing(
  _b('a', name: '한빛빌'),
  name: '한빛빌',
  edit: edit,
  summary: HousingSummary.from(reports),
  known: null,
);

void main() {
  group('자취방 자료', () {
    test('시세는 방 구조별로, 모르는 관리비는 0이 아니라 null로 넘긴다', () {
      final h = _housing([
        _r(type: HousingRoomType.oneRoom, rent: 30),
        _r(type: HousingRoomType.oneRoom, rent: 34),
        _r(type: HousingRoomType.twoRoom, rent: 50, fee: 5),
      ]);
      expect(h['s'], [
        ['원룸', 100, 32, null, 2, null],
        ['2룸', 100, 50, 5, 1, null],
      ]);
      expect(h['sr'], contains('제보 3건'));
      expect(h['sd'], '2026.10');
      expect(h['a'], '월탄3길 40-14');
    });

    test('관리자가 확인한 번호가 있으면 학생 제보 번호는 빼고, 표시도 다르다', () {
      final only = _housing([_r(phone: '010-0000-1111')]);
      expect(only['ph'], ['010-0000-1111']);
      expect(only['pc'], 0);
      final both = _housing(
        [_r(phone: '010-0000-1111')],
        edit: const HousingBuildingOverride(
          buildingId: 'a',
          name: '한빛빌',
          zone: HousingZone.aroundCu,
          landlordPhone: '010-0000-2222',
        ),
      );
      expect(both['ph'], ['010-0000-2222']);
      expect(both['pc'], 1);
    });

    test('전세 제보는 월세 평균에 섞지 않고 따로 넘긴다', () {
      final h = _housing([
        _r(type: HousingRoomType.oneRoom, deposit: 200, rent: 30),
        _r(type: HousingRoomType.oneRoom, deposit: 3800, rent: 0),
      ]);
      expect(h['s'], [
        ['원룸', 200, 30, null, 1, null],
      ]);
      expect(h['j'], [
        [3800, '원룸 · 학생 제보'],
      ]);
    });

    test('빈 값은 빼고, 지도에 없는 새 건물도 세울 수 있게 윤곽을 준다', () {
      final h = map3dHousing(_b('a', name: '한빛빌'), name: '한빛빌', edit: null, summary: null, known: null);
      expect(h.keys, isNot(contains('s')));
      expect(h.keys, isNot(contains('ph')));
      expect(h.keys, isNot(contains('sr')));
      expect((h['r']! as List)[1], [12.3, 0.0]);
    });

    test('교내 건물과 이름만 붙은 가게는 자취방이 아니다', () {
      expect(isMap3dHousing(_b('a', name: '한빛빌', campus: true), null, null, null), isFalse);
      expect(isMap3dHousing(_b('a', name: '왕천파닭'), null, null, null), isFalse);
      for (final n in ['문화빌딩', '수정아파트 상가', '서호 e타운 상가', '교수아파트 다동']) {
        expect(isMap3dHousing(_b('a', name: n), null, null, null), isFalse, reason: n);
      }
      for (final n in ['한빛빌', '드림빌라 D동', '태암수정아파트 101동', '교원학사']) {
        expect(isMap3dHousing(_b('a', name: n), null, null, null), isTrue, reason: n);
      }
      expect(isMap3dHousing(_b('a', name: '왕천파닭'), null, HousingSummary.from([_r()]), null), isTrue);
    });
  });

  test('교내 건물은 층마다 구역과 호실을 넘기고, 자료 없는 중간 층은 뺀다', () {
    final m = map3dCampus(
      const BuildingData(
        name: '음악관',
        shortName: '음악',
        description: '연습실',
        position: LatLng(36.6, 127.3),
        color: Colors.blue,
        floors: [
          FloorData(floor: '본관 1F', rooms: ['101 사무실']),
          FloorData(floor: '후관 3F', rooms: ['301 연습실']),
          FloorData(floor: 'B1', rooms: ['기계실']),
        ],
      ),
    );
    expect(m['f'], [
      [3, [['후관', ['301 연습실']]]],
      [1, [['본관', ['101 사무실']]]],
      [-1, [[null, ['기계실']]]],
    ]);
  });

  test('학생들이 부르는 줄임말도 넘겨 지도 검색이 앱과 같은 말로 찾는다', () {
    BuildingData b(String n) => BuildingData(
      name: n,
      shortName: '',
      description: '',
      position: const LatLng(36.6, 127.3),
      color: Colors.blue,
      floors: const [],
    );
    expect(map3dCampus(b('자연과학관'))['al'], ['자연관', '자관']);
    expect(map3dCampus(b('미술관')).containsKey('al'), isFalse);
    // 이름이 틀리면 줄임말이 조용히 빠진다. 모두 실제 건물 이름이어야 한다.
    final src = File('lib/building_data.dart').readAsStringSync();
    final names = {for (final m in RegExp(r"'([^']+)': _BuildingMeta\(").allMatches(src)) m[1]!};
    expect(names, containsAll(kBuildingAliases.keys));
  });

  test('호연관: 번호가 있는 방은 지도에도 번호와 함께 넘어간다', () {
    final json = jsonDecode(File('assets/buildings/knue_buildings.json').readAsStringSync());
    final raw = (json['buildings'] as List).firstWhere((b) => b['name'] == '호연관');
    final numbered = [
      for (final f in raw['floors'] as List)
        for (final fac in f['facilities'] as List)
          if (fac['room_number'] != null) '${fac['room_number']} ${fac['name']}'.trim(),
    ];
    final m = map3dCampus(
      BuildingData(
        name: '호연관',
        shortName: '호연',
        description: '',
        position: const LatLng(36.6, 127.3),
        color: Colors.blue,
        floors: [
          for (final f in raw['floors'] as List)
            FloorData(
              floor: f['floor'],
              rooms: [for (final fac in f['facilities'] as List) facilityLabel(fac as Map)],
            ),
        ],
      ),
    );
    final sent = [
      for (final f in m['f'] as List)
        for (final section in f[1] as List) ...section[1] as List,
    ];
    expect(numbered, isNotEmpty);
    expect(sent, containsAll(numbered));
  });

  test('편의시설 시간: 주말 휴무·24시간', () {
    final now = DateTime(2026, 12, 31);
    final all = {for (final f in kFacilities) f.name.trim(): map3dFacility(f, now, vacation: false)};
    expect(all['연수원 공감']!['h'], [[540, 1080]]);
    expect(all.values.where((f) => f['w'] == 1), isNotEmpty);
    expect(all.values.where((f) => f['h'] == 'all'), isNotEmpty);
    // 정류장은 시간이 없다.
    expect(all.values.where((f) => f['k'] == 'bus_stop' && f.containsKey('h')), isEmpty);
  });

  test('편의시설의 건물·층·호실이 건물 안내 자료에 있다', () {
    final json = jsonDecode(File('assets/buildings/knue_buildings.json').readAsStringSync());
    final floors = <String, Map<String, List<String>>>{
      for (final b in json['buildings'])
        b['name']: {
          for (final f in b['floors'])
            f['floor']: [for (final r in f['facilities']) r['name'] as String],
        },
    };
    final placed = kFacilities.where((f) => f.place != null).toList();
    expect(placed, hasLength(9));
    for (final f in placed) {
      final p = f.place!;
      final floor = p.floor > 0 ? '${p.floor}F' : 'B${-p.floor}';
      expect(map3dFacility(f, DateTime(2027), vacation: false)['at'], [p.building, p.floor, ?p.room]);
      if (p.building == '관리동') continue; // 층별 자료가 없는 건물
      expect(floors[p.building], contains(floor), reason: f.name);
      if (p.room case final r?) expect(floors[p.building]![floor], contains(r), reason: f.name);
    }
  });

  // 가게 자리에서 잡힌 건물을 보내면 3D 지도가 모르는 상가라 안 움직이거나, 옆 원룸의 카드가 떴다.
  test('편의시설의 지도에서 보기는 제 건물·층이나 제자리로만 간다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final buildings = (await CampusBase.load()).buildings;
    await loadBuildingData();
    final infoById = matchCampusInfo(buildings, kBuildings);

    for (final f in kFacilities) {
      final r = facilityFocusRequest(f, 1);
      expect((r.lat, r.lon), (f.position.latitude, f.position.longitude), reason: f.name);
      if (f.place case final p?) {
        expect((r.buildingName, r.floor, r.room), (p.building, p.floor, p.room), reason: f.name);
        expect(infoById.values.map((i) => i.name), contains(p.building), reason: f.name);
      } else {
        // 그 자리에서 어느 건물이 잡혀도 그 건물을 열지 않는다.
        expect([null, ...buildings].every((b) => focusFlies(r, b, infoById[b?.id])), isTrue, reason: f.name);
      }
    }

    // 건물의 지도에서 보기와 이름으로 찾는 요청은 그 건물을 연다.
    for (final MapEntry(key: id, value: info) in infoById.entries) {
      final b = buildings.firstWhere((b) => b.id == id);
      final at = info.position;
      expect(focusFlies(HousingFocusRequest.at(at.latitude, at.longitude, 1), b, info), isFalse, reason: info.name);
      final named = HousingFocusRequest.room(info.name, 1, null, 1, lat: 36.6, lon: 127.35);
      expect(focusFlies(named, b, info), isFalse);
      expect(focusFlies(named, null, null), isTrue);
    }
  });

  group('처음 보여 줄 곳', () {
    test('층·호실은 그대로, 호실은 번호만', () {
      expect(map3dFocus(campusName: '인문과학관', level: 3, room: '301호 강의실'), {
        't': 'focus', 'n': '인문과학관', 'f': 3, 'r': '301호',
      });
      expect(map3dFocus(housingId: 'x'), {'t': 'focus', 'b': 'x'});
      expect(map3dFocus(), isNull);
      expect(map3dFocus(housingMode: true), {'t': 'focus', 'mode': 'h'});
    });
  });

  group('지도가 하는 말', () {
    test('아는 말만 알아듣고 깨진 말에도 안 죽는다', () {
      expect(Map3dEvent.parse('{"t":"open","b":"437"}').buildingId, '437');
      expect(Map3dEvent.parse('{"t":"open"}').type, Map3dEventType.other);
      expect(Map3dEvent.parse('{"t":"sel","on":true,"b":null}').selected, isTrue);
      expect(Map3dEvent.parse('{"t":"fail","why":"lost"}').reason, 'lost');
      expect(Map3dEvent.parse('{"t":"나중에 생긴 말"}').type, Map3dEventType.other);
      expect(Map3dEvent.parse('깨짐').type, Map3dEventType.other);
      expect(Map3dEvent.parse('[1]').type, Map3dEventType.other);
    });

    test('길찾기: 출발·도착 자리를 읽고, 못 찾으면 길 없이 답한다', () {
      final e = Map3dEvent.parse('{"t":"way","id":3,"a":[1,2.5],"b":[10,20,30,40]}');
      expect(e.type, Map3dEventType.way);
      expect(e.way, 3);
      expect(e.from, const [Offset(1, 2.5)]);
      expect(e.to, const [Offset(10, 20), Offset(30, 40)]);
      expect(Map3dEvent.parse('{"t":"way","id":3,"a":["x"],"b":5}').from, isEmpty);
      expect(map3dWay(3, const WalkRoute([Offset(1, 2.54), Offset(10, 20)], 19.7)), {
        't': 'way',
        'id': 3,
        'p': [1.0, 2.5, 10.0, 20.0],
        'd': 20,
      });
      expect(map3dWay(4, null), {'t': 'way', 'id': 4});
    });

    test('앱이 보내는 말은 따옴표·줄바꿈이 있어도 한 줄 자바스크립트다', () {
      final js = map3dCall({'t': 'data', 'x': '따옴표 " 와\n줄바꿈'});
      expect(js.split('\n'), hasLength(1));
      expect(jsonDecode(js.substring(5, js.length - 1)), {'t': 'data', 'x': '따옴표 " 와\n줄바꿈'});
    });
  });

  test('편의시설: 공휴일·방학이면 지도에 까닭을 넘긴다', () {
    Map<String, Map<String, Object?>> at(DateTime now, {required bool vacation}) => {
      for (final f in kFacilities) f.name.trim(): map3dFacility(f, now, vacation: vacation),
    };
    final newYear = at(DateTime(2027, 1, 1), vacation: true);
    expect(newYear['연수원 공감']!['q'], '공휴일');
    expect(newYear['교내 서점']!['o'], 1);
    expect(newYear['CU 학생회관']!.containsKey('q'), isFalse);
    expect(at(DateTime(2027, 1, 6), vacation: true)['연수원 공감']!['q'], '방학');
    expect(at(DateTime(2027, 4, 6), vacation: false)['연수원 공감']!.containsKey('q'), isFalse);
  });

  group('여는 도중 앱이 꺼진 폰', () {
    final now = DateTime(2026, 12, 31);
    test('한 번이면 가볍게, 두 번이면 쉬었다가 다시', () {
      Map3dMode at(int n, Duration ago) => map3dModeFor(crashes: n, lastCrashAt: now.subtract(ago), now: now);
      expect(map3dModeFor(crashes: 0, lastCrashAt: null, now: now), Map3dMode.full);
      expect(at(1, const Duration(minutes: 1)), Map3dMode.lite);
      expect(at(2, const Duration(days: 1)), Map3dMode.off);
      expect(at(2, const Duration(days: 15)), Map3dMode.lite);
    });

    test('기기에 적어 두고, 무사하면 지운다', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await Map3dGuard.mode(now), Map3dMode.full);
      await Map3dGuard.opening(now);
      expect(await Map3dGuard.mode(now), Map3dMode.lite);
      await Map3dGuard.opening(now);
      expect(await Map3dGuard.mode(now), Map3dMode.off);
      await Map3dGuard.survived();
      expect(await Map3dGuard.mode(now), Map3dMode.full);
      // 받는 동안 지운 셈은 그리기 시작하면 되살리되, 두 번 세지 않는다.
      await Map3dGuard.restart(now);
      await Map3dGuard.restart(now);
      expect(await Map3dGuard.mode(now), Map3dMode.lite);
    });
  });

  // 글자 하나만 틀려도 지도가 통째로 안 열리는데, 앱은 조용히 기존 지도로 돌아간다.
  test('앱에 담긴 지도 화면의 코드가 읽힌다', () {
    final page = File('assets/map3d/index.html').readAsStringSync();
    final dir = Directory.systemTemp.createTempSync('map3d');
    addTearDown(() => dir.deleteSync(recursive: true));
    final codes = RegExp(
      r'<script([^>]*)>(.*?)</script>',
      dotAll: true,
    ).allMatches(page);
    expect(codes, isNotEmpty);
    for (final m in codes) {
      final f = File('${dir.path}/a.${m[1]!.contains('module') ? 'mjs' : 'js'}')
        ..writeAsStringSync(m[2]!);
      final ProcessResult r;
      try {
        r = Process.runSync('node', ['--check', f.path]);
      } on ProcessException {
        return markTestSkipped('node가 없어 확인하지 못했다');
      }
      expect(r.exitCode, 0, reason: '${r.stderr}');
    }
  });

  // 느린 인터넷에서는 파일 하나에 50초가 걸린다. 다 받은 뒤에만 알려서, 앱이 30초 만에 멈춘 줄 알고 닫았다.
  test('지도 파일을 받는 동안에도 1초쯤마다 앱에 알린다', () {
    final page = File('assets/map3d/index.html').readAsStringSync();
    final code = page.substring(page.indexOf('let only=null;'), page.indexOf('async function manifest('));
    final script =
        '''
let now=0,ready=false,gotB=0;const performance={now:()=>now},msg={},MF={},SE='fa',SF=/^x/,SN={},SC=[],core=()=>[],sizeOf=()=>0,fileOf=()=>['a',6000];
const said=[],kept=[],say=()=>said.push([gotB,kept.length]),store={match:async()=>null,put:async(p,r)=>{kept.push((await r.arrayBuffer()).byteLength)}};
let i=0,reply=()=>new Response(new ReadableStream({pull(c){if(i++<100){now+=500;c.enqueue(new Uint8Array(60))}else c.close()}}));const get=async()=>reply();
$code
await raw('a');const during=said.filter(s=>!s[1]);
reply=()=>({arrayBuffer:async()=>new ArrayBuffer(6000)});await raw('a');
console.log(JSON.stringify({during,gotB,kept}));
''';
    final ProcessResult r;
    try {
      r = Process.runSync('node', ['--input-type=module', '-e', script]);
    } on ProcessException {
      return markTestSkipped('node가 없어 확인하지 못했다');
    }
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final out = jsonDecode('${r.stdout}') as Map;
    final during = out['during'] as List;
    expect(during.length, inInclusiveRange(25, 50));
    // 다 받기 전에는 받은 것으로 치지 않는다.
    expect(during.map((s) => s[0]), everyElement(0));
    // 스트림을 못 쓰는 응답도 예전처럼 받는다.
    expect(out['gotB'], 12000);
    expect(out['kept'], [6000, 6000]);
  });

  // 카드가 열린 채 다른 곳으로 옮겨 가면, 화면에 없는 건물의 카드가 그대로 남았다.
  test('건물이 아닌 자리로 가면 열려 있던 카드를 닫는다', () {
    final page = File('assets/map3d/index.html').readAsStringSync();
    final code = page.substring(page.indexOf('function focus(m){'), page.indexOf('/* 톺아보기의 물결이 일 자리'));
    final script =
        '''
let sel={n:'인문과학관'},yaw=0,mode='c';const did=[],A={B:[],H:[]},at=(x,y)=>[x,y],fly=(x,z)=>did.push('fly '+x+' '+z),close=()=>{did.push('close');sel=null},choose=()=>{},fold=()=>{},paint=()=>{},setZone=()=>{};
$code
focus({x:3,y:4});focus({x:5,y:6});console.log(JSON.stringify(did));
''';
    final ProcessResult r;
    try {
      r = Process.runSync('node', ['-e', script]);
    } on ProcessException {
      return markTestSkipped('node가 없어 확인하지 못했다');
    }
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(jsonDecode('${r.stdout}'), ['close', 'fly 3 4', 'fly 5 6']);
  });

  test('앱에 담긴 지도 화면은 같은 판이고, 시세·연락처가 들어 있지 않다', () {
    final page = File('assets/map3d/index.html').readAsStringSync();
    expect(page, contains('FMT=$kMap3dFormat'));
    expect(page, contains('window.KnueMap'));
    expect(page, contains('<html lang="ko"'), reason: '여는 쪽이 이 자리에 밝기·가볍게 표시를 끼운다');
    expect(page, contains('OpenStreetMap 기여자'));
    expect(page, contains("SN={sp:'봄',su:'여름',fa:'가을',wi:'겨울'}"), reason: '계절을 고를 수 있어야 한다');
    expect(page, isNot(contains('fonts.googleapis.com')), reason: '인터넷 없이 열어도 단추가 보여야 한다');
    expect(RegExp(r'01[016]-\d{3,4}-\d{4}').hasMatch(page), isFalse);
  });

  test('주소를 안 넣고 만든 앱에서는 기존 3D 둘러보기를 쓴다', () {
    expect(kMap3dUrl, isEmpty);
    expect(map3dSupported, isFalse);
  });
}
