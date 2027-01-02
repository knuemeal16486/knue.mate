// 정류장 화면 — 한 정류장을 지나는 모든 노선과 실시간 도착(2026-12-13).
// 정렬·합치기는 bus_any_stop.dart(순수 함수), 호출은 NearbyStopService.

import 'dart:async';

import 'package:flutter/material.dart';

import 'bus_any_stop.dart';
import 'bus_favorite_stops.dart';
import 'bus_route_live_screen.dart';
import 'bus_service.dart';
import 'bus_static_db.dart';
import 'nearby_stop.dart';
import 'ui_utils.dart';

/// "방금"·"n초 전"·"n분 전".
String busAgoLabel(Duration d) {
  if (d.inSeconds < 10) return '방금';
  if (d.inSeconds < 60) return '${d.inSeconds}초 전';
  return '${d.inMinutes}분 전';
}

/// 노선 배지 + 도착 시간 한 줄. 버스 탭 가까운 정류장 카드와 정류장 화면이 같이 쓴다.
/// [arrival]이 null이면 도착 정보 없는 노선 줄(흐리게).
class StopArrivalRow extends StatelessWidget {
  final String routeNo;
  final bool isAppRoute;
  final StopArrival? arrival;
  final Duration elapsed;
  final bool isDark;
  final VoidCallback? onTap;

  const StopArrivalRow({
    super.key,
    required this.routeNo,
    required this.isAppRoute,
    required this.arrival,
    required this.elapsed,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final a = arrival;
    final caption = KnueTokens.caption(isDark);
    final badgeColor = isAppRoute ? Theme.of(context).colorScheme.primary : caption;
    final soon = a != null && a.arrivalSeconds - elapsed.inSeconds < 180;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Container(
              constraints: const BoxConstraints(minWidth: 52),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                routeNo,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: badgeColor),
              ),
            ),
            const SizedBox(width: 12),
            if (a == null)
              Text('도착 정보 없음', style: TextStyle(fontSize: 13, color: caption))
            else ...[
              Text(
                formatArrivalIn(a.arrivalSeconds, elapsed),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: KnueTokens.tabularFigures,
                  color: soon ? KnueTokens.warm(isDark) : null,
                ),
              ),
              const SizedBox(width: 8),
              if (a.stopsAway != null)
                Text('${a.stopsAway}정거장 전', style: TextStyle(fontSize: 12, color: caption)),
              const Spacer(),
              if (a.lowFloor) Text('저상', style: TextStyle(fontSize: 11, color: caption)),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

/// 노선을 열 때 강조할 정류장 id — 노선 도시와 같은 도시의 정류장 id(겹친 정류장은 도시마다 다르다).
String focusNodeIdForRoute(BusStopRef stop, int routeCityCode) => stop.sources
    .firstWhere((s) => s.cityCode == routeCityCode, orElse: () => (cityCode: stop.cityCode, nodeId: stop.nodeId))
    .nodeId;

class BusStopScreen extends StatefulWidget {
  final BusStopRef stop;
  final NearbyStopService? service;

  /// 화면 확인·테스트용. 넣으면 네트워크·타이머 없이 이 값을 그린다.
  final (List<BusRouteRef>, List<StopArrival>)? preview;

  const BusStopScreen({super.key, required this.stop, this.service, this.preview});

  @override
  State<BusStopScreen> createState() => _BusStopScreenState();
}

class _BusStopScreenState extends State<BusStopScreen> with WidgetsBindingObserver {
  static const Duration _tick = Duration(seconds: 10);
  DateTime? _lastAttempt;

  late final NearbyStopService _service;
  late final bool _ownsService;
  List<BusRouteRef> _routes = const [];
  List<StopArrival> _arrivals = const [];
  DateTime? _fetchedAt;
  String? _error;
  bool _busy = false;
  bool _routeOpen = false;
  Timer? _timer;
  bool _fav = false;
  BusStaticDb? _db; // 어느 쪽 정류장인지 적는 데 쓴다.

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null && widget.preview == null;
    _service = widget.service ?? NearbyStopService(apiKey: BusService.apiKey, routeApiKey: busRouteApiKey());
    FavoriteStops.contains(widget.stop.nodeId).then((v) {
      if (mounted) setState(() => _fav = v);
    });
    BusStaticDb.load().then((db) {
      if (mounted) setState(() => _db = db);
    });
    final p = widget.preview;
    if (p != null) {
      _routes = p.$1;
      _arrivals = p.$2;
      _fetchedAt = DateTime.now();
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
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_routeOpen) return; // 노선 화면이 위에 있으면 이 화면은 쉰다.
    if (state == AppLifecycleState.resumed) {
      _load();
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
      if (at == null || DateTime.now().difference(at) >= kNearbyArrivalMinGap) {
        _load();
      } else {
        setState(() {}); // "n분 후"를 다시 센다.
      }
    });
  }

  Future<void> _load({bool force = false}) async {
    if (_busy) return;
    setState(() => _busy = true); // 돌아온 사이 지나간 차는 새로 받기 전에 뺀다.
    _lastAttempt = DateTime.now(); // 실패해도 20초 간격을 지킨다.
    String? error;
    try {
      // 경유 노선과 도착은 따로 실패할 수 있다 — 경유 노선이 실패해도 도착만으로 그린다.
      if (_routes.isEmpty) {
        try {
          _routes = await _service.stopRoutes(widget.stop);
        } catch (e) {
          error = busLookupErrorText(e);
        }
      }
      try {
        final (at, list) = await _service.arrivalsFor(widget.stop, force: force);
        _arrivals = list;
        _fetchedAt = at;
        // 도착은 받았으니 경유 노선 실패는 조용히 둔다.
        error = null;
      } catch (e) {
        error = busLookupErrorText(e);
      }
    } finally {
      _busy = false;
    }
    if (mounted) setState(() => _error = error);
  }

  Future<void> _open(StopBoardRow row) async {
    final route = row.route ??
        (row.routeId == null
            ? null
            : BusRouteRef(routeId: row.routeId!, routeNo: row.routeNo, cityCode: row.arrival?.cityCode ?? widget.stop.cityCode));
    if (route == null) return;
    // 노선 화면이 위에 있는 동안 이 화면은 갱신하지 않는다.
    _timer?.cancel();
    _routeOpen = true;
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => BusRouteLiveScreen(
          route: route,
          focusNodeId: focusNodeIdForRoute(widget.stop, route.cityCode),
          service: widget.service,
        ),
      ));
    } finally {
      _routeOpen = false;
    }
    if (mounted && widget.preview == null) {
      _load();
      _startTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final caption = KnueTokens.caption(isDark);
    final at = _fetchedAt;
    final elapsed = at == null ? Duration.zero : DateTime.now().difference(at);
    final live = at == null ? null : liveArrivals(_arrivals, elapsed);
    final rows = stopBoardRows(_routes, live ?? const []);
    final city = widget.stop.cityCode == kSejongCityCode ? '세종' : '청주';
    final side = stopSideLabel(widget.stop, _db);
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: _fav ? '즐겨찾기 해제' : '즐겨찾기',
            icon: Icon(_fav ? Icons.star_rounded : Icons.star_border_rounded),
            onPressed: () async {
              final added = await FavoriteStops.toggle(widget.stop);
              if (mounted) setState(() => _fav = added);
            },
          ),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.stop.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text(
              [
                if (side.isNotEmpty) side == widget.stop.nodeNo ? '정류장 번호 $side' : side,
                city,
              ].join(' · '),
              // 색은 막대의 글자색을 물려받는다 — 막대 바탕은 앱 색이라 카드용 회색은 묻힌다.
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: TextStyle(fontSize: 13, color: KnueTokens.warm(isDark))),
              ),
            if (rows.isEmpty && live == null && _error == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
              )
            else if (rows.isEmpty && _error == null)
              Text('지금 이 정류장으로 오는 버스 정보가 없어요.', style: TextStyle(fontSize: 13, color: caption))
            else if (rows.isNotEmpty)
              KnueCard(
                isDark: isDark,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  children: [
                    for (final r in rows)
                      StopArrivalRow(
                        routeNo: r.route?.title ?? r.routeNo,
                        isAppRoute: kAppBusRoutes.contains(r.routeNo),
                        arrival: r.arrival,
                        elapsed: elapsed,
                        isDark: isDark,
                        onTap: () => _open(r),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            if (at != null)
              Text('도착 예정 시간 · ${busAgoLabel(elapsed)} 갱신',
                  style: TextStyle(fontSize: 11, color: caption)),
          ],
        ),
      ),
    );
  }
}
