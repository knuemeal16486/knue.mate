import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import 'academic_calendar.dart';
import 'constants.dart';
import 'notice_model.dart';
import 'schedule_model.dart';
import 'ui_utils.dart';

/// D-day 제목 최대 글자 수. 카드·홈에서 한 줄로 보이므로 이보다 길면 어차피 잘린다.
const int kDdayTitleMaxLength = 30;

/// 청람일정 화면. 학사일정(월별 크롤링 캐시) + 개인일정을 캘린더에 표시하고,
/// 하단에는 D-day 카드 목록을 보여준다.
class CalendarScreen extends StatefulWidget {
  final DateTime? initialDate;
  const CalendarScreen({super.key, this.initialDate});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _focusedDay = widget.initialDate ?? DateTime.now();
  late DateTime _selectedDay = widget.initialDate ?? DateTime.now();

  /// 월별 학사일정 캐시. 키는 year * 100 + month. 받는 데 성공한 달만 담는다 —
  /// 실패를 빈 목록으로 담으면 "일정이 없습니다"로 보이고 다시 받지도 않는다.
  final Map<int, List<CalendarEvent>> _academicCache = {};

  /// 지금 받고 있는 달.
  final Set<int> _loadingMonths = {};

  int get _focusedKey => _monthKey(_focusedDay.year, _focusedDay.month);
  bool get _loadingCalendar => _loadingMonths.contains(_focusedKey);

  @override
  void initState() {
    super.initState();
    // 묵은 캐시를 먼저 그린 뒤 뒤에서 갱신이 끝나면 revision이 올라온다.
    CalendarCache.revision.addListener(_onCalendarUpdated);
    _loadMonth(_focusedDay.year, _focusedDay.month);
  }

  @override
  void dispose() {
    CalendarCache.revision.removeListener(_onCalendarUpdated);
    super.dispose();
  }

  /// 기기에 저장된 학사일정이 바뀌었다. 보고 있는 달은 그대로 둔 채 다시 읽고,
  /// 다른 달은 넘겨 볼 때 새로 읽게 비운다.
  void _onCalendarUpdated() {
    if (!mounted) return;
    _academicCache.removeWhere((key, _) => key != _focusedKey);
    _loadMonth(_focusedDay.year, _focusedDay.month, reload: true);
  }

  int _monthKey(int year, int month) => year * 100 + month;

  /// [reload]: 이미 읽은 달도 다시 읽는다. [retry]: 사용자가 "다시 시도"를 눌렀다.
  Future<void> _loadMonth(
    int year,
    int month, {
    bool reload = false,
    bool retry = false,
  }) async {
    final key = _monthKey(year, month);
    final known = _academicCache.containsKey(key);
    if (known && !reload) return;
    if (!known) setState(() => _loadingMonths.add(key));
    List<CalendarEvent>? events;
    try {
      events = await AcademicCalendarStore.loadOrNull(
        academicYearOf(year, month),
        retry: retry,
      );
    } catch (e) {
      debugPrint('학사일정 읽기 실패: $e');
    }
    if (!mounted) return;
    setState(() {
      _loadingMonths.remove(key);
      // 못 받았으면 담지 않는다. 앞서 읽은 것이 있으면 그대로 둔다.
      if (events != null) {
        _academicCache[key] = scopeEventsToMonth(events, year, month);
      }
    });
  }

  bool _isSameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<CalendarEvent> _academicEventsOn(DateTime day) {
    final events = _academicCache[_monthKey(day.year, day.month)] ?? [];
    final target = DateTime(day.year, day.month, day.day);
    final onDay = events.where((e) {
      final start = DateTime(
        e.startDate.year,
        e.startDate.month,
        e.startDate.day,
      );
      final end = DateTime(e.endDate.year, e.endDate.month, e.endDate.day);
      return !target.isBefore(start) && !target.isAfter(end);
    });

    // 같은 날 같은 제목이 여러 번 잡히는 일이 잦다 — 학교 페이지가 기간 일정을
    // 행마다 반복해 싣거나, 기간이 겹치는 동일 일정이 따로 등록돼 있어서다.
    // 화면에 같은 칩이 두세 개씩 붙으므로 제목 기준으로 하나만 남긴다.
    final seen = <String>{};
    return onDay.where((e) => seen.add(e.title.trim())).toList();
  }

  List<PersonalEvent> _personalEventsOn(DateTime day) {
    return PreferencesService.personalEvents.value
        .where((e) => _isSameDate(e.date, day))
        .toList();
  }

  List<Object> _mergedEventsOn(DateTime day) => [
    ..._academicEventsOn(day),
    ..._personalEventsOn(day),
  ];

  Future<void> _deleteDday(DdayItem item) async {
    final list = List<DdayItem>.from(PreferencesService.ddayItems.value)
      ..removeWhere((e) => e.id == item.id);
    await PreferencesService.saveDdayItems(list);
  }

  Future<void> _deletePersonalEvent(PersonalEvent event) async {
    final list = List<PersonalEvent>.from(
      PreferencesService.personalEvents.value,
    )..removeWhere((e) => e.id == event.id);
    await PreferencesService.savePersonalEvents(list);
  }

  Future<void> _confirmDeletePersonalEvent(PersonalEvent event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("일정 삭제"),
        content: Text("'${event.title}' 일정을 삭제할까요?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("취소"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("삭제", style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed == true) await _deletePersonalEvent(event);
  }

  Future<void> _showAddPersonalEventDialog(Color color) async {
    final day = _selectedDay;
    final controller = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text("${_formatShortDate(day)} 일정 추가"),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: "일정 제목 입력"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("취소"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
            ),
            child: const Text("추가"),
          ),
        ],
      ),
    );
    // 창이 사라지는 동안 입력칸이 아직 쓰고 있어 여기서 dispose하면 안 된다.
    final title = controller.text.trim();
    if (result == true && title.isNotEmpty) {
      final event = PersonalEvent(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: title,
        date: day,
      );
      final list = List<PersonalEvent>.from(
        PreferencesService.personalEvents.value,
      )..add(event);
      await PreferencesService.savePersonalEvents(list);
    }
  }

  Future<void> _showAddDdayDialog(Color color) async {
    final controller = TextEditingController();
    DateTime picked = DateTime.now();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("D-day 추가"),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    maxLength: kDdayTitleMaxLength,
                    decoration: const InputDecoration(hintText: "제목 입력"),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: picked,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setDialogState(() => picked = d);
                    },
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today, size: 18),
                        const SizedBox(width: 8),
                        Text(_formatShortDate(picked)),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text("취소"),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("추가"),
                ),
              ],
            );
          },
        );
      },
    );
    // 창이 사라지는 동안 입력칸이 아직 쓰고 있어 여기서 dispose하면 안 된다.
    final title = controller.text.trim();
    if (result == true && title.isNotEmpty) {
      final item = DdayItem(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: title,
        date: picked,
      );
      final list = List<DdayItem>.from(PreferencesService.ddayItems.value)
        ..add(item);
      await PreferencesService.saveDdayItems(list);
    }
  }

  String _formatShortDate(DateTime d) =>
      "${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}";

  String _ddayLabel(int daysLeft) {
    if (daysLeft == 0) return "D-DAY";
    return daysLeft > 0 ? "D-$daysLeft" : "D+${-daysLeft}";
  }

  void _showAddChoiceSheet(Color color, bool isDark) {
    KnueHaptics.selection();
    final accentFg = KnueTokens.accentForeground(color, isDark);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.event_note_rounded, color: accentFg),
              title: Text(
                "${_formatShortDate(_selectedDay)} 개인 일정 추가",
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text("선택한 날짜에 개인 메모·일정 기록"),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showAddPersonalEventDialog(color);
              },
            ),
            Divider(
              height: 0.5,
              indent: 56,
              color: KnueTokens.hairline(isDark),
            ),
            ListTile(
              leading: Icon(
                Icons.add_alarm_rounded,
                color: KnueTokens.warm(isDark),
              ),
              title: const Text(
                "D-day 추가",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text("시험·과제·종강까지 남은 날 카운트다운"),
              onTap: () {
                Navigator.pop(sheetCtx);
                _showAddDdayDialog(color);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: themeColor,
      builder: (context, color, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final onBrand = KnueTokens.onAccent(color);
        return Scaffold(
          backgroundColor: KnueTokens.bg(isDark),
          appBar: AppBar(
            title: const Text("청람일정"),
            backgroundColor: Colors.transparent,
            flexibleSpace: AppleAppBarFlexibleSpace(
              themeColor: color,
              isDark: isDark,
            ),
            iconTheme: IconThemeData(color: onBrand),
            actions: [
              IconButton(
                onPressed: () => _showAddDdayDialog(color),
                icon: const Icon(Icons.add_alarm),
                tooltip: "D-day 추가",
              ),
            ],
          ),
          body: ValueListenableBuilder<List<PersonalEvent>>(
            valueListenable: PreferencesService.personalEvents,
            builder: (context, personalEvents, child) {
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_loadingCalendar)
                      const LinearProgressIndicator(minHeight: 2),
                    // D-day를 가장 먼저 — 탭을 열자마자 가장 궁금한 "며칠 남았지"부터
                    // 보이게. 달력·학사일정은 그 아래로.
                    _buildDdaySection(color, isDark),
                    const SizedBox(height: 8),
                    _buildCalendarCard(color, isDark),
                    _buildLegend(isDark),
                    _buildSelectedDayEvents(color, isDark),
                    _buildMonthAgenda(color, isDark),
                    const SizedBox(height: 88),
                  ],
                ),
              );
            },
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () => _showAddChoiceSheet(color, isDark),
            backgroundColor: color,
            foregroundColor: onBrand,
            tooltip: "일정·D-day 추가",
            child: Icon(Icons.add, color: onBrand),
          ),
        );
      },
    );
  }

  Widget _buildCalendarCard(Color color, bool isDark) {
    return KnueCard(
      isDark: isDark,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TableCalendar<Object>(
        locale: 'ko_KR',
        firstDay: DateTime(2000, 1, 1),
        lastDay: DateTime(2100, 12, 31),
        focusedDay: _focusedDay,
        currentDay: DateTime.now(),
        selectedDayPredicate: (day) => _isSameDate(day, _selectedDay),
        eventLoader: _mergedEventsOn,
        onDaySelected: (selected, focused) {
          setState(() {
            _selectedDay = selected;
            _focusedDay = focused;
          });
        },
        onPageChanged: (focused) {
          setState(() {
            _focusedDay = focused;
            // 달을 넘겼는데 선택일이 지난 달에 남아 있으면, 달력은 10월을
            // 보여주는데 아래 카드는 9월 일정을 가리키게 된다.
            final now = DateTime.now();
            _selectedDay =
                (focused.year == now.year && focused.month == now.month)
                ? now
                : DateTime(focused.year, focused.month, 1);
          });
          _loadMonth(focused.year, focused.month);
        },
        headerStyle: HeaderStyle(
          formatButtonVisible: false,
          titleCentered: true,
          titleTextStyle: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
          leftChevronIcon: Icon(
            Icons.chevron_left,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
          rightChevronIcon: Icon(
            Icons.chevron_right,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
        daysOfWeekStyle: const DaysOfWeekStyle(
          weekendStyle: TextStyle(color: Colors.redAccent),
        ),
        calendarStyle: CalendarStyle(
          outsideDaysVisible: false,
          weekendTextStyle: const TextStyle(color: Colors.redAccent),
          todayDecoration: BoxDecoration(
            color: color.withValues(alpha: 0.35),
            shape: BoxShape.circle,
          ),
          selectedDecoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
          markersMaxCount: 4,
        ),
        calendarBuilders: CalendarBuilders<Object>(
          // 기본 마커는 전부 테마색 한 점이라 무슨 일정인지 알 수 없었다.
          // 종류별 잉크색 점으로 바꿔 날짜만 봐도 성격이 구분되게 한다.
          markerBuilder: (context, day, events) {
            if (events.isEmpty) return null;
            final dots = events.take(4).map((e) {
              final ink = e is CalendarEvent
                  ? KnueTokens.inkAt(e.kind.inkIndex, isDark)
                  : (isDark ? Colors.white54 : Colors.black38); // 개인 일정
              return Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
              );
            }).toList();
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: dots),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSelectedDayEvents(Color color, bool isDark) {
    final academic = _academicEventsOn(_selectedDay);
    final personal = _personalEventsOn(_selectedDay);
    final selectedKey = _monthKey(_selectedDay.year, _selectedDay.month);
    final state = calendarMonthState(
      events: _academicCache[selectedKey],
      loading: _loadingMonths.contains(selectedKey),
    );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat('M월 d일 (E)', 'ko_KR').format(_selectedDay),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          if (academic.isEmpty && personal.isEmpty)
            Text(
              switch (state) {
                CalendarMonthState.loading => "불러오는 중…",
                CalendarMonthState.failed => "학사일정을 불러오지 못했어요",
                _ => "일정이 없습니다",
              },
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // 일정 종류마다 다른 잉크색 — 시험/방학/행사가 한눈에 갈린다.
                ...academic.map((e) {
                  final ink = KnueTokens.inkAt(e.kind.inkIndex, isDark);
                  return Chip(
                    avatar: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: ink,
                        shape: BoxShape.circle,
                      ),
                    ),
                    label: Text(e.title),
                    backgroundColor: ink.withValues(
                      alpha: isDark ? 0.18 : 0.10,
                    ),
                    labelStyle: TextStyle(color: ink, fontSize: 12),
                    side: BorderSide.none,
                  );
                }),
                ...personal.map(
                  (e) => GestureDetector(
                    onLongPress: () => _confirmDeletePersonalEvent(e),
                    child: Chip(
                      label: Text(e.title),
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.grey.withValues(alpha: 0.18),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      side: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// 달력 점 색이 무슨 뜻인지 알려주는 줄. 색만 칠해놓고 설명이 없으면
  /// 시험인지 방학인지 알 길이 없다.
  Widget _buildLegend(bool isDark) {
    return Padding(
      key: const ValueKey('tour-calendar-legend'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          for (final kind in AcademicEventKind.values)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: KnueTokens.inkAt(kind.inkIndex, isDark),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  kind.label,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// 보고 있는 달의 학사일정 전체.
  ///
  /// 예전에는 날짜를 하나씩 눌러봐야만 일정이 보였다. 학사일정 화면인데
  /// 정작 일정 목록이 없었던 셈이라, 달력 아래에 그 달치를 죽 펼친다.
  Widget _buildMonthAgenda(Color color, bool isDark) {
    final raw = _academicCache[_focusedKey];
    final state = calendarMonthState(events: raw, loading: _loadingCalendar);

    final events = dedupeCalendarEvents(raw ?? const [])
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    final now = DateTime.now();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE5E7EB),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                "${_focusedDay.month}월 학사일정",
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(width: 6),
              // 받지 못했는데 "0건"이라고 하지 않는다.
              if (raw != null)
                Text(
                  "${events.length}건",
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (state == CalendarMonthState.failed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "학사일정을 불러오지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.",
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _loadMonth(
                    _focusedDay.year,
                    _focusedDay.month,
                    retry: true,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text("다시 시도"),
                ),
              ],
            )
          else if (events.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                state == CalendarMonthState.loading
                    ? "불러오는 중…"
                    : "이 달에는 등록된 학사일정이 없습니다",
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white38 : Colors.black38,
                ),
              ),
            )
          else
            ...events.map((e) => _buildAgendaRow(e, isDark, now)),
        ],
      ),
    );
  }

  Widget _buildAgendaRow(CalendarEvent e, bool isDark, DateTime now) {
    final ink = KnueTokens.inkAt(e.kind.inkIndex, isDark);
    final start = DateTime(
      e.startDate.year,
      e.startDate.month,
      e.startDate.day,
    );
    final end = DateTime(
      e.endDate.year,
      e.endDate.month,
      e.endDate.day,
      23,
      59,
      59,
    );
    final today = DateTime(now.year, now.month, now.day);
    final ongoing = !today.isBefore(start) && !today.isAfter(end);

    return InkWell(
      // 목록에서 누르면 달력의 그 날로 이동 — 같은 날 다른 일정도 같이 보인다.
      onTap: () {
        setState(() {
          _selectedDay = start;
          _focusedDay = start;
        });
        // 지난달에 시작한 일정이면 달력도 그 달로 넘어간다 — 아직 안 읽은 달이다.
        _loadMonth(start.year, start.month);
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 3,
              height: 30,
              margin: const EdgeInsets.only(right: 10, top: 1),
              decoration: BoxDecoration(
                color: ink,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(
              width: 74,
              child: Text(
                _rangeText(e),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: ongoing ? FontWeight.bold : FontWeight.w500,
                  color: ongoing
                      ? ink
                      : (isDark ? Colors.white60 : Colors.black54),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: ongoing ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  if (ongoing)
                    Text(
                      "진행중",
                      style: TextStyle(
                        fontSize: 11,
                        color: ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "9.1" 또는 "9.1 ~ 9.5". 기간 일정이 대부분이라 시작일만으로는 부족하다.
  String _rangeText(CalendarEvent e) {
    String f(DateTime d) => "${d.month}.${d.day}";
    final s = DateTime(e.startDate.year, e.startDate.month, e.startDate.day);
    final en = DateTime(e.endDate.year, e.endDate.month, e.endDate.day);
    return s == en ? f(s) : "${f(s)} ~ ${f(en)}";
  }

  Widget _buildDdaySection(Color color, bool isDark) {
    return ValueListenableBuilder<List<DdayItem>>(
      valueListenable: PreferencesService.ddayItems,
      builder: (context, items, child) {
        final now = DateTime.now();
        final sorted = List<DdayItem>.from(items)
          ..sort((a, b) => a.daysLeft(now).compareTo(b.daysLeft(now)));
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "D-day",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 8),
              if (sorted.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    "등록된 D-day가 없습니다",
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                )
              else
                ...sorted.map(
                  (item) => _buildDdayCard(item, color, isDark, now),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDdayCard(DdayItem item, Color color, bool isDark, DateTime now) {
    final daysLeft = item.daysLeft(now);
    return Dismissible(
      key: ValueKey('dday-${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.redAccent.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.redAccent),
      ),
      onDismissed: (_) => _deleteDday(item),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? Colors.white12 : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _ddayLabel(daysLeft),
                style: TextStyle(
                  color: KnueTokens.onAccent(color),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            Text(
              _formatShortDate(item.date),
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
