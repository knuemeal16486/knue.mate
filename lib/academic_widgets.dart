// 학사 길잡이 화면 조각: 졸업요건 표, 학점 계산, 알아 둘 것, 규정 찾아보기.
// 계산·검색은 academic_progress.dart·academic_data.dart의 순수 함수가 한다.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'academic_data.dart';
import 'academic_progress.dart';
import 'constants.dart' show themeColor;
import 'ui_utils.dart';

const String kAcademicMailTo = 'knuemeal16486@gmail.com';

/// 제보 메일. 제목 형식은 `[학사 길잡이] {화면} {입학년도} {학과}`.
Uri academicMailUri(String screen, {int? year, String? dept}) {
  final subject = [
    '[학사 길잡이]',
    screen,
    if (year != null) '$year',
    if (dept != null && dept.isNotEmpty) dept,
  ].join(' ');
  return Uri.parse(
    'mailto:$kAcademicMailTo?subject=${Uri.encodeComponent(subject)}',
  );
}

/// 화면 맨 위에 늘 보이는 안내. 학교 공식 안내처럼 보이지 않게 한다.
String academicDisclaimer(String basis) =>
    '학교 공식 안내가 아닙니다. 기준: $basis. 최종 확인은 학과 사무실·학사관리과에서 하세요.';

Future<void> _open(Uri uri) async {
  try {
    await launchUrl(uri);
  } catch (_) {
    // 메일 앱이 없으면 조용히 넘어간다.
  }
}

BoxDecoration _cardBox(bool isDark) => BoxDecoration(
  color: KnueTokens.surface(isDark),
  borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
  border: Border.all(color: KnueTokens.hairline(isDark)),
);

class AcademicCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const AcademicCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: _cardBox(isDark),
      // 색 상자 안 ListTile의 물결이 보이게(CLAUDE.md).
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

Widget _sectionTitle(String text, bool isDark) => Padding(
  padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
  child: Text(
    text,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: KnueTokens.caption(isDark),
    ),
  ),
);

/// 주황 "확인 필요" 칩. 누르면 사유.
class UncertainChip extends StatelessWidget {
  final String? why;
  const UncertainChip({super.key, this.why});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = KnueTokens.warm(isDark);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('확인 필요'),
          content: Text(why ?? '원문이 모호하거나 문서끼리 달라요. 학과 사무실이나 학사관리과에 확인하세요.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('닫기'),
            ),
          ],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '확인 필요',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: c,
          ),
        ),
      ),
    );
  }
}

/// 근거 표시. 규정 조문이면 눌러서 조문 화면으로, 교육과정 안내면 쪽만.
class CiteLink extends StatelessWidget {
  final Cite cite;
  final Regulations regs;
  final Color ink;
  const CiteLink({
    super.key,
    required this.cite,
    required this.regs,
    required this.ink,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final article = cite.article == null
        ? null
        : findArticle(regs, cite.doc, cite.article!);
    final page = cite.page == null ? '' : ' · ${cite.page}쪽';
    final text = Text(
      '근거: ${cite.label}$page',
      style: TextStyle(
        fontSize: 12.5,
        color: article == null ? KnueTokens.caption(isDark) : ink,
        decoration: article == null ? null : TextDecoration.underline,
        decorationColor: ink,
      ),
    );
    if (article == null) return text;
    final doc = regs.docs.firstWhere((d) => d.id == cite.doc);
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ArticleScreen(doc: doc, article: article),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: text,
      ),
    );
  }
}

class RuleTile extends StatelessWidget {
  final Rule rule;
  final Regulations regs;
  final Color ink;
  const RuleTile({
    super.key,
    required this.rule,
    required this.regs,
    required this.ink,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rule.text, style: const TextStyle(fontSize: 14.5, height: 1.45)),
          if (rule.quote != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '“${rule.quote}”',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CiteLink(cite: rule.cite, regs: regs, ink: ink),
              if (rule.uncertain) UncertainChip(why: rule.uncertainWhy),
            ],
          ),
        ],
      ),
    );
  }
}

/// 화면마다 아래에 두는 "내용이 틀렸어요".
class AcademicReportLink extends StatelessWidget {
  final Uri mail;
  const AcademicReportLink({super.key, required this.mail});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: TextButton.icon(
        onPressed: () => _open(mail),
        icon: Icon(
          Icons.mail_outline_rounded,
          size: 18,
          color: KnueTokens.caption(isDark),
        ),
        label: Text(
          '내용이 틀렸어요',
          style: TextStyle(color: KnueTokens.caption(isDark)),
        ),
      ),
    );
  }
}

// ── 졸업요건 ──────────────────────────────────────────────────────────────

class RequirementsView extends StatelessWidget {
  final YearData year;
  final Dept dept;
  final Dept? doubleDept;
  final Regulations regs;
  final Color ink;
  final Uri mail;
  const RequirementsView({
    super.key,
    required this.year,
    required this.dept,
    required this.doubleDept,
    required this.regs,
    required this.ink,
    required this.mail,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = year.templates[dept.template]!;
    final dd = doubleDept;
    final col = dd == null || year.templates[dd.template] == null
        ? null
        : pickDoubleColumn(year.templates[dd.template]!, dept.template);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        AcademicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '졸업 ${year.graduationCredits}학점 이상',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${t.title} 기준 · ${year.source} ${t.page}쪽',
                style: TextStyle(
                  fontSize: 13,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
          ),
        ),
        _sectionTitle('영역별 기준 학점', isDark),
        AcademicCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              ..._tree(t.rows, isDark),
              if (col != null) ...[
                const Divider(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '복수전공 ${dd!.name} (${col.label} 열)',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (col.uncertain) const UncertainChip(),
                  ],
                ),
                for (final e in col.printed.entries)
                  _line(e.key, e.value, 1, isDark),
              ],
            ],
          ),
        ),
        for (final f in t.footnotes)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(
              '※ $f',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: KnueTokens.caption(isDark),
              ),
            ),
          ),
        if (dept.rules.isNotEmpty) ...[
          _sectionTitle('${dept.name} 규칙', isDark),
          AcademicCard(
            child: Column(
              children: [
                for (final r in dept.rules)
                  RuleTile(rule: r, regs: regs, ink: ink),
              ],
            ),
          ),
        ],
        _sectionTitle('${year.year}학년도 입학생 공통', isDark),
        AcademicCard(
          child: Column(
            children: [
              for (final r in year.rules)
                RuleTile(rule: r, regs: regs, ink: ink),
            ],
          ),
        ),
        AcademicReportLink(mail: mail),
      ],
    );
  }

  /// 경로가 바뀌는 단계마다 머리 줄을 넣어 나무처럼 보인다
  /// (교양 › 청람인성 › 공존·책임·성찰, 전공 › 교과교육 › 기본·선택).
  List<Widget> _tree(List<ReqRow> rows, bool isDark) {
    final out = <Widget>[];
    List<String> prev = const [];
    for (final r in rows) {
      for (var i = 0; i < r.path.length - 1; i++) {
        if (i < prev.length && prev[i] == r.path[i]) continue;
        out.add(_line(r.path[i], '', i, isDark));
        prev = const []; // 위 단계가 바뀌면 아래 단계도 새로 쓴다.
      }
      out.add(_line(r.path.last, r.printed, r.path.length - 1, isDark));
      prev = r.path;
    }
    return out;
  }

  Widget _line(String label, String value, int depth, bool isDark) {
    final head = depth == 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(depth * 14.0, 5, 0, 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: head ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            RegExp(r'^\d+$').hasMatch(value) ? '$value학점' : value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFeatures: KnueTokens.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

// ── 학점 계산 ─────────────────────────────────────────────────────────────

class CalculatorView extends StatefulWidget {
  final YearData year;
  final Dept dept;
  final Dept? doubleDept;
  final ProgressInput input;
  final ValueChanged<ProgressInput> onChanged;
  final Regulations regs;
  final Color ink;
  final Uri mail;
  const CalculatorView({
    super.key,
    required this.year,
    required this.dept,
    required this.doubleDept,
    required this.input,
    required this.onChanged,
    required this.regs,
    required this.ink,
    required this.mail,
  });

  @override
  State<CalculatorView> createState() => _CalculatorViewState();
}

class _CalculatorViewState extends State<CalculatorView> {
  late ProgressInput _in = widget.input;
  final Map<String, TextEditingController> _ctl = {};

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controller(String id, num? value) => _ctl.putIfAbsent(
    id,
    () => TextEditingController(text: value == null ? '' : '$value'),
  );

  void _set(ProgressInput next) {
    setState(() => _in = next);
    widget.onChanged(next);
  }

  ProgressInput _copy({
    Map<String, int>? earned,
    Map<String, num>? checkValues,
    Set<String>? checkedRules,
    int? Function()? semestersLeft,
    double? Function()? lastGpa,
  }) => ProgressInput(
    earned: earned ?? _in.earned,
    checkValues: checkValues ?? _in.checkValues,
    checkedRules: checkedRules ?? _in.checkedRules,
    semestersLeft: semestersLeft == null ? _in.semestersLeft : semestersLeft(),
    lastGpa: lastGpa == null ? _in.lastGpa : lastGpa(),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final y = widget.year;
    final t = y.templates[widget.dept.template]!;
    final dd = widget.doubleDept;
    final col = dd == null || y.templates[dd.template] == null
        ? null
        : pickDoubleColumn(y.templates[dd.template]!, widget.dept.template);
    final p = computeGraduationProgress(
      template: t,
      graduationCredits: y.graduationCredits,
      checks: y.checks,
      input: _in,
      doubleColumn: col,
      deptRules: widget.dept.rules,
    );
    final ink = widget.ink;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        AcademicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '남은 학점',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${p.totalRemaining}학점',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: ink,
                      fontFeatures: KnueTokens.tabularFigures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: p.totalRequired == 0
                      ? 0
                      : p.totalEarned / p.totalRequired,
                  minHeight: 8,
                  color: ink,
                  backgroundColor: KnueTokens.hairline(isDark),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '인정 ${p.totalEarned} / 기준 ${p.totalRequired}학점',
                style: TextStyle(
                  fontSize: 12.5,
                  color: KnueTokens.caption(isDark),
                ),
              ),
              if (p.perSemester != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '남은 학기마다 ${p.perSemester}학점 (신청 상한 ${p.cap}학점)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.overCap ? KnueTokens.warm(isDark) : null,
                    ),
                  ),
                ),
              for (final n in p.notes)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    n,
                    style: TextStyle(
                      fontSize: 13,
                      color: KnueTokens.warm(isDark),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                '졸업 판정은 포털 졸업 자가진단과 학과 사무실에서 하세요.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
          ),
        ),
        _sectionTitle('이수한 학점 (포털 성적표의 영역별 합계)', isDark),
        AcademicCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (final a in p.areas)
                _numberRow(
                  id: 'earned:${a.key}',
                  label: a.path.join(' · '),
                  hint: '',
                  trailing: a.required == 0
                      ? '면제'
                      : a.remaining == 0
                      ? '충족'
                      : '${a.remaining} 남음',
                  done: a.remaining == 0,
                  value: _in.earned[a.key],
                  isDark: isDark,
                  onChanged: (v) {
                    final m = Map<String, int>.of(_in.earned);
                    final n = int.tryParse(v);
                    n == null ? m.remove(a.key) : m[a.key] = n;
                    _set(_copy(earned: m));
                  },
                ),
            ],
          ),
        ),
        _sectionTitle('학기 계획', isDark),
        AcademicCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              _numberRow(
                id: 'semestersLeft',
                label: '남은 학기 수',
                hint: '예: 4',
                value: _in.semestersLeft,
                isDark: isDark,
                onChanged: (v) =>
                    _set(_copy(semestersLeft: () => int.tryParse(v))),
              ),
              _numberRow(
                id: 'lastGpa',
                label: '직전 학기 평점',
                hint: '예: 3.2',
                decimal: true,
                value: _in.lastGpa,
                isDark: isDark,
                onChanged: (v) =>
                    _set(_copy(lastGpa: () => double.tryParse(v))),
              ),
            ],
          ),
        ),
        _sectionTitle('교원자격·졸업 점검', isDark),
        AcademicCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (final c in p.checks)
                if (c.target.isEmpty || !_isNumeric(c.id))
                  CheckboxListTile(
                    key: ValueKey('rule:${c.id}'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: c.done ?? false,
                    activeColor: ink,
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.target.isEmpty
                                ? c.label
                                : '${c.label} (${c.target})',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        if (c.uncertain) ...[
                          const SizedBox(width: 6),
                          const UncertainChip(),
                        ],
                      ],
                    ),
                    onChanged: (v) {
                      final s = Set<String>.of(_in.checkedRules);
                      v == true ? s.add(c.id) : s.remove(c.id);
                      _set(_copy(checkedRules: s));
                    },
                  )
                else
                  _numberRow(
                    id: 'check:${c.id}',
                    label: c.label,
                    hint: c.target,
                    decimal: c.id.startsWith('gpa'),
                    trailing: c.done == null ? null : (c.done! ? '충족' : '부족'),
                    done: c.done ?? false,
                    uncertain: c.uncertain,
                    value: _in.checkValues[c.id],
                    isDark: isDark,
                    onChanged: (v) {
                      final m = Map<String, num>.of(_in.checkValues);
                      final n = num.tryParse(v);
                      n == null ? m.remove(c.id) : m[c.id] = n;
                      _set(_copy(checkValues: m));
                    },
                  ),
            ],
          ),
        ),
        AcademicReportLink(mail: widget.mail),
      ],
    );
  }

  static const _numericChecks = {
    'firstAid',
    'aptitude',
    'genderEquality',
    'serviceHours',
    'gpaTotal',
    'gpaTeaching',
    'gpaMajor',
    'majorScore',
    'teachingScore',
  };
  bool _isNumeric(String id) => _numericChecks.contains(id);

  Widget _numberRow({
    required String id,
    required String label,
    required String hint,
    required num? value,
    required bool isDark,
    required ValueChanged<String> onChanged,
    String? trailing,
    bool done = false,
    bool decimal = false,
    bool uncertain = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(label, style: const TextStyle(fontSize: 14)),
                if (uncertain) const UncertainChip(),
              ],
            ),
          ),
          SizedBox(
            width: 64,
            child: TextField(
              key: ValueKey(id),
              controller: _controller(id, value),
              keyboardType: TextInputType.numberWithOptions(decimal: decimal),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'),
                ),
              ],
              textAlign: TextAlign.end,
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              trailing ?? '',
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: done ? widget.ink : KnueTokens.caption(isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 알아 둘 것 ────────────────────────────────────────────────────────────

/// 편입생 카드(편입학자 학점인정 지침).
const Topic kTransferTopic = Topic(
  id: 'transfer',
  title: '편입생이라면',
  intro: '계산은 같아요. 이전 대학 학점이 어디까지 인정되는지 먼저 확인하세요.',
  rules: [
    Rule(
      text: '이전 대학 학점은 모두 합쳐 70학점 이내로 인정해요. 성적은 인정하지 않아요.',
      cite: Cite(
        doc: 'transfer_student',
        article: '4',
        label: '편입학자 학점인정 지침 제4조',
      ),
    ),
    Rule(
      text: '수업연한은 2년이에요.',
      cite: Cite(
        doc: 'transfer_student',
        article: '2',
        label: '편입학자 학점인정 지침 제2조',
      ),
    ),
    Rule(
      text: '편입한 학년도의 해당 학년 교육과정을 따라요.',
      cite: Cite(
        doc: 'transfer_student',
        article: '5',
        label: '편입학자 학점인정 지침 제5조',
      ),
    ),
  ],
);

class TopicsView extends StatelessWidget {
  final List<Topic> topics;
  final Regulations regs;
  final Color ink;
  final Uri mail;
  const TopicsView({
    super.key,
    required this.topics,
    required this.regs,
    required this.ink,
    required this.mail,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        for (final t in topics)
          AcademicCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t.intro,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: KnueTokens.caption(isDark),
                  ),
                ),
                const SizedBox(height: 4),
                for (final r in t.rules)
                  RuleTile(rule: r, regs: regs, ink: ink),
              ],
            ),
          ),
        AcademicReportLink(mail: mail),
      ],
    );
  }
}

// ── 규정 찾아보기 ─────────────────────────────────────────────────────────

class RegulationsView extends StatefulWidget {
  final Regulations regs;
  final Color accent;
  final Uri mail;
  const RegulationsView({
    super.key,
    required this.regs,
    required this.accent,
    required this.mail,
  });

  @override
  State<RegulationsView> createState() => _RegulationsViewState();
}

class _RegulationsViewState extends State<RegulationsView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hits = searchArticles(widget.regs, _query);
    return Column(
      children: [
        KnueSearchBar(
          query: _query,
          hintText: '조문 번호나 낱말 (예: 수강신청, 제55조)',
          onChanged: (v) => setState(() => _query = v),
          onClear: () => setState(() => _query = ''),
          accentColor: widget.accent,
          isDark: isDark,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
            children: [
              if (_query.trim().isEmpty)
                for (final d in widget.regs.docs)
                  AcademicCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      title: Text(d.title),
                      subtitle: Text(
                        '조문 ${d.articles.length}개 · 최종 개정 ${d.amended}',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => RegDocScreen(doc: d)),
                      ),
                    ),
                  )
              else if (hits.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '찾는 조문이 없어요',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: KnueTokens.caption(isDark)),
                  ),
                )
              else
                for (final h in hits)
                  AcademicCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      title: Text(
                        '${h.doc.title} ${h.article.no} ${h.article.title}',
                      ),
                      subtitle: Text(
                        h.snippet,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ArticleScreen(doc: h.doc, article: h.article),
                        ),
                      ),
                    ),
                  ),
              AcademicReportLink(mail: widget.mail),
            ],
          ),
        ),
      ],
    );
  }
}

AppBar _plainAppBar(BuildContext context, String title) {
  final color = themeColor.value;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return AppBar(
    title: Text(title),
    backgroundColor: Colors.transparent,
    flexibleSpace: AppleAppBarFlexibleSpace(themeColor: color, isDark: isDark),
    iconTheme: IconThemeData(color: KnueTokens.onAccent(color)),
  );
}

class RegDocScreen extends StatelessWidget {
  final RegDoc doc;
  const RegDocScreen({super.key, required this.doc});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: _plainAppBar(context, doc.title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              '${doc.source} · 최종 개정 ${doc.amended}',
              style: TextStyle(
                fontSize: 12.5,
                color: KnueTokens.caption(isDark),
              ),
            ),
          ),
          AcademicCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final a in doc.articles)
                  ListTile(
                    dense: true,
                    title: Text('${a.no} ${a.title}'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ArticleScreen(doc: doc, article: a),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ArticleScreen extends StatelessWidget {
  final RegDoc doc;
  final RegArticle article;
  const ArticleScreen({super.key, required this.doc, required this.article});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tables = doc.tables.where((t) => t.afterArticle == article.id);
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: _plainAppBar(context, doc.title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
        children: [
          AcademicCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${article.no} ${article.title}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                for (final p in article.paras)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SelectableText(
                      p,
                      style: const TextStyle(fontSize: 15, height: 1.55),
                    ),
                  ),
                for (final n in article.notes)
                  Text(
                    n,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
              ],
            ),
          ),
          for (final t in tables) _RegTableCard(table: t),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text(
              '${doc.source} · 최종 개정 ${doc.amended}',
              style: TextStyle(
                fontSize: 12.5,
                color: KnueTokens.caption(isDark),
              ),
            ),
          ),
          AcademicReportLink(
            mail: academicMailUri('규정 ${doc.title} ${article.no}'),
          ),
        ],
      ),
    );
  }
}

class _RegTableCard extends StatelessWidget {
  final RegTable table;
  const _RegTableCard({required this.table});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = BorderSide(color: KnueTokens.hairline(isDark));
    Widget cell(String s, {bool head = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        s,
        style: TextStyle(
          fontSize: 13,
          fontWeight: head ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
    return AcademicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            table.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder(
                horizontalInside: border,
                bottom: border,
                top: border,
              ),
              children: [
                TableRow(
                  children: [
                    for (final c in table.columns) cell(c, head: true),
                  ],
                ),
                for (final r in table.rows)
                  TableRow(
                    children: [
                      for (var i = 0; i < table.columns.length; i++)
                        cell(i < r.length ? r[i] : ''),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
