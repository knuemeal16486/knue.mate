// 학사 길잡이 화면 조각: 졸업요건 표, 학점 계산, 알아 둘 것, 규정 찾아보기.
// 계산·검색은 academic_progress.dart·academic_data.dart의 순수 함수가 한다.
import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'academic_data.dart';
import 'academic_plan.dart';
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
    // 예전엔 파란 "수정 중" 띠가 위에 따로 있어 안내가 두 줄로 쌓였다(신입생 점검, 2026-12-18) — 한 줄로 합쳤다.
    '학교 공식 안내가 아닙니다(다듬는 중이라 틀릴 수 있어요). 기준: $basis. 최종 확인은 학과 사무실·학사관리과에서 하세요.';

/// 학사 화면 맨 위 안내 띠. 스펙상 늘 보여야 해서 고정하되, 한 줄만 쓰고 누르면 전문을 보인다
/// (2026-12-20 — 세 줄짜리 안내가 탭마다 화면 위를 차지했다).
class AcademicDisclaimerStrip extends StatelessWidget {
  final String text;
  const AcademicDisclaimerStrip({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = KnueTokens.caption(isDark);
    return InkWell(
      key: const ValueKey('academic-disclaimer'),
      onTap: () => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('이 화면에 대해'),
          content: Text(text, style: const TextStyle(fontSize: 14, height: 1.5)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('확인'),
            ),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 14, 6),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 14, color: c),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: c),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: c),
          ],
        ),
      ),
    );
  }
}

Future<void> _open(Uri uri) async {
  try {
    await launchUrl(uri);
  } catch (_) {
    // 메일 앱이 없으면 조용히 넘어간다.
  }
}

/// 학사 카드 = 앱 공용 [KnueCard](그림자·얇은 테두리·라운드 14).
class AcademicCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const AcademicCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return KnueCard(
      isDark: isDark,
      margin: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
        // 색 상자 안 InkWell의 물결이 보이게(CLAUDE.md).
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 설정 화면처럼 줄 여럿을 한 카드에 묶고 사이에 구분선을 긋는다.
class AcademicGroupCard extends StatelessWidget {
  final List<Widget> children;
  final double indent;
  const AcademicGroupCard({
    super.key,
    required this.children,
    this.indent = 60,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AcademicCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: indent,
                color: KnueTokens.hairline(isDark),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

Widget _sectionTitle(String text) => Padding(
  padding: const EdgeInsets.only(top: 14),
  child: KnueSectionHeader(title: text),
);

/// 설정 화면과 같은 옅은 색 네모 아이콘.
class AcademicIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const AcademicIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 34,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: color, size: size * 0.56),
    );
  }
}

/// 맨 위 영역(교양·교직·전공…)의 아이콘과 색. 화면 어디서나 같은 영역은 같은 모양.
IconData academicAreaIcon(String area) => switch (area) {
  '교양' => Icons.auto_stories_rounded,
  '교직' => Icons.cast_for_education_rounded,
  '전공' => Icons.menu_book_rounded,
  kDoubleMajorPrefix => Icons.call_split_rounded,
  kFreeElectiveKey => Icons.explore_rounded,
  _ => Icons.layers_rounded,
};

Color academicAreaColor(String area, bool isDark) =>
    KnueTokens.inkAt(switch (area) {
      '교양' => 0,
      '교직' => 1,
      '전공' => 6,
      kDoubleMajorPrefix => 3,
      kFreeElectiveKey => 4,
      _ => 2,
    }, isDark);

IconData _topicIcon(String id) => switch (id) {
  'transfer' => Icons.swap_horiz_rounded,
  'registration_cap' => Icons.edit_calendar_rounded,
  'seasonal' => Icons.wb_sunny_rounded,
  'double_major' => Icons.call_split_rounded,
  'teacher_cert' => Icons.verified_rounded,
  'thesis_deferral' => Icons.history_edu_rounded,
  'leave_return' => Icons.event_repeat_rounded,
  'grades' => Icons.grade_rounded,
  'tuition_refund' => Icons.payments_rounded,
  'practicum' => Icons.volunteer_activism_rounded,
  _ => Icons.lightbulb_rounded,
};

/// 아이콘 + 제목 + 보조 글 + 오른쪽 끝. 설정 화면의 묶음 줄과 같은 크기.
class AcademicRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final int subtitleLines;
  final Widget? trailing;
  final VoidCallback? onTap;
  const AcademicRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleLines = 2,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: subtitleLines,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: () {
        KnueHaptics.selection();
        onTap!();
      },
      child: row,
    );
  }
}

Widget academicChevron(bool isDark) => Icon(
  Icons.chevron_right_rounded,
  size: 18,
  color: isDark ? const Color(0xFF48484A) : const Color(0xFFC7C7CC),
);

/// 머리를 누르면 펼쳐지는 카드. 접혀 있을 땐 안쪽을 만들지 않는다.
class AcademicFoldCard extends StatefulWidget {
  final Widget header;
  final List<Widget> children;
  final bool initiallyOpen;
  final EdgeInsetsGeometry bodyPadding;
  const AcademicFoldCard({
    super.key,
    required this.header,
    required this.children,
    this.initiallyOpen = false,
    this.bodyPadding = const EdgeInsets.fromLTRB(16, 0, 16, 12),
  });

  @override
  State<AcademicFoldCard> createState() => _AcademicFoldCardState();
}

class _AcademicFoldCardState extends State<AcademicFoldCard> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AcademicCard(
      padding: EdgeInsets.zero,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _open,
              child: InkWell(
                onTap: () {
                  KnueHaptics.selection();
                  setState(() => _open = !_open);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(
                    children: [
                      Expanded(child: widget.header),
                      AnimatedRotation(
                        turns: _open ? 0.25 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: academicChevron(isDark),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_open) ...[
              Divider(
                height: 0.5,
                thickness: 0.5,
                color: KnueTokens.hairline(isDark),
              ),
              Padding(
                padding: widget.bodyPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: widget.children,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 둥근 막대. 학점 진행을 보일 때 쓴다.
class AcademicBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  const AcademicBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.isNaN ? 0 : value.clamp(0.0, 1.0),
        minHeight: height,
        color: color,
        backgroundColor: isDark
            ? const Color(0xFF2C2C2E)
            : const Color(0xFFEDEDF2),
      ),
    );
  }
}

/// 주황 "확인 필요" 칩. 누르면 사유.
class UncertainChip extends StatelessWidget {
  final String? why;
  const UncertainChip({super.key, this.why});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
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
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: KnueStatusChip(label: '확인 필요', warm: true, isDark: isDark),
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

  /// 숫자 칸만 더한다. 숫자 아닌 칸이 하나라도 있으면 합계를 보이지 않는다.
  static int? _sum(Iterable<ReqRow> rows) {
    var s = 0;
    for (final r in rows) {
      if (r.credits == null) return null;
      s += r.credits!;
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = year.templates[dept.template]!;
    final dd = doubleDept;
    final col = dd == null || year.templates[dd.template] == null
        ? null
        : pickDoubleColumn(year.templates[dd.template]!, dept.template);
    final groups = <String, List<ReqRow>>{};
    for (final r in t.rows) {
      groups.putIfAbsent(r.path.first, () => []).add(r);
    }
    final uncertainYearRule = year.rules.where((r) => r.uncertain).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        AcademicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '졸업까지',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: KnueTokens.caption(isDark),
                      ),
                    ),
                  ),
                  if (uncertainYearRule != null)
                    UncertainChip(why: uncertainYearRule.uncertainWhy),
                ],
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${year.graduationCredits}',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: ink,
                        letterSpacing: -0.6,
                        fontFeatures: KnueTokens.tabularFigures,
                      ),
                    ),
                    const TextSpan(
                      text: '학점 이상',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in groups.entries)
                    _areaPill(e.key, _sum(e.value), isDark),
                  if (col != null)
                    _areaPill(
                      kDoubleMajorPrefix,
                      col.credits.isEmpty
                          ? null
                          : col.credits.values.fold<int>(0, (a, b) => a + b),
                      isDark,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${t.title} 기준 · ${year.source} ${t.page}쪽',
                style: TextStyle(
                  fontSize: 12,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
          ),
        ),
        _sectionTitle('영역별 기준 학점'),
        for (final e in groups.entries) _groupCard(e.key, e.value, isDark),
        if (col != null)
          AcademicCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 10),
            child: Column(
              children: [
                _groupHeader(
                  kDoubleMajorPrefix,
                  '복수전공 ${dd!.name}',
                  '${col.label} 열',
                  null,
                  isDark,
                  extra: col.uncertain ? const UncertainChip() : null,
                ),
                const SizedBox(height: 6),
                for (final e in col.printed.entries)
                  _line(e.key.split('>').last, e.value, 0, isDark),
              ],
            ),
          ),
        for (final f in t.footnotes)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Text(
              '※ $f',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: KnueTokens.caption(isDark),
              ),
            ),
          ),
        if (dept.rules.isNotEmpty) ...[
          _sectionTitle('${dept.name} 규칙'),
          AcademicCard(
            child: Column(
              children: [
                for (final r in dept.rules)
                  RuleTile(rule: r, regs: regs, ink: ink),
              ],
            ),
          ),
        ],
        _sectionTitle('${year.year}학년도 입학생 공통'),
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

  Widget _areaPill(String area, int? credits, bool isDark) {
    final c = academicAreaColor(area, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(academicAreaIcon(area), size: 14, color: c),
          const SizedBox(width: 4),
          Text(
            credits == null ? area : '$area $credits',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: c,
              fontFeatures: KnueTokens.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }

  Widget _groupHeader(
    String area,
    String title,
    String? subtitle,
    String? value,
    bool isDark, {
    Widget? extra,
  }) {
    return Row(
      children: [
        AcademicIconBadge(
          icon: academicAreaIcon(area),
          color: academicAreaColor(area, isDark),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: KnueTokens.caption(isDark),
                  ),
                ),
            ],
          ),
        ),
        ?extra,
        if (value != null)
          Text(
            value,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              fontFeatures: KnueTokens.tabularFigures,
            ),
          ),
      ],
    );
  }

  Widget _groupCard(String area, List<ReqRow> rows, bool isDark) {
    final sum = _sum(rows);
    final only = rows.length == 1 && rows.single.path.length == 1;
    final value = only
        ? _credit(rows.single.printed)
        : (sum == null ? null : '$sum학점');
    return AcademicCard(
      padding: EdgeInsets.fromLTRB(14, 12, 16, only ? 12 : 8),
      child: Column(
        children: [
          _groupHeader(area, area, null, value, isDark),
          if (only && rows.single.note != null)
            _noteLine(rows.single.note!, 0, isDark),
          if (!only) ...[const SizedBox(height: 6), ..._tree(rows, isDark)],
        ],
      ),
    );
  }

  static String _credit(String v) => RegExp(r'^\d+$').hasMatch(v) ? '$v학점' : v;

  /// 맨 위 영역은 카드 머리가 맡고, 그 아래 단계가 바뀔 때마다 머리 줄을 넣는다
  /// (청람인성 › 공존·책임·성찰, 교과교육 › 기본·선택).
  List<Widget> _tree(List<ReqRow> rows, bool isDark) {
    final out = <Widget>[];
    List<String> prev = const [];
    for (final r in rows) {
      for (var i = 1; i < r.path.length - 1; i++) {
        if (i < prev.length && prev[i] == r.path[i]) continue;
        out.add(_line(r.path[i], '', i - 1, isDark, head: true));
        prev = const []; // 위 단계가 바뀌면 아래 단계도 새로 쓴다.
      }
      out.add(_line(r.path.last, r.printed, r.path.length - 2, isDark));
      if (r.note != null) {
        out.add(_noteLine(r.note!, r.path.length - 2, isDark));
      }
      prev = r.path;
    }
    return out;
  }

  /// 행 메모("※ 최소 2개 영역 이수" 같은 이수 조건). 졸업 판단에 필요하므로 빼지 않는다.
  Widget _noteLine(String note, int depth, bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(46 + depth * 12.0, 0, 0, 6),
        child: Text(
          note,
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: KnueTokens.caption(isDark),
          ),
        ),
      ),
    );
  }

  Widget _line(
    String label,
    String value,
    int depth,
    bool isDark, {
    bool head = false,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(46 + depth * 12.0, 6, 0, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: head ? FontWeight.w600 : FontWeight.w400,
                color: head ? KnueTokens.caption(isDark) : null,
              ),
            ),
          ),
          Text(
            _credit(value),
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

  /// 이 학생이 볼 과목(체크 학점·계획용). 비면 예전처럼 숫자만.
  final List<PlanCourse> universe;

  /// 다음 수강 신청 학기. 있으면 맨 위에 남은 학기 설계 카드.
  final String? planStart;
  final void Function(RemainingPlan plan)? onOpenPlan;

  /// 학기별 과목 화면(들은 과목 체크)으로.
  final VoidCallback? onOpenCourses;

  /// 졸업요건 기준표(교육과정 원문 표·학과 규칙) 화면으로.
  final VoidCallback? onOpenRequirements;
  final bool transfer;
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
    this.universe = const [],
    this.planStart,
    this.onOpenPlan,
    this.onOpenCourses,
    this.onOpenRequirements,
    this.transfer = false,
  });

  @override
  State<CalculatorView> createState() => _CalculatorViewState();
}

class _CalculatorViewState extends State<CalculatorView> {
  late ProgressInput _in = widget.input;
  final Map<String, TextEditingController> _ctl = {};

  @override
  void didUpdateWidget(CalculatorView old) {
    super.didUpdateWidget(old);
    // 학기별 과목 화면에서 체크를 바꾸고 돌아오면 그 값만 받는다.
    if (!setEquals(widget.input.taken, _in.taken)) {
      _in = withTaken(_in, widget.input.taken);
    }
  }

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
    taken: _in.taken,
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
    final ticked = tickedCredits(widget.universe, _in.taken);
    final covered = coveredRows(widget.universe);
    final start = widget.planStart;
    final p = computeGraduationProgress(
      template: t,
      graduationCredits: y.graduationCredits,
      checks: y.checks,
      input: withTicked(
        _in,
        ticked,
        defaultSemestersLeft: start == null ? null : semestersFrom(start),
      ),
      doubleColumn: col,
      deptRules: widget.dept.rules,
    );
    final plan = start == null || widget.universe.isEmpty
        ? null
        : planRemaining(
            universe: widget.universe,
            taken: _in.taken,
            progress: p,
            start: start,
            cap: p.cap,
            semesters: _in.semestersLeft,
          );
    final ink = widget.ink;
    final groups = groupAreas(p.areas);
    final warnings = [if (widget.transfer) kTransferNote, ...p.notes];
    final checksDone = p.checks.where((c) => c.done == true).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        AcademicCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '남은 학점',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: KnueTokens.caption(isDark),
                ),
              ),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${p.totalRemaining}학점',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: ink,
                      fontFeatures: KnueTokens.tabularFigures,
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${p.totalEarned} / ${p.totalRequired}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: KnueTokens.caption(isDark),
                        fontFeatures: KnueTokens.tabularFigures,
                      ),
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
              const SizedBox(height: 14),
              for (final g in groups.where((g) => g.required > 0))
                Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        child: Text(
                          g.name,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: AcademicBar(
                          value: g.required == 0 ? 1 : g.earned / g.required,
                          color: academicAreaColor(g.name, isDark),
                          height: 5,
                        ),
                      ),
                      SizedBox(
                        width: 54,
                        child: Text(
                          '${g.earned}/${g.required}',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            color: KnueTokens.caption(isDark),
                            fontFeatures: KnueTokens.tabularFigures,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (p.perSemester != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '남은 학기마다 ${p.perSemester}학점 (신청 상한 ${p.cap}학점)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.overCap ? KnueTokens.warm(isDark) : null,
                    ),
                  ),
                ),
              if (warnings.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
                  decoration: BoxDecoration(
                    color: KnueTokens.warm(
                      isDark,
                    ).withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_rounded,
                        size: 16,
                        color: KnueTokens.warm(isDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final w in warnings)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 1.5,
                                ),
                                child: Text(
                                  w,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                '졸업 판정은 포털 졸업 자가진단과 학과 사무실에서 하세요.',
                style: TextStyle(
                  fontSize: 12,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
          ),
        ),
        // 남은 학점은 위 카드 한 곳에만 크게 둔다 — 아래 줄은 거기로 가는 길만.
        AcademicGroupCard(
          children: [
            if (widget.onOpenCourses != null)
              AcademicRow(
                key: const ValueKey('open-courses'),
                leading: AcademicIconBadge(
                  icon: Icons.checklist_rounded,
                  color: ink,
                ),
                title: '들은 과목 체크',
                subtitle: _in.taken.isEmpty
                    ? '체크하면 위 학점에 더해져요. 학점으로 넣은 과목은 체크하지 마세요'
                    : '${widget.universe.where((c) => _in.taken.contains(c.id)).length}과목 체크함 · 학점으로 넣은 과목은 체크하지 마세요',
                trailing: academicChevron(isDark),
                onTap: widget.onOpenCourses,
              ),
            if (plan != null)
              AcademicRow(
                key: const ValueKey('open-plan'),
                leading: AcademicIconBadge(
                  icon: Icons.route_rounded,
                  color: KnueTokens.inkAt(4, isDark),
                ),
                title: '남은 학기 설계',
                subtitle: plan.totalRemaining == 0
                    ? '남은 학점이 없어요'
                    : plan.uncovered.isNotEmpty
                    ? '신청 상한 안에 다 못 넣은 학점이 있어요'
                    : '남은 학기 ${plan.semesters.length}개 · 학기마다 약 ${plan.perSemester}학점',
                subtitleLines: 1,
                trailing: academicChevron(isDark),
                onTap: widget.onOpenPlan == null
                    ? null
                    : () => widget.onOpenPlan!(plan),
              ),
            if (widget.onOpenRequirements != null)
              AcademicRow(
                key: const ValueKey('open-requirements'),
                leading: AcademicIconBadge(
                  icon: Icons.table_chart_rounded,
                  color: KnueTokens.inkAt(6, isDark),
                ),
                title: '기준표 · 학과 규칙',
                subtitle: '${y.year}학년도 교육과정 원문의 영역별 학점과 규칙',
                subtitleLines: 1,
                trailing: academicChevron(isDark),
                onTap: widget.onOpenRequirements,
              ),
          ],
        ),
        _sectionTitle('학기 계획'),
        AcademicGroupCard(
          children: [
            _numberRow(
              id: 'semestersLeft',
              icon: Icons.calendar_month_rounded,
              iconColor: KnueTokens.inkAt(5, isDark),
              label: '남은 학기 수',
              hint: '예: 4',
              value: _in.semestersLeft,
              isDark: isDark,
              onChanged: (v) =>
                  _set(_copy(semestersLeft: () => int.tryParse(v))),
            ),
            _numberRow(
              id: 'lastGpa',
              icon: Icons.trending_up_rounded,
              iconColor: KnueTokens.inkAt(7, isDark),
              label: '직전 학기 평점',
              hint: '예: 3.2',
              decimal: true,
              value: _in.lastGpa,
              isDark: isDark,
              onChanged: (v) => _set(_copy(lastGpa: () => double.tryParse(v))),
            ),
          ],
        ),
        _sectionTitle(
          _in.taken.isEmpty
              ? '이수한 학점 (포털 성적표의 영역별 합계)'
              : '직접 넣는 학점 (체크한 과목은 빼고)',
        ),
        for (final g in groups)
          AcademicFoldCard(
            key: PageStorageKey('area:${g.name}'),
            // 아직 다 못 채운 첫 영역만 펼쳐 둔다.
            initiallyOpen:
                g ==
                groups.firstWhere(
                  (x) => x.remaining > 0,
                  orElse: () => groups.first,
                ),
            bodyPadding: const EdgeInsets.fromLTRB(0, 2, 0, 6),
            header: _areaHeader(g, isDark),
            children: [
              for (final a in g.areas)
                _numberRow(
                  id: 'earned:${a.key}',
                  // 과목 목록이 있는 칸은 체크 학점에 더할 "추가 인정"(편입·타과 인정 등)만 넣는다.
                  label:
                      (a.path.length == 1
                          ? a.path.single
                          : a.path.skip(1).join(' · ')) +
                      (covered.contains(a.key)
                          ? ' (체크 ${ticked[a.key] ?? 0}학점)'
                          : ''),
                  hint: covered.contains(a.key) ? '추가' : '',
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
        _sectionTitle('교원자격·졸업 점검'),
        AcademicFoldCard(
          key: const PageStorageKey('checks'),
          bodyPadding: const EdgeInsets.fromLTRB(0, 2, 0, 6),
          header: Row(
            children: [
              AcademicIconBadge(
                icon: Icons.fact_check_rounded,
                color: KnueTokens.inkAt(1, isDark),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '점검 항목',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${p.checks.length}개 중 $checksDone개 채움',
                      style: TextStyle(
                        fontSize: 12,
                        color: KnueTokens.caption(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          children: [
            for (final c in p.checks)
              if (c.target.isEmpty || !_isNumeric(c.id))
                CheckboxListTile(
                  key: ValueKey('rule:${c.id}'),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  dense: true,
                  value: c.done ?? false,
                  activeColor: ink,
                  title: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        c.target.isEmpty ? c.label : '${c.label} (${c.target})',
                        style: const TextStyle(fontSize: 14),
                      ),
                      if (c.uncertain) const UncertainChip(),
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
        AcademicReportLink(mail: widget.mail),
      ],
    );
  }

  Widget _areaHeader(AreaGroup g, bool isDark) {
    final c = academicAreaColor(g.name, isDark);
    final full = g.remaining == 0;
    return Row(
      children: [
        AcademicIconBadge(icon: academicAreaIcon(g.name), color: c),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    g.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    full ? '충족' : '${g.remaining}학점 남음',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: full ? widget.ink : KnueTokens.caption(isDark),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AcademicBar(
                value: g.required == 0 ? 1 : g.earned / g.required,
                color: c,
                height: 5,
              ),
            ],
          ),
        ),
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
    IconData? icon,
    Color? iconColor,
    String? trailing,
    bool done = false,
    bool decimal = false,
    bool uncertain = false,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: icon == null ? 5 : 10,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            AcademicIconBadge(icon: icon, color: iconColor ?? widget.ink),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: icon == null
                        ? FontWeight.w400
                        : FontWeight.w600,
                  ),
                ),
                if (uncertain) const UncertainChip(),
              ],
            ),
          ),
          SizedBox(
            width: 78,
            child: TextField(
              key: ValueKey(id),
              controller: _controller(id, value),
              keyboardType: TextInputType.numberWithOptions(decimal: decimal),
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'),
                ),
              ],
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: KnueTokens.tabularFigures,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: KnueTokens.caption(isDark),
                ),
                isDense: true,
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF2C2C2E)
                    : const Color(0xFFF2F2F7),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 9,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: widget.ink, width: 1.4),
                ),
              ),
              onChanged: onChanged,
            ),
          ),
          if (trailing != null || icon == null)
            SizedBox(
              width: 54,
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

/// 편입생 카드와 졸업요건 칸에 같이 쓴다. 지침 제5조의 '해당 학년'이 어느 입학년도인지 아직 모른다.
const String kTransferNote =
    '편입생은 어느 해 교육과정을 따르는지 학과 사무실에 확인하세요. 여기서는 고른 입학년도 기준으로 계산해요.';

/// 편입생 카드(편입학자 학점인정 지침).
const Topic kTransferTopic = Topic(
  id: 'transfer',
  title: '편입생이라면',
  intro: '$kTransferNote 이전 대학 학점이 어디까지 인정되는지도 확인하세요.',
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
      uncertain: true,
      uncertainWhy:
          '지침에는 "편입학년도 해당 학년의 교육과정"이라고만 적혀 있어요. 어느 해 교육과정인지 학과 사무실에 확인하세요.',
    ),
  ],
);

/// 주제 카드를 낱말로 거른다(제목·소개·문장, 띄어쓰기 무시). 순수 함수.
List<Topic> searchTopics(List<Topic> topics, String query) {
  String norm(String x) => x.replaceAll(RegExp(r'\s+'), '').toLowerCase();
  final q = norm(query);
  if (q.isEmpty) return topics;
  return [
    for (final t in topics)
      if (norm(t.title).contains(q) ||
          norm(t.intro).contains(q) ||
          t.rules.any((r) => norm(r.text).contains(q)))
        t,
  ];
}

// ── 찾아보기: 알아 둘 것 + 규정 + 물어보기 ──────────────────────────────────
//
// 예전엔 '알아 둘 것'과 '규정'이 따로 탭이었다(2026-12-20에 합침). 검색창 하나로
// 주제 카드와 조문을 같이 찾는다.

class ExploreView extends StatefulWidget {
  final List<Topic> topics;
  final Regulations regs;
  final Color accent;
  final Color ink;
  final Uri mail;

  /// 검색어가 없을 때 맨 위에 두는 물어보기 카드.
  final Widget? askCard;

  /// 선배 팁·비교과 정보 화면을 여는 줄. null이면 안 그린다.
  final VoidCallback? onOpenCommunity;
  const ExploreView({
    super.key,
    required this.topics,
    required this.regs,
    required this.accent,
    required this.ink,
    required this.mail,
    this.askCard,
    this.onOpenCommunity,
  });

  @override
  State<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends State<ExploreView> {
  String _query = '';

  Widget _topicCard(Topic t, int i, bool isDark, {bool open = false}) =>
      AcademicFoldCard(
        key: PageStorageKey('topic:${t.id}'),
        initiallyOpen: open,
        header: Row(
          children: [
            AcademicIconBadge(
              icon: _topicIcon(t.id),
              color: KnueTokens.inkAt(i, isDark),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.intro,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
        children: [
          for (final r in t.rules)
            RuleTile(rule: r, regs: widget.regs, ink: widget.ink),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final searching = _query.trim().isNotEmpty;
    final topics = searchTopics(widget.topics, _query);
    final hits = searching
        ? searchArticles(widget.regs, _query)
        : const <ArticleHit>[];
    final docs = widget.regs.docs;
    void push(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Column(
      children: [
        KnueSearchBar(
          query: _query,
          hintText: '낱말이나 조문 번호 (예: 휴학, 수강신청, 제55조)',
          onChanged: (v) => setState(() => _query = v),
          onClear: () => setState(() => _query = ''),
          accentColor: widget.accent,
          isDark: isDark,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              if (!searching) ...[
                ?widget.askCard,
                const KnueSectionHeader(title: '알아 둘 것'),
                for (var i = 0; i < topics.length; i++)
                  _topicCard(topics[i], i, isDark),
                const KnueSectionHeader(title: '규정 원문'),
                AcademicGroupCard(
                  children: [
                    for (var i = 0; i < docs.length; i++)
                      AcademicRow(
                        leading: AcademicIconBadge(
                          icon: i == 0
                              ? Icons.account_balance_rounded
                              : Icons.description_rounded,
                          color: KnueTokens.inkAt(i, isDark),
                        ),
                        title: docs[i].title,
                        subtitle: '조문 ${docs[i].articles.length}개',
                        subtitleLines: 1,
                        trailing: academicChevron(isDark),
                        onTap: () => push(RegDocScreen(doc: docs[i])),
                      ),
                    if (widget.onOpenCommunity != null)
                      AcademicRow(
                        leading: AcademicIconBadge(
                          icon: Icons.forum_outlined,
                          color: widget.ink,
                        ),
                        title: '선배 팁 · 비교과 정보',
                        subtitle: '복수전공 선발 후기, 해외교육실습·연수',
                        subtitleLines: 1,
                        trailing: academicChevron(isDark),
                        onTap: widget.onOpenCommunity,
                      ),
                  ],
                ),
              ] else if (topics.isEmpty && hits.isEmpty)
                KnueEmptyState(
                  icon: Icons.search_off_rounded,
                  title: '찾는 내용이 없어요',
                  isDark: isDark,
                )
              else ...[
                if (topics.isNotEmpty) ...[
                  KnueSectionHeader(title: '알아 둘 것 ${topics.length}개'),
                  for (var i = 0; i < topics.length; i++)
                    _topicCard(topics[i], i, isDark, open: topics.length == 1),
                ],
                if (hits.isNotEmpty) ...[
                  KnueSectionHeader(title: '조문 ${hits.length}개'),
                  AcademicGroupCard(
                    indent: 14,
                    children: [
                      for (final h in hits)
                        AcademicRow(
                          title: '${h.article.no} ${h.article.title}',
                          subtitle: '${h.doc.title} · ${h.snippet}',
                          trailing: academicChevron(isDark),
                          onTap: () => push(
                            ArticleScreen(doc: h.doc, article: h.article),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
              AcademicReportLink(mail: widget.mail),
            ],
          ),
        ),
      ],
    );
  }
}

/// 학사 화면 앱바. 제목은 메인 탭과 같은 굵기·자간·그림자
/// (`appBarTitleStyle`과 같은 값 — google_fonts를 거치지 않아 테스트에서도 그려진다).
TextStyle academicTitleStyle(Color seed) => TextStyle(
  color: KnueTokens.onAccent(seed),
  fontSize: 20,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.4,
  shadows: KnueTokens.headerShadows(seed),
);

AppBar academicAppBar(BuildContext context, String title) {
  final color = themeColor.value;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return AppBar(
    title: Text(title, style: academicTitleStyle(color).copyWith(fontSize: 17)),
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
      appBar: academicAppBar(context, doc.title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          KnueSectionHeader(title: '${doc.source} · 최종 개정 ${doc.amended}'),
          AcademicGroupCard(
            indent: 14,
            children: [
              for (final a in doc.articles)
                AcademicRow(
                  title: '${a.no} ${a.title}',
                  trailing: academicChevron(isDark),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ArticleScreen(doc: doc, article: a),
                    ),
                  ),
                ),
            ],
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
      appBar: academicAppBar(context, doc.title),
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
