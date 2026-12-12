import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_progress.dart';

ReqRow _r(String path, int? credits) => ReqRow(
  path: path.split('>'),
  credits: credits,
  printed: credits?.toString() ?? 'P/F',
  input: credits != null,
);

// 2026 중등 [별표1] 주전공 열.
final _secondary = ReqTemplate(
  id: 'secondary',
  title: '중등학과',
  page: 35,
  rows: [
    _r('교양>청람인성', 3),
    _r('교양>청람역량', 6),
    _r('교양>청람탐구', 14),
    _r('교직>교직이론', 12),
    _r('교직>교직소양', 8),
    _r('교직>교육실습', 6),
    _r('전공>교과교육>기본', 3),
    _r('전공>교과교육>선택', 6),
    _r('전공>교과내용>기본', 18),
    _r('전공>교과내용>선택', 30),
    _r('자유선택', 29),
    _r('사도교육', null),
  ],
  doubleColumns: const [
    DoubleColumn(
      id: 'general',
      label: '유·초·중·특',
      credits: {'전공': 50},
      printed: {'전공': '50'},
      uncertain: false,
    ),
  ],
  footnotes: const [],
);

final _elementary = ReqTemplate(
  id: 'elementary',
  title: '초등교육과',
  page: 34,
  rows: [
    _r('교양>청람인성', 3),
    _r('교양>청람역량', 6),
    _r('교양>청람탐구', 9),
    _r('교직>교직이론', 12),
    _r('교직>교직소양', 8),
    _r('교직>교육실습', 6),
    _r('전공>기본', 24),
    _r('전공>초등교육학', 9),
    _r('전공>교과교육및실기', 37),
    _r('전공>심화과정', 21),
  ],
  doubleColumns: const [],
  footnotes: const [],
);

const _checks = YearChecks(
  firstAid: 2,
  aptitude: 2,
  genderEquality: 4,
  serviceHours: 60,
  gpaTotal: 2.1,
  gpaTeaching: 2.5,
  gpaMajor: 2.1,
  majorScore: 75,
  teachingScore: 80,
);

GraduationProgress _run(
  ReqTemplate t, {
  Map<String, int> earned = const {},
  Map<String, num> checkValues = const {},
  int? semestersLeft,
  double? lastGpa,
  DoubleColumn? doubleColumn,
}) => computeGraduationProgress(
  template: t,
  graduationCredits: 135,
  checks: _checks,
  input: ProgressInput(
    earned: earned,
    checkValues: checkValues,
    checkedRules: const {},
    semestersLeft: semestersLeft,
    lastGpa: lastGpa,
  ),
  doubleColumn: doubleColumn,
);

AreaProgress _area(GraduationProgress p, String key) =>
    p.areas.firstWhere((a) => a.key == key);

void main() {
  test('empty input', () {
    final p = _run(_secondary);
    expect(p.totalRequired, 135);
    expect(p.totalRemaining, 135);
  });

  test('clamps and carries overflow', () {
    final p = _run(_secondary, earned: {'교양>청람탐구': 20, '교양>청람역량': -5});
    expect(_area(p, '교양>청람탐구').remaining, 0);
    expect(_area(p, '교양>청람역량').earned, 0);
    expect(_area(p, '자유선택').earned, 6);
    expect(p.totalEarned, 14 + 6);
  });

  test('basic overflow goes to elective first', () {
    final p = _run(_secondary, earned: {'전공>교과내용>기본': 24});
    expect(_area(p, '전공>교과내용>기본').remaining, 0);
    expect(_area(p, '전공>교과내용>선택').earned, 6);
    expect(_area(p, '자유선택').earned, 0);
  });

  test('double major adds column and drops free elective', () {
    final p = _run(
      _secondary,
      doubleColumn: pickDoubleColumn(_secondary, 'secondary'),
    );
    expect(p.totalRequired, 23 + 26 + 57 + 50);
    expect(_area(p, '자유선택').required, 0);
    expect(_area(p, '복수전공>전공').required, 50);
  });

  test('elementary double major drops deepening', () {
    final p = _run(_elementary, doubleColumn: _secondary.doubleColumns.first);
    expect(_area(p, '전공>심화과정').required, 0);
  });

  test('uncertain column adds a note', () {
    const col = DoubleColumn(
      id: 'general',
      label: 'x',
      credits: {'전공': 50},
      printed: {},
      uncertain: true,
    );
    final p = _run(_secondary, doubleColumn: col);
    expect(p.notes.any((n) => n.contains('학과 사무실')), isTrue);
  });

  test('per-semester and cap', () {
    final earned = {'교양>청람인성': 3, '교양>청람역량': 6, '교양>청람탐구': 14};
    // 135 − 23 = 112 → 남은 학점을 90으로 맞춘다.
    earned['교직>교직이론'] = 12;
    earned['교직>교직소양'] = 8;
    earned['교직>교육실습'] = 2;
    final p = _run(_secondary, earned: earned, semestersLeft: 4);
    expect(p.totalRemaining, 90);
    expect(p.perSemester, 23);
    expect(p.cap, 21);
    expect(p.overCap, isTrue);
    expect(p.notes.any((n) => n.contains('계절')), isTrue);
    final q = _run(_secondary, earned: earned, semestersLeft: 4, lastGpa: 3.2);
    expect(q.cap, 24);
    expect(q.overCap, isFalse);
  });

  test('no per-semester when semestersLeft is 0 or null', () {
    expect(_run(_secondary, semestersLeft: 0).perSemester, isNull);
    expect(_run(_secondary).perSemester, isNull);
    expect(_run(_secondary).overCap, isFalse);
  });

  test('checks use year values', () {
    final p = _run(_secondary, checkValues: {'firstAid': 1});
    final c = p.checks.firstWhere((c) => c.id == 'firstAid');
    expect(c.done, isFalse);
    expect(c.target, '2회');
    expect(p.checks.firstWhere((c) => c.id == 'aptitude').done, isNull);
    expect(p.checks.any((c) => c.id == '사도교육'), isTrue);
  });

  test('dept rules become checks', () {
    const rule = Rule(
      text: '★ 과목은 반드시 이수',
      cite: Cite(doc: 'requirements', article: null, page: 40, label: 'x'),
    );
    final p = computeGraduationProgress(
      template: _secondary,
      graduationCredits: 135,
      checks: _checks,
      input: const ProgressInput(checkedRules: {'★ 과목은 반드시 이수'}),
      deptRules: const [rule],
    );
    expect(p.checks.firstWhere((c) => c.id == rule.text).done, isTrue);
  });

  test('pickDoubleColumn prefers the matching track column', () {
    const t = ReqTemplate(
      id: 'specialKinder',
      title: '',
      page: 0,
      rows: [],
      doubleColumns: [
        DoubleColumn(
          id: 'kindergarten',
          label: '유아',
          credits: {},
          printed: {},
          uncertain: true,
        ),
        DoubleColumn(
          id: 'general',
          label: '초·중등',
          credits: {},
          printed: {},
          uncertain: true,
        ),
      ],
      footnotes: [],
    );
    expect(pickDoubleColumn(t, 'kindergarten')!.id, 'kindergarten');
    expect(pickDoubleColumn(t, 'secondary')!.id, 'general');
    expect(pickDoubleColumn(_elementary, 'secondary'), isNull);
  });

  test('groupAreas sums by top-level area in order', () {
    AreaProgress a(String key, int req, int earned) => AreaProgress(
      key: key,
      path: key.split('>'),
      required: req,
      earned: earned,
      remaining: (req - earned).clamp(0, req),
    );
    final g = groupAreas([
      a('교양>청람인성>공존', 1, 1),
      a('교양>청람탐구', 14, 20),
      a('전공>교과교육>기본', 8, 3),
      a('자유선택', 4, 0),
    ]);
    expect(g.map((x) => x.name), ['교양', '전공', '자유선택']);
    expect(g[0].required, 15);
    expect(g[0].earned, 15); // 넘친 6은 세지 않는다.
    expect(g[0].remaining, 0);
    expect(g[1].areas.single.key, '전공>교과교육>기본');
    expect(g[1].remaining, 5);
    expect(g[2].earned, 0);
  });
}
