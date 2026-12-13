// 월간 식단 탭 맨 위의 "이번 주 한눈에" 표(2026-12-13). 행은 월~일, 열은 아침·점심·저녁.
// 데이터는 받아 둔 식단 캐시만 쓴다 — 학교에 새로 묻지 않는다(fetchMealApi가 주 단위로 받아 둔다).

import 'package:flutter/material.dart';

import 'constants.dart';
import 'meal_api.dart' show dietMondayOf;
import 'meal_favorites.dart' show menusOf;

/// 하루치 한 줄: 날짜와 끼니별 메뉴. 운영 안 하는 끼니는 키가 없다.
class MealWeekRow {
  final DateTime date;
  final Map<MealType, List<String>> meals;
  const MealWeekRow({required this.date, required this.meals});
}

const _weekdayLabels = ['월', '화', '수', '목', '금', '토', '일'];

/// 이번 주(월~일) 두 식당 중 [source]의 식단을 캐시에서 모은다.
/// 첫 날 요청이 주 단위로 받아 와 나머지 날은 캐시에서 읽는다.
Future<List<MealWeekRow>> loadWeekMealRows(
  MealSource source, {
  DateTime? now,
}) async {
  final monday = dietMondayOf(now ?? DateTime.now());
  // 캐시가 없으면 한 주를 받아 온다(같은 주는 기기당 1시간에 한 번만 학교에 간다).
  await fetchMealApi(monday, source);
  final rows = <MealWeekRow>[];
  for (var i = 0; i < 7; i++) {
    final date = monday.add(Duration(days: i));
    final cached = await MealCache.load(date, source);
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
  return rows;
}

class MealWeekGrid extends StatelessWidget {
  final List<MealWeekRow> rows;
  final MealSource source;
  final DateTime today;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onTapDate;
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
    this.loading = false,
    this.favorites = const {},
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white38 : Colors.black38;
    final body = isDark ? Colors.white : Colors.black87;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SizedBox(width: 44),
            for (final t in MealType.values)
              Expanded(
                child: Center(
                  child: Text(
                    t.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: body,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (loading && rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          for (var i = 0; i < rows.length; i++)
            _row(context, rows[i], i, isDark, muted, body),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    MealWeekRow row,
    int i,
    bool isDark,
    Color muted,
    Color body,
  ) {
    final d = row.date;
    final isToday = DateUtils.isSameDay(d, today);
    final isSelected = DateUtils.isSameDay(d, selectedDate);
    final weekendColor = i == 5
        ? Colors.blue
        : i == 6
        ? Colors.redAccent
        : body;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => onTapDate(d),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: isToday
              ? color.withValues(alpha: isDark ? 0.22 : 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected ? Border.all(color: color, width: 1) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              child: Column(
                children: [
                  Text(
                    _weekdayLabels[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: weekendColor,
                    ),
                  ),
                  Text(
                    '${d.month}/${d.day}',
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ],
              ),
            ),
            for (final t in MealType.values)
              Expanded(child: _cell(row.meals, t, source, body, muted)),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    Map<MealType, List<String>> meals,
    MealType t,
    MealSource source,
    Color body,
    Color muted,
  ) {
    if (mealTimeRangeFor(t, source) == null) {
      return Center(
        child: Text('운영 안 함', style: TextStyle(fontSize: 10, color: muted)),
      );
    }
    final menus = meals[t] ?? const [];
    if (menus.isEmpty) {
      return Center(
        child: Text('–', style: TextStyle(fontSize: 12, color: muted)),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < menus.length; i++) ...[
              if (i > 0) const TextSpan(text: '\n'),
              if (favorites.contains(menus[i]))
                TextSpan(
                  text: '♥ ${menus[i]}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                )
              else
                TextSpan(text: menus[i]),
            ],
          ],
          style: TextStyle(fontSize: 10.5, height: 1.3, color: body),
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      ),
    );
  }
}
