/// 학사 길잡이 — 들은 과목 체크와 남은 학기 학점 설계(순수 함수).
///
/// 과목표의 구분(예: '교과내용>선택>한국사')을 졸업요건 입력 칸('전공>교과내용>선택')에
/// 이어, 체크한 과목 학점을 칸에 더하고, 안 들은 과목을 남은 정규학기에 놓는다.
/// 계획은 예시다 — 실제 개설·시간표는 그 학기 수강편람의 몫이다.
library;

import 'dart:math' as math;

import 'academic_courses.dart';
import 'academic_data.dart';
import 'academic_progress.dart';

/// 과목 하나(교육실습 포함)를 계획에 쓰기 좋게 편 것.
class PlanCourse {
  /// 과목 번호. 교육실습은 `practicum:{이름}`.
  final String id;
  final String name;

  /// P/F·학점 없음은 0.
  final int credits;
  final bool star;
  final bool basic;

  /// 펼친 편성 학기('1~2-1' → '1-1','2-1').
  final List<String> slots;

  /// 이어진 졸업요건 칸. 못 이으면 null(자동으로 세지 않는다).
  final String? rowKey;
  final PlanKind kind;
  const PlanCourse({
    required this.id,
    required this.name,
    required this.credits,
    required this.star,
    required this.basic,
    required this.slots,
    required this.rowKey,
    required this.kind,
  });
}

const _dropHeads = {'전공과정', '전공', '교과교육및교과내용'};

/// 과목 구분 → 그 학과 틀의 입력 칸 키. [rowKeys]에 없는 칸이면 null.
String? courseRowKey(
  String area, {
  required String templateId,
  required PlanKind kind,
  required Set<String> rowKeys,
}) {
  String? have(String k) => rowKeys.contains(k) ? k : null;
  switch (kind) {
    case PlanKind.track:
      return have('전공>심화과정');
    case PlanKind.double:
      // 복수전공 칸은 주전공 틀이 아니라 복수전공 열에서 온다(학점 계산이 '복수전공>전공'으로 더한다).
      return '$kDoubleMajorPrefix>전공';
    case PlanKind.teaching:
      return have('교직>$area');
    case PlanKind.practicum:
      // 칸 이름이 해마다 다르다: 2025~ 학교현장실습, 2022~2024 현장교육실습(초등은 그 밑의 교육실습).
      return have('교직>교육실습>학교현장실습') ??
          have('교직>교육실습>현장교육실습') ??
          have('교직>교육실습>현장교육실습>교육실습');
    case PlanKind.major:
      break;
  }
  final parts = area.split('>').where((p) => p.isNotEmpty && p != '-').toList();
  while (parts.isNotEmpty && _dropHeads.contains(parts.first)) {
    parts.removeAt(0);
  }
  if (parts.isEmpty) return null;
  if (parts.first == '특수교육전공') {
    final sub = parts.length > 1 ? parts[1] : '';
    return have(switch (sub) {
      '기본' => '전공>특수교육>전공기본',
      '중등특수기본' => '전공>중등표시과목교육>중등특수기본',
      _ => '전공>특수교육>그 밖',
    });
  }
  // 바이오의약학과는 '전공>선택>공통'처럼 교과내용 토막 없이 적었다.
  if (parts.first == '기본' || parts.first == '선택') {
    final k = have('전공>교과내용>${parts.first}');
    if (k != null) return k;
  }
  final second = parts.length > 1
      ? (parts[1] == '기본선택' ? '선택' : parts[1])
      : null;
  return (second == null ? null : have('전공>${parts[0]}>$second')) ??
      have('전공>${parts[0]}');
}

/// 이 학생이 볼 과목 전부. 포함 규칙은 [semesterPlan]과 같다.
List<PlanCourse> courseUniverse(
  CourseYear y, {
  required ReqTemplate template,
  required String deptId,
  int? college,
  String? doubleDeptId,
  String? trackId,
}) {
  final rk = {
    for (final r in template.rows)
      if (r.input) r.key,
  };
  final out = <PlanCourse>[];
  final seen = <String>{};
  void add(Course c, PlanKind k) {
    if (!seen.add(c.no)) return;
    out.add(
      PlanCourse(
        id: c.no,
        name: c.name,
        credits: c.hours == 'P/F' ? 0 : (c.credits ?? 0),
        star: c.star,
        basic: c.basic,
        slots: [for (final s in c.slots) ...expandSlot(s)],
        rowKey: courseRowKey(
          c.area,
          templateId: template.id,
          kind: k,
          rowKeys: rk,
        ),
        kind: k,
      ),
    );
  }

  for (final c in y.departments[deptId] ?? const <Course>[]) {
    add(c, PlanKind.major);
  }
  if (doubleDeptId != null) {
    for (final c in y.departments[doubleDeptId] ?? const <Course>[]) {
      add(c, PlanKind.double);
    }
  } else if (deptId == 'elementary') {
    for (final c in y.track(trackId)?.courses ?? const <Course>[]) {
      add(c, PlanKind.track);
    }
  }
  final group = teachingGroup(college);
  if (group != null) {
    for (final c in y.teaching[group] ?? const <Course>[]) {
      add(c, PlanKind.teaching);
    }
    final elementary = deptId == 'elementary' || doubleDeptId == 'elementary';
    for (final p in y.practicum) {
      if (p.elementaryOnly && !elementary) continue;
      // 교육실습Ⅰ·Ⅱ는 2학점씩(학교현장실습 4학점), 초등 참관실습은 P/F.
      final credits = p.elementaryOnly ? 0 : 2;
      out.add(
        PlanCourse(
          id: practicumId(p.name),
          name: p.name,
          credits: credits,
          star: false,
          basic: false,
          slots: p.slots,
          rowKey: credits == 0
              ? null
              : courseRowKey(
                  '',
                  templateId: template.id,
                  kind: PlanKind.practicum,
                  rowKeys: rk,
                ),
          kind: PlanKind.practicum,
        ),
      );
    }
  }
  return out;
}

/// 체크한 과목 학점을 칸별로 더한다. 목록에 없는 번호·칸 없는 과목은 세지 않는다.
Map<String, int> tickedCredits(List<PlanCourse> universe, Set<String> taken) {
  final out = <String, int>{};
  for (final c in universe) {
    if (c.rowKey == null || c.credits == 0 || !taken.contains(c.id)) continue;
    out[c.rowKey!] = (out[c.rowKey!] ?? 0) + c.credits;
  }
  return out;
}

/// 과목 목록으로 채우는 칸. 이 칸들의 숫자 입력은 "추가 인정"이 된다.
Set<String> coveredRows(List<PlanCourse> universe) => {
  for (final c in universe)
    if (c.rowKey != null && c.credits > 0) c.rowKey!,
};

/// 칸마다 이수 = 체크 학점 + 직접 넣은 추가 인정. 남은 학기를 안 넣었으면 [defaultSemestersLeft].
ProgressInput withTicked(
  ProgressInput i,
  Map<String, int> ticked, {
  int? defaultSemestersLeft,
}) {
  final earned = {...i.earned};
  ticked.forEach((k, v) => earned[k] = (earned[k] ?? 0) + v);
  return ProgressInput(
    earned: earned,
    checkValues: i.checkValues,
    checkedRules: i.checkedRules,
    semestersLeft: i.semestersLeft ?? defaultSemestersLeft,
    lastGpa: i.lastGpa,
    taken: i.taken,
  );
}

ProgressInput withTaken(ProgressInput i, Set<String> taken) => ProgressInput(
  earned: i.earned,
  checkValues: i.checkValues,
  checkedRules: i.checkedRules,
  semestersLeft: i.semestersLeft,
  lastGpa: i.lastGpa,
  taken: taken,
);

// ── 남은 학기 ─────────────────────────────────────────────────────────

int _grade(String k) => int.parse(k.split('-').first);
int _term(String k) => int.parse(k.split('-').last);

String _after(String k) =>
    _term(k) == 1 ? '${_grade(k)}-2' : '${_grade(k) + 1}-1';

/// 다음에 수강 신청할 학기. 방학(2·7·8월)이면 곧 시작할 학기, 학기 중이면 그다음 학기.
/// 4학년 2학기 다음은 '5-1'(추가 학기).
String nextRegistrationSemester({
  required int admissionYear,
  required bool transfer,
  required DateTime now,
}) {
  final (grade, term) = estimateGradeTerm(
    admissionYear: admissionYear,
    transfer: transfer,
    now: now,
  );
  final cur = '$grade-$term';
  return const {2, 7, 8}.contains(now.month) ? cur : _after(cur);
}

/// 수강 신청 학기를 하나씩 세는 번호. [nextRegistrationSemester]가 넘어가는 때
/// (3월 1일·9월 1일)에 1씩 는다. 순수 함수 — 테스트 대상.
int registrationTermIndex(DateTime now) => switch (now.month) {
  1 || 2 => now.year * 2 - 1,
  >= 3 && <= 8 => now.year * 2,
  _ => now.year * 2 + 1,
};

/// [enteredTerm]에 적은 남은 학기 수가 [nowTerm]에는 몇 학기인지.
///
/// 지난 학기만큼 빼되 1보다 작아지지 않는다 — 앱을 쓰는 동안은 적어도 한 학기가
/// 남아 있고, 계획([planRemaining])도 1학기 이상이어야 그린다. 직접 적은 0은 그대로
/// 두고, 기기 시계가 뒤로 가도 늘리지 않는다. 순수 함수 — 테스트 대상.
int semestersLeftAt(int entered, {required int enteredTerm, required int nowTerm}) {
  if (entered <= 1 || nowTerm <= enteredTerm) return entered;
  return math.max(1, entered - (nowTerm - enteredTerm));
}

String planSemesterLabel(String key) => _grade(key) > 4
    ? '추가 학기 ${(_grade(key) - 5) * 2 + _term(key)}'
    : semesterLabel(key);

/// 남은 학기 수(다음 신청 학기부터 4학년 2학기까지, 지났으면 1).
int semestersFrom(String start) {
  final i = kSemesterKeys.indexOf(start);
  return i < 0 ? 1 : kSemesterKeys.length - i;
}

class PlannedSemester {
  final String key;
  final List<PlanCourse> courses = [];

  /// 과목 목록이 없는 칸(교양·자유선택 등)에 채울 학점.
  final Map<String, int> fillers = {};
  PlannedSemester(this.key);

  int get total =>
      courses.fold<int>(0, (s, c) => s + c.credits) +
      fillers.values.fold<int>(0, (s, v) => s + v);
}

class RemainingPlan {
  final List<PlannedSemester> semesters;
  final int totalRemaining;
  final int perSemester;
  final int cap;

  /// 신청 상한 안에 끝내 못 넣은 칸별 학점.
  final Map<String, int> uncovered;
  const RemainingPlan({
    required this.semesters,
    required this.totalRemaining,
    required this.perSemester,
    required this.cap,
    required this.uncovered,
  });
}

/// 졸업학점이 칸 합계보다 클 때 남는 몫을 담는 칸(자유선택이 없는 틀).
const String kGeneralFillKey = '졸업학점 채우기';

/// 기본 칸을 넘친 학점은 같은 과정의 선택 칸으로 옮겨져 있어 둘을 한 묶음으로 센다.
String _rowGroup(String row) =>
    row.replaceFirst(RegExp(r'>(기본|선택|그 밖)$'), '');

/// 안 들은 과목을 남은 학기에 놓는다. 과목은 해마다 같은 차례(1·2학기)에 열린다고 본다.
/// 순서: 교육실습 → ★ → 기본 칸 → 교직 칸 → 나머지 칸(부족분만큼), 같은 칸은 편성 학기 이른 순.
/// 체크 없이 학점만 적은 칸은 적은 만큼 앞 학기의 교육실습·★부터 들은 것으로 보고 뺀다.
/// 학기 합계는 [cap]을 넘지 않는다. 과목 목록이 없는 칸은 학기마다 남는 자리에 나눠 적는다.
/// [semesters]는 학생이 적은 남은 학기 수(없으면 [start]부터 4학년 2학기까지, 지났으면 1).
/// 4학년 2학기를 넘는 학기는 '5-1'처럼 이어 붙인다(추가 학기).
RemainingPlan planRemaining({
  required List<PlanCourse> universe,
  required Set<String> taken,
  required GraduationProgress progress,
  required String start,
  required int cap,
  int? semesters,
}) {
  final n = semesters != null && semesters > 0
      ? semesters
      : semestersFrom(start);
  final keys = [start];
  while (keys.length < n) {
    keys.add(_after(keys.last));
  }
  final sems = [for (final k in keys) PlannedSemester(k)];
  final need = <String, int>{
    for (final a in progress.areas)
      if (a.remaining > 0) a.key: a.remaining,
  };
  final rowSum = need.values.fold<int>(0, (s, v) => s + v);
  final free = progress.areas.any((a) => a.key == kFreeElectiveKey)
      ? kFreeElectiveKey
      : kGeneralFillKey;
  if (progress.totalRemaining > rowSum) {
    need[free] = (need[free] ?? 0) + progress.totalRemaining - rowSum;
  }
  final perSemester = (progress.totalRemaining / keys.length).ceil();

  int firstSlot(PlanCourse c) => c.slots
      .map(kSemesterKeys.indexOf)
      .where((i) => i >= 0)
      .fold(99, math.min);
  final open = universe.where((c) => !taken.contains(c.id)).toList();
  // 안정 정렬: 원문 순서를 지키며 편성 학기 이른 것부터.
  final order = open.indexed.toList()
    ..sort((a, b) {
      final c = firstSlot(a.$2).compareTo(firstSlot(b.$2));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final sorted = [for (final e in order) e.$2];
  final placed = <String>{};

  bool place(PlanCourse c) {
    if (placed.contains(c.id) || c.slots.isEmpty) return false;
    final terms = c.slots.map(_term).toSet();
    final minGrade = c.slots.map(_grade).reduce(math.min);
    final opts = sems
        .where(
          (s) => terms.contains(_term(s.key)) && s.total + c.credits <= cap,
        )
        .toList();
    if (opts.isEmpty) return false;
    final exact = opts.where((s) => c.slots.contains(s.key));
    final later = opts.where((s) => _grade(s.key) >= minGrade);
    final s = exact.isNotEmpty
        ? exact.first
        : (later.isNotEmpty ? later.first : opts.first);
    s.courses.add(c);
    placed.add(c.id);
    final row = c.rowKey;
    if (row == null) return true;
    // 칸을 채우고 남은 학점은 학점 계산처럼 같은 과정의 선택, 그다음 자유선택에서 뺀다.
    var over = c.credits;
    for (final k in {row, '${_rowGroup(row)}>선택', '${_rowGroup(row)}>그 밖', free}) {
      final use = math.min(over, need[k] ?? 0);
      if (use <= 0) continue;
      need[k] = need[k]! - use;
      over -= use;
    }
    return true;
  }

  // 칸이 찼는지만 보면 생물·사회처럼 ★이 기준 학점보다 많은 학과에서 못 들은 ★까지 빠진다.
  final ticked = tickedCredits(universe, taken).keys.map(_rowGroup).toSet();
  final typed = <String, int>{};
  for (final a in progress.areas) {
    final g = _rowGroup(a.key);
    if (!ticked.contains(g)) typed[g] = (typed[g] ?? 0) + a.earned;
  }
  final heard = <PlanCourse>[];
  final startAt = kSemesterKeys.indexOf(start);
  void placeUnheard(PlanCourse c) {
    final g = _rowGroup(c.rowKey ?? '');
    // 덜 찬 칸에서는 지난 학기 것만 — 1학년이 적은 학점에 2학년 ★이 들어 있을 리 없다.
    final possible =
        !need.containsKey(c.rowKey) || startAt < 0 || firstSlot(c) < startAt;
    if (c.credits > 0 && possible && (typed[g] ?? 0) >= c.credits) {
      typed[g] = typed[g]! - c.credits;
      heard.add(c);
    } else {
      place(c);
    }
  }

  for (final c in sorted.where((c) => c.kind == PlanKind.practicum)) {
    placeUnheard(c);
  }
  for (final c in sorted.where(
    (c) => c.star && (c.kind == PlanKind.major || c.kind == PlanKind.double),
  )) {
    placeUnheard(c);
  }
  int rank(String k) => k.contains('기본')
      ? 0
      : k.startsWith('교직')
      ? 1
      : 2;
  final rows = need.keys.toList()..sort((a, b) => rank(a).compareTo(rank(b)));
  for (final row in rows) {
    for (final c in [...sorted.where((c) => !heard.contains(c)), ...heard]) {
      if ((need[row] ?? 0) <= 0) break;
      if (c.rowKey == row && c.credits > 0) place(c);
    }
  }

  final covered = coveredRows(universe);
  final fill = [
    for (final k in need.keys)
      if (!covered.contains(k)) k,
  ];
  // 학기당 목표만큼 먼저 고르게, 남으면 상한까지.
  for (final limit in [math.min(cap, perSemester), cap]) {
    for (final s in sems) {
      var room = limit - s.total;
      for (final k in fill) {
        if (room <= 0) break;
        final amt = math.min(room, need[k]!);
        if (amt <= 0) continue;
        s.fillers[k] = (s.fillers[k] ?? 0) + amt;
        need[k] = need[k]! - amt;
        room -= amt;
      }
    }
  }

  return RemainingPlan(
    semesters: sems,
    totalRemaining: progress.totalRemaining,
    perSemester: perSemester,
    cap: cap,
    uncovered: {
      for (final e in need.entries)
        if (e.value > 0) e.key: e.value,
    },
  );
}
