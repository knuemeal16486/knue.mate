import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_courses.dart';
import 'package:knue_mate/academic_data.dart';

void main() {
  late Courses courses;
  late Requirements reqs;
  setUpAll(() {
    courses = parseCourses(
      jsonDecode(File('assets/academic/courses.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    reqs =
        parseAcademicFile(
              'requirements.json',
              File('assets/academic/requirements.json').readAsStringSync(),
            )
            as Requirements;
  });

  test('asset covers every year and department of requirements.json', () {
    expect(courses.years.keys.toSet(), reqs.years.keys.toSet());
    for (final e in reqs.years.entries) {
      final y = courses.years[e.key]!;
      expect(
        y.departments.keys.toSet(),
        e.value.departments.map((d) => d.id).toSet(),
        reason: '${e.key}',
      );
      expect(y.tracks, hasLength(11), reason: '${e.key} 초등 심화');
      expect(y.teaching.keys.toSet(), {'12', '34'});
    }
  });

  test('parseCourses rejects bad schema and bad slots', () {
    Map<String, dynamic> doc(Object slots) => {
      'schema': 1,
      'asOf': '2026-12-12',
      'years': {
        '2026': {
          'source': 's',
          'teaching': {},
          'practicum': [],
          'departments': {
            'x': [
              {
                'no': '1',
                'name': 'n',
                'star': false,
                'credits': 3,
                'hours': '3-3-0',
                'slots': slots,
                'area': 'a',
              },
            ],
          },
          'tracks': [],
        },
      },
    };
    expect(
      parseCourses(doc(['1~2-1'])).years[2026]!.departments['x'],
      hasLength(1),
    );
    expect(() => parseCourses(doc(['5학기'])), throwsFormatException);
    expect(() => parseCourses(doc([])), throwsFormatException);
    expect(
      () => parseCourses({
        ...doc(['1-1']),
        'schema': 2,
      }),
      throwsFormatException,
    );
    expect(() => parseCourses({'schema': 1}), throwsFormatException);
  });

  test('expandSlot splits grade bands', () {
    expect(expandSlot('3-2'), ['3-2']);
    expect(expandSlot('1~2-1'), ['1-1', '2-1']);
    expect(expandSlot('3~4-2'), ['3-2', '4-2']);
  });

  test('history 2024: courses land in their semester, ★ first', () {
    final plan = semesterPlan(
      courses.years[2024]!,
      deptId: 'history',
      college: 2,
    );
    final s21 = plan['2-1']!.where((e) => e.kind == PlanKind.major).toList();
    expect(s21.first.name, '역사교육론');
    expect(s21.first.star, isTrue);
    expect(s21.map((e) => e.name), contains('한국고대사'));
    expect(
      plan['1-1']!.where((e) => e.kind == PlanKind.major).map((e) => e.name),
      containsAll(['한국사개론', '동양사개론', '서양사개론']),
    );
    // 제1·2대학 교직: 교육학개론 1학년 2학기.
    expect(
      plan['1-2']!.where((e) => e.kind == PlanKind.teaching).map((e) => e.name),
      contains('교육학개론'),
    );
    // 교육실습Ⅰ 3-2, Ⅱ 4-1. 초등 참관실습은 없다.
    final practicum = {
      for (final k in kSemesterKeys)
        for (final e in plan[k]!)
          if (e.kind == PlanKind.practicum) e.name: k,
    };
    expect(practicum, {'교육실습Ⅰ': '3-2', '교육실습Ⅱ': '4-1'});
  });

  test('korean: banded courses show in both grades with a label', () {
    final plan = semesterPlan(
      courses.years[2026]!,
      deptId: 'korean',
      college: 2,
    );
    for (final k in ['1-2', '2-2']) {
      final e = plan[k]!.firstWhere((e) => e.name == '국어교육론');
      expect(e.band, '1~2학년 중');
      expect(e.otherSlots, isEmpty);
    }
  });

  test('elementary + 과학 심화: track courses, repeated slots, 참관실습', () {
    final plan = semesterPlan(
      courses.years[2026]!,
      deptId: 'elementary',
      college: 1,
      trackId: 'science',
    );
    final bio = plan['2-1']!.firstWhere((e) => e.name == '기초생물학및실험');
    expect(bio.kind, PlanKind.track);
    expect(bio.otherSlots, ['1-2', '2-2']);
    expect(
      plan['1-2']!.where((e) => e.kind == PlanKind.track).map((e) => e.name),
      contains('과학본성의이해'),
    );
    expect(
      plan['2-1']!
          .where((e) => e.kind == PlanKind.practicum)
          .map((e) => e.name),
      contains('초등교육참관실습'),
    );
  });

  test('double major replaces the elementary track', () {
    final plan = semesterPlan(
      courses.years[2026]!,
      deptId: 'elementary',
      college: 1,
      doubleDeptId: 'english',
      trackId: 'science',
    );
    final kinds = {
      for (final k in kSemesterKeys) ...plan[k]!.map((e) => e.kind),
    };
    expect(kinds, contains(PlanKind.double));
    expect(kinds, isNot(contains(PlanKind.track)));
  });

  test('departments without a college get no 교직 or 교육실습', () {
    final plan = semesterPlan(courses.years[2026]!, deptId: 'semiconductor');
    final kinds = {
      for (final k in kSemesterKeys) ...plan[k]!.map((e) => e.kind),
    };
    expect(kinds, {PlanKind.major});
  });

  test('2025+ names 교육실습ⅡA/ⅡB', () {
    expect(
      courses.years[2025]!.practicum.map((p) => p.name),
      contains('교육실습ⅡA(학교) 또는 ⅡB(학교 외)'),
    );
  });

  test('teachingGroup by college', () {
    expect(teachingGroup(1), '12');
    expect(teachingGroup(2), '12');
    expect(teachingGroup(3), '34');
    expect(teachingGroup(4), '34');
    expect(teachingGroup(null), isNull);
  });

  test('estimateSemester', () {
    String s(int adm, DateTime now, {bool transfer = false}) =>
        estimateSemester(admissionYear: adm, transfer: transfer, now: now);
    expect(s(2026, DateTime(2026, 4)), '1-1');
    expect(s(2026, DateTime(2026, 10)), '1-2');
    expect(s(2026, DateTime(2027, 1)), '1-2');
    expect(s(2026, DateTime(2027, 2)), '2-1');
    expect(s(2026, DateTime(2026, 4), transfer: true), '3-1');
    expect(s(2020, DateTime(2026, 10)), '4-2');
    expect(s(2027, DateTime(2026, 10)), '1-1');
  });

  test('doubleMajorOptions follows the 복수전공 지침', () {
    final y = reqs.years[2026]!;
    List<String> ids(String main) =>
        doubleMajorOptions(y, main).map((d) => d.id).toList();
    expect(ids('korean'), isNot(contains('korean')));
    expect(ids('korean'), contains('elementary'));
    // 특수교육과 안의 다른 과정은 복수전공이 아니다.
    expect(ids('special_kinder'), isNot(contains('special_elem')));
    expect(ids('special_kinder'), contains('korean'));
    expect(ids('korean'), contains('special_elem'));
    // 연계전공은 관련 학과 학생만.
    expect(ids('history'), contains('social_integrated'));
    expect(ids('korean'), isNot(contains('social_integrated')));
    expect(ids('physics'), contains('science_integrated'));
    expect(ids('math'), isNot(contains('science_integrated')));
  });

  test('track short names', () {
    expect(courses.years[2026]!.tracks.map((t) => t.shortName).toList(), [
      '초등교육학',
      '국어',
      '영어',
      '도덕',
      '사회',
      '수학',
      '과학',
      '실과',
      '음악',
      '미술',
      '체육',
    ]);
  });

  test('planSummary counts by kind in display order', () {
    const e = [
      PlanEntry(kind: PlanKind.teaching, name: 'a', hours: ''),
      PlanEntry(kind: PlanKind.major, name: 'b', hours: ''),
      PlanEntry(kind: PlanKind.major, name: 'c', hours: ''),
    ];
    expect(planSummary(e), '전공 2 · 교직 1');
    expect(planSummary(const []), '편성된 과목 없음');
  });
}
