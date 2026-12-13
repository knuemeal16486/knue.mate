// 즐겨찾기 정류장(2026-12-13). 기기에만 저장한다 — Firestore 없음.
// 키 `bus_favorite_stops`는 kSettingKeys에 넣지 않는다(설정 초기화에도 남는다).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bus_any_stop.dart';
import 'bus_service.dart';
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

  static Future<bool> contains(String nodeId) async =>
      (await load()).any((s) => s.nodeId == nodeId);
}

/// "511 3분 · 747 11분" — 빠른 순 서로 다른 노선 2개. 순수 함수 — 테스트 대상.
String favoriteSummary(List<StopArrival> arrivals) {
  final sorted = [...arrivals]..sort((a, b) => a.arrivalSeconds.compareTo(b.arrivalSeconds));
  final seen = <String>{};
  final parts = <String>[];
  for (final a in sorted) {
    if (!seen.add(a.routeNo)) continue;
    final m = a.arrivalSeconds ~/ 60;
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

class FavoriteStopsSectionState extends State<FavoriteStopsSection> {
  late final NearbyStopService _service;
  late final bool _ownsService;
  List<BusStopRef> _stops = const [];
  final Map<String, String> _summary = {};

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ??
        NearbyStopService(apiKey: BusService.apiKey, routeApiKey: busRouteApiKey());
    refresh();
  }

  @override
  void dispose() {
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  /// 목록을 다시 읽고 앞 3개의 도착 요약을 받는다. 당겨서 새로 고침이 부른다.
  Future<void> refresh({bool force = false}) async {
    final stops = await FavoriteStops.load();
    if (!mounted) return;
    setState(() => _stops = stops);
    for (final s in stops.take(kFavoriteSummaryCount)) {
      try {
        final (_, list) = await _service.arrivalsFor(s, force: force);
        if (!mounted) return;
        setState(() => _summary[s.nodeId] = favoriteSummary(list));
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: KnueCard(
        isDark: widget.isDark,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            for (final s in _stops)
              InkWell(
                onTap: () => _open(s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.star_rounded, size: 18, color: KnueTokens.warm(widget.isDark)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(s.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                      if (s.nodeNo != null) ...[
                        const SizedBox(width: 6),
                        Text(s.nodeNo!, style: TextStyle(fontSize: 12, color: caption)),
                      ],
                      const Spacer(),
                      if ((_summary[s.nodeId] ?? '').isNotEmpty)
                        Text(_summary[s.nodeId]!, style: TextStyle(fontSize: 12, color: caption)),
                      const SizedBox(width: 6),
                      Text('›', style: TextStyle(fontSize: 16, color: caption)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
