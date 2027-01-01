import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../academic_widgets.dart' show AcademicCard, AcademicIconBadge;
import '../../constants.dart';
import '../../legal_tips.dart' show keepKoreanWords;
import '../../ui_utils.dart';
import '../map/map3d_screen.dart' show map3dSupported;
import 'feature_guide.dart';

/// 설정 → 모든 기능 톺아보기. 내용은 [kFeatureGuide], 서버에서 받는 것은 없다.
class FeatureGuideScreen extends StatefulWidget {
  const FeatureGuideScreen({super.key});

  @override
  State<FeatureGuideScreen> createState() => _FeatureGuideScreenState();
}

class _FeatureGuideScreenState extends State<FeatureGuideScreen> {
  final _guide = guideFor(defaultTargetPlatform, map3d: map3dSupported);
  final _search = TextEditingController();
  String _query = '';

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
                    children: [
                      for (final (i, s) in found.indexed)
                        searching ? _result(s, isDark) : _section(s, i, isDark),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _section(GuideSection s, int index, bool isDark) => AcademicCard(
    padding: EdgeInsets.zero,
    child: ExpansionTile(
      key: PageStorageKey(s.title),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: KnueTokens.accentForeground(themeColor.value, isDark),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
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
        style: TextStyle(fontSize: 12, color: KnueTokens.caption(isDark)),
      ),
      children: [for (final e in s.items) _item(e, isDark)],
    ),
  );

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

  Widget _item(GuideItem e, bool isDark) {
    Text line(String s, TextStyle style) =>
        Text(keepKoreanWords(s), semanticsLabel: s, style: style);
    // 없으면 화면 읽기가 묶음 전체를 한 번에 읽는다.
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(
              e.title,
              TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 3),
            line(
              e.how,
              TextStyle(
                fontSize: 13,
                height: 1.5,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            if (e.note case final note?) ...[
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
    );
  }
}
