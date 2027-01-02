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

    // 칸 이름이 해마다 다르다(2025~ 학교현장실습, 2022~2024 현장교육실습).
    test('체크한 교육실습은 모든 해·학과에서 교육실습 칸을 채운다', () {
      final bad = <String>[];
      for (final e in reqs.years.entries) {
        for (final d in e.value.departments) {
          if (teachingGroup(d.college) == null) continue; // 교직이 없는 학과
          final u = universe(e.key, d.id);
          final got = tickedCredits(u, {
            for (final c in u)
              if (c.kind == PlanKind.practicum) c.id,
          });
          final filled = e.value.templates[d.template]!.rows.where(
            (r) => r.credits != null && got[r.key] == r.credits,
          );
          if (got.length != 1 || filled.length != 1) {
            bad.add('${e.key} ${d.id} $got');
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

      // 계획의 시작 학기가 바뀌는 달에만 번호도 바뀐다. 4학년을 넘긴 학생도 같다.
      for (final (year, transfer) in [
        (2026, false),
        (2023, false),
        (2022, false),
        (2024, true),
      ]) {
        String start(DateTime d) => nextRegistrationSemester(
          admissionYear: year,
          transfer: transfer,
          now: d,
        );
        for (var m = 4; m < 30; m++) {
          final a = DateTime(2026, m - 1, 15), b = DateTime(2026, m, 15);
          expect(
            start(a) != start(b),
            registrationTermIndex(a) != registrationTermIndex(b),
            reason: '$year $transfer $b',
          );
        }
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
      // 4학년을 넘긴 학생의 2월은 1월과 같은 추가 학기다(4학년 1학기로 돌아가지 않는다).
      expect(n(2023, DateTime(2027, 2, 10)), '5-1');
      expect(semestersFrom(n(2023, DateTime(2027, 2, 10))), 1);
      expect(n(2023, DateTime(2027, 3, 10)), '5-2');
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

    // 칸마다 기준 학점을 적고 [over]만 바꾼 학생의 계획.
    RemainingPlan typedPlan(
      int year,
      String deptId,
      Map<String, int> over, {
      required String start,
      Set<String> taken = const {},
    }) {
      final y = reqs.years[year]!;
      final u = universe(year, deptId);
      final input = ProgressInput(
        earned: {
          for (final r in y.templates[y.dept(deptId)!.template]!.rows)
            if (r.input && r.credits != null) r.key: r.credits!,
          ...over,
        },
      );
      return planRemaining(
        universe: u,
        taken: taken,
        progress: progress(
          year,
          deptId,
          withTicked(input, tickedCredits(u, taken)),
        ),
        start: start,
        cap: 21,
      );
    }

    List<String> names(RemainingPlan p) => [
      for (final s in p.semesters)
        for (final c in s.courses) c.name,
    ];

    test('학점만 적은 학생에겐 끝낸 교육실습·★을 다시 놓지 않는다', () {
      // 자유선택 20학점만 남은 4학년.
      final p = typedPlan(2024, 'physics', {'자유선택': 14}, start: '4-1');
      expect(names(p), isEmpty);
      expect(p.semesters.map((s) => s.total), [10, 10]);

      // 3학년까지 마친 학생에겐 4학년 1학기 것만 남는다.
      final half = typedPlan(2024, 'physics', {
        '교직>교육실습>현장교육실습': 2,
        '전공>교과교육>선택': 3,
      }, start: '4-1');
      expect(names(half), ['교육실습Ⅱ', '물리교재론']);

      // P/F 과목은 학점으로 알 수 없으니 그대로 보인다.
      final elementary = typedPlan(2024, 'elementary', const {}, start: '3-1');
      expect(names(elementary), ['초등교육참관실습']);

      // 초등교육학 5학점(초등교육론·아동발달)을 들은 학생의 남은 4학점은 안 들은 과목으로 채운다.
      final rest = typedPlan(2024, 'elementary', {
        '전공>초등교육학': 5,
      }, start: '3-1');
      expect(names(rest), ['초등교육참관실습', '교육과정기반초등수업설계', '초등교직및교과논술특강']);
    });

    // 생물 교과교육은 ★이 12학점인데 기준은 9학점이다.
    test('적은 학점이 ★ 학점보다 적으면 모자란 만큼 ★이 남는다', () {
      final p = typedPlan(2024, 'biology', {
        '전공>교과교육>기본': 6,
        '전공>교과교육>선택': 3,
      }, start: '4-1');
      expect(names(p), ['생물논술']);
    });

    test('덜 찬 칸에서는 아직 오지 않은 학기의 ★을 빼지 않는다', () {
      // 1학년을 마치고 전공기본 9학점을 적은 학생 — ★은 2학년 2학기 과목이다.
      final p = typedPlan(2024, 'special_elem', {
        '전공>특수교육>전공기본': 9,
      }, start: '2-1');
      expect(names(p), contains('특수교육교육과정론'));
    });

    test('체크하는 학생에겐 체크하지 않은 ★이 남는다', () {
      final p = typedPlan(
        2024,
        'physics',
        {'전공>교과교육>기본': 0, '전공>교과교육>선택': 0},
        start: '4-1',
        taken: {
          for (final c in universe(2024, 'physics'))
            if (const {'과학교육론', '과학교재론', '물리교육연구'}.contains(c.name)) c.id,
        },
      );
      expect(names(p).toSet(), {'물리논술교육및지도법', '물리교재론'});
    });

    test('아무것도 안 적은 학생에겐 어느 해·학과든 ★이 모두 놓인다', () {
      final bad = <String>[];
      for (final e in reqs.years.entries) {
        for (final d in e.value.departments) {
          final u = universe(e.key, d.id);
          final p = planRemaining(
            universe: u,
            taken: const {},
            progress: progress(e.key, d.id, const ProgressInput()),
            start: '1-1',
            cap: 21,
          );
          final placed = {
            for (final s in p.semesters)
              for (final c in s.courses) c.id,
          };
          for (final c in u.where((c) => c.star && !placed.contains(c.id))) {
            bad.add('${e.key} ${d.id} ${c.name}');
          }
        }
      }
      expect(bad, isEmpty);
    });

    // ★이 칸 기준보다 많은 학과에서 넘친 학점을 자유선택에서 안 빼서, 135학점 남은 학생에게 140학점을 짰다.
    test('남은 학점보다 많이 짜지 않는다', () {
      final bad = <String>[];
      for (final year in reqs.years.keys) {
        for (final d in reqs.years[year]!.departments) {
          final all = universe(year, d.id);
          final left = progress(year, d.id, const ProgressInput());
          final p = planRemaining(
            universe: all,
            taken: const {},
            progress: left,
            start: '1-1',
            cap: 24,
          );
          // 요건 칸이 없는 과목은 들어도 졸업학점 계산에 안 들어간다.
          final outside = p.semesters
              .expand((s) => s.courses)
              .where((c) => c.rowKey == null)
              .fold<int>(0, (s, c) => s + c.credits);
          final planned = p.semesters.fold<int>(0, (s, e) => s + e.total);
          final missing = p.uncovered.values.fold<int>(0, (s, v) => s + v);
          final sum = planned - outside + missing;
          // 넘친 학점을 받아 줄 자유선택이 없으면 마지막 과목만큼은 넘칠 수 있다.
          final slack = left.areas.any((a) => a.key == kFreeElectiveKey) ? 0 : 2;
          if (sum < left.totalRemaining || sum > left.totalRemaining + slack) {
            bad.add('$year ${d.name} $sum/${left.totalRemaining}');
          }
        }
      }
      expect(bad, isEmpty);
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
