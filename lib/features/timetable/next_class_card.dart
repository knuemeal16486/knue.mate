// 홈 "다음 수업" 카드. 누르면 지도에서 그 건물·층을 연다.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../academic_calendar.dart' show CalendarCache, academicYearOf, isVacationOn;
import '../../ui_utils.dart';
import 'timetable_logic.dart';
import 'timetable_model.dart';
import 'timetable_screen.dart';
import 'timetable_store.dart';

class NextClassCard extends StatefulWidget {
  final Color accent;
  final bool isDark;

  /// 미리보기·테스트용 지금 시각. 없으면 실제 시각.
  final DateTime? now;
  const NextClassCard({super.key, required this.accent, required this.isDark, this.now});

  @override
  State<NextClassCard> createState() => _NextClassCardState();
}

class _NextClassCardState extends State<NextClassCard> {
  Timer? _tick;
  bool _vacation = false;

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    TimetableStore.load();
    _loadVacation();
    // "N분 남음"이 1분마다 바뀐다. 홈 탭을 떠나면 화면이 dispose되며 같이 멈춘다.
    if (widget.now == null) {
      _tick = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  /// 기기에 저장된 학사일정만 읽는다 — 새 요청 없음.
  Future<void> _loadVacation() async {
    final now = _now;
    try {
      final year = await CalendarCache.load(academicYearOf(now.year, now.month));
      if (mounted) setState(() => _vacation = isVacationOn(year?.events ?? const [], now));
    } catch (_) {}
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _openTimetable() =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TimetableScreen()));

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<TimetableCourse>>(
      valueListenable: TimetableStore.courses,
      builder: (context, courses, _) => ValueListenableBuilder<bool>(
        valueListenable: TimetableStore.hintDismissed,
        builder: (context, dismissed, _) {
          // 안내는 방학에도 보인다 — 신입생은 2월(겨울방학)에 앱을 깔고 시간표를 넣는다.
          if (courses.isEmpty) return dismissed ? const SizedBox.shrink() : _hint();
          if (_vacation) return const SizedBox.shrink();
          final n = nextClass(courses, _now);
          if (n == null) return const SizedBox.shrink();
          return _card(n);
        },
      ),
    );
  }

  Widget _section(Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      KnueSectionHeader(
        title: '다음 수업',
        actionText: '시간표',
        actionColor: widget.accent,
        onAction: _openTimetable,
      ),
      child,
      const SizedBox(height: 22),
    ],
  );

  Widget _hint() {
    final isDark = widget.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: KnueCard(
        isDark: isDark,
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            key: const ValueKey('next-class-hint'),
            leading: Icon(Icons.calendar_view_week_rounded, color: widget.accent),
            title: const Text('수업을 넣어 두면 다음 수업과 강의실을 알려 드려요', style: TextStyle(fontSize: 14)),
            trailing: IconButton(
              tooltip: '닫기',
              icon: Icon(Icons.close_rounded, size: 18, color: KnueTokens.caption(isDark)),
              onPressed: TimetableStore.dismissHint,
            ),
            onTap: _openTimetable,
          ),
        ),
      ),
    );
  }

  Widget _card(NextClass n) {
    final isDark = widget.isDark;
    final color = courseColor(n.course.colorIndex, isDark);
    final when = nextClassWhen(n, _now);
    final soon = n.ongoing || when.contains('분 뒤');
    final place = slotPlace(n.slot);
    final hasMap = n.slot.buildingName != null;
    return _section(
      KnueCard(
        isDark: isDark,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const ValueKey('next-class-card'),
            borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
            onTap: () {
              if (!hasMap || !openSlotOnMap(context, n.slot)) _openTimetable();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 48,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          when,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: soon ? KnueTokens.warm(isDark) : KnueTokens.caption(isDark),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          n.course.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        if (place.isNotEmpty)
                          Text(
                            place,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: KnueTokens.caption(isDark)),
                          ),
                      ],
                    ),
                  ),
                  if (hasMap) Icon(Icons.map_rounded, color: widget.accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
