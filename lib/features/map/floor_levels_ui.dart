import 'package:flutter/material.dart';

import '../../ui_utils.dart' show KnueTokens;
import 'building_levels.dart';
import 'floor_focus.dart' show kFloorFocusColor;
import 'sky_bridges.dart' show SkyBridgeLink;

// 건물 층 보기의 화면 조각: 지도 왼쪽의 층 줄과 아래의 층 카드.
// 상태는 없다 — 무엇이 골라졌는지는 지도 화면(HousingScreen)이 갖는다.

BoxDecoration _panel(bool isDark, double radius) => BoxDecoration(
  color: isDark
      ? const Color(0xFF1C1C1E).withValues(alpha: 0.96)
      : Colors.white.withValues(alpha: 0.98),
  borderRadius: BorderRadius.circular(radius),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
      blurRadius: 18,
      offset: const Offset(0, 5),
    ),
  ],
  border: Border.all(
    color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.08),
    width: 0.8,
  ),
);

/// 층 선택 줄. 위층이 위. 자리가 모자라면 안에서 스크롤하고, 고른 칸이 줄 밖에
/// 있으면 그 칸이 보이게 옮긴다.
class FloorRail extends StatefulWidget {
  final BuildingLevels levels;

  /// 골라진 층 번호. 없으면 null.
  final int? selected;
  final ValueChanged<int> onTap;
  final bool isDark;

  /// 구름다리가 나가는 층 — 칸 오른쪽 위에 점을 찍는다.
  final Set<int> bridged;

  const FloorRail({
    super.key,
    required this.levels,
    required this.selected,
    required this.onTap,
    required this.isDark,
    this.bridged = const {},
  });

  static const double width = 44, cell = 38;

  @override
  State<FloorRail> createState() => _FloorRailState();
}

class _FloorRailState extends State<FloorRail> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(FloorRail old) {
    super.didUpdateWidget(old);
    // 층 목록 객체는 화면이 build마다 새로 만든다 — 내용(층수)으로 비교한다.
    if (old.selected != widget.selected ||
        old.levels.above != widget.levels.above ||
        old.levels.below != widget.levels.below) {
      _revealSelected();
    }
  }

  /// 고른 칸이 줄 밖에 있을 때만 옮긴다 — 보이는 칸을 눌렀는데 줄이 움직이면
  /// 다음에 누를 칸이 손 밑에서 달아난다.
  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final i = widget.levels.levels.indexWhere(
        (l) => l.number == widget.selected,
      );
      if (i < 0) return;
      final pos = _scroll.position;
      final top = i * FloorRail.cell;
      if (top >= pos.pixels &&
          top + FloorRail.cell <= pos.pixels + pos.viewportDimension) {
        return;
      }
      _scroll.jumpTo(
        (top - (pos.viewportDimension - FloorRail.cell) / 2).clamp(
          0.0,
          pos.maxScrollExtent,
        ),
      );
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const width = FloorRail.width, cell = FloorRail.cell;
    final isDark = widget.isDark;
    final levels = widget.levels;
    return Container(
      width: width,
      decoration: _panel(isDark, 13),
      clipBehavior: Clip.antiAlias,
      // 물결이 색 상자에 가리지 않게.
      child: Material(
        type: MaterialType.transparency,
        child: ListView.builder(
          controller: _scroll,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemExtent: cell,
          itemCount: levels.levels.length,
          itemBuilder: (context, i) {
            final level = levels.levels[i];
            final on = level.number == widget.selected;
            final bridged = widget.bridged.contains(level.number);
            return Semantics(
              button: true,
              selected: on,
              label: bridged ? '${level.label}, 구름다리' : level.label,
              // 칸 글자('B1')는 낭독에서 빼고 층 이름으로 읽힌다. 안쪽을 빼면 누르기도
              // 같이 빠지므로 여기서 다시 단다.
              excludeSemantics: true,
              onTap: () => widget.onTap(level.number),
              child: InkWell(
                onTap: () => widget.onTap(level.number),
                child: Center(
                  child: Container(
                    width: width - 8,
                    height: cell - 8,
                    alignment: Alignment.center,
                    decoration: on
                        ? BoxDecoration(
                            color: kFloorFocusColor,
                            borderRadius: BorderRadius.circular(9),
                          )
                        : null,
                    // 칸 전체를 채워야 점이 칸 모서리에 간다(글자 크기에 맞춰지면 숫자를 덮는다).
                    child: Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: Text(
                            level.short,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: on
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              fontFeatures: KnueTokens.tabularFigures,
                              color: on
                                  ? Colors.white
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                        ),
                        if (bridged)
                          Positioned(
                            top: 3,
                            right: 3,
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: on ? Colors.white : kFloorFocusColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 고른 층의 호실 목록 카드.
class FloorLevelCard extends StatefulWidget {
  final String buildingName;
  final Level level;

  /// 강의실 검색에서 찾던 호실([LevelSection.rooms]의 글자 그대로). 강조하고 그 줄까지 스크롤한다.
  final String? highlightRoom;
  final VoidCallback onClose;
  final VoidCallback onOpenBuilding;
  final bool isDark;
  final double maxHeight;

  /// 이 층에서 구름다리로 건너갈 수 있는 곳. 누르면 [onTapLink].
  final List<SkyBridgeLink> links;
  final ValueChanged<SkyBridgeLink>? onTapLink;

  const FloorLevelCard({
    super.key,
    required this.buildingName,
    required this.level,
    required this.onClose,
    required this.onOpenBuilding,
    required this.isDark,
    required this.maxHeight,
    this.highlightRoom,
    this.links = const [],
    this.onTapLink,
  });

  @override
  State<FloorLevelCard> createState() => _FloorLevelCardState();
}

class _FloorLevelCardState extends State<FloorLevelCard> {
  final _highlightKey = GlobalKey();

  /// '구름다리로 이어져요 · 종합교육관 1층 ›' 한 줄. 누르면 그 건물·층으로 간다.
  Widget _linkRow(SkyBridgeLink l, bool isDark) {
    final accent = isDark ? const Color(0xFF4DB6AC) : kFloorFocusColor;
    final target =
        '${l.building} ${l.level > 0 ? '${l.level}층' : '지하 ${-l.level}층'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      child: Material(
        color: kFloorFocusColor.withValues(alpha: isDark ? 0.22 : 0.09),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onTapLink == null ? null : () => widget.onTapLink!(l),
          child: ConstrainedBox(
            // 누르는 칸은 44 이상.
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(Icons.sync_alt_rounded, size: 18, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    '구름다리',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      target,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20, color: accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _revealHighlight();
  }

  @override
  void didUpdateWidget(FloorLevelCard old) {
    super.didUpdateWidget(old);
    if (old.level.number != widget.level.number ||
        old.buildingName != widget.buildingName ||
        old.highlightRoom != widget.highlightRoom) {
      _revealHighlight();
    }
  }

  void _revealHighlight() {
    if (widget.highlightRoom == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _highlightKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.3);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final level = widget.level;
    final ink = isDark ? Colors.white : Colors.black87;
    var highlighted = false;

    Widget room(String text) {
      // 같은 글자의 호실이 둘이면 첫 줄만 강조한다(키가 겹치면 안 된다).
      final on = !highlighted && text == widget.highlightRoom;
      if (on) highlighted = true;
      return Container(
        key: on ? _highlightKey : null,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: on
            ? BoxDecoration(
                color: kFloorFocusColor.withValues(alpha: isDark ? 0.28 : 0.12),
                borderRadius: BorderRadius.circular(8),
              )
            : null,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
            color: ink,
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        decoration: _panel(isDark, 20),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              // 오른쪽은 44px 버튼이 여백을 대신한다.
              padding: const EdgeInsets.only(left: 16, right: 4, top: 2),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: kFloorFocusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${widget.buildingName} ${level.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: widget.onClose,
                    tooltip: '층 보기 닫기',
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: KnueTokens.caption(isDark),
                    ),
                  ),
                ],
              ),
            ),
            for (final l in widget.links) _linkRow(l, isDark),
            Flexible(
              child: level.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Text(
                        '이 층의 호실 정보가 아직 없어요',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: KnueTokens.caption(isDark),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      // 다른 층이면 목록을 새로 만들어 맨 위에서 시작한다. build 중에
                      // 스크롤을 되돌리면(jumpTo) 스크롤 알림을 듣는 AppBar가 죽는다.
                      key: ValueKey('${widget.buildingName}|${level.number}'),
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final s in level.sections) ...[
                            if (s.name != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  2,
                                ),
                                child: Text(
                                  s.name!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? const Color(0xFF4DB6AC)
                                        : kFloorFocusColor,
                                  ),
                                ),
                              ),
                            for (final r in s.rooms) room(r),
                          ],
                        ],
                      ),
                    ),
            ),
            Divider(height: 1, color: KnueTokens.hairline(isDark)),
            TextButton(
              onPressed: widget.onOpenBuilding,
              style: TextButton.styleFrom(
                foregroundColor: isDark
                    ? const Color(0xFF4DB6AC)
                    : kFloorFocusColor,
                minimumSize: const Size.fromHeight(44),
                shape: const RoundedRectangleBorder(),
              ),
              child: const Text(
                '건물 안내 보기',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
