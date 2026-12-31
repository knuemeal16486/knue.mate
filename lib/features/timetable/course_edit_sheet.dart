// 수업 한 과목을 넣고 고치는 시트. 나중에 시간표 캡처 읽기(설계 문서의 C)를 얹으면
// 읽은 결과를 [initial]로 넘겨 이 시트에서 하나씩 확인한다.
import 'package:flutter/material.dart';

import '../../building_data.dart';
import '../../ui_utils.dart';
import 'timetable_logic.dart';
import 'timetable_model.dart';
import 'timetable_store.dart';

/// 시트를 띄운다. 저장하면 true.
Future<bool> showCourseEditSheet(BuildContext context, {TimetableCourse? initial}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: KnueTokens.surface(Theme.of(context).brightness == Brightness.dark),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(KnueTokens.radiusSheet)),
    ),
    builder: (_) => CourseEditSheet(initial: initial),
  );
  return saved == true;
}

/// 저장을 막을 이유. 없으면 null. 순수 함수 — 테스트 대상.
String? courseProblem(String name, List<ClassSlot> slots) {
  if (name.trim().isEmpty) return '과목 이름을 넣어 주세요.';
  if (slots.any((s) => !s.isValid)) return '끝나는 시각이 시작보다 늦어야 해요.';
  return null;
}

class CourseEditSheet extends StatefulWidget {
  final TimetableCourse? initial;

  /// 자동완성 이름(테스트·미리보기용). 없으면 교육과정 자료에서 읽는다.
  final List<String>? courseNames;
  final List<BuildingData>? buildings;
  const CourseEditSheet({super.key, this.initial, this.courseNames, this.buildings});

  @override
  State<CourseEditSheet> createState() => _CourseEditSheetState();
}

class _SlotDraft {
  int weekday, startMin, endMin;
  String? building;
  dynamic floor;
  final TextEditingController room;
  _SlotDraft(this.weekday, this.startMin, this.endMin, this.building, this.floor, String? room)
    : room = TextEditingController(text: room ?? '');

  ClassSlot toSlot() {
    final r = room.text.trim();
    return ClassSlot(
      weekday: weekday,
      startMin: startMin,
      endMin: endMin,
      buildingName: building,
      floor: r.isEmpty ? null : floor ?? floorFromRoom(r),
      room: r.isEmpty ? null : r,
    );
  }
}

class _CourseEditSheetState extends State<CourseEditSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _prof = TextEditingController(text: widget.initial?.professor ?? '');
  late final List<_SlotDraft> _slots = [
    for (final s in widget.initial?.slots ?? const <ClassSlot>[])
      _SlotDraft(s.weekday, s.startMin, s.endMin, s.buildingName, s.floor, s.room),
  ];
  List<String> _names = const [];
  List<String> _nameHits = const [];

  /// 저장을 막은 이유. 스낵바는 이 시트 뒤에 깔려 안 보여서 저장 버튼 위에 적는다.
  String? _problem;

  /// 무엇이든 고치면 앞서 띄운 안내는 지운다.
  void _edit(VoidCallback change) => setState(() {
    change();
    _problem = null;
  });

  List<BuildingData> get _buildings => widget.buildings ?? kBuildings;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) _addSlot();
    final given = widget.courseNames;
    if (given != null) {
      _names = given;
    } else {
      TimetableStore.courseNames(DefaultAssetBundle.of(context)).then((n) {
        if (mounted) _names = n;
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _prof.dispose();
    for (final s in _slots) {
      s.room.dispose();
    }
    super.dispose();
  }

  void _addSlot() {
    // 길이는 직전 줄(없으면 1시간 — 에타 시간표의 수업은 한 시간 단위)을 따른다.
    final last = _slots.isEmpty ? null : _slots.last;
    final len = last == null ? 60 : last.endMin - last.startMin;
    final start = last?.startMin ?? 9 * 60;
    _slots.add(_SlotDraft(last == null ? 1 : (last.weekday % 5) + 1, start, start + len, last?.building, null, null));
  }

  Future<void> _pickTime(_SlotDraft s, bool isStart) async {
    final cur = isStart ? s.startMin : s.endMin;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60),
      initialEntryMode: TimePickerEntryMode.input,
    );
    if (t == null) return;
    final m = t.hour * 60 + t.minute;
    _edit(() {
      if (isStart) {
        final len = s.endMin - s.startMin;
        s.startMin = m;
        s.endMin = (m + len).clamp(m + 5, 24 * 60);
      } else {
        s.endMin = m;
      }
    });
  }

  Future<void> _pickRoom(_SlotDraft s) async {
    final b = _buildings.where((x) => x.name == s.building).firstOrNull;
    if (b == null) return;
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RoomPicker(building: b),
    );
    if (picked == null) return;
    _edit(() {
      s.floor = picked['floor'];
      s.room.text = picked['room'] as String;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final slots = [for (final s in _slots) s.toSlot()];
    final problem = courseProblem(name, slots);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    final prof = _prof.text.trim();
    final course = TimetableCourse(
      id: widget.initial?.id ?? 'c${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      professor: prof.isEmpty ? null : prof,
      colorIndex: widget.initial?.colorIndex ?? TimetableStore.nextColorIndex(),
      slots: slots,
    );
    final clash = overlapsIn(TimetableStore.courses.value, course);
    if (clash.isNotEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text('${clash.map((x) => x.name).join(', ')} 수업과 시간이 겹쳐요. 그래도 저장할까요?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('다시 볼게요')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('저장')),
          ],
        ),
      );
      if (go != true) return;
    }
    await TimetableStore.upsert(course);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final caption = KnueTokens.caption(isDark);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(
            widget.initial == null ? '수업 추가' : '수업 고치기',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('course-name'),
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: '과목 이름', border: OutlineInputBorder()),
            onChanged: (v) => _edit(() => _nameHits = courseNameCandidates(_names, v)),
          ),
          if (_nameHits.isNotEmpty && !_nameHits.contains(_name.text.trim()))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final n in _nameHits)
                    ActionChip(
                      label: Text(n),
                      onPressed: () => _edit(() {
                        _name.text = n;
                        _nameHits = const [];
                      }),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _prof,
            decoration: const InputDecoration(labelText: '교수 (선택)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 18),
          Text('시간', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: caption)),
          for (final s in _slots) _slotCard(s, isDark),
          if (_slots.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '시간 없는 과목으로 저장해요(교육실습처럼). 시간표 아래 줄에 보여요.',
                style: TextStyle(fontSize: 12, color: caption),
              ),
            ),
          TextButton.icon(
            onPressed: () => _edit(_addSlot),
            icon: const Icon(Icons.add_rounded),
            label: const Text('시간 추가'),
          ),
          const SizedBox(height: 8),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  problem,
                  key: const ValueKey('course-problem'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ),
          FilledButton(
            key: const ValueKey('course-save'),
            onPressed: _save,
            child: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('저장')),
          ),
        ],
      ),
    );
  }

  Widget _slotCard(_SlotDraft s, bool isDark) {
    final b = _buildings.where((x) => x.name == s.building).firstOrNull;
    final names = [for (final x in _buildings) x.name]..sort();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: KnueTokens.hairline(isDark)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 4,
                  children: [
                    for (var d = 1; d <= 6; d++)
                      ChoiceChip(
                        label: Text(kWeekdayNames[d - 1]),
                        selected: s.weekday == d,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => _edit(() => s.weekday = d),
                      ),
                  ],
                ),
              ),
                IconButton(
                  tooltip: '이 시간 빼기',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => _edit(() {
                    _slots.remove(s);
                    s.room.dispose();
                  }),
                ),
            ],
          ),
          Row(
            children: [
              TextButton(onPressed: () => _pickTime(s, true), child: Text(hhmm(s.startMin))),
              const Text('~'),
              TextButton(onPressed: () => _pickTime(s, false), child: Text(hhmm(s.endMin))),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: DropdownButtonFormField<String?>(
              initialValue: names.contains(s.building) ? s.building : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '건물', border: OutlineInputBorder(), isDense: true),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('고르지 않음')),
                for (final n in names) DropdownMenuItem<String?>(value: n, child: Text(n)),
              ],
              onChanged: (v) => _edit(() {
                s.building = v;
                s.floor = null;
              }),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextField(
              key: ValueKey('slot-room-${_slots.indexOf(s)}'),
              controller: s.room,
              decoration: InputDecoration(
                labelText: '강의실',
                hintText: '302호',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: b != null && b.floors.isNotEmpty
                    ? IconButton(
                        tooltip: '목록에서 고르기',
                        icon: const Icon(Icons.list_rounded),
                        onPressed: () => _pickRoom(s),
                      )
                    : null,
              ),
              // 손으로 고친 호실은 자료의 층을 모른다(지도는 건물까지만 연다)
              onChanged: (_) => _edit(() => s.floor = null),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomPicker extends StatefulWidget {
  final BuildingData building;
  const _RoomPicker({required this.building});

  @override
  State<_RoomPicker> createState() => _RoomPickerState();
}

class _RoomPickerState extends State<_RoomPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final hits = roomCandidates(widget.building, _q);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '${widget.building.name} 호실·층 검색',
                  prefixIcon: const Icon(Icons.search_rounded),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final r in hits)
                    ListTile(
                      title: Text(r['room'] as String),
                      subtitle: Text(floorLabel(r['floor']) ?? '${r['floor']}'),
                      onTap: () => Navigator.pop(context, r),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
