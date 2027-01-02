// 내 시간표 — 주간 격자. 설계: docs/superpowers/specs/2026-12-18-my-timetable-design.md
import 'package:flutter/material.dart';

import '../../building_data.dart';
import '../../campus_map_screen.dart';
import '../../constants.dart' show AppTab;
import '../../housing_screen.dart' show HousingFocusRequest;
import '../../root_screen.dart';
import '../../ui_utils.dart';
import 'capture_import_screen.dart';
import 'course_edit_sheet.dart';
import 'timetable_logic.dart';
import 'timetable_model.dart';
import 'timetable_store.dart';

/// 과목 색(넣은 순서대로 0..7).
Color courseColor(int index, bool isDark) => KnueTokens.inkAt(index, isDark);

/// 그 수업 강의실을 지도에서 연다 — 지도 탭으로 가서 건물·층을 고른다. 지도 탭을 숨겨
/// 뒀으면 캠퍼스맵을 새 화면으로 연다. 건물을 모르면 false.
bool openSlotOnMap(BuildContext context, ClassSlot s) {
  final name = s.buildingName;
  if (name == null) return false;
  final b = kBuildings.where((x) => x.name == name).firstOrNull;
  CampusMapScreen.externalFocus.value = HousingFocusRequest.room(
    name,
    s.floor,
    s.room,
    0,
    lat: b?.position.latitude,
    lon: b?.position.longitude,
  );
  final nav = Navigator.of(context);
  if (RootNavigationScreen.switchTab(AppTab.map)) {
    nav.popUntil((r) => r.isFirst);
  } else {
    nav.push(MaterialPageRoute<void>(builder: (_) => const CampusMapScreen()));
  }
  return true;
}

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  @override
  void initState() {
    super.initState();
    TimetableStore.load();
  }

  Future<void> _newSemester() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('새 학기 시작'),
        content: const Text('지금 시간표를 모두 지워요. 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('지우기')),
        ],
      ),
    );
    if (ok == true) await TimetableStore.save(const []);
  }

  void _openSlot(TimetableCourse c, ClassSlot? s) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final place = s == null ? '' : slotPlace(s);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: KnueTokens.surface(isDark),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                [
                  s == null ? '시간 없음' : '${kWeekdayNames[s.weekday - 1]} ${hhmm(s.startMin)}~${hhmm(s.endMin)}',
                  if (place.isNotEmpty) place,
                  if (c.professor != null) c.professor!,
                ].join(' · '),
              ),
            ),
            if (s?.buildingName != null)
              ListTile(
                leading: const Icon(Icons.map_rounded),
                title: const Text('지도에서 보기'),
                onTap: () {
                  Navigator.pop(sheet);
                  openSlotOnMap(context, s!);
                },
              ),
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('고치기'),
              onTap: () {
                Navigator.pop(sheet);
                showCourseEditSheet(context, initial: c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('과목 지우기'),
              onTap: () {
                Navigator.pop(sheet);
                TimetableStore.remove(c.id);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: AppBar(
        title: const Text('내 시간표'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => v == 'capture' ? importTimetableCapture(context) : _newSemester(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'capture', child: Text('캡처로 가져오기')),
              PopupMenuItem(value: 'new', child: Text('새 학기 시작')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('timetable-add'),
        onPressed: () => showCourseEditSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('수업 추가'),
      ),
      body: ValueListenableBuilder<List<TimetableCourse>>(
        valueListenable: TimetableStore.courses,
        builder: (context, courses, _) => courses.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '수업을 넣어 두면 홈에서 다음 수업과\n강의실을 알려 드려요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: KnueTokens.caption(isDark), height: 1.5),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const ValueKey('timetable-capture'),
                        onPressed: () => importTimetableCapture(context),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('에브리타임 캡처로 가져오기'),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    WeekGrid(courses: courses, isDark: isDark, onTap: _openSlot),
                    for (final c in courses.where((c) => c.slots.isEmpty))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: KnueCard(
                          isDark: isDark,
                          padding: EdgeInsets.zero,
                          child: Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              dense: true,
                              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(['시간 없음', ?c.professor].join(' · ')),
                              onTap: () => _openSlot(c, null),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// 주간 격자. 한 시간 = [hourHeight].
class WeekGrid extends StatelessWidget {
  final List<TimetableCourse> courses;
  final bool isDark;
  final void Function(TimetableCourse, ClassSlot) onTap;
  final double hourHeight;
  const WeekGrid({super.key, required this.courses, required this.isDark, required this.onTap, this.hourHeight = 56});

  @override
  Widget build(BuildContext context) {
    final l = layoutWeek(courses);
    const labelW = 28.0, headH = 26.0;
    final line = KnueTokens.hairline(isDark);
    final caption = KnueTokens.caption(isDark);
    final hours = l.endHour - l.startHour;
    return KnueCard(
      isDark: isDark,
      padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
      child: LayoutBuilder(
        builder: (context, box) {
          final colW = (box.maxWidth - labelW) / l.days;
          return SizedBox(
            height: headH + hours * hourHeight,
            child: Stack(
              children: [
                for (var d = 0; d < l.days; d++)
                  Positioned(
                    left: labelW + d * colW,
                    width: colW,
                    top: 0,
                    height: headH,
                    child: Center(
                      child: Text(kWeekdayNames[d], style: TextStyle(fontSize: 12, color: caption)),
                    ),
                  ),
                for (var h = 0; h <= hours; h++) ...[
                  Positioned(
                    left: labelW,
                    right: 0,
                    top: headH + h * hourHeight,
                    child: Container(height: 0.5, color: line),
                  ),
                  if (h < hours)
                    Positioned(
                      left: 0,
                      width: labelW - 4,
                      top: headH + h * hourHeight + 2,
                      child: Text(
                        hourLabel(l.startHour + h),
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 11, color: caption),
                      ),
                    ),
                ],
                for (final c in courses)
                  for (final s in c.slots)
                    if (s.weekday <= l.days)
                      Positioned(
                        left: labelW + (s.weekday - 1) * colW + 1.5,
                        width: colW - 3,
                        top: headH + (s.startMin - l.startHour * 60) / 60 * hourHeight + 1,
                        height: (s.endMin - s.startMin) / 60 * hourHeight - 2,
                        child: _Block(course: c, slot: s, isDark: isDark, onTap: () => onTap(c, s)),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Block extends StatelessWidget {
  final TimetableCourse course;
  final ClassSlot slot;
  final bool isDark;
  final VoidCallback onTap;
  const _Block({required this.course, required this.slot, required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = courseColor(course.colorIndex, isDark);
    final place = [?slot.buildingName, ?slot.room].join(' '); // 에타처럼 건물과 호실을 같이
    return Material(
      key: slot.buildingName == null ? null : const ValueKey('tour-class-on-map'),
      color: color.withValues(alpha: isDark ? 0.32 : 0.16),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 3, 3, 3),
          // 짧은 칸(1시간)에 글자가 넘치면 에타처럼 아래를 잘라 낸다.
          child: OverflowBox(
            alignment: Alignment.topLeft,
            maxHeight: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.2, color: color),
                ),
                for (final line in [?course.professor, if (place.isNotEmpty) place])
                  Text(
                    line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, height: 1.2, color: KnueTokens.caption(isDark)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
