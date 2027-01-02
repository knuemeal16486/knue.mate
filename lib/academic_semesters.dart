// 학사 길잡이 — 학기별 과목(정규학기 8개).
//
// 교육과정 안내의 학과 과목표·교직과정 편제표에 적힌 "편성" 학기를 보여 준다.
// 실제 개설·시간표는 그 학기 수강편람의 몫이라 화면에 그렇게 적는다.
import 'package:flutter/material.dart';

import 'academic_courses.dart';
import 'academic_data.dart';
import 'academic_progress.dart' show kDoubleMajorPrefix;
import 'academic_widgets.dart';
import 'ui_utils.dart';

class AcademicSemesterScreen extends StatefulWidget {
  final CourseYear year;
  final Dept dept;
  final Dept? doubleDept;
  final CourseTrack? track;

  /// 처음 펼칠 학기('2-1'). 보통 지금 학기 어림값.
  final String initial;
  final String? current;
  final String disclaimer;
  final Color ink;
  final Uri mail;

  /// 들은(듣고 있는) 과목 id(`PlanEntry.id`). null이면 체크 칸을 안 보인다.
  final Set<String>? taken;
  final ValueChanged<Set<String>>? onTakenChanged;
  const AcademicSemesterScreen({
    super.key,
    required this.year,
    required this.dept,
    this.doubleDept,
    this.track,
    required this.initial,
    this.current,
    required this.disclaimer,
    required this.ink,
    required this.mail,
    this.taken,
    this.onTakenChanged,
  });

  @override
  State<AcademicSemesterScreen> createState() => _AcademicSemesterScreenState();
}

class _AcademicSemesterScreenState extends State<AcademicSemesterScreen> {
  late String _key = kSemesterKeys.contains(widget.initial)
      ? widget.initial
      : kSemesterKeys.first;
  late final Map<String, List<PlanEntry>> _plan = semesterPlan(
    widget.year,
    deptId: widget.dept.id,
    college: widget.dept.college,
    doubleDeptId: widget.doubleDept?.id,
    trackId: widget.track?.id,
  );
  late final Set<String>? _taken = widget.taken == null
      ? null
      : {...widget.taken!};

  void _toggle(PlanEntry e) {
    final t = _taken;
    if (t == null) return;
    KnueHaptics.selection();
    setState(() => t.contains(e.id) ? t.remove(e.id) : t.add(e.id));
    widget.onTakenChanged?.call({...t});
  }

  String _groupTitle(PlanKind k) => switch (k) {
    PlanKind.major => '전공 · ${widget.dept.name}',
    PlanKind.double => '복수전공 · ${widget.doubleDept?.name ?? ''}',
    PlanKind.track => '심화과정 · ${widget.track?.shortName ?? ''}',
    PlanKind.teaching =>
      '교직 · ${teachingGroup(widget.dept.college) == '12' ? '제1·2대학' : '제3·4대학'}',
    PlanKind.practicum => '교육실습',
  };

  (IconData, Color) _groupIcon(PlanKind k, bool isDark) => switch (k) {
    PlanKind.major => (academicAreaIcon('전공'), academicAreaColor('전공', isDark)),
    PlanKind.double => (
      academicAreaIcon(kDoubleMajorPrefix),
      academicAreaColor(kDoubleMajorPrefix, isDark),
    ),
    PlanKind.track => (Icons.auto_stories_rounded, KnueTokens.inkAt(5, isDark)),
    PlanKind.teaching => (
      academicAreaIcon('교직'),
      academicAreaColor('교직', isDark),
    ),
    PlanKind.practicum => (
      Icons.co_present_rounded,
      KnueTokens.inkAt(6, isDark),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final entries = _plan[_key]!;
    final banded = _plan.values.any((l) => l.any((e) => e.band != null));
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: academicAppBar(context, '학기별 과목'),
      body: Column(
        children: [
          AcademicDisclaimerStrip(text: widget.disclaimer),
          _SemesterPicker(
            selected: _key,
            current: widget.current,
            counts: {for (final k in kSemesterKeys) k: _plan[k]!.length},
            ink: widget.ink,
            onChanged: (k) => setState(() => _key = k),
          ),
          Expanded(
            child: ListView(
              key: PageStorageKey('semester-$_key'),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                  child: Row(
                    children: [
                      Text(
                        semesterLabel(_key),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (_key == widget.current) ...[
                        const SizedBox(width: 8),
                        KnueStatusChip(label: '지금(추정)', isDark: isDark),
                      ],
                      const Spacer(),
                      if (_taken != null && entries.isNotEmpty)
                        Text(
                          '들은 과목 ${entries.where((e) => _taken.contains(e.id)).length}/${entries.length}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: KnueTokens.caption(isDark),
                            fontFeatures: KnueTokens.tabularFigures,
                          ),
                        ),
                    ],
                  ),
                ),
                if (entries.isEmpty)
                  AcademicCard(
                    child: Text(
                      '이 학기에 편성된 과목이 없어요.',
                      style: TextStyle(color: KnueTokens.caption(isDark)),
                    ),
                  ),
                for (final kind in PlanKind.values)
                  if (entries.any((e) => e.kind == kind))
                    _group(
                      kind,
                      entries.where((e) => e.kind == kind).toList(),
                      isDark,
                    ),
                const SizedBox(height: 4),
                _Notes(
                  lines: [
                    '학기는 교육과정에 편성된 학기예요. 실제 개설·시간표는 그 학기 수강편람에서 확인하세요.',
                    '★ 표시 과목은 교과교육 영역에서 모두 들어야 해요(특수교육과는 자격 취득에 필수).',
                    '교양은 학기가 정해져 있지 않아요. 졸업요건 칸에서 영역별 학점을 보세요.',
                    if (banded)
                      '이 학과는 일부 과목을 "1~2학년 중"처럼 두 학년에 묶어 편성해서, 두 학년 모두에 보여요.',
                    '같은 과목이 여러 학기에 편성돼 있으면 한 번만 들으면 돼요.',
                    if (_taken != null)
                      '들은(듣고 있는) 과목을 체크하면 졸업요건 학점과 남은 학기 설계에 들어가요. 졸업요건 칸에 학점으로 이미 넣은 과목은 체크하지 마세요. 체크는 이 기기에만 저장돼요.',
                    if (teachingGroup(widget.dept.college) == null)
                      '이 학과는 교직과정 편제표에 없어 교직·교육실습을 넣지 않았어요.',
                  ],
                  isDark: isDark,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(
                    '출처: ${widget.year.source}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                ),
                AcademicReportLink(mail: widget.mail),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(PlanKind kind, List<PlanEntry> list, bool isDark) {
    final (icon, tint) = _groupIcon(kind, isDark);
    return AcademicCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                AcademicIconBadge(icon: icon, color: tint, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _groupTitle(kind),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${list.length}과목',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: KnueTokens.caption(isDark),
                    fontFeatures: KnueTokens.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < list.length; i++) ...[
            Divider(
              height: 0.5,
              thickness: 0.5,
              indent: 14,
              color: KnueTokens.hairline(isDark),
            ),
            _CourseRow(
              entry: list[i],
              isDark: isDark,
              taken: _taken?.contains(list[i].id),
              onToggle: _taken == null ? null : () => _toggle(list[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _SemesterPicker extends StatelessWidget {
  final String selected;
  final String? current;
  final Map<String, int> counts;
  final Color ink;
  final ValueChanged<String> onChanged;
  const _SemesterPicker({
    required this.selected,
    required this.current,
    required this.counts,
    required this.ink,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        children: [
          for (var g = 1; g <= 4; g++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  children: [
                    Text(
                      '$g학년',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: KnueTokens.caption(isDark),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (final t in [1, 2]) ...[
                          if (t == 2) const SizedBox(width: 4),
                          Expanded(child: _pill('$g-$t', '$t학기', isDark)),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pill(String key, String label, bool isDark) {
    final on = key == selected;
    return Semantics(
      button: true,
      selected: on,
      label: semesterLabel(key),
      child: GestureDetector(
        key: ValueKey('sem-$key'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (on) return;
          KnueHaptics.selection();
          onChanged(key);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: on
                ? ink.withValues(alpha: isDark ? 0.30 : 0.16)
                : (isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE9E9EE)),
            borderRadius: BorderRadius.circular(9),
            border: key == current
                ? Border.all(color: ink.withValues(alpha: 0.7), width: 1.2)
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: on ? FontWeight.w800 : FontWeight.w600,
              color: on ? ink : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseRow extends StatelessWidget {
  final PlanEntry entry;
  final bool isDark;
  final bool? taken;
  final VoidCallback? onToggle;
  const _CourseRow({
    required this.entry,
    required this.isDark,
    this.taken,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final cap = KnueTokens.caption(isDark);
    final credit = e.hours.isEmpty
        ? null
        : e.hours == 'P/F'
        ? 'P/F'
        : '${e.hours.split('-').first}학점';
    // 구분의 첫 칸(전공과정 등)은 묶음 제목과 겹치고, '(1)' 같은 번호는 뜻이 없다.
    final area = e.area
        .split('>')
        .skip(1)
        .where((s) => !RegExp(r'^\(\d+\)$').hasMatch(s))
        .join(' · ');
    // 시수('3-3-0')는 뺐다(2026-12-20) — 학년 묶음('1~2학년 중')은 그 학과에만 있어 남긴다.
    final sub = [?credit, if (area.isNotEmpty) area, ?e.band].join(' · ');
    final body = Padding(
      padding: EdgeInsets.fromLTRB(14, 10, taken == null ? 14 : 4, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            e.name,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(fontSize: 12, color: cap)),
          ],
          if (e.star || e.otherSlots.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  if (e.star)
                    KnueStatusChip(label: '★ 필수', warm: true, isDark: isDark),
                  if (e.otherSlots.isNotEmpty)
                    KnueStatusChip(
                      label:
                          '${e.otherSlots.map((k) => k.replaceFirst('-', '학년 ')).map((s) => '$s학기').join('·')}에도',
                      isDark: isDark,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (taken == null) return body;
    return InkWell(
      onTap: onToggle,
      child: Row(
        children: [
          Expanded(child: body),
          Checkbox(
            key: ValueKey('take:${e.id}'),
            value: taken,
            onChanged: (_) => onToggle?.call(),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _Notes extends StatelessWidget {
  final List<String> lines;
  final bool isDark;
  const _Notes({required this.lines, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final c = KnueTokens.caption(isDark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('·  ', style: TextStyle(fontSize: 12.5, color: c)),
                Expanded(
                  child: Text(
                    l,
                    style: TextStyle(fontSize: 12.5, height: 1.45, color: c),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
