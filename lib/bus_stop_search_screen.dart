// 정류장·노선 검색 화면(2026-12-13). 검색은 키보드 검색 버튼(제출)에서만 부른다 —
// 글자마다 부르면 공공데이터 일일 한도가 샌다.

import 'package:flutter/material.dart';

import 'bus_any_stop.dart';
import 'bus_route_live_screen.dart';
import 'bus_service.dart';
import 'bus_static_db.dart';
import 'bus_stop_screen.dart';
import 'nearby_stop.dart';
import 'ui_utils.dart';

class BusStopSearchScreen extends StatefulWidget {
  final NearbyStopService? service;

  const BusStopSearchScreen({super.key, this.service});

  @override
  State<BusStopSearchScreen> createState() => _BusStopSearchScreenState();
}

class _BusStopSearchScreenState extends State<BusStopSearchScreen> {
  late final NearbyStopService _service;
  late final bool _ownsService;
  final _controller = TextEditingController();
  List<BusRouteRef> _routes = const [];
  List<BusStopRef> _stops = const [];
  bool _busy = false;
  bool _searched = false;
  String? _error;
  BusStaticDb? _db; // 어느 쪽 정류장인지 적는 데 쓴다.

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ??
        NearbyStopService(apiKey: BusService.apiKey, routeApiKey: busRouteApiKey());
    BusStaticDb.load().then((db) {
      if (mounted) setState(() => _db = db);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var routes = <BusRouteRef>[];
    var stops = <BusStopRef>[];
    String? error;
    // 노선 검색이 막혀도(노선정보 키) 정류장 결과는 보여 준다.
    if (RegExp(r'^[0-9A-Za-z-]{1,6}$').hasMatch(q)) {
      try {
        routes = await _service.searchRoutes(q);
      } catch (e) {
        error = busLookupErrorText(e);
      }
    }
    try {
      stops = await _service.searchStops(q);
      if (stops.isNotEmpty) error = null;
    } catch (e) {
      error = busLookupErrorText(e);
    }
    if (!mounted) return;
    setState(() {
      _routes = routes;
      _stops = stops;
      _error = error;
      _searched = true;
      _busy = false;
    });
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final caption = KnueTokens.caption(isDark);
    final onBar = Theme.of(context).appBarTheme.foregroundColor; // 막대 바탕이 앱 색이라 글자도 거기 맞춘다.
    final empty = _searched && _routes.isEmpty && _stops.isEmpty;
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
          style: TextStyle(color: onBar),
          cursorColor: onBar,
          decoration: InputDecoration(
            hintText: '정류장·버스 번호 검색',
            hintStyle: TextStyle(color: onBar?.withValues(alpha: 0.9)),
            border: InputBorder.none,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: TextStyle(fontSize: 13, color: KnueTokens.warm(isDark))),
            ),
          if (empty && _error == null)
            Text('청주·세종 정류장과 버스만 찾을 수 있어요.', style: TextStyle(fontSize: 13, color: caption)),
          if (_routes.isNotEmpty || _stops.isNotEmpty)
            KnueCard(
              isDark: isDark,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    for (final r in _routes)
                      ListTile(
                        leading: const Icon(Icons.directions_bus_rounded),
                        title: Text(r.title),
                        subtitle: r.startName == null && r.endName == null
                            ? null
                            : Text([r.startName, r.endName].nonNulls.join(' ↔ ')),
                        onTap: () => _push(BusRouteLiveScreen(route: r, service: widget.service)),
                      ),
                    for (final s in _stops)
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(s.name),
                        subtitle: Text([
                          if (stopSideLabel(s, _db).isNotEmpty) stopSideLabel(s, _db),
                          s.cityCode == kSejongCityCode ? '세종' : '청주',
                        ].join(' · ')),
                        onTap: () => _push(BusStopScreen(stop: s, service: widget.service)),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
