// 학사 길잡이 "내 학사" 칸(개인화 대시보드)과 대화형 길잡이 화면.
// 답은 academic_assistant.dart의 순수 함수가 기기 안 자료로만 만든다(AI·서버 없음).
import 'dart:async';

import 'package:flutter/material.dart';

import 'academic_assistant.dart';
import 'academic_courses.dart' show semesterLabel;
import 'academic_data.dart';
import 'academic_progress.dart';
import 'academic_widgets.dart';
import 'constants.dart' show themeColor;
import 'features/timetable/timetable_screen.dart';
import 'notice_model.dart';
import 'ui_utils.dart';

String _md(DateTime d) => '${d.month}월 ${d.day}일';

String _range(CalendarEvent e) {
  final same =
      e.startDate.year == e.endDate.year &&
      e.startDate.month == e.endDate.month &&
      e.startDate.day == e.endDate.day;
  return same ? _md(e.startDate) : '${_md(e.startDate)} ~ ${_md(e.endDate)}';
}

class AcademicHomeView extends StatelessWidget {
  final AssistantContext assistant;
  final int grade;
  final bool transfer;
  final List<CalendarEvent> events;
  final DateTime now;
  final Color ink;
  final Uri mail;

  /// 학점 계산 칸으로.
  final VoidCallback onOpenCalculator;

  /// 대화 화면 열기. [question]이 있으면 그 질문을 바로 묻는다.
  final void Function(AssistantQuestion? question) onAsk;

  /// 학기별 과목. [semester]는 지금 학기 어림값('2-1'), [semesterSummary]는
  /// 그 학기 과목 수 요약. 자료가 없으면 null이라 줄을 안 그린다.
  final String? semester;
  final String? semesterSummary;
  final VoidCallback? onOpenSemesters;

  const AcademicHomeView({
    super.key,
    required this.assistant,
    required this.grade,
    required this.transfer,
    required this.events,
    required this.now,
    required this.ink,
    required this.mail,
    required this.onOpenCalculator,
    required this.onAsk,
    this.semester,
    this.semesterSummary,
    this.onOpenSemesters,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = assistant;
    final p = c.progress;
    final pending = p.checks.where((x) => x.done != true).take(3).toList();
    final soon = upcomingEvents(events, now);
    final suggestions = suggestedQuestions(c).take(6);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // ── 내 카드 ──
        KnueCard(
          isDark: isDark,
          margin: const EdgeInsets.only(bottom: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onOpenCalculator,
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                                Text(
                                  c.who,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    '$grade학년(추정)',
                                    if (c.doubleDept != null)
                                      '복수전공 ${c.doubleDept!.name}',
                                    if (transfer) '편입',
                                  ].join(' · '),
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
                      const SizedBox(height: 16),
                      if (c.input.earned.isEmpty)
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
                          decoration: BoxDecoration(
                            color: ink.withValues(alpha: isDark ? 0.16 : 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '내 학점을 넣으면 남은 학점을 계산해 드려요',
                                  style: TextStyle(fontSize: 13.5),
                                ),
                              ),
                              Text(
                                '학점 넣기',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: ink,
                              ),
                            ],
                          ),
                        )
                      else ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '남은 학점',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: KnueTokens.caption(isDark),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${p.totalRemaining}학점',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: ink,
                                fontFeatures: KnueTokens.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AcademicBar(
                          value: p.totalRequired == 0
                              ? 0
                              : p.totalEarned / p.totalRequired,
                          color: ink,
                          height: 8,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '인정 ${p.totalEarned} / 기준 ${p.totalRequired}학점'
                          '${p.perSemester == null ? '' : ' · 학기마다 ${p.perSemester}학점'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: KnueTokens.caption(isDark),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // ── 학기별 과목 ──
        if (semester != null && onOpenSemesters != null) ...[
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: KnueSectionHeader(title: '학기별 과목'),
          ),
          AcademicGroupCard(
            children: [
              AcademicRow(
                key: const ValueKey('open-semesters'),
                leading: AcademicIconBadge(
                  icon: Icons.view_week_rounded,
                  color: KnueTokens.inkAt(3, isDark),
                ),
                title: '${semesterLabel(semester!)} 과목',
                subtitle: semesterSummary == null
                    ? '1학년 1학기부터 4학년 2학기까지 보기'
                    : '$semesterSummary — 8개 학기 모두 보기',
                subtitleLines: 2,
                trailing: academicChevron(isDark),
                onTap: onOpenSemesters,
              ),
              AcademicRow(
                key: const ValueKey('open-plan-home'),
                leading: AcademicIconBadge(
                  icon: Icons.route_rounded,
                  color: KnueTokens.inkAt(4, isDark),
                ),
                title: '남은 학기 설계',
                subtitle: p.totalRemaining == 0
                    ? '들은 과목을 체크하면 남은 학기에 과목을 놓아 줘요'
                    : '남은 ${p.totalRemaining}학점을 학기마다 나눠 보기',
                subtitleLines: 2,
                trailing: academicChevron(isDark),
                onTap: onOpenCalculator,
              ),
            ],
          ),
        ],

        // ── 내 시간표 ──
        AcademicGroupCard(
          children: [
            AcademicRow(
              key: const ValueKey('open-timetable'),
              leading: AcademicIconBadge(
                icon: Icons.calendar_view_week_rounded,
                color: KnueTokens.inkAt(2, isDark),
              ),
              title: '내 시간표',
              subtitle: '수업과 강의실을 넣어 두면 홈에서 다음 수업을 알려 줘요',
              subtitleLines: 2,
              trailing: academicChevron(isDark),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const TimetableScreen()),
              ),
            ),
          ],
        ),

        // ── 다음에 챙길 것 ──
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: KnueSectionHeader(title: '다음에 챙길 것'),
        ),
        AcademicGroupCard(
          children: [
            for (final e in soon)
              AcademicRow(
                leading: AcademicIconBadge(
                  icon: Icons.event_rounded,
                  color: KnueTokens.inkAt(5, isDark),
                ),
                title: e.title,
                subtitle: _range(e),
                subtitleLines: 1,
                trailing: _dday(daysUntil(e.startDate, now), isDark),
              ),
            for (final x in pending)
              AcademicRow(
                leading: AcademicIconBadge(
                  icon: Icons.fact_check_rounded,
                  color: KnueTokens.inkAt(1, isDark),
                ),
                title: x.label,
                subtitle: x.target.isEmpty ? '학점 계산 칸에서 체크' : '기준 ${x.target}',
                subtitleLines: 1,
                trailing: academicChevron(isDark),
                onTap: onOpenCalculator,
              ),
            if (soon.isEmpty && pending.isEmpty)
              AcademicRow(
                leading: AcademicIconBadge(
                  icon: Icons.check_circle_rounded,
                  color: KnueTokens.inkAt(4, isDark),
                ),
                title: '지금 챙길 것이 없어요',
                subtitle: '다가오는 학사일정과 덜 채운 점검 항목을 여기서 알려 드려요',
              ),
          ],
        ),

        // ── 물어보기 ──
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: KnueSectionHeader(title: '물어보기'),
        ),
        AcademicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BotBubble(
                ink: ink,
                child: Text(
                  '궁금한 걸 물어보세요. ${c.who} 기준으로 학교 규정에서 찾아 답해 드려요.',
                  style: const TextStyle(fontSize: 14, height: 1.45),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in suggestions)
                    _QuestionPill(
                      label: q.label,
                      ink: ink,
                      onTap: () => onAsk(q),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Material(
                color: isDark
                    ? const Color(0xFF2C2C2E)
                    : const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  key: const ValueKey('ask-free'),
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => onAsk(null),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 11, 10, 11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '직접 물어보기 (예: 휴학하려면?)',
                            style: TextStyle(
                              fontSize: 14,
                              color: KnueTokens.caption(isDark),
                            ),
                          ),
                        ),
                        Icon(Icons.arrow_upward_rounded, size: 18, color: ink),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        AcademicReportLink(mail: mail),
      ],
    );
  }

  Widget _dday(int d, bool isDark) => KnueStatusChip(
    label: d <= 0 ? '진행 중' : 'D-$d',
    warm: d <= 7,
    isDark: isDark,
  );
}

class _QuestionPill extends StatelessWidget {
  final String label;
  final Color ink;
  final VoidCallback onTap;
  const _QuestionPill({
    required this.label,
    required this.ink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: ink.withValues(alpha: isDark ? 0.16 : 0.08),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          KnueHaptics.selection();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// 길잡이 말풍선: 왼쪽 동그란 아이콘 + 회색 풍선.
class _BotBubble extends StatelessWidget {
  final Color ink;
  final Widget child;

  /// 카드 위(내 학사 칸)면 회색, 바탕 위(대화 화면)면 카드색 + 테두리.
  final bool onCard;
  const _BotBubble({
    required this.ink,
    required this.child,
    this.onCard = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AcademicIconBadge(icon: Icons.forum_rounded, color: ink, size: 30),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
            decoration: BoxDecoration(
              color: onCard
                  ? (isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7))
                  : KnueTokens.surface(isDark),
              border: onCard
                  ? null
                  : Border.all(color: KnueTokens.hairline(isDark), width: 0.5),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: child,
          ),
        ),
      ],
    );
  }
}

/// 근거 문장은 처음 [kShown]개만, 나머지는 "더 보기"로 — 답이 길면 첫 줄이 화면 위로 밀려난다.
class _ReplyRules extends StatefulWidget {
  static const kShown = 3;
  final List<Rule> rules;
  final Regulations regs;
  final Color ink;
  const _ReplyRules({
    required this.rules,
    required this.regs,
    required this.ink,
  });

  @override
  State<_ReplyRules> createState() => _ReplyRulesState();
}

class _ReplyRulesState extends State<_ReplyRules> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final rest = widget.rules.length - _ReplyRules.kShown;
    final shown = _all || rest <= 0
        ? widget.rules
        : widget.rules.take(_ReplyRules.kShown);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in shown)
          RuleTile(rule: r, regs: widget.regs, ink: widget.ink),
        if (!_all && rest > 0)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: widget.ink,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => setState(() => _all = true),
            child: Text('근거 $rest개 더 보기'),
          ),
      ],
    );
  }
}

// ── 대화 화면 ─────────────────────────────────────────────────────────────

class _Msg {
  final bool user;
  final String text;
  final AssistantReply? reply;
  const _Msg.user(this.text) : user = true, reply = null;
  const _Msg.bot(this.reply) : user = false, text = '';
  const _Msg.typing() : user = false, text = '', reply = null;
  bool get typing => !user && reply == null;
}

/// 질문 버튼과 직접 입력으로 묻는 화면. 답 아래 버튼을 누르면 그 칸([AssistantLink])을
/// 돌려주며 닫힌다. 대화는 저장하지 않는다.
class AcademicChatScreen extends StatefulWidget {
  final AssistantContext assistant;
  final String disclaimer;
  final AssistantQuestion? initialQuestion;
  final bool focusInput;

  /// 답을 보이기 전 "입력 중" 시간. 테스트에서 줄인다.
  final Duration typingDelay;

  const AcademicChatScreen({
    super.key,
    required this.assistant,
    required this.disclaimer,
    this.initialQuestion,
    this.focusInput = false,
    this.typingDelay = const Duration(milliseconds: 450),
  });

  @override
  State<AcademicChatScreen> createState() => _AcademicChatScreenState();
}

class _AcademicChatScreenState extends State<AcademicChatScreen> {
  final _msgs = <_Msg>[];
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _msgs.add(
      _Msg.bot(
        AssistantReply(
          lines: [
            '안녕하세요! ${widget.assistant.who} 기준으로 답해 드릴게요.',
            '아래 버튼을 누르거나 직접 물어보세요. 답은 학교 규정과 교육과정 안내에서 찾아요.',
          ],
        ),
      ),
    );
    final q = widget.initialQuestion;
    if (q != null) _ask(q.label, id: q.id);
    if (widget.focusInput) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _ask(String text, {String? id}) {
    final t = text.trim();
    if (t.isEmpty || _typing != null) return;
    setState(() {
      _msgs
        ..add(_Msg.user(t))
        ..add(const _Msg.typing());
    });
    _toBottom();
    _typing = Timer(widget.typingDelay, () {
      if (!mounted) return;
      final reply = answerAssistant(t, widget.assistant, id: id);
      setState(() {
        _typing = null;
        _msgs
          ..removeLast()
          ..add(_Msg.bot(reply));
      });
      _toBottom();
    });
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _send() {
    final t = _text.text;
    _text.clear();
    _ask(t);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = themeColor.value;
    final ink = KnueTokens.accentForeground(color, isDark);
    final suggestions = suggestedQuestions(widget.assistant);
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: academicAppBar(context, '학사 길잡이에게 묻기'),
      body: Column(
        children: [
          AcademicDisclaimerStrip(text: widget.disclaimer),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
              itemCount: _msgs.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _message(_msgs[i], ink, color, isDark),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              itemCount: suggestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, i) => _QuestionPill(
                label: suggestions[i].label,
                ink: ink,
                onTap: () => _ask(suggestions[i].label, id: suggestions[i].id),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('chat-input'),
                      controller: _text,
                      focusNode: _focus,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: '예: 휴학하려면? 제55조',
                        isDense: true,
                        filled: true,
                        fillColor: KnueTokens.surface(isDark),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(
                            color: KnueTokens.hairline(isDark),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(
                            color: KnueTokens.hairline(isDark),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: ink, width: 1.4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    key: const ValueKey('chat-send'),
                    tooltip: '보내기',
                    style: IconButton.styleFrom(backgroundColor: color),
                    onPressed: _send,
                    icon: Icon(
                      Icons.arrow_upward_rounded,
                      color: KnueTokens.onAccent(color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(_Msg m, Color ink, Color color, bool isDark) {
    if (m.user) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(4),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: Text(
              m.text,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: KnueTokens.onAccent(color),
              ),
            ),
          ),
        ),
      );
    }
    if (m.typing) {
      return _BotBubble(
        ink: ink,
        onCard: false,
        child: Text(
          '찾는 중…',
          style: TextStyle(fontSize: 14, color: KnueTokens.caption(isDark)),
        ),
      );
    }
    final r = m.reply!;
    final regs = widget.assistant.regs;
    return _BotBubble(
      ink: ink,
      onCard: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in r.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                l,
                style: const TextStyle(fontSize: 14, height: 1.45),
              ),
            ),
          if (r.rules.isNotEmpty) ...[
            const SizedBox(height: 4),
            _ReplyRules(rules: r.rules, regs: regs, ink: ink),
          ],
          for (final h in r.hits)
            InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ArticleScreen(doc: h.doc, article: h.article),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${h.doc.title} ${h.article.no} ${h.article.title}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    Text(
                      h.snippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: KnueTokens.caption(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (r.link != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: ink,
                  side: BorderSide(color: ink.withValues(alpha: 0.5)),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context, r.link),
                child: Text(r.link!.label),
              ),
            ),
        ],
      ),
    );
  }
}

/// 화면 상태에서 [AssistantContext]를 만든다.
AssistantContext buildAssistantContext({
  required YearData year,
  required Dept dept,
  required Dept? doubleDept,
  required List<Topic> topics,
  required Regulations regs,
  required ProgressInput input,
}) {
  final dd = doubleDept;
  final col = dd == null || year.templates[dd.template] == null
      ? null
      : pickDoubleColumn(year.templates[dd.template]!, dept.template);
  return AssistantContext(
    year: year,
    dept: dept,
    doubleDept: doubleDept,
    topics: topics,
    regs: regs,
    input: input,
    progress: computeGraduationProgress(
      template: year.templates[dept.template]!,
      graduationCredits: year.graduationCredits,
      checks: year.checks,
      input: input,
      doubleColumn: col,
      deptRules: dept.rules,
    ),
  );
}
