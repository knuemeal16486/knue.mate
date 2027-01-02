// 학사 길잡이: 내 학사·졸업요건(내 학점)·찾아보기(알아 둘 것·규정·물어보기).
// 다섯 칸이던 것을 세 칸으로 줄였다(2026-12-20) — 남은 학점·남은 학기 설계·
// 들은 과목 체크가 여러 칸에 겹쳐 있었다.
//
// 자료는 에셋에서 바로 읽고, 열 때 하루 한 번 수집 사이트의 덮어쓰기를 본다
// (academic_store.dart). 학교 서버·Firestore에는 요청하지 않는다. 학교 공식
// 안내처럼 보이지 않게 맨 위에 늘 안내 문구를 두고, "졸업 가능" 같은 판정은
// 하지 않는다 — 판정은 포털 졸업 자가진단과 학과 사무실의 몫이다.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'academic_assistant.dart';
import 'academic_community_screen.dart';
import 'academic_calendar.dart' show CalendarCache, academicYearOf;
import 'academic_courses.dart';
import 'academic_data.dart';
import 'academic_home.dart';
import 'academic_plan.dart';
import 'academic_plan_screen.dart';
import 'academic_progress.dart';
import 'academic_semesters.dart';
import 'academic_store.dart';
import 'academic_widgets.dart';
import 'constants.dart' show themeColor;
import 'notice_model.dart';
import 'ui_utils.dart';

enum AcademicSection {
  home('내 학사'),
  requirements('졸업요건'),
  explore('찾아보기');

  const AcademicSection(this.label);
  final String label;
}

class AcademicGuideScreen extends StatefulWidget {
  const AcademicGuideScreen({
    super.key,
    this.previewBundle,
    this.previewEvents,
    this.previewNow,
    this.chatTypingDelay = const Duration(milliseconds: 450),
  });

  /// 있으면 에셋·원격을 건너뛴다(테스트·미리보기용).
  final AcademicBundle? previewBundle;

  /// 있으면 기기 학사일정 캐시 대신 쓴다(테스트·미리보기용).
  final List<CalendarEvent>? previewEvents;
  final DateTime? previewNow;
  final Duration chatTypingDelay;

  @override
  State<AcademicGuideScreen> createState() => _AcademicGuideScreenState();
}

class _AcademicGuideScreenState extends State<AcademicGuideScreen> {
  AcademicBundle? _bundle;
  AcademicProfile? _profile;
  ProgressInput _input = const ProgressInput();
  bool _ready = false;
  AcademicSection _section = AcademicSection.home;
  List<CalendarEvent> _events = const [];

  DateTime get _now => widget.previewNow ?? DateTime.now();
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    AcademicRepository.bundle.addListener(_onBundle);
    _start();
  }

  Future<void> _start() async {
    if (widget.previewBundle != null) {
      _bundle = widget.previewBundle;
    } else {
      try {
        await AcademicRepository.load(rootBundle);
      } catch (e) {
        debugPrint('학사 자료 읽기 실패: $e');
      }
      _bundle = AcademicRepository.bundle.value;
      unawaited(AcademicRepository.syncRemote());
    }
    final profile = await AcademicRepository.readProfile();
    final input = await AcademicRepository.readInput(now: _now);
    final events = widget.previewEvents ?? await _cachedEvents();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _input = input;
      _events = events;
      _ready = true;
    });
  }

  /// 홈 카드가 받아 둔 학사일정만 읽는다 — 학교·Firestore에 새로 묻지 않는다.
  Future<List<CalendarEvent>> _cachedEvents() async {
    final now = _now;
    final ay = academicYearOf(now.year, now.month);
    final out = <CalendarEvent>[];
    for (final y in [ay, if (now.month == 2) ay + 1]) {
      try {
        final c = await CalendarCache.load(y);
        if (c != null) out.addAll(c.events);
      } catch (_) {}
    }
    return out;
  }

  Future<void> _openChat(
    AssistantContext assistant,
    String disclaimer,
    AssistantQuestion? q,
  ) async {
    final link = await Navigator.push<AssistantLink>(
      context,
      MaterialPageRoute(
        builder: (_) => AcademicChatScreen(
          assistant: assistant,
          disclaimer: disclaimer,
          initialQuestion: q,
          focusInput: q == null,
          typingDelay: widget.chatTypingDelay,
        ),
      ),
    );
    if (!mounted || link == null) return;
    setState(
      () => _section = switch (link) {
        AssistantLink.calculator ||
        AssistantLink.requirements => AcademicSection.requirements,
        AssistantLink.regulations => AcademicSection.explore,
      },
    );
  }

  void _onBundle() {
    if (widget.previewBundle != null || !mounted) return;
    final b = AcademicRepository.bundle.value;
    if (b != null) setState(() => _bundle = b);
  }

  @override
  void dispose() {
    AcademicRepository.bundle.removeListener(_onBundle);
    // 디바운스 중이던 입력도 저장한다.
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      unawaited(AcademicRepository.saveInput(_input, now: _now));
    }
    super.dispose();
  }

  void _onInput(ProgressInput i) {
    _input = i;
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 500),
      () => AcademicRepository.saveInput(_input, now: _now),
    );
  }

  Future<void> _saveProfile(AcademicProfile p) async {
    await AcademicRepository.saveProfile(p);
    if (mounted) setState(() => _profile = p);
  }

  void _editProfile(AcademicBundle b, AcademicProfile? current) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: KnueTokens.bg(isDark),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(KnueTokens.radiusSheet),
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: AcademicProfileForm(
                requirements: b.requirements,
                courses: b.courses,
                initial: current,
                now: _now,
                onSave: (p) {
                  Navigator.pop(ctx);
                  _saveProfile(p);
                },
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: themeColor,
      builder: (context, color, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final ink = KnueTokens.accentForeground(color, isDark);
        final b = _bundle;
        final profile = b == null
            ? null
            : validProfile(_profile, b.requirements);
        final summary = b == null || profile == null || profile.deptId.isEmpty
            ? null
            : _profileSummary(b, profile);
        final onBrand = KnueTokens.onAccent(color);
        return Scaffold(
          backgroundColor: KnueTokens.bg(isDark),
          appBar: AppBar(
            toolbarHeight: summary == null ? kToolbarHeight : 64,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('학사 길잡이', style: academicTitleStyle(color)),
                if (summary != null)
                  // 내 학적은 제목 아래에. 누르면 고친다.
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _editProfile(b!, profile),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              summary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: onBrand.withValues(alpha: 0.88),
                                shadows: KnueTokens.headerShadows(color),
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: onBrand.withValues(alpha: 0.88),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            backgroundColor: Colors.transparent,
            flexibleSpace: AppleAppBarFlexibleSpace(
              themeColor: color,
              isDark: isDark,
            ),
            iconTheme: IconThemeData(color: onBrand),
          ),
          body: _body(color, ink, isDark),
        );
      },
    );
  }

  String _profileSummary(AcademicBundle b, AcademicProfile p) {
    final year = b.requirements.years[p.curriculumYear]!;
    final dept = year.dept(p.deptId)!;
    final dbl = p.doubleDeptId == null ? null : year.dept(p.doubleDeptId!);
    final track = b.courses.years[p.curriculumYear]?.track(p.trackId);
    return [
      '${p.admissionYear % 100}학번 ${dept.name}',
      if (dbl != null) '복수전공 ${dbl.name}',
      if (track != null) '심화 ${track.shortName}',
      if (p.transfer) '편입',
    ].join(' · ');
  }

  Widget _body(Color color, Color ink, bool isDark) {
    final b = _bundle;
    if (!_ready) return const Center(child: CircularProgressIndicator());
    if (b == null) {
      return const Center(child: Text('학사 자료를 읽지 못했어요'));
    }
    final profile = validProfile(_profile, b.requirements);
    if (profile == null || profile.deptId.isEmpty) {
      return ListView(
        children: [
          AcademicDisclaimerStrip(text: academicDisclaimer(_regsBasis(b))),
          AcademicProfileForm(
            requirements: b.requirements,
            courses: b.courses,
            initial: profile,
            now: _now,
            onSave: _saveProfile,
          ),
        ],
      );
    }
    final year = b.requirements.years[profile.curriculumYear]!;
    final dept = year.dept(profile.deptId)!;
    final doubleDept = profile.doubleDeptId == null
        ? null
        : year.dept(profile.doubleDeptId!);
    final mail = academicMailUri(
      _section.label,
      year: profile.admissionYear,
      dept: dept.name,
    );
    final basis = switch (_section) {
      AcademicSection.requirements => year.source,
      AcademicSection.home => '${year.source}, ${_regsBasis(b)}',
      AcademicSection.explore => _regsBasis(b),
    };
    final topics = [if (profile.transfer) kTransferTopic, ...b.topics.topics];
    final courseYear = b.courses.years[profile.curriculumYear];
    final track = courseYear?.track(profile.trackId);
    final semester = estimateSemester(
      admissionYear: profile.admissionYear,
      transfer: profile.transfer,
      now: _now,
    );
    final template = year.templates[dept.template];
    final universe = courseYear == null || template == null
        ? const <PlanCourse>[]
        : courseUniverse(
            courseYear,
            template: template,
            deptId: dept.id,
            college: dept.college,
            doubleDeptId: doubleDept?.id,
            trackId: track?.id,
          );
    final planStart = nextRegistrationSemester(
      admissionYear: profile.admissionYear,
      transfer: profile.transfer,
      now: _now,
    );
    // 체크한 과목 학점을 더한 입력(내 학사 칸의 답도 같은 값을 쓴다).
    final effective = withTicked(
      _input,
      tickedCredits(universe, _input.taken),
      defaultSemestersLeft: semestersFrom(planStart),
    );
    void openPlan(RemainingPlan plan) => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AcademicPlanScreen(
          plan: plan,
          disclaimer: academicDisclaimer(courseYear?.source ?? year.source),
          ink: ink,
          mail: academicMailUri(
            '남은 학기 설계',
            year: profile.admissionYear,
            dept: dept.name,
          ),
        ),
      ),
    );
    void openSemesters() {
      if (courseYear == null) return;
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => AcademicSemesterScreen(
            year: courseYear,
            dept: dept,
            doubleDept: doubleDept,
            track: track,
            initial: semester,
            current: semester,
            disclaimer: academicDisclaimer(courseYear.source),
            ink: ink,
            mail: academicMailUri(
              '학기별 과목',
              year: profile.admissionYear,
              dept: dept.name,
            ),
            taken: _input.taken,
            onTakenChanged: (t) =>
                setState(() => _onInput(withTaken(_input, t))),
          ),
        ),
      );
    }

    final assistant = buildAssistantContext(
      year: year,
      admissionYear: profile.admissionYear,
      dept: dept,
      doubleDept: doubleDept,
      topics: topics,
      regs: b.regulations,
      input: effective,
    );
    void openRequirements() => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: KnueTokens.bg(isDark),
          appBar: academicAppBar(context, '졸업요건 기준표'),
          body: Column(
            children: [
              AcademicDisclaimerStrip(text: academicDisclaimer(year.source)),
              Expanded(
                child: RequirementsView(
                  year: year,
                  dept: dept,
                  doubleDept: doubleDept,
                  regs: b.regulations,
                  ink: ink,
                  mail: mail,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      children: [
        AcademicDisclaimerStrip(text: academicDisclaimer(basis)),
        KnueSegmentedControl<AcademicSection>(
          items: [
            for (final s in AcademicSection.values) (value: s, label: s.label),
          ],
          selected: _section,
          onChanged: (s) => setState(() => _section = s),
          accentColor: color,
          isDark: isDark,
        ),
        Expanded(
          child: switch (_section) {
            AcademicSection.home => AcademicHomeView(
              assistant: assistant,
              grade: estimateGrade(
                admissionYear: profile.admissionYear,
                transfer: profile.transfer,
                now: _now,
              ),
              transfer: profile.transfer,
              events: _events,
              now: _now,
              ink: ink,
              mail: mail,
              onOpenCalculator: () =>
                  setState(() => _section = AcademicSection.requirements),
              semester: courseYear == null ? null : semester,
              semesterSummary: courseYear == null
                  ? null
                  : planSummary(
                      semesterPlan(
                        courseYear,
                        deptId: dept.id,
                        college: dept.college,
                        doubleDeptId: doubleDept?.id,
                        trackId: track?.id,
                      )[semester]!,
                    ),
              onOpenSemesters: openSemesters,
            ),
            AcademicSection.requirements => CalculatorView(
              // 프로필이 바뀌면 입력 칸을 새로 만든다.
              key: ValueKey(
                'calc-${profile.curriculumYear}-${dept.id}-${doubleDept?.id}',
              ),
              year: year,
              dept: dept,
              doubleDept: doubleDept,
              input: _input,
              onChanged: _onInput,
              regs: b.regulations,
              ink: ink,
              mail: mail,
              universe: universe,
              planStart: courseYear == null ? null : planStart,
              onOpenPlan: openPlan,
              onOpenCourses: courseYear == null ? null : openSemesters,
              onOpenRequirements: openRequirements,
              transfer: profile.transfer,
            ),
            AcademicSection.explore => ExploreView(
              topics: topics,
              regs: b.regulations,
              accent: color,
              ink: ink,
              mail: mail,
              askCard: AcademicAskCard(
                assistant: assistant,
                ink: ink,
                onAsk: (q) =>
                    _openChat(assistant, academicDisclaimer(basis), q),
              ),
              onOpenCommunity: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AcademicCommunityScreen(
                    depts: year.departments.where((d) => d.selectable).toList(),
                    color: color,
                  ),
                ),
              ),
            ),
          },
        ),
      ],
    );
  }

  String _regsBasis(AcademicBundle b) => '학칙·학사 규정 (${b.regulations.asOf} 정리)';
}

/// 지금 가장 최근에 입학한(또는 곧 입학할) 학년도. 2월부터는 그해 신입생이 앱을 켠다.
int _newestCohort(DateTime now) => now.month >= 2 ? now.year : now.year - 1;

/// 자료([years], 오름차순)보다 늦게 입학한 학년도들. 자료가 들어오면 저절로 빠진다.
/// 순수 함수 — 테스트 대상.
List<int> pendingAdmissionYears(List<int> years, DateTime now) => [
  if (years.isNotEmpty)
    for (var y = years.last + 1; y <= _newestCohort(now); y++) y,
];

/// 처음 켠 사람에게 미리 골라 둘 입학년도. 아직 자료가 없는 신입생이 있을 때는
/// null — 2027학번이 모르고 2026학년도 기준을 자기 것으로 보지 않게 직접 고르게 한다.
/// 순수 함수 — 테스트 대상.
int? defaultAdmissionYear(List<int> years, DateTime now) =>
    years.isEmpty || pendingAdmissionYears(years, now).isNotEmpty
    ? null
    : years.last;

/// 편입생이 고를 입학년도(오름차순). 따르는 교육과정([kTransferYears]년 전) 자료가 있는 해만.
/// 순수 함수 — 테스트 대상.
List<int> transferAdmissionYears(List<int> years, DateTime now) => [
  for (final y in years)
    if (y + kTransferYears <= _newestCohort(now)) y + kTransferYears,
];

/// 입학년도 칸의 "2021 이전".
const int _beforeData = 0;

/// 입학년도·학과·편입·복수전공 고르기.
class AcademicProfileForm extends StatefulWidget {
  final Requirements requirements;
  final Courses courses;
  final AcademicProfile? initial;

  /// 없으면 지금 시각(테스트·미리보기용).
  final DateTime? now;
  final ValueChanged<AcademicProfile> onSave;
  const AcademicProfileForm({
    super.key,
    required this.requirements,
    required this.courses,
    required this.initial,
    this.now,
    required this.onSave,
  });

  @override
  State<AcademicProfileForm> createState() => _AcademicProfileFormState();
}

class _AcademicProfileFormState extends State<AcademicProfileForm> {
  /// null = 아직 안 고름, [_beforeData] = "2021 이전".
  late int? _year =
      widget.initial?.admissionYear ?? defaultAdmissionYear(_years, _now);
  late String _dept = widget.initial?.deptId ?? '';
  late bool _transfer = widget.initial?.transfer ?? false;
  late String? _double = widget.initial?.doubleDeptId;
  late String? _track = widget.initial?.trackId;

  List<int> get _years => widget.requirements.years.keys.toList()..sort();
  DateTime get _now => widget.now ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = KnueTokens.accentForeground(themeColor.value, isDark);
    final transferYears = transferAdmissionYears(_years, _now);
    final curriculum = _year == null
        ? null
        : _year! - (_transfer ? kTransferYears : 0);
    final y = widget.requirements.years[curriculum];
    final pending = _transfer
        ? const <int>[]
        : pendingAdmissionYears(_years, _now);
    final known = _transfer ? transferYears : _years;
    final before = '${_years.first + (_transfer ? kTransferYears : 0) - 1}';
    final mains =
        y?.departments.where((d) => d.selectable).toList() ?? const [];
    final doubles = y == null ? const <Dept>[] : doubleMajorOptions(y, _dept);
    final dept = mains.any((d) => d.id == _dept) ? _dept : null;
    final dbl = doubles.any((d) => d.id == _double) ? _double : null;
    // 초등 심화과정은 복수전공이 없을 때만 고른다(복수전공이면 심화과정이 0학점).
    final tracks = dept == 'elementary' && dbl == null
        ? widget.courses.years[curriculum]?.tracks ?? const <CourseTrack>[]
        : const <CourseTrack>[];
    final track = tracks.any((t) => t.id == _track) ? _track : null;
    Widget dropdownRow({
      required IconData icon,
      required Color tint,
      required String title,
      required Widget field,
    }) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
      child: Row(
        children: [
          AcademicIconBadge(icon: icon, color: tint),
          const SizedBox(width: 12),
          SizedBox(
            width: 64,
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: DropdownButtonHideUnderline(child: field)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AcademicIconBadge(
                icon: Icons.school_rounded,
                color: ink,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '내 학적 정보',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '입학년도마다 졸업요건이 달라요. 이 기기에만 저장돼요.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: KnueTokens.caption(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const KnueSectionHeader(title: '입학년도'),
          AcademicCard(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.start,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final yr in [...pending.reversed, ...known.reversed])
                    ChoiceChip(
                      label: Text(pending.contains(yr) ? '$yr (자료 준비 중)' : '$yr'),
                      selected: _year == yr,
                      showCheckmark: false,
                      backgroundColor: Colors.transparent,
                      side: BorderSide(color: KnueTokens.hairline(isDark)),
                      selectedColor: ink.withValues(
                        alpha: isDark ? 0.28 : 0.16,
                      ),
                      onSelected: (_) => setState(() => _year = yr),
                    ),
                  ChoiceChip(
                    label: Text('$before 이전'),
                    selected: _year == _beforeData,
                    showCheckmark: false,
                    backgroundColor: Colors.transparent,
                    side: BorderSide(color: KnueTokens.hairline(isDark)),
                    selectedColor: ink.withValues(alpha: isDark ? 0.28 : 0.16),
                    onSelected: (_) => setState(() => _year = _beforeData),
                  ),
                ],
              ),
            ),
          ),
          AcademicCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
              child: Row(
                children: [
                  AcademicIconBadge(
                    icon: Icons.swap_horiz_rounded,
                    color: KnueTokens.inkAt(2, isDark),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      '편입생이에요',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Switch(
                    value: _transfer,
                    activeThumbColor: ink,
                    onChanged: (v) => setState(() {
                      _transfer = v;
                      if (!(v ? transferYears : _years).contains(_year))
                        _year = null;
                    }),
                  ),
                ],
              ),
            ),
          ),
          if (_year == null)
            AcademicCard(
              child: Text(
                '입학년도를 골라 주세요. 입학한 해의 졸업요건으로 계산해요.',
                style: TextStyle(
                  fontSize: 13,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            )
          else if (y == null && _year != _beforeData)
            AcademicCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$_year학년도 자료는 준비 중이에요',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$_year학년도 입학생의 졸업요건 기준은 아직 공개되지 않았어요. '
                    '자료가 나오면 추가할게요. 그때까지 ${_years.last}학년도 기준을 '
                    '참고로 볼 수 있어요. 학점과 과목은 달라질 수 있고, 학번과 학년은 '
                    '${_years.last}학번 기준으로 나와요.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _year = _years.last),
                    child: Text(
                      '${_years.last}학년도 기준 참고로 보기',
                      style: TextStyle(color: ink),
                    ),
                  ),
                ],
              ),
            )
          else if (y == null)
            AcademicCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '아직 자료가 없어요',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$before학년도 이전 ${_transfer ? '편입생이 따르는' : '입학생의'} 교육과정 자료는 아직 넣지 못했어요. '
                    '자료를 보내 주시면 추가할게요.',
                    style: TextStyle(
                      fontSize: 13,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      try {
                        await launchUrl(
                          academicMailUri('자료 요청', dept: '$before 이전'),
                        );
                      } catch (_) {}
                    },
                    child: Text('메일로 알려 주기', style: TextStyle(color: ink)),
                  ),
                ],
              ),
            )
          else ...[
            if (_transfer)
              AcademicCard(
                child: Text(
                  '편입한 해의 3학년과 같은 $curriculum학년도 교육과정으로 계산해요.',
                  style: TextStyle(
                    fontSize: 13,
                    color: KnueTokens.caption(isDark),
                  ),
                ),
              ),
            const SizedBox(height: 4),
            const KnueSectionHeader(title: '학과'),
            AcademicGroupCard(
              children: [
                dropdownRow(
                  icon: Icons.menu_book_rounded,
                  tint: academicAreaColor('전공', isDark),
                  title: '주전공',
                  field: DropdownButton<String>(
                    isExpanded: true,
                    value: dept,
                    hint: const Text('학과를 골라 주세요'),
                    items: [
                      for (final d in mains)
                        DropdownMenuItem(value: d.id, child: Text(d.name)),
                    ],
                    onChanged: (v) => setState(() {
                      _dept = v ?? '';
                      if (_double == _dept) _double = null;
                    }),
                  ),
                ),
                dropdownRow(
                  icon: Icons.call_split_rounded,
                  tint: academicAreaColor(kDoubleMajorPrefix, isDark),
                  title: '복수전공',
                  field: DropdownButton<String?>(
                    isExpanded: true,
                    value: dbl,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('없음'),
                      ),
                      for (final d in doubles)
                        DropdownMenuItem<String?>(
                          value: d.id,
                          child: Text(d.name),
                        ),
                    ],
                    onChanged: (v) => setState(() => _double = v),
                  ),
                ),
                if (tracks.isNotEmpty)
                  dropdownRow(
                    icon: Icons.auto_stories_rounded,
                    tint: KnueTokens.inkAt(5, isDark),
                    title: '심화과정',
                    field: DropdownButton<String?>(
                      key: const ValueKey('track-dropdown'),
                      isExpanded: true,
                      value: track,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('아직 안 정함'),
                        ),
                        for (final t in tracks)
                          DropdownMenuItem<String?>(
                            value: t.id,
                            child: Text(t.shortName),
                          ),
                      ],
                      onChanged: (v) => setState(() => _track = v),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: themeColor.value,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: dept == null
                    ? null
                    : () => widget.onSave(
                        AcademicProfile(
                          admissionYear: _year!,
                          deptId: dept,
                          transfer: _transfer,
                          doubleDeptId: dbl,
                          trackId: track,
                        ),
                      ),
                child: Text(
                  '저장',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: KnueTokens.onAccent(themeColor.value),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
