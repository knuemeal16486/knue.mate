import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../academic_widgets.dart' show AcademicCard, AcademicIconBadge;
import '../../constants.dart';
import '../../legal_tips.dart' show keepKoreanWords;
import '../../ui_utils.dart';
import '../map/map3d_screen.dart' show map3dSupported;
import 'feature_guide.dart';
import 'guide_tour_host.dart';

/// 지금 이 기기에서 볼 수 있는 것.
List<GuideSection> guideHere() =>
    guideFor(defaultTargetPlatform, map3d: map3dSupported);

/// 설정 → 모든 기능 톺아보기. 내용은 [kFeatureGuide], 서버에서 받는 것은 없다.
/// 묶음을 누르면 그 안의 기능을 차례로 다, '해보기'를 누르면 그것만 그 화면으로 가서
/// 직접 해본다([GuideTourHost]).
class FeatureGuideScreen extends StatefulWidget {
  const FeatureGuideScreen({super.key, this.back});

  /// 해보고 돌아온 것. 그 묶음을 펼치고 그 줄까지 내려 둔다.
  final GuideItem? back;

  @override
  State<FeatureGuideScreen> createState() => _FeatureGuideScreenState();
}

class _FeatureGuideScreenState extends State<FeatureGuideScreen> {
  final _guide = guideHere();
  final _search = TextEditingController();
  final _backRow = GlobalKey();

  /// 펼쳐 둔 묶음의 제목.
  late final _open = {
    for (final s in _guide)
      if (s.items.any((e) => e.title == widget.back?.title)) s.title,
  };
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _backRow.currentContext;
      if (row != null) Scrollable.ensureVisible(row, alignment: 0.3);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = themeColor.value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final searching = _query.trim().isNotEmpty;
    final found = searchGuide(_guide, _query);
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: AppBar(
        title: const Text('모든 기능 톺아보기'),
        backgroundColor: Colors.transparent,
        flexibleSpace: AppleAppBarFlexibleSpace(
          themeColor: color,
          isDark: isDark,
        ),
        iconTheme: IconThemeData(color: KnueTokens.onAccent(color)),
      ),
      body: Column(
        children: [
          KnueSearchBar(
            controller: _search,
            query: _query,
            hintText: '알람, 위젯처럼 찾아보세요',
            onChanged: (v) => setState(() => _query = v),
            accentColor: color,
            isDark: isDark,
          ),
          Expanded(
            child: found.isEmpty
                ? SingleChildScrollView(
                    child: KnueEmptyState(
                      icon: Icons.search_off_rounded,
                      title: '찾는 기능이 없어요',
                      isDark: isDark,
                    ),
                  )
                : ListView(
                    // 낱말이 바뀌면 맨 위부터, 찾다가 돌아오면 보던 자리에서 잇는다.
                    key: searching
                        ? ValueKey(_query.trim())
                        : const PageStorageKey('guide'),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    // 돌아온 줄이 화면 밖이어도 만들어 둬야 찾아갈 수 있다.
                    cacheExtent: widget.back == null ? null : 4000,
                    children: [
                      if (!searching) _intro(color, isDark),
                      for (final (i, s) in found.indexed)
                        searching ? _result(s, isDark) : _section(s, i, isDark),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _try(GuideItem e) => GuideTourHost.hostKey.currentState?.start(e);

  void _tryAll(GuideSection s) =>
      GuideTourHost.hostKey.currentState?.startAll(s);

  Widget _intro(Color color, bool isDark) => AcademicCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AcademicIconBadge(
              icon: Icons.water_drop_rounded,
              color: KnueTokens.accentForeground(color, isDark),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                keepKoreanWords(
                  '묶음을 누르면 그 안의 기능을 차례로 다 해봐요. 그 화면으로 데려가서 누를 곳에 물결을 띄워 줘요.',
                ),
                semanticsLabel:
                    '묶음을 누르면 그 안의 기능을 차례로 다 해봐요. 그 화면으로 데려가서 누를 곳에 물결을 띄워 줘요.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: KnueTokens.onAccent(color),
          ),
          onPressed: () => _tryAll(_guide.first),
          child: const Text('처음부터 해보기'),
        ),
      ],
    ),
  );

  Widget _section(GuideSection s, int index, bool isDark) {
    final open = _open.contains(s.title);
    final color = KnueTokens.accentForeground(themeColor.value, isDark);
    return AcademicCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ListTile(
                  onTap: () => _tryAll(s),
                  contentPadding: const EdgeInsets.fromLTRB(14, 2, 0, 2),
                  leading: AcademicIconBadge(
                    icon: s.icon,
                    color: KnueTokens.inkAt(index, isDark),
                  ),
                  title: Text(
                    s.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                    ),
                  ),
                  subtitle: Text(
                    '${s.items.length}가지 · ${s.items.take(3).map((e) => e.title).join(', ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                  trailing: Icon(
                    Icons.play_circle_rounded,
                    color: color,
                    semanticLabel: '차례로 해보기',
                  ),
                ),
              ),
              IconButton(
                tooltip: '${s.title} ${open ? '접기' : '펼치기'}',
                onPressed: () => setState(
                  () => open ? _open.remove(s.title) : _open.add(s.title),
                ),
                icon: AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: KnueTokens.caption(isDark),
                  ),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (open)
                  for (final e in s.items) _item(e, isDark, brief: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _result(GuideSection s, bool isDark) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KnueSectionHeader(title: s.title),
        KnueCard(
          isDark: isDark,
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final e in s.items) _item(e, isDark)],
          ),
        ),
      ],
    ),
  );

  /// [brief]면 해볼 수 있는 것은 첫 문장만 보여 준다. 나머지는 해보고 나면 나온다.
  Widget _item(GuideItem e, bool isDark, {bool brief = false}) {
    final color = KnueTokens.accentForeground(themeColor.value, isDark);
    final canTry =
        tourOf(e, still: MediaQuery.disableAnimationsOf(context)) != null;
    final short = brief && canTry;
    Text line(String s, TextStyle style) =>
        Text(keepKoreanWords(s), semanticsLabel: s, style: style);
    // container가 없으면 화면 읽기가 묶음 전체를 한 번에 읽는다.
    return Semantics(
      key: e.title == widget.back?.title ? _backRow : null,
      container: true,
      button: canTry,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: canTry ? () => _try(e) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: line(
                        e.title,
                        TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1C1C1E),
                        ),
                      ),
                    ),
                    if (canTry)
                      Container(
                        margin: const EdgeInsets.only(left: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: isDark ? 0.18 : 0.11),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '해보기',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                line(
                  short ? e.how.split(RegExp(r'(?<=[.!?]) ')).first : e.how,
                  TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                if (e.note case final note? when !short) ...[
                  const SizedBox(height: 3),
                  line(
                    note,
                    TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
