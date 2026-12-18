import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/campus_map_screen.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('강의실 검색 결과는 건물·층·호실과 좌표를 지도 요청으로 옮긴다', () {
    const building = BuildingData(
      name: '음악관',
      shortName: '음악관',
      description: '',
      position: LatLng(36.6075107, 127.3614496),
      color: Colors.purple,
      floors: [
        FloorData(floor: '후관 2F', rooms: ['213 후관관리실']),
      ],
    );
    final r = classroomFocusRequest(building, {
      'floor': '후관 2F',
      'room': '213 후관관리실',
    }, 7);
    expect(r.buildingName, '음악관');
    expect(r.floor, '후관 2F');
    expect(r.room, '213 후관관리실');
    expect(r.seq, 7);
    // 지도에서 건물을 못 찾을 때 옮겨 갈 자리.
    expect(r.lat, 36.6075107);
    expect(r.lon, 127.3614496);
  });

  test('층 값이 숫자여도 그대로 넘긴다', () {
    const building = BuildingData(
      name: 'x',
      shortName: 'x',
      description: '',
      position: LatLng(1, 2),
      color: Colors.grey,
      floors: [],
    );
    final r = classroomFocusRequest(building, {'floor': 3, 'room': '301'}, 1);
    expect(r.floor, 3);
    expect(r.room, '301');
  });
}
