// 졸업까지 남은 학점 계산(학사 길잡이 B). 순수 함수 — 화면은 결과만 그린다.
//
// 규칙 출처: 교육과정 운영 지침 제14조③(전공 기본 초과분은 선택으로),
// 제15조③(복수전공자는 자유선택 면제), 제16조(초과분은 자유선택으로),
// 학사관리 규정(직전 학기 평점 3.1 이상이면 24학점, 아니면 21학점).
import 'academic_data.dart';

class AreaProgress {
  final String key;
  final List<String> path;
  final int required;
  final int earned;
  final int remaining;
  const AreaProgress({
    required this.key,
    required this.path,
    required this.required,
    required this.earned,
    required this.remaining,
  });
}

class CheckItem {
  final String id;
  final String label;
  final String target;

  /// null = 아직 입력하지 않음.
  final bool? done;
  final bool uncertain;
  const CheckItem({
    required this.id,
    required this.label,
    required this.target,
    required this.done,
    this.uncertain = false,
  });
}

class GraduationProgress {
  final List<AreaProgress> areas;
  final int totalRequired;
  final int totalEarned;
  final int totalRemaining;
  final int? perSemester;
  final int cap;
  final bool overCap;
  final List<CheckItem> checks;
  final List<String> notes;
  const GraduationProgress({
    required this.areas,
    required this.totalRequired,
    required this.totalEarned,
    required this.totalRemaining,
    required this.perSemester,
    required this.cap,
    required this.overCap,
    required this.checks,
    required this.notes,
  });
}

class ProgressInput {
  /// 영역 키(`path.join('>')`) → 이수 학점.
  final Map<String, int> earned;

  /// `firstAid`·`aptitude`·`genderEquality`·`serviceHours`·`gpaTotal`·
  /// `gpaTeaching`·`gpaMajor`·`majorScore`·`teachingScore`.
  final Map<String, num> checkValues;

  /// 끝낸 P/F 행 키와 학과 rule 문장.
  final Set<String> checkedRules;
  final int? semestersLeft;
  final double? lastGpa;

  /// 들은(또는 듣고 있는) 과목 번호. 교육실습은 `practicum:{이름}`.
  final Set<String> taken;
  const ProgressInput({
    this.earned = const {},
    this.checkValues = const {},
    this.checkedRules = const {},
    this.semestersLeft,
    this.lastGpa,
    this.taken = const {},
  });
}

/// 맨 위 영역(교양·교직·전공·복수전공·자유선택) 하나의 합계.
class AreaGroup {
  final String name;
  final List<AreaProgress> areas;
  const AreaGroup(this.name, this.areas);

  int get required => areas.fold(0, (s, a) => s + a.required);

  /// 칸마다 기준을 넘친 학점은 세지 않는다(넘친 몫은 계산이 이미 옮겼다).
  int get earned =>
      areas.fold(0, (s, a) => s + (a.earned < a.required ? a.earned : a.required));
  int get remaining => required - earned;
}

/// 영역을 `path.first`로 묶는다. 처음 나온 순서를 지킨다.
List<AreaGroup> groupAreas(List<AreaProgress> areas) {
  final byName = <String, List<AreaProgress>>{};
  for (final a in areas) {
    byName.putIfAbsent(a.path.first, () => []).add(a);
  }
  return [for (final e in byName.entries) AreaGroup(e.key, e.value)];
}

/// 학기당 신청 상한. 학사관리 규정: 직전 학기 평점 3.1 이상이면 24학점, 아니면 21학점.
const double kCapHighGpa = 3.1;
const int kCapHigh = 24;
const int kCapLow = 21;
int registrationCap(double? lastGpa) =>
    (lastGpa ?? 0) >= kCapHighGpa ? kCapHigh : kCapLow;

const String kFreeElectiveKey = '자유선택';
const String kDoubleMajorPrefix = '복수전공';
const String kDoubleUncertainNote = '복수전공 학점은 학과 사무실에 확인하세요';

/// 주전공 틀 id와 같은 열(특수 트랙), 없으면 `general` 열.
DoubleColumn? pickDoubleColumn(ReqTemplate target, String mainTemplateId) {
  for (final c in target.doubleColumns) {
    if (c.id == mainTemplateId) return c;
  }
  for (final c in target.doubleColumns) {
    if (c.id == 'general') return c;
  }
  return null;
}

GraduationProgress computeGraduationProgress({
  required ReqTemplate template,
  required int graduationCredits,
  required YearChecks checks,
  required ProgressInput input,
  DoubleColumn? doubleColumn,
  List<Rule> deptRules = const [],
}) {
  final keys = <String>[];
  final paths = <String, List<String>>{};
  final required = <String, int>{};
  for (final r in template.rows) {
    if (!r.input || r.credits == null) continue;
    keys.add(r.key);
    paths[r.key] = r.path;
    required[r.key] = r.credits!;
  }
  final notes = <String>[];
  if (doubleColumn != null) {
    if (required.containsKey(kFreeElectiveKey)) required[kFreeElectiveKey] = 0;
    if (template.id == 'elementary' && required.containsKey('전공>심화과정')) {
      required['전공>심화과정'] = 0;
    }
    doubleColumn.credits.forEach((k, v) {
      final key = '$kDoubleMajorPrefix>$k';
      keys.add(key);
      paths[key] = key.split('>');
      required[key] = v;
    });
    if (doubleColumn.uncertain) notes.add(kDoubleUncertainNote);
  }

  final earned = {
    for (final k in keys)
      k: (input.earned[k] ?? 0) < 0 ? 0 : (input.earned[k] ?? 0),
  };
  int over(String k) =>
      earned[k]! > required[k]! ? earned[k]! - required[k]! : 0;

  // 전공 기본 초과분 → 같은 과정의 선택(또는 그 밖) 영역.
  for (final k in keys) {
    if (!k.endsWith('>기본') || over(k) == 0) continue;
    final parent = k.substring(0, k.length - '>기본'.length);
    final sibling = ['$parent>선택', '$parent>그 밖'].where(earned.containsKey);
    if (sibling.isEmpty) continue;
    final o = over(k);
    earned[k] = earned[k]! - o;
    earned[sibling.first] = earned[sibling.first]! + o;
  }
  // 나머지 초과분 → 자유선택.
  if (earned.containsKey(kFreeElectiveKey)) {
    var carry = 0;
    for (final k in keys) {
      if (k == kFreeElectiveKey) continue;
      carry += over(k);
    }
    earned[kFreeElectiveKey] = earned[kFreeElectiveKey]! + carry;
  }

  final areas = [
    for (final k in keys)
      AreaProgress(
        key: k,
        path: paths[k]!,
        required: required[k]!,
        earned: earned[k]!,
        remaining: over(k) > 0 ? 0 : required[k]! - earned[k]!,
      ),
  ];
  final sumRequired = areas.fold<int>(0, (s, a) => s + a.required);
  final totalRequired = sumRequired > graduationCredits
      ? sumRequired
      : graduationCredits;
  final totalEarned = areas.fold<int>(
    0,
    (s, a) => s + (a.earned < a.required ? a.earned : a.required),
  );
  final totalRemaining = totalRequired - totalEarned < 0
      ? 0
      : totalRequired - totalEarned;

  final cap = registrationCap(input.lastGpa);
  final left = input.semestersLeft;
  final perSemester = (left == null || left <= 0)
      ? null
      : (totalRemaining / left).ceil();
  final overCap = perSemester != null && perSemester > cap;
  if (overCap) {
    notes.add('학기당 $cap학점을 넘어요. 계절학기는 학기마다 6학점까지 들을 수 있어요.');
  }

  CheckItem count(String id, String label, int target, String unit) {
    final v = input.checkValues[id];
    return CheckItem(
      id: id,
      label: label,
      target: '$target$unit',
      done: v == null ? null : v >= target,
    );
  }

  CheckItem atLeast(
    String id,
    String label,
    num target,
    String unit, {
    bool uncertain = false,
  }) {
    final v = input.checkValues[id];
    return CheckItem(
      id: id,
      label: label,
      target: '$target$unit 이상',
      done: v == null ? null : v >= target,
      uncertain: uncertain,
    );
  }

  final items = <CheckItem>[
    count('firstAid', '응급처치·심폐소생술 실습', checks.firstAid, '회'),
    count('aptitude', '교직 적성·인성검사', checks.aptitude, '회'),
    count('genderEquality', '성인지 교육', checks.genderEquality, '회'),
    count('serviceHours', '교육봉사', checks.serviceHours, '시간'),
    atLeast('gpaTotal', '전체 평점', checks.gpaTotal, ''),
    atLeast('gpaTeaching', '교직 평점', checks.gpaTeaching, ''),
    atLeast('gpaMajor', '전공 평점', checks.gpaMajor, ''),
    atLeast(
      'majorScore',
      '교원자격 전공 성적(100점 환산)',
      checks.majorScore,
      '점',
      uncertain: true,
    ),
    atLeast(
      'teachingScore',
      '교원자격 교직 성적(100점 환산)',
      checks.teachingScore,
      '점',
      uncertain: true,
    ),
    for (final r in template.rows)
      if (r.credits == null)
        CheckItem(
          id: r.key,
          label: r.path.join(' · '),
          target: r.printed,
          done: input.checkedRules.contains(r.key),
        ),
    for (final r in deptRules)
      CheckItem(
        id: r.text,
        label: r.text,
        target: '',
        done: input.checkedRules.contains(r.text),
        uncertain: r.uncertain,
      ),
  ];

  return GraduationProgress(
    areas: areas,
    totalRequired: totalRequired,
    totalEarned: totalEarned,
    totalRemaining: totalRemaining,
    perSemester: perSemester,
    cap: cap,
    overCap: overCap,
    checks: items,
    notes: notes,
  );
}
