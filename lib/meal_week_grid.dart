// 주간 식단 표(2026-12-13). 행은 요일(월~일/금), 열은 운영하는 끼니만.
// 데이터는 캐시·Firestore·학교 API를 주 단위로 한 번에 채워 쓴다.

import 'package:flutter/material.dart';

import 'constants.dart';
import 'meal_api.dart' show dietMondayOf;
import 'meal_favorites.dart' show menusOf;
import 'ui_utils.dart' show KnueTokens;

/// 하루치 한 줄: 날짜와 끼니별 메뉴. 운영 안 하는 끼니는 키가 없다.
class MealWeekRow {
  final DateTime date;
  final Map<MealType, List<String>> meals;
  const MealWeekRow({required this.date, required this.meals});
}

/// 주간 식단 로드 결과. [failed]는 네트워크에서 받지 못했고 받아 둔 것도 없을 때 true.
class MealWeekLoadResult {
  final List<MealWeekRow> rows;
  final bool failed;
  const MealWeekLoadResult({required this.rows, this.failed = false});
}

const _weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];

/// 해당 식당에서 운영하는 끼니 목록(미운영 끼니 열을 표에서 빼기 위함).
List<MealType> visibleMealTypesFor(MealSource source) => [
  for (final t in MealType.values)
    if (mealTimeRangeFor(t, source) != null) t,
];

/// 표에 보여 줄 요일 행 목록.
/// 교직원식당(`MealSource.b`)은 평일만 운영하므로 메뉴가 비어 있는 토·일 행을 뺀다.
List<MealWeekRow> visibleWeekRows(List<MealWeekRow> rows, MealSource source) {
  if (source != MealSource.b) return rows;
  return [
    for (final r in rows)
      if (r.date.weekday <= DateTime.friday ||
          r.meals.values.any((list) => list.isNotEmpty))
        r,
  ];
}

/// 주간 범위 라벨 (예: `12.14(월) ~ 12.20(일)`).
String weekRangeLabel(DateTime weekMonday) {
  final start = dietMondayOf(weekMonday);
  final end = start.add(const Duration(days: 6));
  return '${start.month}.${start.day}(월) ~ ${end.month}.${end.day}(일)';
}

/// 오늘 기준 주간 오프셋 배지 (`이번 주`, `지난주`, `다음 주`, `N주 전/후`).
String weekOffsetBadge(DateTime weekMonday, DateTime today) {
  final targetMon = dietMondayOf(weekMonday);
  final currentMon = dietMondayOf(today);
  final weeks = targetMon.difference(currentMon).inDays ~/ 7;
  if (weeks == 0) return '이번 주';
  if (weeks == -1) return '지난주';
  if (weeks == 1) return '다음 주';
  return weeks < 0 ? '${-weeks}주 전' : '$weeks주 후';
}

/// 식단이 없는 주에 보일 글. 앞으로 올 주와 지난 주는 이유가 다르다.
({String title, String body}) emptyWeekText(
  DateTime weekMonday,
  DateTime today,
) {
  final badge = weekOffsetBadge(weekMonday, today);
  if (dietMondayOf(weekMonday).isBefore(dietMondayOf(today))) {
    return (title: '$badge 식단이 없어요', body: '불러온 식단이 없는 주예요.');
  }
  return (title: '$badge 식단은 아직 없어요', body: '학교가 식단을 올리면 여기에 보여요.');
}

/// 기기에 받아 둔 식단만 보고 그 주에 메뉴가 있는지. 학교·Firestore에 묻지 않는다 —
/// 빈 주를 볼 때마다 다른 식당·다른 주까지 새로 받으면 학교 요청이 는다.
Future<bool> cachedWeekHasMenu(MealSource source, DateTime weekDate) async {
  final monday = dietMondayOf(weekDate);
  for (var i = 0; i < 7; i++) {
    final date = DateTime(monday.year, monday.month, monday.day + i);
    final raw = (await MealCache.load(date, source))?['meals'];
    if (raw is! Map) continue;
    final day = Map<String, dynamic>.from(raw);
    if (visibleMealTypesFor(source).any((t) => menusOf(day, t).isNotEmpty)) {
      return true;
    }
  }
  return false;
}

/// 식단이 없는 주의 빈 화면. [actions]는 실제로 식단이 있는 곳만 넣는다.
class MealWeekEmpty extends StatelessWidget {
  final DateTime weekMonday;
  final DateTime today;
  final Color color;
  final List<(String, VoidCallback)> actions;

  const MealWeekEmpty({
    super.key,
    required this.weekMonday,
    required this.today,
    required this.color,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = KnueTokens.accentForeground(color, isDark);
    final text = emptyWeekText(weekMonday, today);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const size = Size.fromHeight(46);
    const label = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: fg.withValues(alpha: isDark ? 0.2 : 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.calendar_today_rounded, size: 25, color: fg),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            text.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            text.body,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: KnueTokens.caption(isDark)),
          ),
          for (final (i, (title, onTap)) in actions.indexed) ...[
            SizedBox(height: i == 0 ? 18 : 8),
            if (i == 0)
              FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: KnueTokens.onAccent(color),
                  minimumSize: size,
                  shape: shape,
                ),
                child: Text(title, style: label),
              )
            else
              OutlinedButton(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? Colors.white : Colors.black87,
                  side: BorderSide(color: KnueTokens.hairline(isDark)),
                  minimumSize: size,
                  shape: shape,
                ),
                child: Text(title, style: label),
              ),
          ],
        ],
      ),
    );
  }
}

/// [weekDate]가 속한 주(월~일)의 식단을 캐시·공용DB·학교 API에서 모아 반환한다.
Future<MealWeekLoadResult> loadWeekMealResult(
  MealSource source, {
  DateTime? weekDate,
  bool forceRefresh = false,
}) async {
  final target = weekDate ?? DateTime.now();
  final monday = dietMondayOf(target);
  final fetch = await fetchMealWeekResult(
    source,
    monday,
    forceRefresh: forceRefresh,
  );
  final fetchedMap = fetch.data is Map
      ? Map<DateTime, Map<String, dynamic>>.from(fetch.data as Map)
      : const <DateTime, Map<String, dynamic>>{};

  final rows = <MealWeekRow>[];
  for (var i = 0; i < 7; i++) {
    final date = monday.add(Duration(days: i));
    final cached = fetchedMap[date] ?? await MealCache.load(date, source);
    final raw = cached?['meals'];
    final day = raw is Map ? Map<String, dynamic>.from(raw) : null;
    rows.add(
      MealWeekRow(
        date: date,
        meals: {
          for (final t in MealType.values)
            if (mealTimeRangeFor(t, source) != null) t: menusOf(day, t),
        },
      ),
    );
  }
  return MealWeekLoadResult(rows: rows, failed: fetch.failed);
}

/// 이번 주(월~일) 두 식당 중 [source]의 식단을 모아 온다.
Future<List<MealWeekRow>> loadWeekMealRows(
  MealSource source, {
  DateTime? now,
}) async =>
    (await loadWeekMealResult(source, weekDate: now)).rows;

class MealWeekGrid extends StatelessWidget {
  final List<MealWeekRow> rows;
  final MealSource source;
  final DateTime today;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onTapDate;
  final void Function(DateTime date, MealType type)? onTapMeal;
  final MealType? filterType;
  final Color color;
  final bool loading;

  /// 좋아하는 메뉴(정규화된 이름). 나오는 칸은 ♥로 표시한다.
  final Set<String> favorites;

  const MealWeekGrid({
    super.key,
    required this.rows,
    required this.source,
    required this.today,
    required this.selectedDate,
    required this.onTapDate,
    required this.color,
    this.onTapMeal,
    this.filterType,
    this.loading = false,
    this.favorites = const {},
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white38 : Colors.black38;
    final body = isDark ? Colors.white : Colors.black87;
    final hairline = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    if (loading && rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final displayRows = visibleWeekRows(rows, source);
    final activeFilter = filterType;
    if (activeFilter != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < displayRows.length; i++)
            _focusedRow(
              context,
              displayRows[i],
              activeFilter,
              isDark,
              muted,
              body,
              hairline,
            ),
        ],
      );
    }

    final types = visibleMealTypesFor(source);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              const SizedBox(width: 46),
              for (final t in types)
                Expanded(
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          t.icon,
                          size: 13.5,
                          color: muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          t.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: body,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: hairline),
        for (final row in displayRows)
          _tableRow(context, row, types, isDark, muted, body, hairline),
      ],
    );
  }

  Widget _dateColumn(
    DateTime d,
    bool isToday,
    Color muted,
    Color body,
  ) {
    final wdIndex = (d.weekday - 1).clamp(0, 6);
    final weekendColor = d.weekday == DateTime.saturday
        ? Colors.blue
        : d.weekday == DateTime.sunday
        ? Colors.redAccent
        : body;
    return SizedBox(
      width: 46,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _weekdayLabels[wdIndex],
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: isToday ? color : weekendColor,
            ),
          ),
          Text(
            '${d.month}/${d.day}',
            style: TextStyle(fontSize: 10.5, color: muted),
          ),
          if (isToday) ...[
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '오늘',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: KnueTokens.onAccent(color),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tableRow(
    BuildContext context,
    MealWeekRow row,
    List<MealType> types,
    bool isDark,
    Color muted,
    Color body,
    Color hairline,
  ) {
    final d = row.date;
    final isToday = DateUtils.isSameDay(d, today);
    final isSelected = DateUtils.isSameDay(d, selectedDate);
    return Container(
      decoration: BoxDecoration(
        color: isToday
            ? color.withValues(alpha: isDark ? 0.18 : 0.10)
            : Colors.transparent,
        borderRadius: isToday || isSelected ? BorderRadius.circular(10) : null,
        border: isSelected
            ? Border.all(color: color.withValues(alpha: 0.8), width: 1)
            : Border(bottom: BorderSide(color: hairline, width: 0.8)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onTapDate(d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(child: _dateColumn(d, isToday, muted, body)),
              ),
            ),
            for (var idx = 0; idx < types.length; idx++)
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: hairline, width: 0.8),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      if (onTapMeal != null) {
                        onTapMeal!(d, types[idx]);
                      } else {
                        onTapDate(d);
                      }
                    },
                    child: _tableCell(row.meals, types[idx], body, muted),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tableCell(
    Map<MealType, List<String>> meals,
    MealType t,
    Color body,
    Color muted,
  ) {
    final menus = meals[t] ?? const [];
    if (menus.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text('–', style: TextStyle(fontSize: 12, color: muted)),
        ),
      );
    }
    const maxPreview = 5;
    final visibleCount = menus.length > maxPreview ? maxPreview : menus.length;
    final remaining = menus.length - visibleCount;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < visibleCount; i++) ...[
              if (i > 0) const TextSpan(text: '\n'),
              if (favorites.contains(menus[i]))
                TextSpan(
                  text: '♥ ${menus[i]}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                )
              else
                TextSpan(
                  text: menus[i],
                  style: i == 0
                      ? const TextStyle(fontWeight: FontWeight.w600)
                      : null,
                ),
            ],
            if (remaining > 0) ...[
              const TextSpan(text: '\n'),
              TextSpan(
                text: '+$remaining',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: muted,
                ),
              ),
            ],
          ],
          style: TextStyle(fontSize: 11.5, height: 1.35, color: body),
        ),
        textAlign: TextAlign.left,
      ),
    );
  }

  Widget _focusedRow(
    BuildContext context,
    MealWeekRow row,
    MealType mealType,
    bool isDark,
    Color muted,
    Color body,
    Color hairline,
  ) {
    final d = row.date;
    final isToday = DateUtils.isSameDay(d, today);
    final isSelected = DateUtils.isSameDay(d, selectedDate);
    final menus = row.meals[mealType] ?? const [];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isToday
            ? color.withValues(alpha: isDark ? 0.18 : 0.09)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.02)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? color : hairline,
          width: isSelected ? 1.2 : 0.8,
        ),
      ),
      child: InkWell(
        key: DateUtils.isSameDay(d, rows.first.date)
            ? const ValueKey('tour-week-meal')
            : null,
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (onTapMeal != null) {
            onTapMeal!(d, mealType);
          } else {
            onTapDate(d);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _dateColumn(d, isToday, muted, body),
              const SizedBox(width: 10),
              Expanded(
                child: menus.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '등록된 메뉴 없음',
                          style: TextStyle(fontSize: 12.5, color: muted),
                        ),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < menus.length; i++)
                            _menuChip(menus[i], i == 0, isDark, body),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menuChip(String menu, bool isMain, bool isDark, Color body) {
    final isFav = favorites.contains(menu);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isFav
            ? color.withValues(alpha: isDark ? 0.25 : 0.14)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.white),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isFav
              ? color.withValues(alpha: 0.65)
              : (isDark ? Colors.white12 : Colors.black12),
          width: 0.8,
        ),
      ),
      child: Text(
        isFav ? '♥ $menu' : menu,
        style: TextStyle(
          fontSize: 13,
          height: 1.45,
          fontWeight: isFav
              ? FontWeight.w800
              : (isMain ? FontWeight.w700 : FontWeight.w500),
          color: isFav ? color : body,
        ),
      ),
    );
  }
}
