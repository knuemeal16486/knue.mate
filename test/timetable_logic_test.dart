import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart' show Color;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/features/timetable/timetable_logic.dart';
import 'package:knue_mate/features/timetable/timetable_model.dart';

ClassSlot slot(int day, String from, String to, {String? b, dynamic floor, String? room}) {
  int m(String s) => int.parse(s.split(':')[0]) * 60 + int.parse(s.split(':')[1]);
  return ClassSlot(
    weekday: day,
    startMin: m(from),
    endMin: m(to),
    buildingName: b,
    floor: floor,
    room: room,
  );
}

TimetableCourse course(String name, List<ClassSlot> slots, {String id = ''}) =>
    TimetableCourse(id: id.isEmpty ? name : id, name: name, colorIndex: 0, slots: slots);

void main() {
  everytimeCases();
  // 2026-03-04 = 수요일
  final wed0930 = DateTime(2026, 3, 4, 9, 30);

  group('nextClass', () {
    final week = [
      course('물리학', [slot(3, '09:00', '10:15', b: '자연과학관', floor: 3, room: '302호')]),
      course('교육학', [slot(3, '13:00', '14:15'), slot(5, '10:30', '11:45')]),
    ];

    test('수업 중이면 그 수업', () {
      final n = nextClass(week, wed0930)!;
      expect(n.course.name, '물리학');
      expect(n.ongoing, isTrue);
      expect(nextClassWhen(n, wed0930), '수업 중 · 45분 남음');
    });

    test('끝나는 분은 지난 수업으로 본다', () {
      final n = nextClass(week, DateTime(2026, 3, 4, 10, 15))!;
      expect(n.course.name, '교육학');
      expect(n.ongoing, isFalse);
      expect(nextClassWhen(n, DateTime(2026, 3, 4, 10, 15)), '오늘 13:00');
    });

    test('한 시간 안이면 남은 분', () {
      final now = DateTime(2026, 3, 4, 12, 35);
      expect(nextClassWhen(nextClass(week, now)!, now), '25분 뒤 · 13:00');
    });

    test('오늘 끝났으면 다음 수업일', () {
      final now = DateTime(2026, 3, 4, 18);
      final n = nextClass(week, now)!;
      expect(n.start, DateTime(2026, 3, 6, 10, 30));
      expect(nextClassWhen(n, now), '금요일 10:30');
    });

    test('내일', () {
      final now = DateTime(2026, 3, 5, 20);
      expect(nextClassWhen(nextClass(week, now)!, now), '내일 10:30');
    });

    test('금요일 저녁이면 다음 주 수요일', () {
      final n = nextClass(week, DateTime(2026, 3, 6, 19))!;
      expect(n.start, DateTime(2026, 3, 11, 9));
    });

    test('비었으면 null', () {
      expect(nextClass(const [], wed0930), isNull);
    });
  });

  test('장소 글자', () {
    expect(slotPlace(slot(1, '09:00', '10:00', b: '자연과학관', floor: 3, room: '302호')), '자연과학관 3층 302호');
    expect(slotPlace(slot(1, '09:00', '10:00', b: '미래도서관', floor: 'B1', room: '세미나실')), '미래도서관 지하 1층 세미나실');
    expect(slotPlace(slot(1, '09:00', '10:00', b: '체육관')), '체육관');
    expect(slotPlace(slot(1, '09:00', '10:00', room: '온라인')), '온라인');
    expect(slotPlace(slot(1, '09:00', '10:00')), '');
  });

  group('겹침', () {
    final a = slot(1, '09:00', '10:15');
    test('같은 요일에 걸치면 겹친다', () {
      expect(slotsOverlap(a, slot(1, '10:00', '11:00')), isTrue);
    });
    test('끝과 시작이 맞닿으면 안 겹친다', () {
      expect(slotsOverlap(a, slot(1, '10:15', '11:00')), isFalse);
    });
    test('다른 요일은 안 겹친다', () {
      expect(slotsOverlap(a, slot(2, '09:00', '10:15')), isFalse);
    });
    test('고치는 과목 자신과는 겹침으로 안 친다', () {
      final saved = [course('물리학', [a], id: 'p')];
      final draft = course('물리학', [slot(1, '09:30', '10:30')], id: 'p');
      expect(overlapsIn(saved, draft), isEmpty);
      final other = course('화학', [slot(1, '09:30', '10:30')], id: 'c');
      expect(overlapsIn(saved, other).single.name, '물리학');
    });
  });

  group('주간 격자', () {
    test('기본은 월~금 9~18시', () {
      final l = layoutWeek([course('a', [slot(2, '10:00', '11:00')])]);
      expect((l.days, l.startHour, l.endHour), (5, 9, 18));
    });
    test('토요일·이른·늦은 수업에 맞춰 늘인다', () {
      final l = layoutWeek([
        course('a', [slot(6, '08:30', '09:20'), slot(1, '18:00', '20:40')]),
      ]);
      expect((l.days, l.startHour, l.endHour), (6, 8, 21));
    });
  });

  group('저장 형식', () {
    test('왕복', () {
      final c = [
        TimetableCourse(
          id: 'x',
          name: '물리학',
          professor: '김교수',
          colorIndex: 3,
          slots: [slot(3, '09:00', '10:15', b: '자연과학관', floor: 'B1', room: '302호')],
        ),
      ];
      final back = decodeTimetable(encodeTimetable(c));
      expect(back.single.name, '물리학');
      expect(back.single.professor, '김교수');
      expect(back.single.colorIndex, 3);
      final s = back.single.slots.single;
      expect((s.weekday, s.startMin, s.endMin, s.buildingName, s.floor, s.room), (3, 540, 615, '자연과학관', 'B1', '302호'));
    });
    test('깨진 값은 빈 시간표, 잘못된 줄만 버린다', () {
      expect(decodeTimetable(null), isEmpty);
      expect(decodeTimetable('{'), isEmpty);
      expect(decodeTimetable('[1,2]'), isEmpty);
      final raw = '{"v":1,"courses":['
          '{"id":"a","name":"좋음","color":1,"slots":[{"d":1,"s":540,"e":600},{"d":9,"s":540,"e":600},{"d":2,"s":600,"e":540}]},'
          '{"id":"b","slots":[]},'
          '"엉뚱한 값"'
          ']}';
      final back = decodeTimetable(raw);
      expect(back.single.name, '좋음');
      expect(back.single.slots.length, 1);
    });
  });

  test('강의실 후보', () {
    const b = BuildingData(
      name: '자연과학관',
      shortName: '자연',
      description: '',
      position: LatLng(0, 0),
      color: Color(0xFF000000),
      floors: [
        FloorData(floor: 1, rooms: ['101호', '102호']),
        FloorData(floor: 3, rooms: ['302호 물리실험실']),
      ],
    );
    expect(roomCandidates(b, '').length, 3);
    expect(roomCandidates(b, '물리').single['room'], '302호 물리실험실');
    expect(roomCandidates(b, '3').single['floor'], 3);
  });

  test('과목 이름 후보', () {
    const names = ['일반물리학', '물리교육론', '현대물리학', '교육학개론', '물리학실험'];
    expect(courseNameCandidates(names, '물리').take(2), ['물리교육론', '물리학실험']);
    expect(courseNameCandidates(names, '물리 학'), containsAll(['일반물리학', '현대물리학', '물리학실험']));
    expect(courseNameCandidates(names, ' '), isEmpty);
  });
}

// 에브리타임 실제 시간표에서 본 것(2026-12-18): 교육실습처럼 시간 없는 과목, 밤 10시까지 수업,
// 호실을 번호로만 적는 경우(자연과학관-440-0).
void everytimeCases() {
  test('시간 없는 과목도 저장·복원된다', () {
    final c = course('교육실습I', const []);
    final back = decodeTimetable(encodeTimetable([c]));
    expect(back.single.name, '교육실습I');
    expect(back.single.slots, isEmpty);
    expect(nextClass(back, DateTime(2026, 3, 4, 9)), isNull);
  });

  test('밤 10시 수업까지 격자가 늘어난다', () {
    final l = layoutWeek([course('초등미술교육방법론', [slot(4, '18:00', '22:00')])]);
    expect((l.startHour, l.endHour), (9, 22));
  });

  test('호실 번호로 층을 짐작한다', () {
    expect(floorFromRoom('440'), 4);
    expect(floorFromRoom('308호'), 3);
    expect(floorFromRoom('1103'), 11);
    expect(floorFromRoom('B104'), isNull);
    expect(floorFromRoom('실험실'), isNull);
  });

  test('시각 글자는 에타처럼 12시간', () {
    expect([for (final h in [8, 12, 13, 21]) hourLabel(h)], ['8', '12', '1', '9']);
  });
}
