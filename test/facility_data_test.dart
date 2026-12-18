import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/campus_facilities_data.dart';
import 'package:latlong2/latlong.dart';

void main() {
  // 구조로 옮기기 전 글자. 값이 바뀌면 여기서 걸린다.
  const before = {
    '연수원 공감 ': '09:00~18:00',
    '도서관 공감': '08:00~20:00',
    '브리드 커피': '09:00~18:00',
    'CU 학생회관': '24시간 무인',
    'CU 다정관': '24시간 무인',
    '교원대 우체국': '09:00~18:00 (주말 휴무)',
    '학생회관 식당': '11:00~14:00 / 17:00~19:00',
    '교내 서점': '09:00~18:00 (주말 휴무)',
    '기숙사 식당': '07:00~19:00',
    '농협은행 교원대출장소': '09:00~16:00 (주말 휴무)',
    'CU 뉴교원대원룸점': '24시간',
    'CU 한국교원대점': '24시간',
    '셀프빨래방': '24시간 무인',
  };

  test('13곳은 구조를 갖고, detail 글자는 옮기기 전과 같다', () {
    for (final e in before.entries) {
      final f = kFacilities.firstWhere((f) => f.name == e.key);
      expect(f.hours, isNotNull, reason: e.key);
      expect(f.detail, e.value, reason: e.key);
    }
  });

  test('구조가 있는 시설은 정확히 13곳이다', () {
    expect(kFacilities.where((f) => f.hours != null).length, 13);
  });

  test('시간 구조가 없는 시설(관리자 추가 등)은 넘긴 글자를 그대로 보인다', () {
    const f = MapFacility(
      name: '임시',
      type: FacilityType.cafe,
      position: LatLng(0, 0),
      detail: '점심에만',
    );
    expect(f.hours, isNull);
    expect(f.detail, '점심에만');
    expect(f.detailFor(vacation: true), '점심에만');
  });
}
