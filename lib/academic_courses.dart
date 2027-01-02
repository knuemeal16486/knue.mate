/// 학사 길잡이 — 학기별 과목표(courses.json)와 8개 정규학기 계획.
///
/// 자료는 교육과정 안내 PDF의 학과 과목표·교직과정 편제표를
/// tool/build_academic.py(--part courses)로 뽑은 것이다. 학기는 교육과정의
/// "편성" 학기다 — 실제 개설은 그 학기 수강편람에서 확인해야 한다.
library;

import 'academic_data.dart';

/// 과목 하나. [slots]는 '2-1'(2학년 1학기) 또는 '1~2-1'(1~2학년 중 1학기,
/// 국어교육과처럼 학년을 묶어 편성한 학과).
class Course {
  final String no;
  final String name;

  /// ★ — 교과교육 영역에서 모두 이수해야 하는 과목(특수교육과는 자격 취득에 필수).
  final bool star;
  final int? credits;
  final String hours;
  final List<String> slots;

  /// 과목표의 구분 칸을 '>'로 이은 것(예: '교과내용>선택>한국사').
  final String area;
  const Course({
    required this.no,
    required this.name,
    required this.star,
    required this.credits,
    required this.hours,
    required this.slots,
    required this.area,
  });

  /// 교육과정의 '기본'(기본이수) 과목인지.
  bool get basic => area.split('>').contains('기본');
}

class Practicum {
  final String name;
  final List<String> slots;
  final String term;
  final bool elementaryOnly;
  const Practicum({
    required this.name,
    required this.slots,
    required this.term,
    required this.elementaryOnly,
  });
}

class CourseTrack {
  final String id;
  final String name;
  final List<Course> courses;
  const CourseTrack({
    required this.id,
    required this.name,
    required this.courses,
  });

  /// '초등국어심화' → '국어', '초등교육학심화' → '초등교육학'.
  String get shortName {
    final core = name.replaceFirst(RegExp(r'심화$'), '');
    return core == '초등교육학' ? core : core.replaceFirst(RegExp(r'^초등'), '');
  }
}

class CourseYear {
  final String source;

  /// '12'(제1·2대학) / '34'(제3·4대학) → 교직이론·교직소양 과목.
  final Map<String, List<Course>> teaching;
  final List<Practicum> practicum;
  final Map<String, List<Course>> departments;
  final List<CourseTrack> tracks;
  const CourseYear({
    required this.source,
    required this.teaching,
    required this.practicum,
    required this.departments,
    required this.tracks,
  });

  CourseTrack? track(String? id) {
    for (final t in tracks) {
      if (t.id == id) return t;
    }
    return null;
  }
}

class Courses {
  final String asOf;
  final Map<int, CourseYear> years;
  const Courses({required this.asOf, required this.years});
}

Map<String, dynamic> _obj(Object? v, String what) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw FormatException('$what: 객체가 아님');
}

List<dynamic> _arr(Object? v, String what) {
  if (v is List) return v;
  throw FormatException('$what: 목록이 아님');
}

final _slotPattern = RegExp(r'^(\d|\d~\d)-[12]$');

Course _course(Object? v) {
  final j = _obj(v, 'course');
  final slots = _arr(j['slots'], 'slots').cast<String>().toList();
  if (slots.isEmpty || !slots.every(_slotPattern.hasMatch)) {
    throw FormatException('slots: $slots');
  }
  return Course(
    no: j['no'] as String,
    name: j['name'] as String,
    star: j['star'] as bool,
    credits: j['credits'] as int?,
    hours: j['hours'] as String,
    slots: slots,
    area: j['area'] as String,
  );
}

List<Course> _courses(Object? v) => _arr(v, 'courses').map(_course).toList();

/// 밖에서 온 덮어쓰기일 수 있어 형식을 엄격히 본다. 틀리면 [FormatException].
Courses parseCourses(Map<String, dynamic> j) {
  try {
    if (j['schema'] != kAcademicSchema) {
      throw FormatException('schema ${j['schema']} != $kAcademicSchema');
    }
    final asOf = j['asOf'];
    if (asOf is! String) throw const FormatException('asOf 없음');
    return Courses(
      asOf: asOf,
      years: {
        for (final e in _obj(j['years'], 'years').entries)
          int.parse(e.key): () {
            final y = _obj(e.value, 'year');
            return CourseYear(
              source: y['source'] as String,
              teaching: {
                for (final t in _obj(y['teaching'], 'teaching').entries)
                  t.key: _courses(t.value),
              },
              practicum: _arr(y['practicum'], 'practicum').map((p) {
                final m = _obj(p, 'practicum');
                return Practicum(
                  name: m['name'] as String,
                  slots: _arr(m['slots'], 'slots').cast<String>().toList(),
                  term: m['term'] as String,
                  elementaryOnly: m['elementaryOnly'] as bool,
                );
              }).toList(),
              departments: {
                for (final d in _obj(y['departments'], 'departments').entries)
                  d.key: _courses(d.value),
              },
              tracks: _arr(y['tracks'], 'tracks').map((t) {
                final m = _obj(t, 'track');
                return CourseTrack(
                  id: m['id'] as String,
                  name: m['name'] as String,
                  courses: _courses(m['courses']),
                );
              }).toList(),
            );
          }(),
      },
    );
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('courses.json: $e');
  }
}

// ── 8개 학기 ──────────────────────────────────────────────────────────

/// 1학년 1학기 … 4학년 2학기.
const List<String> kSemesterKeys = [
  '1-1', '1-2', '2-1', '2-2', '3-1', '3-2', '4-1', '4-2', //
];

String semesterLabel(String key) {
  final p = key.split('-');
  return '${p[0]}학년 ${p[1]}학기';
}

enum PlanKind {
  major('전공'),
  double('복수전공'),
  track('심화'),
  teaching('교직'),
  practicum('교육실습');

  const PlanKind(this.label);
  final String label;
}

/// 교육실습은 과목 번호가 없어 이름으로 체크를 적는다.
String practicumId(String name) => 'practicum:$name';

class PlanEntry {
  final PlanKind kind;
  final String name;
  final String? no;

  /// '3-3-0'(학점-이론-실습) 또는 'P/F'. 교육실습은 ''.
  final String hours;
  final bool star;
  final bool basic;
  final String area;

  /// 학년을 묶어 편성한 과목('1~2학년 중'). 그 묶음의 두 학년에 다 보인다.
  final String? band;

  /// 같은 과목을 다른 학기에도 편성했다(한 번만 들으면 된다).
  final List<String> otherSlots;
  const PlanEntry({
    required this.kind,
    required this.name,
    this.no,
    required this.hours,
    this.star = false,
    this.basic = false,
    this.area = '',
    this.band,
    this.otherSlots = const [],
  });

  /// 체크에 쓰는 번호(과목 번호, 교육실습은 [practicumId]).
  String get id => no ?? practicumId(name);
}

/// '1~2-1' → ['1-1', '2-1'], '3-2' → ['3-2'].
List<String> expandSlot(String slot) {
  final dash = slot.lastIndexOf('-');
  final grade = slot.substring(0, dash);
  final term = slot.substring(dash + 1);
  if (!grade.contains('~')) return ['$grade-$term'];
  final r = grade.split('~').map(int.parse).toList();
  return [for (var g = r[0]; g <= r[1]; g++) '$g-$term'];
}

/// 교직 과목 묶음: 제1·2대학 '12', 제3·4대학 '34'. 대학이 없는 학과(교원
/// 양성이 아닌 학과)는 null.
String? teachingGroup(int? college) => switch (college) {
  1 || 2 => '12',
  3 || 4 => '34',
  _ => null,
};

/// 학기마다 볼 과목. 칸 하나에 [kSemesterKeys] 순서대로 8개.
/// 전공 → 복수전공 → 심화 → 교직 → 교육실습, 그 안에서는 ★ → 기본 → 나머지.
/// 초등 심화는 복수전공이 없을 때만 넣는다(복수전공이면 심화과정이 0학점).
Map<String, List<PlanEntry>> semesterPlan(
  CourseYear y, {
  required String deptId,
  int? college,
  String? doubleDeptId,
  String? trackId,
}) {
  final plan = {for (final k in kSemesterKeys) k: <PlanEntry>[]};
  void addCourses(PlanKind kind, List<Course> courses) {
    final rows = <(int, int, String, PlanEntry)>[];
    for (final c in courses) {
      final keys = <String, String?>{};
      for (final s in c.slots) {
        for (final k in expandSlot(s)) {
          keys[k] = s.contains('~') ? '${s.split('-').first}학년 중' : null;
        }
      }
      for (final e in keys.entries) {
        if (!plan.containsKey(e.key)) continue;
        rows.add((
          c.star ? 0 : 1,
          c.basic ? 0 : 1,
          e.key,
          PlanEntry(
            kind: kind,
            name: c.name,
            no: c.no,
            hours: c.hours,
            star: c.star,
            basic: c.basic,
            area: c.area,
            band: e.value,
            otherSlots: [
              for (final k in keys.keys)
                if (k != e.key && e.value == null) k,
            ],
          ),
        ));
      }
    }
    // 안정 정렬: 원문 순서를 지키며 ★·기본을 앞으로.
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final c1 = a.$2.$1.compareTo(b.$2.$1);
        if (c1 != 0) return c1;
        final c2 = a.$2.$2.compareTo(b.$2.$2);
        return c2 != 0 ? c2 : a.$1.compareTo(b.$1);
      });
    for (final r in indexed) {
      plan[r.$2.$3]!.add(r.$2.$4);
    }
  }

  addCourses(PlanKind.major, y.departments[deptId] ?? const []);
  if (doubleDeptId != null) {
    addCourses(PlanKind.double, y.departments[doubleDeptId] ?? const []);
  } else if (deptId == 'elementary') {
    final t = y.track(trackId);
    if (t != null) addCourses(PlanKind.track, t.courses);
  }
  final group = teachingGroup(college);
  if (group != null) {
    addCourses(PlanKind.teaching, y.teaching[group] ?? const []);
    final elementary = deptId == 'elementary' || doubleDeptId == 'elementary';
    for (final p in y.practicum) {
      if (p.elementaryOnly && !elementary) continue;
      for (final s in p.slots) {
        plan[s]?.add(
          PlanEntry(kind: PlanKind.practicum, name: p.name, hours: ''),
        );
      }
    }
  }
  return plan;
}

/// 한 학기 과목 수 요약('전공 6 · 교직 2').
String planSummary(List<PlanEntry> entries) {
  if (entries.isEmpty) return '편성된 과목 없음';
  return [
    for (final k in PlanKind.values)
      if (entries.any((e) => e.kind == k))
        '${k.label} ${entries.where((e) => e.kind == k).length}',
  ].join(' · ');
}

/// 지금 몇 학년 몇 학기인지 어림한다(휴학은 모른다). 3~6월 1학기,
/// 7월~이듬해 1월 2학기, 2월은 다음 학년 1학기. 편입은 3학년부터.
/// 4학년을 넘기면 5학년, 6학년으로 계속 센다(추가 학기).
(int grade, int term) estimateGradeTerm({
  required int admissionYear,
  required bool transfer,
  required DateTime now,
}) {
  final m = now.month;
  // 학년도는 3월에 바뀌지만 2월은 곧 시작할 학년도로 본다.
  final ay = m >= 2 ? now.year : now.year - 1;
  final term = m >= 2 && m <= 6 ? 1 : 2;
  if (ay < admissionYear) return (transfer ? 3 : 1, 1);
  return (ay - admissionYear + (transfer ? 3 : 1), term);
}

/// [estimateGradeTerm]을 과목표의 칸 이름으로('3-2'). 4학년을 넘겨도 4학년으로 적는다.
String estimateSemester({
  required int admissionYear,
  required bool transfer,
  required DateTime now,
}) {
  final (grade, term) = estimateGradeTerm(
    admissionYear: admissionYear,
    transfer: transfer,
    now: now,
  );
  return '${grade.clamp(1, 4)}-$term';
}

/// 복수전공으로 고를 수 있는 학과(학사 규정 복수전공 지침 제2·6조).
/// - 학과에 관계없이 이수할 수 있다(제6조①). 주전공은 뺀다.
/// - 특수교육과 안의 다른 과정은 복수전공이 아니다(제2조).
/// - 연계전공은 관련 학과 학생만(제6조②③).
List<Dept> doubleMajorOptions(YearData year, String mainId) {
  bool special(String id) => id.startsWith('special_');
  return [
    for (final d in year.departments)
      if (d.id != mainId &&
          !(special(mainId) && special(d.id)) &&
          (kLinkedMajors[d.id]?.contains(mainId) ?? true))
        d,
  ];
}

/// 연계전공 → 관련 학과(복수전공 지침 제6조③).
const Map<String, List<String>> kLinkedMajors = {
  'social_integrated': ['social_studies', 'geography', 'history', 'ethics'],
  'science_integrated': ['physics', 'chemistry', 'biology', 'earth_science'],
};
