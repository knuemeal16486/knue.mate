// 노선 화면 — 아무 노선의 정류장 목록과 실시간 차 위치(2026-12-13).

import 'dart:async';

import 'package:flutter/material.dart';

import 'bus_any_stop.dart';
import 'bus_model.dart';
import 'bus_service.dart';
import 'bus_stop_screen.dart' show busAgoLabel;
import 'nearby_stop.dart';
import 'ui_utils.dart';

class BusRouteLiveScreen extends StatefulWidget {
  final BusRouteRef route;

  /// 처음 보여 줄 정류장(정류장 화면에서 들어올 때).
  final String? focusNodeId;
  final NearbyStopService? service;

  /// 화면 확인·테스트용. 넣으면 네트워크·타이머 없이 이 값을 그린다.
  final (List<RouteStop>, List<BusLocation>)? preview;

  const BusRouteLiveScreen({
    super.key,
    required this.route,
    this.focusNodeId,
    this.service,
    this.preview,
  });

  @override
  State<BusRouteLiveScreen> createState() => _BusRouteLiveScreenState();
}

class _BusRouteLiveScreenState extends State<BusRouteLiveScreen> with WidgetsBindingObserver {
  static const Duration _tick = Duration(seconds: 10);
  static const double _rowHeight = 56;

  late final NearbyStopService _service;
  late final bool _ownsService;
  final _scroll = ScrollController();
  List<RouteDirection> _dirs = const [];
  List<BusLocation> _vehicles = const [];
  int _dir = 0;
  DateTime? _fetchedAt;
  DateTime? _lastAttempt; // 실패해도 20초 간격을 지키려고 시도 시각을 따로 둔다.
  bool _loaded = false;
  String? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null && widget.preview == null;
    _service = widget.service ?? NearbyStopService(apiKey: BusService.apiKey, routeApiKey: busRouteApiKey());
    final p = widget.preview;
    if (p != null) {
      _setStops(p.$1);
      _vehicles = p.$2;
      _fetchedAt = DateTime.now();
      _loaded = true;
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _scroll.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshVehicles();
      _startTimer();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (_) {
      if (!mounted) return;
      final at = _lastAttempt;
      if (_dirs.isNotEmpty && (at == null || DateTime.now().difference(at) >= kRouteVehicleMinGap)) {
        _refreshVehicles();
      } else {
        setState(() {});
      }
    });
  }

  void _setStops(List<RouteStop> stops) {
    _dirs = splitRouteDirections(stops);
    final f = widget.focusNodeId;
    final i = f == null ? -1 : _dirs.indexWhere((d) => d.stops.any((s) => s.nodeId == f));
    _dir = i < 0 ? 0 : i;
    _scrollToFocus();
  }

  void _scrollToFocus() {
    final f = widget.focusNodeId;
    if (f == null || _dirs.isEmpty) return;
    final idx = _dirs[_dir].stops.indexWhere((s) => s.nodeId == f);
    if (idx < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo((idx * _rowHeight - _rowHeight * 2).clamp(0.0, max));
    });
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    _lastAttempt = DateTime.now();
    String? error;
    try {
      _setStops(await _service.routeStops(widget.route));
    } catch (e) {
      error = busLookupErrorText(e);
    }
    if (error == null && _dirs.isNotEmpty) {
      try {
        final (at, v) = await _service.routeVehicles(widget.route);
        _vehicles = v;
        _fetchedAt = at;
      } catch (e) {
        error = busLookupErrorText(e);
      }
    }
    _busy = false;
    if (mounted) {
      setState(() {
        _loaded = true;
        _error = error;
      });
      _scrollToFocus(); // 목록은 차 위치까지 받은 뒤에야 그려져서, 위에서 부른 것은 움직일 목록이 없었다.
    }
  }

  Future<void> _refreshVehicles({bool force = false}) async {
    if (_busy || widget.preview != null) return;
    if (_dirs.isEmpty) return _load();
    _busy = true;
    _lastAttempt = DateTime.now();
    String? error;
    try {
      final (at, v) = await _service.routeVehicles(widget.route, force: force);
      _vehicles = v;
      _fetchedAt = at;
    } catch (e) {
      error = busLookupErrorText(e);
    }
    _busy = false;
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final r = widget.route;
    final ends = [r.startName, r.endName].whereType<String>().join(' ↔ ');
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.title}${r.variant == null ? '번' : ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            // 색은 막대의 글자색을 물려받는다 — 막대 바탕은 앱 색이라 카드용 회색은 묻힌다.
            if (ends.isNotEmpty) Text(ends, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
      body: _body(isDark),
    );
  }

  Widget _body(bool isDark) {
    final caption = KnueTokens.caption(isDark);
    if (!_loaded) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    if (_dirs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? '노선 정보를 못 받았어요.', style: TextStyle(fontSize: 14, color: caption)),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                if (widget.preview != null) return;
                setState(() => _loaded = false);
                _load();
              },
              child: const Text('다시 시도'),
            ),
          ],
        ),
      );
    }
    final dir = _dirs[_dir];
    final byIdx = vehiclesByStopIndex(dir.stops, _vehicles);
    final at = _fetchedAt;
    return Column(
      children: [
        if (_dirs.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  for (var i = 0; i < _dirs.length; i++)
                    ButtonSegment(
                        value: i,
                        label: Text(_dirs[i].label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
                selected: {_dir},
                onSelectionChanged: (s) {
                  setState(() => _dir = s.first);
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                  _scrollToFocus();
                },
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(_error!, style: TextStyle(fontSize: 13, color: KnueTokens.warm(isDark))),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refreshVehicles(force: true),
            child: ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              itemExtent: _rowHeight,
              itemCount: dir.stops.length,
              itemBuilder: (_, i) => _row(
                dir.stops[i],
                byIdx[i] ?? const [],
                first: i == 0,
                last: i == dir.stops.length - 1,
                isDark: isDark,
              ),
            ),
          ),
        ),
        Padding(
          // 폰 아래쪽 손잡이 줄(제스처 막대) 위에 놓는다.
          padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + MediaQuery.paddingOf(context).bottom),
          child: Text(
            at == null ? '' : '차 위치 · ${busAgoLabel(DateTime.now().difference(at))} 갱신',
            style: TextStyle(fontSize: 11, color: caption),
          ),
        ),
      ],
    );
  }

  Widget _row(RouteStop s, List<BusLocation> cars,
      {required bool first, required bool last, required bool isDark}) {
    final primary = Theme.of(context).colorScheme.primary;
    final caption = KnueTokens.caption(isDark);
    final focus = s.nodeId == widget.focusNodeId;
    return Container(
      key: focus ? const Key('focus-stop') : null,
      color: focus ? primary.withValues(alpha: isDark ? 0.18 : 0.08) : null,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.center,
                  child: FractionallySizedBox(
                    heightFactor: 1,
                    child: Align(
                      alignment: first ? Alignment.bottomCenter : (last ? Alignment.topCenter : Alignment.center),
                      child: Container(
                        width: 2,
                        height: first || last ? _rowHeight / 2 : _rowHeight,
                        color: KnueTokens.hairline(isDark),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: focus ? 12 : 9,
                  height: focus ? 12 : 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: focus ? primary : KnueTokens.surface(isDark),
                    border: Border.all(color: focus ? primary : caption, width: 2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.nodeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: focus ? FontWeight.w700 : FontWeight.w500)),
                if (s.nodeNo != null) Text(s.nodeNo!, style: TextStyle(fontSize: 11, color: caption)),
              ],
            ),
          ),
          for (final c in cars) ...[
            const SizedBox(width: 8),
            Icon(Icons.directions_bus_rounded, size: 18, color: primary),
            const SizedBox(width: 2),
            Text(c.vehicleno, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: primary)),
          ],
        ],
      ),
    );
  }
}
