import 'package:flutter/material.dart';

import '../../bus_last_bus.dart';
import '../../ui_utils.dart';

/// 빨강은 "곧 떠난다"에만 — 시간표 탭의 남은 시간 알약과 같은 색.
Color _urgent(bool isDark) =>
    isDark ? const Color(0xFFF87171) : const Color(0xFFC81E1E);

Color _ink(bool isDark) => isDark ? Colors.white : const Color(0xFF1C1C1E);

/// 시간표 탭의 '막차' 표시. KnueStatusChip의 앰버는 다음 차 카드의 파란 바탕 위에서
/// 흐려 보여서 불투명한 바탕과 진한 글씨를 쓴다.
class LastBusChip extends StatelessWidget {
  final bool isDark;

  const LastBusChip({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF4A3508) : const Color(0xFFFDECC8),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '막차',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: isDark ? KnueTokens.warmDark : const Color(0xFF8A4B08),
        ),
      ),
    );
  }
}

/// 노선·출발지·시각 한 줄. [trailing](남은 시간이나 알람 종)은 시각 오른쪽에,
/// [trailingBelow]면 시각 아래에 둔다 — "1시간 10분 뒤"처럼 길어질 때.
class _BusRow extends StatelessWidget {
  final BusDeparture bus;
  final bool isDark;
  final bool divider;
  final bool muted;
  final String? sub;
  final Widget trailing;
  final bool trailingBelow;

  const _BusRow({
    required this.bus,
    required this.isDark,
    required this.divider,
    required this.trailing,
    this.trailingBelow = false,
    this.muted = false,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final caption = KnueTokens.caption(isDark);
    final ink = muted ? caption : _ink(isDark);
    final time = Text(
      bus.time,
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        fontFeatures: KnueTokens.tabularFigures,
        color: ink,
      ),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: divider
          ? BoxDecoration(
              border: Border(
                top: BorderSide(color: KnueTokens.hairline(isDark)),
              ),
            )
          : null,
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 38),
            child: Text(
              bus.line.route,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bus.line.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: sub == null ? FontWeight.w500 : FontWeight.w600,
                    color: sub == null ? caption : ink,
                  ),
                ),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      sub!,
                      style: TextStyle(fontSize: 12.5, color: caption),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (trailingBelow)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [time, trailing],
            )
          else ...[time, const SizedBox(width: 8), trailing],
        ],
      ),
    );
  }
}

/// "7분 뒤". 가장 먼저 떠나는 차만 [urgent]로 빨갛게 한다.
class _Eta extends StatelessWidget {
  final int minutes;
  final bool urgent;
  final bool isDark;

  const _Eta({
    required this.minutes,
    required this.isDark,
    this.urgent = false,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 52),
      child: Text(
        busEtaText(minutes),
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          fontFeatures: KnueTokens.tabularFigures,
          color: urgent ? _urgent(isDark) : KnueTokens.caption(isDark),
        ),
      ),
    );
  }
}

/// 실시간 탭 맨 위 '오늘 막차'. 보일 때인지는 부르는 쪽이 [showLastBusCard]로 본다.
class LastBusCard extends StatefulWidget {
  final DateTime now;
  final bool isDark;
  final Color accent;

  const LastBusCard({
    super.key,
    required this.now,
    required this.isDark,
    required this.accent,
  });

  @override
  State<LastBusCard> createState() => _LastBusCardState();
}

class _LastBusCardState extends State<LastBusCard> {
  /// 사용자가 고른 방향. 고르기 전에는 [defaultLastBusWay]를 따른다.
  BusWay? _picked;

  Widget _segment(BusWay way, BusWay selected, String label) {
    final on = way == selected;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (on) return;
            KnueHaptics.selection();
            setState(() => _picked = way);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? widget.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: on
                    ? KnueTokens.onAccent(widget.accent)
                    : KnueTokens.caption(widget.isDark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final way = _picked ?? defaultLastBusWay(widget.now);
    final buses = lastBusesOf(way, widget.now);
    final soonest = buses.indexWhere((b) => !b.departed);
    return KnueCard(
      isDark: isDark,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.nightlight_round,
                size: 18,
                color: KnueTokens.warm(isDark),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '오늘 막차',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: _ink(isDark),
                  ),
                ),
              ),
              Text(
                '시간표 기준',
                style: TextStyle(
                  fontSize: 12,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: KnueTokens.hairline(isDark).withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                _segment(BusWay.toSchool, way, '학교로 들어오기'),
                _segment(BusWay.fromSchool, way, '학교에서 나가기'),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (final (i, b) in buses.indexed)
            _BusRow(
              bus: b,
              isDark: isDark,
              divider: i > 0,
              muted: b.departed,
              sub: b.viaText,
              trailingBelow: true,
              trailing: _Eta(
                minutes: b.minutesLeft,
                isDark: isDark,
                urgent: i == soonest,
              ),
            ),
        ],
      ),
    );
  }
}

/// 시간표 탭의 '아직 남은 다른 막차'.
class OtherLastBusesCard extends StatelessWidget {
  final List<BusDeparture> buses;
  final bool isDark;

  const OtherLastBusesCard({
    super.key,
    required this.buses,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return KnueCard(
      isDark: isDark,
      radius: 20,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '아직 남은 다른 막차',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: _ink(isDark),
            ),
          ),
          const SizedBox(height: 4),
          for (final (i, b) in buses.indexed)
            _BusRow(
              bus: b,
              isDark: isDark,
              divider: i > 0,
              trailing: _Eta(minutes: b.minutesLeft, isDark: isDark),
            ),
        ],
      ),
    );
  }
}

/// 실시간 탭에 오는 버스가 없을 때. "다시 확인해 주세요" 대신 다음에 탈 차를 보여 준다.
class BusIdleSection extends StatelessWidget {
  final BusIdlePlan plan;
  final bool isDark;
  final Color accent;
  final VoidCallback onOpenTimetable;

  /// 첫차 줄의 종. 다음 차(낮)에는 종이 없다 — 시간표 탭에서 맞춘다.
  final ValueChanged<BusDeparture> onTapAlarm;
  final bool Function(BusDeparture) hasAlarm;

  const BusIdleSection({
    super.key,
    required this.plan,
    required this.isDark,
    required this.accent,
    required this.onOpenTimetable,
    required this.onTapAlarm,
    required this.hasAlarm,
  });

  @override
  Widget build(BuildContext context) {
    final caption = KnueTokens.caption(isDark);
    final fg = KnueTokens.accentForeground(accent, isDark);
    final between = plan.phase == BusIdlePhase.between;
    final first = plan.buses.first;
    final (title, body, listTitle) = switch (plan.phase) {
      BusIdlePhase.between => (
          '지금 오고 있는 버스가 없어요',
          first.minutesLeft == 0
              ? '${first.line.route}번이 지금 출발할 시간이에요.'
              : '가장 빠른 차는 ${busEtaText(first.minutesLeft)} ${first.line.route}번이에요.',
          '학교에서 나가는 다음 버스',
        ),
      BusIdlePhase.ended => (
          '오늘 나가는 버스는 끝났어요',
          '내일 첫차는 ${first.time}에 출발하는 ${first.line.route}번이에요.',
          '학교에서 나가는 내일 첫차',
        ),
      BusIdlePhase.beforeFirst => (
          '아직 첫차 전이에요',
          '첫차는 ${first.time}에 출발하는 ${first.line.route}번이에요.',
          '학교에서 나가는 오늘 첫차',
        ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: between
                      ? fg.withValues(alpha: isDark ? 0.2 : 0.12)
                      : KnueTokens.warm(isDark).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  between
                      ? Icons.directions_bus_filled_outlined
                      : Icons.nightlight_round,
                  size: 25,
                  color: between ? fg : KnueTokens.warm(isDark),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: _ink(isDark),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(body, style: TextStyle(fontSize: 13.5, color: caption)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          KnueCard(
            isDark: isDark,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        listTitle,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: _ink(isDark),
                        ),
                      ),
                    ),
                    Text(
                      '시간표 기준',
                      style: TextStyle(fontSize: 12, color: caption),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final (i, b) in plan.buses.indexed)
                  _BusRow(
                    bus: b,
                    isDark: isDark,
                    divider: i > 0,
                    trailing: between
                        ? _Eta(
                            minutes: b.minutesLeft,
                            isDark: isDark,
                            urgent: i == 0,
                          )
                        : IconButton(
                            tooltip: '${b.line.route}번 ${b.time} 알람',
                            onPressed: () => onTapAlarm(b),
                            iconSize: 20,
                            // 종을 카드 오른쪽 선에 맞추고 누르는 자리는 왼쪽으로 넓힌다.
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerRight,
                            color: hasAlarm(b) ? KnueTokens.warm(isDark) : caption,
                            icon: Icon(
                              hasAlarm(b)
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                            ),
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onOpenTimetable,
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: KnueTokens.onAccent(accent),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
              ),
            ),
            child: const Text(
              '시간표 전체 보기',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
