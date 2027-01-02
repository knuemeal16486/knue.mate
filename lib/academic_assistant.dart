// 학사 길잡이 "내 학사" 칸의 순수 함수: 학년 어림, 다가오는 일정, 대화형 길잡이의 답.
//
// 답은 기기 안 자료(요건표·주제 카드·규정)와 내가 넣은 학점으로만 만든다 — AI·서버를
// 부르지 않으니 규정을 지어내지 않는다. "졸업 가능" 같은 판정 문구는 쓰지 않는다.
import 'academic_courses.dart' show estimateSemester;
import 'academic_data.dart';
import 'academic_progress.dart';
import 'notice_model.dart';

/// 입학년도로 어림한 학년(1~4). 편입생은 3학년부터. 휴학·유예는 모르므로 "추정"으로 보인다.
///
/// 지금 학기([estimateSemester])에서 그대로 떼어 온다. 따로 셈하던 때엔 2월에 카드는
/// "3학년", 바로 아래 줄은 "4학년 1학기"로 서로 달랐다(2월은 곧 시작할 학년도로 본다).
int estimateGrade({
  required int admissionYear,
  required bool transfer,
  required DateTime now,
}) => int.parse(
  estimateSemester(
    admissionYear: admissionYear,
    transfer: transfer,
    now: now,
  ).split('-').first,
);

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// [start]까지 남은 날수(오늘 0, 지났으면 음수).
int daysUntil(DateTime start, DateTime now) =>
    _day(start).difference(_day(now)).inDays;

/// 오늘 진행 중이거나 [days]일 안에 시작하는 일정, 시작 순으로 [max]개.
List<CalendarEvent> upcomingEvents(
  List<CalendarEvent> events,
  DateTime now, {
  int days = 45,
  int max = 3,
}) {
  final today = _day(now);
  final until = today.add(Duration(days: days));
  final list =
      events
          .where(
            (e) =>
                !_day(e.endDate).isBefore(today) &&
                !_day(e.startDate).isAfter(until),
          )
          .toList()
        ..sort((a, b) => a.startDate.compareTo(b.startDate));
  return list.take(max).toList();
}

class AssistantContext {
  final YearData year;
  final Dept dept;
  final Dept? doubleDept;
  final List<Topic> topics;
  final Regulations regs;
  final ProgressInput input;
  final GraduationProgress progress;

  /// 입학년도. 편입생은 [year](따르는 교육과정)와 다르다.
  final int admissionYear;
  const AssistantContext({
    required this.year,
    required this.dept,
    required this.doubleDept,
    required this.topics,
    required this.regs,
    required this.input,
    required this.progress,
    required this.admissionYear,
  });

  String get who => '${admissionYear % 100}학번 ${dept.name}';
}

/// 답 아래 "○○ 열기" 버튼이 데려갈 칸.
enum AssistantLink {
  calculator('졸업요건에서 학점 넣기'),
  requirements('졸업요건 보기'),
  regulations('규정 찾아보기');

  const AssistantLink(this.label);
  final String label;
}

class AssistantReply {
  final List<String> lines;
  final List<Rule> rules;
  final List<ArticleHit> hits;
  final AssistantLink? link;
  const AssistantReply({
    this.lines = const [],
    this.rules = const [],
    this.hits = const [],
    this.link,
  });
}

class AssistantQuestion {
  final String id;
  final String label;
  const AssistantQuestion(this.id, this.label);
}

const _personal = [
  AssistantQuestion('remaining', '남은 학점은?'),
  AssistantQuestion('cap', '이번 학기 몇 학점까지 신청해?'),
  AssistantQuestion('requirements', '졸업요건 알려 줘'),
  AssistantQuestion('checks', '교원자격 뭐 챙겨야 해?'),
];

/// 띄어쓰기를 빼고 비교한다.
const Map<String, List<String>> _personalWords = {
  'remaining': ['남은학점', '남았', '졸업까지', '몇학점남', '더들어야'],
  'cap': ['상한', '최대', '몇학점까지', '신청학점', '수강신청', '신청할수'],
  'requirements': ['졸업요건', '졸업학점', '요건', '몇학점들어야', '졸업하려면'],
  'checks': [
    '교원자격',
    '자격증',
    '무시험',
    '응급',
    '심폐',
    '교육봉사',
    '인적성',
    '성인지',
    '점검',
    '챙겨',
  ],
};

/// 주제 제목 낱말 말고도 자주 쓰는 말.
const Map<String, List<String>> _topicWords = {
  'seasonal': ['계절'],
  'leave_return': ['휴학', '복학'],
  'grades': ['성적', '학사경고', '평점'],
  'tuition_refund': ['등록금', '환불', '반환'],
  'thesis_deferral': ['논문', '유예'],
  'double_major': ['복수전공', '복전'],
  'practicum': ['교육실습', '실습', '교생'],
  'transfer': ['편입'],
};

/// 너무 흔해 주제를 가르지 못하는 낱말.
const _generic = {'학점', '신청', '교육', '학기'};

String _norm(String s) => s.replaceAll(RegExp(r'\s+'), '').toLowerCase();

List<String> _titleWords(Topic t) => [
  for (final w in t.title.split(RegExp(r'[\s·()/,]+')))
    if (w.length >= 2 && !_generic.contains(w)) w,
  ...?_topicWords[t.id],
];

/// 처음 보일 질문 버튼: 개인화 질문 넷, 그다음 주제.
List<AssistantQuestion> suggestedQuestions(AssistantContext c) => [
  ..._personal,
  for (final t in c.topics) AssistantQuestion('topic:${t.id}', t.title),
];

/// 직접 쓴 질문의 의도. 내 정보로 답하는 질문이 주제보다 먼저다.
String? matchAssistant(String text, AssistantContext c) {
  final q = _norm(text);
  if (q.isEmpty) return null;
  String? best;
  var bestScore = 0;
  void consider(String id, Iterable<String> words) {
    final score = words.where((w) => q.contains(_norm(w))).length;
    if (score > bestScore) {
      best = id;
      bestScore = score;
    }
  }

  for (final e in _personalWords.entries) {
    consider(e.key, e.value);
  }
  if (best != null) return best;
  for (final t in c.topics) {
    consider('topic:${t.id}', _titleWords(t));
  }
  return best;
}

const _judgeElsewhere = '졸업 판정은 포털 졸업 자가진단과 학과 사무실에서 하세요.';

/// 질문에 답한다. [id]가 있으면(질문 버튼) 그 의도로, 없으면 낱말로 고른다.
AssistantReply answerAssistant(String text, AssistantContext c, {String? id}) {
  final intent = id ?? matchAssistant(text, c);
  switch (intent) {
    case 'remaining':
      return _remaining(c);
    case 'cap':
      return _cap(c);
    case 'requirements':
      return _requirements(c);
    case 'checks':
      return _checks(c);
  }
  if (intent != null && intent.startsWith('topic:')) {
    final topic = _topic(c, intent.substring(6));
    if (topic != null) {
      return AssistantReply(lines: [topic.intro], rules: topic.rules);
    }
  }
  final hits = searchArticles(c.regs, text).take(3).toList();
  if (hits.isNotEmpty) {
    return AssistantReply(
      lines: const ['규정에서 찾은 조문이에요. 눌러서 전문을 보세요.'],
      hits: hits,
      link: AssistantLink.regulations,
    );
  }
  return const AssistantReply(
    lines: ['찾는 내용이 없어요.', '다른 낱말로 물어보거나 규정 칸에서 찾아보세요. 학과 사무실·학사관리과가 가장 정확해요.'],
    link: AssistantLink.regulations,
  );
}

Topic? _topic(AssistantContext c, String id) {
  for (final t in c.topics) {
    if (t.id == id) return t;
  }
  return null;
}

AssistantReply _remaining(AssistantContext c) {
  final p = c.progress;
  if (c.input.earned.isEmpty) {
    return AssistantReply(
      lines: [
        '${c.who}은 졸업까지 ${p.totalRequired}학점 이상이 필요해요.',
        '아직 이수한 학점을 넣지 않았어요. 졸업요건 칸에 포털 성적표의 영역별 합계를 넣거나 들은 과목을 체크하면 남은 학점을 알려 드릴게요. 같은 과목은 한쪽에만 넣으세요.',
      ],
      link: AssistantLink.calculator,
    );
  }
  final short = [
    for (final g in groupAreas(p.areas))
      if (g.remaining > 0) '${g.name} ${g.remaining}',
  ];
  return AssistantReply(
    lines: [
      '${c.who} 기준으로 남은 학점은 ${p.totalRemaining}학점이에요 '
          '(인정 ${p.totalEarned} / 기준 ${p.totalRequired}).',
      if (short.isNotEmpty) '덜 채운 영역: ${short.join(' · ')}학점',
      if (p.perSemester != null && c.input.semestersLeft != null)
        '남은 ${c.input.semestersLeft}학기 동안 학기마다 ${p.perSemester}학점이 필요해요.',
      ...p.notes,
      _judgeElsewhere,
    ],
    link: AssistantLink.calculator,
  );
}

AssistantReply _cap(AssistantContext c) {
  final gpa = c.input.lastGpa;
  final topic = _topic(c, 'registration_cap');
  return AssistantReply(
    lines: [
      if (gpa != null)
        '직전 학기 평점 $gpa 기준으로 이번 학기 신청 상한은 ${registrationCap(gpa)}학점이에요.'
      else ...[
        '한 학기에 $kCapLow학점까지 신청할 수 있어요. 직전 학기 평점이 $kCapHighGpa 이상이면 $kCapHigh학점까지예요.',
        '졸업요건 칸에 직전 학기 평점을 넣으면 내 상한으로 알려 드릴게요.',
      ],
      if (c.progress.perSemester != null)
        '남은 학점을 채우려면 학기마다 ${c.progress.perSemester}학점이 필요해요.',
    ],
    rules: topic?.rules ?? const [],
    link: AssistantLink.calculator,
  );
}

AssistantReply _requirements(AssistantContext c) {
  final t = c.year.templates[c.dept.template]!;
  final sums = <String, int?>{};
  for (final r in t.rows) {
    final k = r.path.first;
    final prev = sums.containsKey(k) ? sums[k] : 0;
    sums[k] = prev == null || r.credits == null ? null : prev + r.credits!;
  }
  final parts = [
    for (final e in sums.entries)
      if (e.value != null) '${e.key} ${e.value}',
  ];
  return AssistantReply(
    lines: [
      '${c.year.year}학년도 입학생 ${c.dept.name}은 졸업까지 ${c.year.graduationCredits}학점 이상이에요.',
      if (parts.isNotEmpty) '영역별 기준: ${parts.join(' · ')}학점',
      if (c.doubleDept != null)
        '복수전공 ${c.doubleDept!.name} 학점은 따로 정해져 있어요. 졸업요건 칸에서 보세요.',
    ],
    rules: c.dept.rules,
    link: AssistantLink.requirements,
  );
}

AssistantReply _checks(AssistantContext c) {
  final pending = c.progress.checks.where((x) => x.done != true).toList();
  final topic = _topic(c, 'teacher_cert');
  return AssistantReply(
    lines: [
      if (pending.isEmpty)
        '넣어 주신 점검 항목은 모두 채웠어요. 최종 확인은 학과 사무실에서 하세요.'
      else ...[
        '아직 채우지 않은 점검 항목이 ${pending.length}개예요.',
        for (final x in pending.take(6))
          '• ${x.label}${x.target.isEmpty ? '' : ' (${x.target})'}',
        if (pending.length > 6) '• 외 ${pending.length - 6}개',
      ],
    ],
    rules: topic?.rules ?? const [],
    link: AssistantLink.calculator,
  );
}
