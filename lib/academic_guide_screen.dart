// 학사 길잡이: 졸업요건·내 학점 계산·알아 둘 것·규정 찾아보기.
//
// 자료는 에셋에서 바로 읽고, 열 때 하루 한 번 수집 사이트의 덮어쓰기를 본다
// (academic_store.dart). 학교 서버·Firestore에는 요청하지 않는다. 학교 공식
// 안내처럼 보이지 않게 맨 위에 늘 안내 문구를 두고, "졸업 가능" 같은 판정은
// 하지 않는다 — 판정은 포털 졸업 자가진단과 학과 사무실의 몫이다.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'academic_data.dart';
import 'academic_progress.dart';
import 'academic_store.dart';
import 'academic_widgets.dart';
import 'constants.dart' show themeColor;
import 'ui_utils.dart';

enum AcademicSection {
  requirements('졸업요건'),
  calculator('학점 계산'),
  topics('알아 둘 것'),
  regulations('규정');

  const AcademicSection(this.label);
  final String label;
}

class AcademicGuideScreen extends StatefulWidget {
  const AcademicGuideScreen({super.key, this.previewBundle});

  /// 있으면 에셋·원격을 건너뛴다(테스트·미리보기용).
  final AcademicBundle? previewBundle;

  @override
  State<AcademicGuideScreen> createState() => _AcademicGuideScreenState();
}

class _AcademicGuideScreenState extends State<AcademicGuideScreen> {
  AcademicBundle? _bundle;
  AcademicProfile? _profile;
  ProgressInput _input = const ProgressInput();
  bool _ready = false;
  AcademicSection _section = AcademicSection.requirements;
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
    final input = await AcademicRepository.readInput();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _input = input;
      _ready = true;
    });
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
      unawaited(AcademicRepository.saveInput(_input));
    }
    super.dispose();
  }

  void _onInput(ProgressInput i) {
    _input = i;
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 500),
      () => AcademicRepository.saveInput(_input),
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
                initial: current,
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
        return Scaffold(
          backgroundColor: KnueTokens.bg(isDark),
          appBar: AppBar(
            title: const Text('학사 길잡이'),
            backgroundColor: Colors.transparent,
            flexibleSpace: AppleAppBarFlexibleSpace(
              themeColor: color,
              isDark: isDark,
            ),
            iconTheme: IconThemeData(color: KnueTokens.onAccent(color)),
          ),
          body: _body(color, ink, isDark),
        );
      },
    );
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
          _Disclaimer(text: academicDisclaimer(_regsBasis(b))),
          AcademicProfileForm(
            requirements: b.requirements,
            initial: profile,
            onSave: _saveProfile,
          ),
        ],
      );
    }
    final year = b.requirements.years[profile.admissionYear]!;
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
      AcademicSection.requirements || AcademicSection.calculator => year.source,
      _ => _regsBasis(b),
    };
    final topics = [if (profile.transfer) kTransferTopic, ...b.topics.topics];

    return Column(
      children: [
        _Disclaimer(text: academicDisclaimer(basis)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Material(
            color: KnueTokens.surface(isDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: KnueTokens.hairline(isDark)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _editProfile(b, profile),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    Icon(Icons.school_rounded, size: 18, color: ink),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        [
                          '${profile.admissionYear % 100}학번 · ${dept.name}',
                          if (doubleDept != null) '복수전공 ${doubleDept.name}',
                          if (profile.transfer) '편입',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    Icon(
                      Icons.edit_rounded,
                      size: 16,
                      color: KnueTokens.caption(isDark),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
            AcademicSection.requirements => RequirementsView(
              year: year,
              dept: dept,
              doubleDept: doubleDept,
              regs: b.regulations,
              ink: ink,
              mail: mail,
            ),
            AcademicSection.calculator => CalculatorView(
              // 프로필이 바뀌면 입력 칸을 새로 만든다.
              key: ValueKey(
                'calc-${profile.admissionYear}-${dept.id}-${doubleDept?.id}',
              ),
              year: year,
              dept: dept,
              doubleDept: doubleDept,
              input: _input,
              onChanged: _onInput,
              regs: b.regulations,
              ink: ink,
              mail: mail,
            ),
            AcademicSection.topics => TopicsView(
              topics: topics,
              regs: b.regulations,
              ink: ink,
              mail: mail,
            ),
            AcademicSection.regulations => RegulationsView(
              regs: b.regulations,
              accent: color,
              mail: mail,
            ),
          },
        ),
      ],
    );
  }

  String _regsBasis(AcademicBundle b) => '학칙·학사 규정 (${b.regulations.asOf} 정리)';
}

class _Disclaimer extends StatelessWidget {
  final String text;
  const _Disclaimer({required this.text});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: KnueTokens.warm(isDark).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          height: 1.4,
          color: KnueTokens.caption(isDark),
        ),
      ),
    );
  }
}

/// 입학년도·학과·편입·복수전공 고르기.
class AcademicProfileForm extends StatefulWidget {
  final Requirements requirements;
  final AcademicProfile? initial;
  final ValueChanged<AcademicProfile> onSave;
  const AcademicProfileForm({
    super.key,
    required this.requirements,
    required this.initial,
    required this.onSave,
  });

  @override
  State<AcademicProfileForm> createState() => _AcademicProfileFormState();
}

class _AcademicProfileFormState extends State<AcademicProfileForm> {
  /// null = "2021 이전".
  late int? _year = widget.initial?.admissionYear ?? _years.last;
  late String _dept = widget.initial?.deptId ?? '';
  late bool _transfer = widget.initial?.transfer ?? false;
  late String? _double = widget.initial?.doubleDeptId;

  List<int> get _years => widget.requirements.years.keys.toList()..sort();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = KnueTokens.accentForeground(themeColor.value, isDark);
    final y = _year == null ? null : widget.requirements.years[_year];
    final mains =
        y?.departments.where((d) => d.selectable).toList() ?? const [];
    final doubles =
        y?.departments.where((d) => d.id != _dept).toList() ?? const [];
    final dept = mains.any((d) => d.id == _dept) ? _dept : null;
    final dbl = doubles.any((d) => d.id == _double) ? _double : null;
    final label = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: KnueTokens.caption(isDark),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '내 학적 정보',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            '입학년도마다 졸업요건이 달라요. 이 기기에만 저장돼요.',
            style: TextStyle(fontSize: 13, color: KnueTokens.caption(isDark)),
          ),
          const SizedBox(height: 16),
          Text('입학년도', style: label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final yr in _years.reversed)
                ChoiceChip(
                  label: Text('$yr'),
                  selected: _year == yr,
                  onSelected: (_) => setState(() => _year = yr),
                ),
              ChoiceChip(
                label: const Text('2021 이전'),
                selected: _year == null,
                onSelected: (_) => setState(() => _year = null),
              ),
            ],
          ),
          if (y == null) ...[
            const SizedBox(height: 16),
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
                    '2021학년도 이전 입학생의 교육과정 자료는 아직 넣지 못했어요. '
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
                          academicMailUri('자료 요청', dept: '2021 이전'),
                        );
                      } catch (_) {}
                    },
                    child: Text('메일로 알려 주기', style: TextStyle(color: ink)),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            Text('학과(주전공)', style: label),
            DropdownButton<String>(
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
            const SizedBox(height: 12),
            Text('복수전공', style: label),
            DropdownButton<String?>(
              isExpanded: true,
              value: dbl,
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('없음')),
                for (final d in doubles)
                  DropdownMenuItem<String?>(value: d.id, child: Text(d.name)),
              ],
              onChanged: (v) => setState(() => _double = v),
            ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('편입생이에요'),
                value: _transfer,
                activeThumbColor: ink,
                onChanged: (v) => setState(() => _transfer = v),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: themeColor.value,
                ),
                onPressed: dept == null
                    ? null
                    : () => widget.onSave(
                        AcademicProfile(
                          admissionYear: _year!,
                          deptId: dept,
                          transfer: _transfer,
                          doubleDeptId: dbl,
                        ),
                      ),
                child: Text(
                  '저장',
                  style: TextStyle(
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
