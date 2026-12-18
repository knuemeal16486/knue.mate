// 홈 "빠른 실행" 칸 — 아이폰 홈 화면처럼 꾹 누르면 아이콘이 떨리고, 끌어서 순서를 바꾼다.
// 꾹 누른 손가락을 떼지 않고 바로 끌 수 있고, 떨리는 동안엔 짧게(0.15초) 눌러도 집힌다. 끝내기는 머리글의 "완료".
// 순서는 기기에 저장한다(PreferencesService.keyQuickOrder — 설정 초기화에 들어 있다).
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';

class QuickAction {
  final String id;
  final Widget child;
  const QuickAction(this.id, this.child);
}

/// 저장된 순서를 지금 있는 칸에 맞춘다: 없어진 칸은 빼고, 새로 생긴 칸은 기본 순서대로 뒤에 붙인다. 순수 함수.
List<String> resolveQuickOrder(List<String>? saved, List<String> ids) {
  if (saved == null) return [...ids];
  final known = ids.toSet();
  final out = <String>[];
  for (final id in saved) {
    if (known.contains(id) && !out.contains(id)) out.add(id);
  }
  for (final id in ids) {
    if (!out.contains(id)) out.add(id);
  }
  return out;
}

/// [id]를 [to]번째 자리로 옮긴 새 목록. 순수 함수.
List<String> moveQuickItem(List<String> order, String id, int to) {
  final out = [...order]..remove(id);
  out.insert(to.clamp(0, out.length), id);
  return out;
}

/// 격자 위 한 점이 몇 번째 칸인가(칸 밖이면 가장 가까운 칸). 순수 함수.
int quickSlotAt(Offset p, {required double cellW, required double cellH, required double gap, required int columns, required int count}) {
  final rows = (count + columns - 1) ~/ columns;
  final col = (p.dx / cellW).floor().clamp(0, columns - 1);
  final row = (p.dy / (cellH + gap)).floor().clamp(0, rows - 1);
  return math.min(row * columns + col, count - 1);
}

class QuickActionGrid extends StatefulWidget {
  final List<QuickAction> actions;

  /// 떨리는(순서 바꾸기) 중인가. 화면이 머리글에 "완료"를 띄우려고 같이 본다.
  final ValueNotifier<bool> editing;
  final int columns;
  final double rowGap;

  /// 칸 높이. 없으면 글자 크기 설정에 맞춰 잡는다(아이콘 40 + 이름 + 설명).
  final double? cellHeight;
  const QuickActionGrid({
    super.key,
    required this.actions,
    required this.editing,
    this.columns = 4,
    this.rowGap = 14,
    this.cellHeight,
  });

  @override
  State<QuickActionGrid> createState() => _QuickActionGridState();
}

class _QuickActionGridState extends State<QuickActionGrid> with SingleTickerProviderStateMixin {
  late final AnimationController _wiggle = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  final _stackKey = GlobalKey();
  late List<String> _order = _ids;
  String? _dragId;
  Offset _dragTopLeft = Offset.zero; // 끌고 있는 칸의 왼쪽 위(격자 좌표)
  Offset _grab = Offset.zero; // 칸 왼쪽 위에서 손가락까지
  // 짧게 눌러도 집히는 인식기를 쓰는가. 떨림이 켜진 그 손가락이 아직 끌고 있으면 바꾸지 않는다 —
  // 인식기를 바꾸면 하던 제스처가 끊겨, 꾹 눌러 바로 끌기가 안 됐다.
  bool _quickPress = false;

  List<String> get _ids => [for (final a in widget.actions) a.id];

  @override
  void initState() {
    super.initState();
    widget.editing.addListener(_onEditing);
    _onEditing();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() => _order = resolveQuickOrder(p.getStringList(PreferencesService.keyQuickOrder), _ids));
    });
  }

  @override
  void didUpdateWidget(QuickActionGrid old) {
    super.didUpdateWidget(old);
    if (old.editing != widget.editing) {
      old.editing.removeListener(_onEditing);
      widget.editing.addListener(_onEditing);
    }
    _order = resolveQuickOrder(_order, _ids);
  }

  @override
  void dispose() {
    widget.editing.removeListener(_onEditing);
    _wiggle.dispose();
    super.dispose();
  }

  void _onEditing() {
    if (_dragId == null) _quickPress = widget.editing.value;
    if (widget.editing.value) {
      if (!_wiggle.isAnimating) _wiggle.repeat();
    } else {
      _wiggle.stop();
      _wiggle.value = 0;
    }
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(PreferencesService.keyQuickOrder, _order);
  }

  Offset? _local(Offset global) {
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global);
  }

  Offset _slotTopLeft(int i, double cellW, double cellH) =>
      Offset((i % widget.columns) * cellW, (i ~/ widget.columns) * (cellH + widget.rowGap));

  void _start(String id, Offset global, double cellW, double cellH) {
    final p = _local(global);
    if (p == null) return;
    final topLeft = _slotTopLeft(_order.indexOf(id), cellW, cellH);
    // 끄는 칸을 먼저 정한 뒤 떨림을 켠다 — 그래야 _onEditing이 이 제스처의 인식기를 바꾸지 않는다.
    setState(() {
      _dragId = id;
      _dragTopLeft = topLeft;
      _grab = p - topLeft;
    });
    if (!widget.editing.value) widget.editing.value = true;
    HapticFeedback.mediumImpact();
  }

  void _move(Offset global, double cellW, double cellH, Size area) {
    final id = _dragId;
    final p = _local(global);
    if (id == null || p == null) return;
    final topLeft = p - _grab;
    final center = topLeft + Offset(cellW / 2, cellH / 2);
    final slot = quickSlotAt(
      Offset(center.dx.clamp(0, area.width - 1), center.dy.clamp(0, area.height - 1)),
      cellW: cellW,
      cellH: cellH,
      gap: widget.rowGap,
      columns: widget.columns,
      count: _order.length,
    );
    setState(() {
      _dragTopLeft = topLeft;
      if (slot != _order.indexOf(id)) {
        _order = moveQuickItem(_order, id, slot);
        HapticFeedback.selectionClick();
      }
    });
  }

  void _end() {
    if (_dragId == null) return;
    setState(() {
      _dragId = null;
      _quickPress = widget.editing.value;
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing.value;
    final ts = MediaQuery.textScalerOf(context);
    final cellH = widget.cellHeight ?? (48 + ts.scale(11.5) * 1.5 + ts.scale(9.5) * 1.5 + 2);
    final byId = {for (final a in widget.actions) a.id: a};
    return LayoutBuilder(
      builder: (context, c) {
        final cellW = c.maxWidth / widget.columns;
        final rows = (_order.length + widget.columns - 1) ~/ widget.columns;
        final area = Size(c.maxWidth, rows * cellH + (rows - 1) * widget.rowGap);
        // 끌고 있는 칸은 맨 위에 그린다(Stack 끝).
        final drawn = [..._order.where((id) => id != _dragId), ?_dragId];
        return SizedBox(
          key: _stackKey,
          width: area.width,
          height: area.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final id in drawn)
                if (byId[id] case final a?)
                  () {
                    final dragging = id == _dragId;
                    final i = _order.indexOf(id);
                    final pos = dragging ? _dragTopLeft : _slotTopLeft(i, cellW, cellH);
                    return AnimatedPositioned(
                      key: ValueKey(id),
                      // 끄는 동안엔 손가락을 바로 따라가고, 놓으면 제자리로 미끄러진다.
                      duration: dragging ? Duration.zero : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      left: pos.dx,
                      top: pos.dy,
                      width: cellW,
                      height: cellH,
                      child: RawGestureDetector(
                        // 떨리는 동안엔 짧게 눌러도 집히게 — 누르는 시간이 다른 인식기로 바꾼다.
                        key: ValueKey(_quickPress),
                        behavior: HitTestBehavior.opaque,
                        gestures: {
                          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                            () => LongPressGestureRecognizer(
                              duration: _quickPress ? const Duration(milliseconds: 150) : kLongPressTimeout,
                            ),
                            (r) => r
                              ..onLongPressStart = ((d) => _start(id, d.globalPosition, cellW, cellH))
                              ..onLongPressMoveUpdate = ((d) => _move(d.globalPosition, cellW, cellH, area))
                              ..onLongPressEnd = ((_) => _end())
                              ..onLongPressCancel = _end,
                          ),
                        },
                        child: AnimatedScale(
                          scale: dragging ? 1.12 : 1,
                          duration: const Duration(milliseconds: 150),
                          child: _Wiggle(
                            animation: _wiggle,
                            on: editing && !dragging,
                            phase: (i.isEven ? 0.0 : 0.5) + (i % 3) * 0.13,
                            // 떨리는 동안엔 눌러도 열리지 않는다(아이폰과 같다).
                            child: IgnorePointer(
                              ignoring: editing,
                              child: Semantics(
                                hint: editing ? null : '길게 눌러 순서 바꾸기',
                                child: Align(alignment: Alignment.topCenter, child: a.child),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }(),
            ],
          ),
        );
      },
    );
  }
}

class _Wiggle extends AnimatedWidget {
  final bool on;
  final double phase;
  final Widget child;
  const _Wiggle({required Animation<double> animation, required this.on, required this.phase, required this.child})
    : super(listenable: animation);

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final t = (listenable as Animation<double>).value;
    return Transform.rotate(angle: math.sin((t + phase) * 2 * math.pi) * 0.035, child: child);
  }
}
