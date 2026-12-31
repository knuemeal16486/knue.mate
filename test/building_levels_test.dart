import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/features/map/building_levels.dart';
import 'package:latlong2/latlong.dart';

BuildingData _b(String name, List<(dynamic, List<String>)> floors) =>
    BuildingData(
      name: name,
      shortName: name,
      description: '',
      position: const LatLng(0, 0),
      color: Colors.grey,
      floors: [for (final f in floors) FloorData(floor: f.$1, rooms: f.$2)],
    );

/// 앱(`loadBuildingData`)과 같은 식으로 에셋을 읽는다.
List<BuildingData> _asset() {
  final json = jsonDecode(
    File('assets/buildings/knue_buildings.json').readAsStringSync(),
  );
  return [
    for (final b in json['buildings'] as List)
      _b(b['name'] as String, [
        for (final f in b['floors'] as List)
          (
            f['floor'],
            [
              for (final fac in f['facilities'] as List)
                facilityLabel(fac as Map),
            ],
          ),
      ]),
  ];
}

void main() {
  test('층 값을 층 번호로 읽는다', () {
    expect(parseLevelNumber('3F'), 3);
    expect(parseLevelNumber(3), 3);
    expect(parseLevelNumber('3'), 3);
    expect(parseLevelNumber('B1'), -1);
    expect(parseLevelNumber('b2'), -2);
    expect(parseLevelNumber('R (B1)'), -1);
    expect(parseLevelNumber(-2), -2);
    expect(parseLevelNumber('12F (남자)'), 12);
    expect(parseLevelNumber('본관 2F'), 2);
    expect(parseLevelNumber('후관 3F'), 3);
    expect(parseLevelNumber('3층'), 3);
    expect(parseLevelNumber('지하 1층'), -1);
  });

  test('못 읽는 층 값은 null', () {
    expect(parseLevelNumber('옥상'), isNull);
    expect(parseLevelNumber(''), isNull);
    expect(parseLevelNumber(0), isNull);
    expect(parseLevelNumber(null), isNull);
    expect(parseLevelNumber('M'), isNull);
  });

  test('층 글자에서 구역 이름을 뗀다', () {
    expect(levelSectionName('12F (남자)'), '남자');
    expect(levelSectionName('본관 2F'), '본관');
    expect(levelSectionName('R (B1)'), 'R');
    expect(levelSectionName('3F'), isNull);
    expect(levelSectionName(3), isNull);
  });

  test('층 목록은 위에서 아래로, 지상·지하 층수를 센다', () {
    final lv = buildingLevels(
      _b('인문과학관', [
        ('4F', ['401']),
        ('3F', ['301']),
        ('2F', ['201']),
        ('1F', ['101']),
      ]),
    )!;
    expect(lv.above, 4);
    expect(lv.below, 0);
    expect([for (final l in lv.levels) l.short], ['4', '3', '2', '1']);
    expect(lv.byNumber(3)!.label, '3층');
    expect(lv.byNumber(3)!.sections.single.rooms, ['301']);
    expect(lv.byNumber(5), isNull);
  });

  test('같은 층으로 읽힌 줄은 구역으로 나뉘고, 빠진 층도 칸이 있다', () {
    final lv = buildingLevels(
      _b('다정관', [
        ('7F (남자)', ['701']),
        ('7F (여자)', ['751', '752']),
        ('B1', ['편의점']),
      ]),
    )!;
    expect(lv.above, 7);
    expect(lv.below, 1);
    expect(lv.levels.length, 8);
    expect(lv.levels.last.short, 'B1');
    expect(lv.levels.last.label, '지하 1층');
    final seven = lv.byNumber(7)!;
    expect([for (final s in seven.sections) s.name], ['남자', '여자']);
    expect(seven.sections[1].rooms, ['751', '752']);
    expect(seven.isEmpty, isFalse);
    expect(lv.byNumber(3)!.isEmpty, isTrue);
  });

  test('같은 층·같은 구역 줄은 한 구역으로 합친다', () {
    final lv = buildingLevels(
      _b('x', [
        ('2F', ['201']),
        (2, ['202']),
      ]),
    )!;
    expect(lv.byNumber(2)!.sections.single.rooms, ['201', '202']);
  });

  test('못 읽는 줄만 빠진다. 전부 못 읽으면 null', () {
    final lv = buildingLevels(
      _b('x', [
        ('옥상', ['정원']),
        ('2F', ['201']),
      ]),
    )!;
    expect(lv.above, 2);
    expect([for (final l in lv.levels) l.short], ['2', '1']);
    expect(buildingLevels(_b('y', [('옥상', ['정원'])])), isNull);
    expect(buildingLevels(_b('z', [])), isNull);
    // 지상층을 하나도 못 읽으면 층 높이를 정할 수 없다.
    expect(buildingLevels(_b('w', [('B1', ['창고'])])), isNull);
  });

  test('levelOf는 자료의 층 값으로 층을 찾는다', () {
    final lv = buildingLevels(
      _b('음악관', [
        ('본관 1F', ['101']),
        ('후관 3F', ['301']),
      ]),
    )!;
    expect(levelOf(lv, '후관 3F')!.number, 3);
    expect(levelOf(lv, 1)!.number, 1);
    expect(levelOf(lv, '옥상'), isNull);
    expect(levelOf(lv, '9F'), isNull);
  });

  test('실제 에셋 16동의 지상·지하 층수', () {
    const expected = <String, (int, int)>{
      '다정관': (12, 1),
      '다감관': (11, 0),
      '대학본부': (6, 0),
      '종합교육관': (7, 0),
      '제2학생회관': (2, 0),
      '인문과학관': (4, 0),
      '호연관': (4, 0),
      '미래도서관': (6, 1),
      '제1학생회관': (3, 0),
      '미술관': (3, 0),
      '자연과학관': (4, 0),
      '융합과학관': (5, 0),
      '체육관': (3, 0),
      '교육연구관': (6, 0),
      '교양학관': (4, 0),
      '음악관': (3, 0),
    };
    final got = <String, (int, int)>{};
    for (final b in _asset()) {
      final lv = buildingLevels(b);
      expect(lv, isNotNull, reason: b.name);
      got[b.name] = (lv!.above, lv.below);
      // 자료의 모든 줄이 어느 층엔가 들어갔다.
      final rooms = [
        for (final l in lv.levels)
          for (final s in l.sections) ...s.rooms,
      ];
      expect(
        rooms.length,
        b.floors.fold<int>(0, (n, f) => n + f.rooms.length),
        reason: b.name,
      );
    }
    expect(got, expected);
  });

  test('호실 번호는 room·room_number 어느 이름으로 적혀 있어도 읽는다', () {
    expect(facilityLabel({'room': '301', 'name': '강의실'}), '301 강의실');
    expect(facilityLabel({'room_number': '101', 'name': '강의실'}), '101 강의실');
    expect(facilityLabel({'room': null, 'room_number': 102, 'name': '연구실'}), '102 연구실');
    expect(facilityLabel({'room': '', 'name': ' 휴게실 '}), '휴게실');
    expect(facilityLabel({'room': '103'}), '103');
    expect(facilityLabel({}), '');
  });

  test('호연관: 자료에 번호가 있는 방은 모두 번호와 함께 나온다', () {
    final json = jsonDecode(
      File('assets/buildings/knue_buildings.json').readAsStringSync(),
    );
    final raw = (json['buildings'] as List).firstWhere(
      (b) => b['name'] == '호연관',
    );
    final numbered = [
      for (final f in raw['floors'] as List)
        for (final fac in f['facilities'] as List)
          if (fac['room_number'] != null) fac,
    ];
    expect(numbered, isNotEmpty);
    final shown = [
      for (final f in _asset().firstWhere((b) => b.name == '호연관').floors)
        ...f.rooms,
    ];
    for (final fac in numbered) {
      expect(shown, contains('${fac['room_number']} ${fac['name']}'.trim()));
    }
  });

  test('음악관 2층은 본관·후관 두 구역', () {
    final music = _asset().firstWhere((b) => b.name == '음악관');
    final two = buildingLevels(music)!.byNumber(2)!;
    expect([for (final s in two.sections) s.name], ['본관', '후관']);
  });
}
