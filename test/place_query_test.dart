import 'package:flutter/material.dart' show Colors;
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/features/map/place_query.dart';
import 'package:latlong2/latlong.dart';

BuildingData b(String name, String short, List<FloorData> floors) => BuildingData(
  name: name,
  shortName: short,
  description: '',
  position: const LatLng(36.6, 127.4),
  color: Colors.teal,
  floors: floors,
);

final science = b('자연과학관', '자관', const [
  FloorData(floor: '3F', rooms: ['302 물리실험실', '305']),
  FloorData(floor: '4F', rooms: ['407 강의실']),
]);
final edu = b('종합교육관', '종교관', const [
  FloorData(floor: '3F', rooms: ['304 강의실']),
  FloorData(floor: '5F', rooms: ['505-1 세미나실']),
]);
final union1 = b('제1학생회관', '학생회관', const [FloorData(floor: '1F', rooms: [])]);
final union2 = b('제2학생회관', '제2학생회관', const [FloorData(floor: '1F', rooms: [])]);
final library = b('미래도서관', '도서관', const [
  FloorData(floor: '1F', rooms: []),
  FloorData(floor: 'R (B1)', rooms: ['B104 세미나실']),
]);
final all = [science, edu, union1, union2, library];

void main() {
  group('약칭', () {
    test('사용자가 알려 준 약칭으로 건물을 찾는다', () {
      expect(buildingMatchesQuery(science, '자연관'), isTrue);
      expect(buildingMatchesQuery(edu, '종교관'), isTrue);
      expect(buildingMatchesQuery(union1, '학관'), isTrue);
      expect(buildingMatchesQuery(union2, '학관'), isTrue);
      expect(buildingMatchesQuery(science, '종교관'), isFalse);
    });
  });

  group('parseRoomQuery', () {
    test('약칭 + 호실 → 그 층', () {
      final h = parseRoomQuery('자연관 302호', all).single;
      expect((h.building.name, h.floor, h.room, h.known), ('자연과학관', '3F', '302 물리실험실', true));
    });

    test('띄어쓰기·호 없이도', () {
      expect(parseRoomQuery('자연관302', all).single.room, '302 물리실험실');
      expect(parseRoomQuery('종교관 304', all).single.building.name, '종합교육관');
    });

    test('포털 표기(건물-호실-분반)', () {
      final h = parseRoomQuery('자연과학관-407-0', all).single;
      expect((h.floor, h.room), ('4F', '407 강의실'));
    });

    test('붙은 번호(505-1)가 실제 호실이면 그 방', () {
      expect(parseRoomQuery('종교관 505-1', all).single.room, '505-1 세미나실');
      expect(parseRoomQuery('종합교육관-304-0', all).single.room, '304 강의실');
    });

    test('자료에 없는 호실은 번호로 층을 짐작한다', () {
      final h = parseRoomQuery('자연관 340', all).single;
      expect((h.floor, h.room, h.known), ('3F', '340호', false));
    });

    test('짐작한 층이 자료에 없으면 층 번호만', () {
      final h = parseRoomQuery('자연관 512', all).single;
      expect((h.floor, h.known), (5, false));
    });

    test('지하 호실', () {
      final h = parseRoomQuery('도서관 B104', all).single;
      expect((h.building.name, h.floor, h.room), ('미래도서관', 'R (B1)', 'B104 세미나실'));
    });

    test('약칭이 두 건물에 걸치면 둘 다', () {
      expect([for (final h in parseRoomQuery('학관 101', all)) h.building.name], ['제1학생회관', '제2학생회관']);
    });

    test('건물이나 호실이 없으면 빈 목록', () {
      expect(parseRoomQuery('자연관', all), isEmpty);
      expect(parseRoomQuery('302', all), isEmpty);
      expect(parseRoomQuery('없는관 302', all), isEmpty);
    });
  });

  test('호실 번호로 층', () {
    expect([for (final r in ['440', '308호', '1103', 'B104', '실험실']) floorFromRoom(r)], [4, 3, 11, -1, null]);
  });
}
