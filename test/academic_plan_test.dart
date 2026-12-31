import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_courses.dart';
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_plan.dart';
import 'package:knue_mate/academic_plan_screen.dart' show planRowLabel;
import 'package:knue_mate/academic_progress.dart';
import 'package:knue_mate/academic_store.dart';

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

  Set<String> rows(int year, String template) => {
    for (final r in reqs.years[year]!.templates[template]!.rows)
      if (r.input) r.key,
  };

  List<PlanCourse> universe(
    int year,
    String deptId, {
    String? doubleDeptId,
    String? trackId,
  }) {
    final y = reqs.years[year]!;
    final d = y.dept(deptId)!;
    return courseUniverse(
      courses.years[year]!,
      template: y.templates[d.template]!,
      deptId: deptId,
      college: d.college,
      doubleDeptId: doubleDeptId,
      trackId: trackId,
    );
  }

  GraduationProgress progress(int year, String deptId, ProgressInput input) {
    final y = reqs.years[year]!;
    final d = y.dept(deptId)!;
    return computeGraduationProgress(
      template: y.templates[d.template]!,
      graduationCredits: y.graduationCredits,
      checks: y.checks,
      input: input,
      deptRules: d.rules,
    );
  }

  group('courseRowKey', () {
    String? key(String area, String t, {PlanKind kind = PlanKind.major}) =>
        courseRowKey(area, templateId: t, kind: kind, rowKeys: rows(2026, t));

    test('maps areas onto requirement rows', () {
      expect(key('교과내용>선택>한국사', 'secondary'), '전공>교과내용>선택');
      expect(key('전공과정>교과교육>기본선택', 'secondary'), '전공>교과교육>선택');
      expect(key('교과교육>-', 'education'), '전공>교과교육');
      expect(key('교과교육및교과내용>교과교육및실기', 'elementary'), '전공>교과교육및실기');
      expect(key('특수교육전공>융합', 'specialKinder'), '전공>특수교육>그 밖');
      expect(key('특수교육전공>기본', 'specialElem'), '전공>특수교육>전공기본');
      expect(key('특수교육전공>중등특수기본', 'specialSecondary'), '전공>중등표시과목교육>중등특수기본');
      expect(key('융합', 'secondary'), isNull);
      expect(key('교직이론', 'secondary', kind: PlanKind.teaching), '교직>교직이론');
      expect(key('', 'secondary', kind: PlanKind.practicum), '교직>교육실습>학교현장실습');
      expect(
        key('교과교육및교과내용>심화>초등과학심화', 'elementary', kind: PlanKind.track),
        '전공>심화과정',
      );
    });

    // 기술교육과 '융합' 영역(2025~)은 원문에 졸업요건 칸이 없어 못 잇는다(영역 확인 필요).
    test('at least 90% of major courses land on a row, every year', () {
      final bad = <String>[];
      for (final e in reqs.years.entries) {
        for (final d in e.value.departments) {
          final cs = courses.years[e.key]!.departments[d.id]!;
          final rk = rows(e.key, d.template);
          final ok = cs
              .where(
                (c) =>
                    courseRowKey(
                      c.area,
                      templateId: d.template,
                      kind: PlanKind.major,
                      rowKeys: rk,
                    ) !=
                    null,
              )
              .length;
          final floor = d.id == 'technology' ? 0.7 : 0.9;
          if (ok < cs.length * floor) {
            bad.add('${e.key} ${d.id} $ok/${cs.length}');
          }
        }
      }
      expect(bad, isEmpty);
    });
  });

  test('tickedCredits counts only known course numbers', () {
    final u = universe(2026, 'korean');
    expect(tickedCredits(u, {'211-101', 'nope'}), {'전공>교과교육>기본': 3});
    expect(coveredRows(u), containsAll(['전공>교과교육>기본', '교직>교직이론']));
    expect(coveredRows(u), isNot(contains('자유선택')));
  });

  test('withTicked adds ticks to typed extra credits', () {
    const i = ProgressInput(earned: {'전공>교과교육>기본': 2});
    final w = withTicked(i, {
      '전공>교과교육>기본': 3,
      '교직>교직이론': 4,
    }, defaultSemestersLeft: 6);
    expect(w.earned, {'전공>교과교육>기본': 5, '교직>교직이론': 4});
    expect(w.semestersLeft, 6);
    expect(
      withTicked(
        const ProgressInput(semestersLeft: 2),
        const {},
        defaultSemestersLeft: 6,
      ).semestersLeft,
      2,
    );
  });

  test('taken survives a JSON round trip', () {
    const i = ProgressInput(taken: {'211-101', 'practicum:교육실습Ⅰ'});
    final back = progressInputFromJson(
      jsonDecode(jsonEncode(progressInputToJson(i))),
    );
    expect(back.taken, {'211-101', 'practicum:교육실습Ⅰ'});
    expect(progressInputFromJson({'taken': 3}).taken, isEmpty);
  });

  group('남은 학기 수 세기', () {
    test('registrationTermIndex는 다음 신청 학기와 같은 날(3/1·9/1) 넘어간다', () {
      int at(int y, int m, int d) => registrationTermIndex(DateTime(y, m, d));
      expect(at(2026, 9, 1), at(2026, 8, 31) + 1);
      expect(at(2026, 12, 31), at(2026, 9, 1));
      expect(at(2027, 1, 1), at(2026, 12, 31));
      expect(at(2027, 2, 28), at(2026, 12, 31));
      expect(at(2027, 3, 1), at(2027, 2, 28) + 1);
      expect(at(2027, 8, 31), at(2027, 3, 1));

      // 계획의 시작 학기가 바뀌는 달에만 번호도 바뀐다.
      String start(DateTime d) => nextRegistrationSemester(
        admissionYear: 2026,
        transfer: false,
        now: d,
      );
      for (var m = 4; m < 30; m++) {
        final a = DateTime(2026, m - 1, 15), b = DateTime(2026, m, 15);
        expect(
          start(a) != start(b),
          registrationTermIndex(a) != registrationTermIndex(b),
          reason: '$b',
        );
      }
    });

    test('semestersLeftAt은 지난 학기만큼 빼고 1에서 멈춘다', () {
      expect(semestersLeftAt(4, enteredTerm: 10, nowTerm: 10), 4);
      expect(semestersLeftAt(4, enteredTerm: 10, nowTerm: 11), 3);
      expect(semestersLeftAt(4, enteredTerm: 10, nowTerm: 13), 1);
      expect(semestersLeftAt(4, enteredTerm: 10, nowTerm: 99), 1);
      expect(semestersLeftAt(1, enteredTerm: 10, nowTerm: 12), 1);
      expect(semestersLeftAt(0, enteredTerm: 10, nowTerm: 12), 0);
      expect(
        semestersLeftAt(4, enteredTerm: 10, nowTerm: 8),
        4,
        reason: '기기 시계가 뒤로 가도 늘리지 않는다',
      );
    });
  });

  group('plan', () {
    test('nextRegistrationSemester', () {
      String n(int adm, DateTime now) => nextRegistrationSemester(
        admissionYear: adm,
        transfer: false,
        now: now,
      );
      expect(n(2026, DateTime(2026, 4)), '1-2');
      expect(n(2026, DateTime(2026, 8)), '1-2');
      expect(n(2026, DateTime(2026, 12)), '2-1');
      expect(n(2026, DateTime(2027, 2)), '2-1');
      expect(n(2023, DateTime(2026, 10)), '5-1');
      expect(planSemesterLabel('5-1'), '추가 학기 1');
      expect(planSemesterLabel('5-2'), '추가 학기 2');
      expect(planSemesterLabel('2-1'), '2학년 1학기');
    });

    test('fresh 국어 student from 2-1: within cap, ★ and 실습 placed', () {
      final u = universe(2026, 'korean');
      final p = planRemaining(
        universe: u,
        taken: const {},
        progress: progress(2026, 'korean', const ProgressInput()),
        start: '2-1',
        cap: 21,
      );
      expect(p.semesters.map((s) => s.key), [
        '2-1', '2-2', '3-1', '3-2', '4-1', '4-2', //
      ]);
      for (final s in p.semesters) {
        expect(s.total, lessThanOrEqualTo(21), reason: s.key);
      }
      final all = [for (final s in p.semesters) ...s.courses];
      expect(all.map((c) => c.id), contains('211-101'));
      expect(
        p.semesters
            .firstWhere((s) => s.key == '3-2')
            .courses
            .map((c) => c.name),
        contains('교육실습Ⅰ'),
      );
      expect(all.map((c) => c.id).toSet().length, all.length); // 중복 없음
      final fillerRows = {for (final s in p.semesters) ...s.fillers.keys};
      expect(fillerRows.any((k) => k.startsWith('교양') || k == '자유선택'), isTrue);
      expect(p.perSemester, (p.totalRemaining / 6).ceil());
    });

    test('nothing left means nothing suggested', () {
      final u = universe(2026, 'korean');
      final taken = {for (final c in u) c.id};
      final y = reqs.years[2026]!;
      final t = y.templates[y.dept('korean')!.template]!;
      final covered = coveredRows(u);
      final typed = {
        for (final r in t.rows)
          if (r.input && r.credits != null && !covered.contains(r.key))
            r.key: r.credits!,
      };
      final input = withTicked(
        ProgressInput(earned: typed, taken: taken),
        tickedCredits(u, taken),
      );
      final p = planRemaining(
        universe: u,
        taken: taken,
        progress: progress(2026, 'korean', input),
        start: '3-1',
        cap: 21,
      );
      expect(p.totalRemaining, 0);
      expect([for (final s in p.semesters) ...s.courses], isEmpty);
      expect(p.uncovered, isEmpty);
    });

    test('extra semester holds what fits, the rest is uncovered', () {
      final u = universe(2026, 'korean');
      final p = planRemaining(
        universe: u,
        taken: const {},
        progress: progress(2026, 'korean', const ProgressInput()),
        start: '5-1',
        cap: 21,
      );
      expect(p.semesters.map((s) => s.key), ['5-1']);
      expect(p.semesters.single.total, lessThanOrEqualTo(21));
      expect(p.uncovered, isNotEmpty);
    });

    test('row labels say which area', () {
      expect(planRowLabel('전공>교과내용>선택'), '교과내용 선택');
      expect(planRowLabel('전공>기본'), '전공 기본');
      expect(planRowLabel('교직>교직이론'), '교직이론');
      expect(planRowLabel('교직>교육실습>교육봉사'), '교육봉사');
      expect(planRowLabel('교양>청람탐구'), '교양 청람탐구');
      expect(planRowLabel('복수전공>전공'), '복수전공');
      expect(planRowLabel('자유선택'), '자유선택');
    });

    test('semester count follows what the student entered', () {
      final u = universe(2026, 'korean');
      final p = planRemaining(
        universe: u,
        taken: const {},
        progress: progress(2026, 'korean', const ProgressInput()),
        start: '4-1',
        cap: 21,
        semesters: 4,
      );
      expect(p.semesters.map((s) => s.key), ['4-1', '4-2', '5-1', '5-2']);
      expect(p.perSemester, (p.totalRemaining / 4).ceil());
      final short = planRemaining(
        universe: u,
        taken: const {},
        progress: progress(2026, 'korean', const ProgressInput()),
        start: '2-1',
        cap: 21,
        semesters: 2,
      );
      expect(short.semesters.map((s) => s.key), ['2-1', '2-2']);
    });

    test('elementary with a double major: no track, double row', () {
      final u = universe(
        2026,
        'elementary',
        doubleDeptId: 'english',
        trackId: 'science',
      );
      expect(u.where((c) => c.kind == PlanKind.track), isEmpty);
      final eng = u.where((c) => c.kind == PlanKind.double).toList();
      expect(eng, isNotEmpty);
      expect(eng.every((c) => c.rowKey == '복수전공>전공'), isTrue);
    });
  });
}
