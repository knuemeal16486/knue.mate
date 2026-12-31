// 선배 팁·비교과 정보 화면(2026-12-13). 자취방 제보와 같은 방식 — 목록을 받고, 학생이 쓴다.
// 데이터·검증은 academic_community.dart. 여기는 그리기와 쓰기 시트만 둔다.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'academic_community.dart';
import 'academic_data.dart';
import 'academic_widgets.dart';
import 'constants.dart' show showToast;
import 'ui_utils.dart';

enum _CommunityTab { tips, programs }

/// 신고 메일. 다른 학사 화면과 같은 받는 곳·제목 형식을 쓰고, 어느 글인지([postKey])만
/// 담는다 — 신고하는 사람의 정보는 넣지 않는다. 순수 함수 — 테스트 대상.
Uri communityReportMailUri(String postKey) {
  final body = '신고할 글: $postKey\n\n신고 이유를 적어 주세요.\n';
  return Uri.parse(
    '${academicMailUri('글 신고 $postKey')}&body=${Uri.encodeComponent(body)}',
  );
}

class AcademicCommunityScreen extends StatefulWidget {
  /// 학과 거르기·글쓰기 학과 칸에 쓴다(고를 수 있는 학과 목록, 이름 기준).
  final List<Dept> depts;
  final Color color;
  const AcademicCommunityScreen({
    super.key,
    required this.depts,
    required this.color,
  });

  @override
  State<AcademicCommunityScreen> createState() =>
      _AcademicCommunityScreenState();
}

class _AcademicCommunityScreenState extends State<AcademicCommunityScreen> {
  _CommunityTab _tab = _CommunityTab.tips;
  List<SeniorTip>? _tips;
  List<ExtraProgram>? _programs;
  bool _loading = false;
  bool _failed = false;
  String? _deptFilter;
  String? _categoryFilter;

  /// 숨긴 글. null = 아직 읽는 중(그동안 숨긴 글이 잠깐 비치지 않게 목록을 안 그린다).
  Set<String>? _hidden;
  bool _showHidden = false;

  @override
  void initState() {
    super.initState();
    _loadHidden();
    _load();
  }

  Future<void> _loadHidden() async {
    var hidden = <String>{};
    try {
      hidden = await HiddenCommunityPosts.load();
    } catch (_) {
      // 못 읽으면 숨긴 글 없이 보여 준다.
    }
    if (mounted) setState(() => _hidden = hidden);
  }

  void _toggleHidden(String postKey) {
    final next = <String>{...?_hidden};
    final hiding = next.add(postKey);
    if (!hiding) next.remove(postKey);
    setState(() => _hidden = next);
    HiddenCommunityPosts.save(next);
    showToast(
      context,
      hiding ? '글을 숨겼어요. 목록 맨 아래에서 다시 볼 수 있어요.' : '글을 다시 보여요.',
    );
  }

  Future<void> _report(String postKey) async {
    var opened = false;
    try {
      opened = await launchUrl(communityReportMailUri(postKey));
    } catch (_) {}
    if (!opened && mounted) {
      showToast(context, '메일 앱을 열 수 없어요. $kAcademicMailTo로 알려 주세요.');
    }
  }

  Widget _postMenu(String postKey) => _PostMenu(
    hidden: _hidden?.contains(postKey) ?? false,
    onReport: () => _report(postKey),
    onToggleHidden: () => _toggleHidden(postKey),
  );

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      if (_tab == _CommunityTab.tips) {
        final t = await AcademicCommunityService.tips(force: force);
        if (mounted) {
          setState(() => _tips = sortNewestFirst(t, (x) => x.createdAt));
        }
      } else {
        final p = await AcademicCommunityService.programs(force: force);
        if (mounted) {
          setState(() => _programs = sortNewestFirst(p, (x) => x.createdAt));
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _switch(_CommunityTab t) {
    if (t == _tab) return;
    setState(() => _tab = t);
    final loaded = t == _CommunityTab.tips ? _tips != null : _programs != null;
    if (!loaded) {
      _load();
    }
  }

  Future<void> _write() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _tab == _CommunityTab.tips
          ? _TipForm(depts: widget.depts, color: widget.color)
          : _ProgramForm(color: widget.color),
    );
    if (saved == true) {
      _load(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = KnueTokens.accentForeground(widget.color, isDark);
    final isTips = _tab == _CommunityTab.tips;
    final deptNames = [for (final d in widget.depts) d.name];

    final hidden = _hidden;
    // 숨긴 글을 다시 볼 때는 흐리게 — 어느 글이 숨겨진 것인지 알아보게.
    Widget dimIfHidden(String key, Widget card) => hidden!.contains(key)
        ? Opacity(opacity: 0.5, child: card)
        : card;
    var rows = const <Widget>[];
    var hiddenCount = 0;
    if (hidden != null && isTips) {
      String keyOf(SeniorTip t) =>
          communityPostKey(AcademicCommunityService.tipsCollection, t.id);
      final split = splitHiddenPosts(
        filterTipsByDept(_tips ?? const [], _deptFilter),
        hidden,
        keyOf,
        showHidden: _showHidden,
      );
      hiddenCount = split.hiddenCount;
      rows = [
        for (final t in split.shown)
          dimIfHidden(
            keyOf(t),
            _TipCard(
              tip: t,
              isDark: isDark,
              color: widget.color,
              menu: _postMenu(keyOf(t)),
            ),
          ),
      ];
    } else if (hidden != null) {
      String keyOf(ExtraProgram p) =>
          communityPostKey(AcademicCommunityService.programsCollection, p.id);
      final split = splitHiddenPosts(
        filterProgramsByCategory(_programs ?? const [], _categoryFilter),
        hidden,
        keyOf,
        showHidden: _showHidden,
      );
      hiddenCount = split.hiddenCount;
      rows = [
        for (final p in split.shown)
          dimIfHidden(
            keyOf(p),
            _ProgramCard(
              item: p,
              isDark: isDark,
              color: widget.color,
              menu: _postMenu(keyOf(p)),
            ),
          ),
      ];
    }
    final loadedEmpty = isTips
        ? (_tips?.isEmpty ?? false)
        : (_programs?.isEmpty ?? false);

    return Scaffold(
      appBar: AppBar(title: const Text('선배 팁 · 비교과 정보')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _write,
        icon: const Icon(Icons.edit_outlined),
        label: Text(isTips ? '팁 남기기' : '정보 남기기'),
        backgroundColor: widget.color,
        foregroundColor: ink,
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            KnueSegmentedControl<_CommunityTab>(
              items: const [
                (value: _CommunityTab.tips, label: '선배 팁'),
                (value: _CommunityTab.programs, label: '비교과 정보'),
              ],
              selected: _tab,
              onChanged: _switch,
              accentColor: widget.color,
              isDark: isDark,
              margin: EdgeInsets.zero,
            ),
            const SizedBox(height: 12),
            AcademicDisclaimerStrip(text: _disclaimer(isTips)),
            const SizedBox(height: 12),
            if (isTips)
              _FilterRow(
                label: '학과',
                all: '전체',
                options: deptNames,
                selected: _deptFilter,
                color: widget.color,
                onChanged: (v) => setState(() => _deptFilter = v),
              )
            else
              _FilterRow(
                label: '분류',
                all: '전체',
                options: kExtraCategories,
                selected: _categoryFilter,
                color: widget.color,
                onChanged: (v) => setState(() => _categoryFilter = v),
              ),
            const SizedBox(height: 12),
            if (_failed && rows.isEmpty)
              _Notice(
                text: '목록을 불러오지 못했어요. 인터넷 연결을 확인하고 아래로 당겨 다시 불러 주세요.',
                isDark: isDark,
              )
            else if ((_loading || hidden == null) && rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (rows.isEmpty)
              _Notice(
                text: loadedEmpty
                    ? '아직 남겨진 글이 없어요. 첫 글을 남겨 보세요.'
                    : hiddenCount > 0
                    ? '보여 드릴 글이 없어요. 숨긴 글은 아래에서 다시 볼 수 있어요.'
                    : '이 조건에 맞는 글이 없어요.',
                isDark: isDark,
              )
            else ...[
              for (final r in rows)
                Padding(padding: const EdgeInsets.only(bottom: 10), child: r),
            ],
            if (hiddenCount > 0)
              TextButton(
                onPressed: () => setState(() => _showHidden = !_showHidden),
                child: Text(
                  _showHidden ? '숨긴 글 감추기' : '숨긴 글 $hiddenCount개 보기',
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _disclaimer(bool tips) => tips
      ? '학생들이 남긴 경험담입니다. 학교 공식 안내가 아니며 내용은 사실과 다를 수 있어요. '
            '정확한 요건과 선발 기준은 학과 사무실·수강편람으로 확인하세요. 이름·학번·연락처는 적지 마세요.'
      : '학생들이 알려 준 정보입니다. 학교 공식 안내가 아니며 일정·비용·조건은 바뀔 수 있어요. '
            '신청 전 학교 공지와 담당 부서에서 확인하세요. 이름·학번·연락처는 적지 마세요.';
}

class _FilterRow extends StatelessWidget {
  final String label;
  final String all;
  final List<String> options;
  final String? selected;
  final Color color;
  final ValueChanged<String?> onChanged;
  const _FilterRow({
    required this.label,
    required this.all,
    required this.options,
    required this.selected,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ChoiceChip(
          label: Text('$label · $all'),
          selected: selected == null,
          onSelected: (_) => onChanged(null),
        ),
        for (final o in options)
          ChoiceChip(
            label: Text(o),
            selected: selected == o,
            selectedColor: color.withValues(alpha: 0.25),
            onSelected: (_) => onChanged(selected == o ? null : o),
          ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  final bool isDark;
  const _Notice({required this.text, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return KnueCard(
      isDark: isDark,
      child: Text(text, style: const TextStyle(fontSize: 14)),
    );
  }
}

enum _PostAction { report, toggleHidden }

/// 글마다 붙는 ⋮ 메뉴: 신고하기 · 이 글 숨기기.
class _PostMenu extends StatelessWidget {
  final bool hidden;
  final VoidCallback onReport;
  final VoidCallback onToggleHidden;
  const _PostMenu({
    required this.hidden,
    required this.onReport,
    required this.onToggleHidden,
  });

  @override
  Widget build(BuildContext context) => PopupMenuButton<_PostAction>(
    tooltip: '글 메뉴',
    icon: const Icon(Icons.more_vert_rounded, size: 20),
    onSelected: (a) => a == _PostAction.report ? onReport() : onToggleHidden(),
    itemBuilder: (_) => [
      const PopupMenuItem(value: _PostAction.report, child: Text('신고하기')),
      PopupMenuItem(
        value: _PostAction.toggleHidden,
        child: Text(hidden ? '다시 보이기' : '이 글 숨기기'),
      ),
    ],
  );
}

String _date(DateTime? d) => d == null
    ? ''
    : '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

class _TipCard extends StatelessWidget {
  final SeniorTip tip;
  final bool isDark;
  final Color color;
  final Widget menu;
  const _TipCard({
    required this.tip,
    required this.isDark,
    required this.color,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final meta = [
      tip.dept,
      if (tip.admissionYear != null) '${tip.admissionYear}학번',
      if (tip.college != null) '제${tip.college}대학',
      if (tip.doubleMajor != null) '복수전공 ${tip.doubleMajor}',
      if (tip.gpa != null) '학점 ${tip.gpa}',
      if (tip.outcome != null) tip.outcome!,
    ].join(' · ');
    return KnueCard(
      isDark: isDark,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showDetail(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tip.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    menu,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tip.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
                if (tip.doubleCourses != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '복수전공 과목: ${tip.doubleCourses}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  _date(tip.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tip.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(_date(tip.createdAt), style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              Text(tip.body, style: const TextStyle(fontSize: 15, height: 1.5)),
              if (tip.doubleCourses != null) ...[
                const SizedBox(height: 12),
                Text('복수전공 과목: ${tip.doubleCourses}'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgramCard extends StatelessWidget {
  final ExtraProgram item;
  final bool isDark;
  final Color color;
  final Widget menu;
  const _ProgramCard({
    required this.item,
    required this.isDark,
    required this.color,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    return KnueCard(
      isDark: isDark,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                KnueStatusChip(
                  label: item.category,
                  warm: false,
                  isDark: isDark,
                ),
                const Spacer(),
                Text(
                  _date(item.createdAt),
                  style: const TextStyle(fontSize: 11),
                ),
                menu,
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(item.body, style: const TextStyle(fontSize: 14, height: 1.45)),
            if (item.period != null) _kv('기간', item.period!),
            if (item.cost != null) _kv('비용', item.cost!),
            if (item.eligibility != null) _kv('지원 조건', item.eligibility!),
            if (item.link != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('관련 페이지 열기'),
                  onPressed: () => _openLink(context, item.link!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text('$k: $v', style: const TextStyle(fontSize: 13)),
  );
}

/// 공통 시트 틀: 제목·오류 문장·저장 버튼.
class _SheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> fields;
  final String? error;
  final bool saving;
  final Color color;
  final VoidCallback onSave;
  const _SheetFrame({
    required this.title,
    required this.fields,
    required this.error,
    required this.saving,
    required this.color,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            ...fields,
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: KnueTokens.accentForeground(color, isDark),
              ),
              onPressed: saving ? null : onSave,
              child: Text(saving ? '저장 중…' : '남기기'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TipForm extends StatefulWidget {
  final List<Dept> depts;
  final Color color;
  const _TipForm({required this.depts, required this.color});

  @override
  State<_TipForm> createState() => _TipFormState();
}

class _TipFormState extends State<_TipForm> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _year = TextEditingController();
  final _double = TextEditingController();
  final _courses = TextEditingController();
  final _gpa = TextEditingController();
  final _outcome = TextEditingController();
  String? _dept;
  int? _college;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _body, _year, _double, _courses, _gpa, _outcome]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final draft = SeniorTipDraft(
      title: _title.text,
      body: _body.text,
      dept: _dept ?? '',
      admissionYear: int.tryParse(_year.text.trim()),
      college: _college,
      doubleMajor: _double.text,
      doubleCourses: _courses.text,
      gpa: _gpa.text,
      outcome: _outcome.text,
    );
    final err = draft.validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final failed = await AcademicCommunityService.submitTip(draft);
    if (!mounted) return;
    if (failed != null) {
      setState(() {
        _saving = false;
        _error = failed;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: '선배 팁 남기기',
      color: widget.color,
      error: _error,
      saving: _saving,
      onSave: _save,
      fields: [
        DropdownButtonFormField<String>(
          initialValue: _dept,
          decoration: const InputDecoration(labelText: '학과 *'),
          items: [
            for (final d in widget.depts)
              DropdownMenuItem(value: d.name, child: Text(d.name)),
          ],
          onChanged: (v) => setState(() => _dept = v),
        ),
        TextField(
          controller: _title,
          maxLength: kTipTitleMax,
          decoration: const InputDecoration(labelText: '제목 *'),
        ),
        TextField(
          controller: _body,
          maxLength: kTipBodyMax,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: '내용 *',
            alignLabelWithHint: true,
          ),
        ),
        TextField(
          controller: _year,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '입학년도 (예: 2023)'),
        ),
        DropdownButtonFormField<int>(
          initialValue: _college,
          decoration: const InputDecoration(labelText: '대학'),
          items: const [
            DropdownMenuItem(value: 1, child: Text('제1대학')),
            DropdownMenuItem(value: 2, child: Text('제2대학')),
            DropdownMenuItem(value: 3, child: Text('제3대학')),
            DropdownMenuItem(value: 4, child: Text('제4대학')),
          ],
          onChanged: (v) => setState(() => _college = v),
        ),
        TextField(
          controller: _double,
          maxLength: kTipFieldMax,
          decoration: const InputDecoration(labelText: '복수전공 (학과 이름)'),
        ),
        TextField(
          controller: _courses,
          maxLength: kTipCoursesMax,
          maxLines: 2,
          decoration: const InputDecoration(labelText: '복수전공 과목 (기억나는 만큼)'),
        ),
        TextField(
          controller: _gpa,
          maxLength: kTipFieldMax,
          decoration: const InputDecoration(labelText: '지원 당시 학점 (예: 3.8)'),
        ),
        TextField(
          controller: _outcome,
          maxLength: kTipFieldMax,
          decoration: const InputDecoration(labelText: '결과 (예: 합격·탈락)'),
        ),
      ],
    );
  }
}

class _ProgramForm extends StatefulWidget {
  final Color color;
  const _ProgramForm({required this.color});

  @override
  State<_ProgramForm> createState() => _ProgramFormState();
}

class _ProgramFormState extends State<_ProgramForm> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _period = TextEditingController();
  final _cost = TextEditingController();
  final _eligibility = TextEditingController();
  final _link = TextEditingController();
  String? _category;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _body, _period, _cost, _eligibility, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final draft = ExtraProgramDraft(
      category: _category ?? '',
      title: _title.text,
      body: _body.text,
      period: _period.text,
      cost: _cost.text,
      eligibility: _eligibility.text,
      link: _link.text,
    );
    final err = draft.validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final failed = await AcademicCommunityService.submitProgram(draft);
    if (!mounted) return;
    if (failed != null) {
      setState(() {
        _saving = false;
        _error = failed;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: '비교과 정보 남기기',
      color: widget.color,
      error: _error,
      saving: _saving,
      onSave: _save,
      fields: [
        DropdownButtonFormField<String>(
          initialValue: _category,
          decoration: const InputDecoration(labelText: '분류 *'),
          items: [
            for (final c in kExtraCategories)
              DropdownMenuItem(value: c, child: Text(c)),
          ],
          onChanged: (v) => setState(() => _category = v),
        ),
        TextField(
          controller: _title,
          maxLength: kTipTitleMax,
          decoration: const InputDecoration(labelText: '프로그램 이름 *'),
        ),
        TextField(
          controller: _body,
          maxLength: kTipBodyMax,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: '내용 *',
            alignLabelWithHint: true,
          ),
        ),
        TextField(
          controller: _period,
          maxLength: kExtraFieldMax,
          decoration: const InputDecoration(labelText: '기간'),
        ),
        TextField(
          controller: _cost,
          maxLength: kExtraFieldMax,
          decoration: const InputDecoration(labelText: '비용'),
        ),
        TextField(
          controller: _eligibility,
          maxLength: kExtraEligibilityMax,
          decoration: const InputDecoration(labelText: '지원 조건'),
        ),
        TextField(
          controller: _link,
          maxLength: kExtraLinkMax,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: '관련 페이지 (https://…)'),
        ),
      ],
    );
  }
}

/// 학생이 올린 링크라 어디로 가는지 도메인을 먼저 보여 주고 묻는다. 형식이 틀렸거나
/// 열 앱이 없을 수도 있다 — 조용히 실패하지 않게 알린다.
Future<void> _openLink(BuildContext context, String link) async {
  final domain = externalLinkDomain(link);
  var opened = false;
  if (domain != null) {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('외부 페이지로 이동할까요?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              domain,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '학생이 올린 링크라 앱에서 확인한 주소가 아니에요. '
              '개인정보나 비밀번호를 넣을 때는 주소를 다시 확인해 주세요.',
              style: TextStyle(fontSize: 13.5, height: 1.45),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('열기'),
          ),
        ],
      ),
    );
    if (go != true) return;
    try {
      opened = await launchUrl(
        Uri.parse(link.trim()),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }
  if (!opened && context.mounted) showToast(context, '링크를 열 수 없어요');
}
