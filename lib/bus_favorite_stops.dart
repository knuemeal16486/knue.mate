// 즐겨찾기 정류장(2026-12-13). 기기에만 저장한다 — Firestore 없음.
// 키 `bus_favorite_stops`는 kSettingKeys에 넣지 않는다(설정 초기화에도 남는다).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bus_any_stop.dart';
import 'bus_service.dart';
import 'bus_static_db.dart';
import 'bus_stop_screen.dart';
import 'nearby_stop.dart';
import 'ui_utils.dart';

/// 도착 요약을 받는 앞쪽 즐겨찾기 수(나머지는 이름만 — 호출을 아낀다).
const int kFavoriteSummaryCount = 3;

class FavoriteStops {
  static const key = 'bus_favorite_stops';

  /// 저장값이 깨졌거나 옛 형식이면 빈 목록(앱이 죽지 않게).
  static Future<List<BusStopRef>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return const [];
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (BusStopRef.fromJson(e) case final s?) s,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// 있으면 빼고 없으면 맨 뒤에 더한다. 추가되면 true.
  static Future<bool> toggle(BusStopRef stop) async {
    final list = [...await load()];
    final had = list.remove(stop);
    if (!had) list.add(stop);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode([for (final s in list) s.toJson()]));
    return !had;
  }

  static Future<bool> contains(String nodeId) async => (await load()).any((s) => s.nodeId == nodeId);
}

/// 이보다 오래된 요약은 숨긴다(받은 값을 현재처럼 보이지 않게).
const Duration kFavoriteSummaryMaxAge = Duration(minutes: 2);

/// "511 3분 · 747 11분" — 빠른 순 서로 다른 노선 2개. 순수 함수 — 테스트 대상.
/// [elapsed]는 받은 뒤 지난 시간 — 도착 초에서 빼고, 이미 지난 차는 뺀다.
/// [kFavoriteSummaryMaxAge]보다 오래되면 빈 문자열.
String favoriteSummary(List<StopArrival> arrivals, {Duration elapsed = Duration.zero}) {
  if (elapsed > kFavoriteSummaryMaxAge) return '';
  final left = <(StopArrival, int)>[
    for (final a in arrivals)
      if (a.arrivalSeconds - elapsed.inSeconds >= 0) (a, a.arrivalSeconds - elapsed.inSeconds),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  final seen = <String>{};
  final parts = <String>[];
  for (final (a, sec) in left) {
    if (!seen.add(a.routeNo)) continue;
    final m = sec ~/ 60;
    parts.add('${a.routeNo} ${m < 1 ? '곧' : '$m분'}');
    if (parts.length == 2) break;
  }
  return parts.join(' · ');
}

class FavoriteStopsSection extends StatefulWidget {
  final bool isDark;
  final NearbyStopService? service;

  const FavoriteStopsSection({super.key, required this.isDark, this.service});

  @override
  State<FavoriteStopsSection> createState() => FavoriteStopsSectionState();
}

class FavoriteStopsSectionState extends State<FavoriteStopsSection> with WidgetsBindingObserver {
  late final NearbyStopService _service;
  late final bool _ownsService;
  List<BusStopRef> _stops = const [];
  // 도착 목록과 받은 시각. 그릴 때 지난 시간을 빼서 요약을 만든다.
  final Map<String, (DateTime, List<StopArrival>)> _summary = {};
  BusStaticDb? _db; // 어느 쪽 정류장인지 적는 데 쓴다.

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? NearbyStopService(apiKey: BusService.apiKey, routeApiKey: busRouteApiKey());
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  /// 목록을 다시 읽고 앞 3개의 도착 요약을 받는다. 당겨서 새로 고침이 부른다.
  Future<void> refresh({bool force = false}) async {
    final stops = await FavoriteStops.load();
    if (!mounted) return;
    setState(() {
      _stops = stops;
      _summary.removeWhere((id, _) => !stops.any((s) => s.nodeId == id));
    });
    if (stops.isNotEmpty && _db == null) {
      // 이름과 도착 시간은 이걸 기다리지 않는다.
      BusStaticDb.load().then((db) {
        if (mounted) setState(() => _db = db);
      });
    }
    for (final s in stops.take(kFavoriteSummaryCount)) {
      try {
        final (at, list) = await _service.arrivalsFor(s, force: force);
        if (!mounted) return;
        setState(() => _summary[s.nodeId] = (at, list));
      } catch (_) {
        // 요약은 덤이라 실패하면 이름만 둔다.
      }
    }
  }

  Future<void> _open(BusStopRef s) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BusStopScreen(stop: s)));
    if (mounted) refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_stops.isEmpty) return const SizedBox.shrink();
    final caption = KnueTokens.caption(widget.isDark);
    final now = DateTime.now();
    String summaryOf(String id) {
      final e = _summary[id];
      return e == null ? '' : favoriteSummary(e.$2, elapsed: now.difference(e.$1));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: KnueCard(
        isDark: widget.isDark,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            for (final s in _stops)
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => _open(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Icon(Icons.star_rounded, size: 18, color: KnueTokens.warm(widget.isDark)),
                        const SizedBox(width: 8),
                        // 한 줄에 들어가면 도착 요약은 오른쪽 끝, 모자라면(좁은 화면·큰 글씨) 이름 아래로.
                        Expanded(
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                  ),
                                  if (stopSideLabel(s, _db).isNotEmpty)
                                    Text(
                                      stopSideLabel(s, _db),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12, color: caption),
                                    ),
                                ],
                              ),
                              if (summaryOf(s.nodeId).isNotEmpty)
                                Text(summaryOf(s.nodeId), style: TextStyle(fontSize: 12, color: caption)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('›', style: TextStyle(fontSize: 16, color: caption)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
