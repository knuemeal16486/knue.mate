// 학사 길잡이 — 남은 학기 학점 설계 화면과 학점 계산 칸의 요약 카드.
//
// 계획은 lib/academic_plan.dart의 planRemaining이 만든 예시다. 실제 개설·시간표는
// 수강편람의 몫이라 화면에 늘 그렇게 적고, "졸업 가능" 같은 판정은 하지 않는다.
import 'package:flutter/material.dart';

import 'academic_courses.dart';
import 'academic_plan.dart';
import 'academic_widgets.dart';
import 'ui_utils.dart';

/// 졸업요건 칸 키 → 화면 이름('전공>교과내용>선택' → '교과내용 선택', '교직>교육실습>교육봉사' → '교육봉사').
String planRowLabel(String key) {
  final parts = key.split('>');
  if (parts.length == 1) return key;
  final rest = parts.skip(1).join(' ');
  return switch (parts.first) {
    '교양' => '교양 $rest',
    '복수전공' => '복수전공',
    '교직' => parts.last,
    '전공' when parts.length == 2 => '전공 $rest',
    '전공' => rest,
    _ => parts.last,
  };
}

String _reason(PlanCourse c) => switch (c.kind) {
  PlanKind.practicum => '교육실습',
  PlanKind.teaching => '교직',
  PlanKind.track => '심화과정',
  PlanKind.double => c.star ? '복수전공 · ★ 필수' : '복수전공',
  PlanKind.major =>
    c.star
        ? '전공 · ★ 필수'
        : c.basic
        ? '전공 기본'
        : '전공 선택',
};

class PlanSummaryCard extends StatelessWidget {
  final RemainingPlan plan;
  final Color ink;
  final VoidCallback? onTap;
  const PlanSummaryCard({
    super.key,
    required this.plan,
    required this.ink,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cap = KnueTokens.caption(isDark);
    final next = plan.semesters.first;
    final names = next.courses.map((c) => c.name).toList();
    return AcademicCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        key: const ValueKey('open-plan'),
        onTap: onTap == null
            ? null
            : () {
                KnueHaptics.selection();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AcademicIconBadge(icon: Icons.route_rounded, color: ink),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '남은 학기 설계',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (onTap != null) academicChevron(isDark),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                plan.totalRemaining == 0
                    ? '남은 학점이 없어요'
                    : '${plan.totalRemaining}학점 · 남은 학기 ${plan.semesters.length}개 · '
                          '학기마다 약 ${plan.perSemester}학점',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (plan.totalRemaining > 0) ...[
                const SizedBox(height: 4),
                Text(
                  names.isEmpty
                      ? '${planSemesterLabel(next.key)} ${next.total}학점 — 교양·자유선택으로'
                      : '${planSemesterLabel(next.key)} ${next.total}학점 예시: '
                            '${names.take(3).join(', ')}'
                            '${names.length > 3 ? ' 외 ${names.length - 3}과목' : ''}',
                  style: TextStyle(fontSize: 12.5, height: 1.4, color: cap),
                ),
              ],
              if (plan.uncovered.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '신청 상한 안에 다 못 넣은 학점이 있어요',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: KnueTokens.warm(isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AcademicPlanScreen extends StatelessWidget {
  final RemainingPlan plan;
  final String disclaimer;
  final Color ink;
  final Uri mail;
  const AcademicPlanScreen({
    super.key,
    required this.plan,
    required this.disclaimer,
    required this.ink,
    required this.mail,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cap = KnueTokens.caption(isDark);
    final warm = KnueTokens.warm(isDark);
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: academicAppBar(context, '남은 학기 설계'),
      body: Column(
        children: [
          AcademicDisclaimerStrip(text: disclaimer),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                AcademicCard(
                  child: Row(
                    children: [
                      _stat('남은 학점', '${plan.totalRemaining}', ink),
                      _stat('남은 학기', '${plan.semesters.length}', null),
                      _stat('학기마다', '${plan.perSemester}', null),
                      _stat('신청 상한', '${plan.cap}', null),
                    ],
                  ),
                ),
                if (plan.uncovered.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: warm.withValues(alpha: isDark ? 0.14 : 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '신청 상한 안에 다 못 넣은 학점: '
                      '${plan.uncovered.entries.map((e) => '${planRowLabel(e.key)} ${e.value}').join(', ')}. '
                      '계절학기나 추가 학기를 학과 사무실과 상의하세요.',
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                  ),
                for (final s in plan.semesters) _semester(s, isDark, cap),
                const SizedBox(height: 4),
                for (final l in const [
                  '예시 계획이에요. 실제 개설·시간표는 그 학기 수강편람에서 확인하세요.',
                  '과목은 해마다 같은 차례(1학기·2학기)에 열린다고 보고 놓았어요.',
                  '학기별 과목 화면에서 들은 과목을 체크하면 계획이 다시 짜여요.',
                ])
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                    child: Text(
                      '·  $l',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: cap,
                      ),
                    ),
                  ),
                AcademicReportLink(mail: mail),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color? color) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: color,
            fontFeatures: KnueTokens.tabularFigures,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11.5)),
      ],
    ),
  );

  Widget _semester(PlannedSemester s, bool isDark, Color cap) {
    final over = s.total > plan.cap;
    return AcademicCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    planSemesterLabel(s.key),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${s.total} / ${plan.cap}학점',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: over ? KnueTokens.warm(isDark) : cap,
                    fontFeatures: KnueTokens.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          if (s.courses.isEmpty && s.fillers.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Text(
                '채울 과목이 없어요',
                style: TextStyle(fontSize: 13, color: cap),
              ),
            ),
          for (final c in s.courses) ...[
            Divider(
              height: 0.5,
              thickness: 0.5,
              indent: 14,
              color: KnueTokens.hairline(isDark),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          _reason(c),
                          style: TextStyle(fontSize: 12, color: cap),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    c.credits == 0 ? 'P/F' : '${c.credits}학점',
                    style: TextStyle(
                      fontSize: 13,
                      color: cap,
                      fontFeatures: KnueTokens.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ],
          for (final f in s.fillers.entries) ...[
            Divider(
              height: 0.5,
              thickness: 0.5,
              indent: 14,
              color: KnueTokens.hairline(isDark),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          planRowLabel(f.key),
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '원하는 과목으로 채워요',
                          style: TextStyle(fontSize: 12, color: cap),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${f.value}학점',
                    style: TextStyle(
                      fontSize: 13,
                      color: cap,
                      fontFeatures: KnueTokens.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
