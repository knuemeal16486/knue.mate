// 내 위치에서 가장 가까운 버스 정류장과 그 정류장의 실시간 도착 정보(2026-11-12).
//
// 버스 탭의 노선 카드는 차량 위치(BusLcInfoInqireService)로 "교원대·탑연삼거리까지
// 몇 정거장"을 어림한다. 이 파일은 다른 길을 쓴다 — 국토교통부(TAGO)의
//   - 정류소정보 getCrdntPrxmtSttnList: 좌표 → 근처 정류장
//   - 도착정보   getSttnAcctoArvlPrearngeInfoList: 정류장 → 오는 버스·도착 예정(초)
// 둘 다 이미 앱에 들어 있는 BUS_API_KEY로 된다(2026-11-12 확인).
//
// 정류장은 같은 이름이 **길 양쪽에 하나씩** 있다(한국교원대정문 2107·3333). 방향이
// 다르니 정류장 번호(nodeno, 정류장 표지판의 번호)를 같이 보여 준다.
//
// ⚠️ 도시 코드는 정류장마다 다르다. 청주 터미널 같은 곳엔 세종시(citycode 12)
// 정류장이 청주 정류장과 **같은 자리·같은 번호**로 겹쳐 있고, 세종 정류장을
// 청주 코드(33010)로 물으면 빈 결과가 온다(2026-11-12 실측). 그래서 같은 번호·
// 같은 자리의 정류장은 하나로 합치고([NearbyStop.sources]) 도착 정보는 각자의
// 도시 코드로 물어 합친다.
//
// 학교 서버가 아니라 공공데이터포털로 가는 요청이다. 기기마다 부르지만 화면이
// 열려 있을 때만, 같은 정류장은 [kNearbyArrivalMinGap]보다 자주 받지 않는다.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'bus_any_stop.dart';
import 'bus_model.dart';
import 'bus_route_snapshot.dart';
import 'bus_static_db.dart';
import 'offline_cache.dart';

/// 청주시 도시 코드(TAGO).
const int kCheongjuCityCode = 33010;

/// 이 거리 안의 정류장만 "가까운 정류장"으로 친다.
const double kNearbyStopMaxMeters = 1000;

/// 고를 수 있게 보여 줄 정류장 수.
const int kNearbyStopChoices = 4;

/// 같은 정류장 도착 정보를 다시 받는 최소 간격.
const Duration kNearbyArrivalMinGap = Duration(seconds: 20);

/// 이만큼 움직이지 않았으면 근처 정류장을 다시 찾지 않는다.
const double kNearbyRelocateMeters = 100;

/// 앱이 다루는 노선(버스 탭 노선 카드). 도착 목록에서 표시해 준다.
const Set<String> kAppBusRoutes = {
  '513', '514', '518', '913', '500', '502', '503', '509', '511', '747',
};

/// 정류장 하나를 TAGO에 물을 때 쓰는 값.
typedef StopSource = ({int cityCode, String nodeId});

class NearbyStop {
  /// 대표 정류장 id(청주 것이 있으면 그것). 고른 정류장을 기억하는 데 쓴다.
  final String nodeId;
  final String name;

  /// 같은 자리·같은 번호로 겹친 정류장들(도시가 다르다). 도착 정보는 전부 물어 합친다.
  final List<StopSource> sources;

  /// 정류장 표지판의 번호. 같은 이름의 길 건너 정류장과 구분한다.
  final String? nodeNo;
  final double latitude;
  final double longitude;

  /// 내 위치에서의 직선거리(m).
  final double distanceMeters;

  const NearbyStop({
    required this.nodeId,
    required this.name,
    required this.sources,
    required this.nodeNo,
    required this.latitude,
    required this.longitude,
    required this.distanceMeters,
  });

  /// 검색·즐겨찾기가 쓰는 같은 정류장 표현.
  BusStopRef get ref => BusStopRef(
        nodeId: nodeId,
        name: name,
        nodeNo: nodeNo,
        sources: sources,
        latitude: latitude,
        longitude: longitude,
      );
}

class StopArrival {
  final String routeNo;

  /// 노선 id(CJB…). 버스 탭 노선 카드에 붙일 때 노선 번호보다 확실하다.
  final String? routeId;
  final String? routeType;

  /// 도착까지 남은 정거장 수.
  final int? stopsAway;

  /// 도착 예정까지 남은 시간(초). API가 계산한 값이다.
  final int arrivalSeconds;
  final bool lowFloor;

  /// 이 도착을 받은 도시(청주·세종 겹친 정류장에서 노선 도시를 가리는 데 쓴다).
  /// 파서는 모르므로 null — [NearbyStopService.arrivalsFor]가 단다.
  final int? cityCode;

  const StopArrival({
    required this.routeNo,
    this.routeId,
    required this.routeType,
    required this.stopsAway,
    required this.arrivalSeconds,
    required this.lowFloor,
    this.cityCode,
  });

  StopArrival withCity(int city) => StopArrival(
        routeNo: routeNo,
        routeId: routeId,
        routeType: routeType,
        stopsAway: stopsAway,
        arrivalSeconds: arrivalSeconds,
        lowFloor: lowFloor,
        cityCode: city,
      );

  bool get isAppRoute => kAppBusRoutes.contains(routeNo);
}

/// 두 좌표 사이 직선거리(m, 하버사인). 순수 함수 — 테스트 대상.
double distanceMeters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) *
          math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}

/// TAGO 응답의 item 목록. 결과가 하나면 배열이 아니라 객체로, 없으면 빈
/// 문자열("")로 온다. 순수 함수 — 테스트 대상.
List<Map<String, dynamic>> tagoItems(Map<String, dynamic> json) {
  final response = json['response'];
  if (response is! Map) {
    // 키 오류 등은 OpenAPI_ServiceResponse로 온다.
    throw TagoApiException(_tagoErrorMessage(json) ?? '알 수 없는 응답');
  }
  final header = response['header'];
  if (header is Map && header['resultCode'] != '00') {
    throw TagoApiException('${header['resultCode']} ${header['resultMsg']}');
  }
  final items = (response['body'] as Map?)?['items'];
  if (items is! Map) return const [];
  final item = items['item'];
  if (item is Map) return [item.cast<String, dynamic>()];
  if (item is List) {
    return [for (final e in item) if (e is Map) e.cast<String, dynamic>()];
  }
  return const [];
}

String? _tagoErrorMessage(Map<String, dynamic> json) {
  final r = json['OpenAPI_ServiceResponse'];
  if (r is! Map) return null;
  final h = r['cmmMsgHeader'];
  if (h is! Map) return null;
  return '${h['returnAuthMsg'] ?? h['errMsg']}';
}

class TagoApiException implements Exception {
  final String message;
  TagoApiException(this.message);
  @override
  String toString() => 'TagoApiException: $message';
}

double? _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v');

/// 같은 정류장으로 합칠 거리. 길 건너 정류장(약 30m 이상, 번호도 다르다)과
/// 섞이지 않게 번호가 같을 때만 합친다.
const double kSameStopMeters = 40;

/// 근처 정류장 응답 → 가까운 순. [kNearbyStopMaxMeters]보다 먼 것은 빼고,
/// 같은 번호·같은 자리로 겹친 다른 도시 정류장은 하나로 합친다(청주 이름을
/// 쓴다). 순수 함수 — 테스트 대상.
List<NearbyStop> parseNearbyStops(
  Map<String, dynamic> json, {
  required double userLat,
  required double userLng,
}) {
  final raw = <(NearbyStop, int)>[];
  for (final e in tagoItems(json)) {
    final lat = _num(e['gpslati']);
    final lng = _num(e['gpslong']);
    final id = e['nodeid']?.toString();
    final name = e['nodenm']?.toString().trim();
    if (lat == null || lng == null || id == null || name == null || name.isEmpty) {
      continue;
    }
    final d = distanceMeters(userLat, userLng, lat, lng);
    if (d > kNearbyStopMaxMeters) continue;
    final city = _num(e['citycode'])?.round() ?? kCheongjuCityCode;
    raw.add((
      NearbyStop(
        nodeId: id,
        name: name,
        sources: [(cityCode: city, nodeId: id)],
        nodeNo: e['nodeno']?.toString(),
        latitude: lat,
        longitude: lng,
        distanceMeters: d,
      ),
      city,
    ));
  }
  // 청주 정류장을 먼저 두어 합칠 때 대표가 되게 한다.
  raw.sort((a, b) {
    final ac = a.$2 == kCheongjuCityCode ? 0 : 1;
    final bc = b.$2 == kCheongjuCityCode ? 0 : 1;
    if (ac != bc) return ac - bc;
    return a.$1.distanceMeters.compareTo(b.$1.distanceMeters);
  });

  final out = <NearbyStop>[];
  for (final (stop, _) in raw) {
    final i = out.indexWhere((o) =>
        stop.nodeNo != null &&
        o.nodeNo == stop.nodeNo &&
        distanceMeters(o.latitude, o.longitude, stop.latitude, stop.longitude) < kSameStopMeters);
    if (i < 0) {
      out.add(stop);
      continue;
    }
    final o = out[i];
    out[i] = NearbyStop(
      nodeId: o.nodeId,
      name: o.name,
      sources: [...o.sources, ...stop.sources],
      nodeNo: o.nodeNo,
      latitude: o.latitude,
      longitude: o.longitude,
      distanceMeters: math.min(o.distanceMeters, stop.distanceMeters),
    );
  }
  out.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
  return out;
}

/// 도착 정보 응답 → 빨리 오는 순. 같은 노선 차가 여럿이면 다 둔다.
/// 순수 함수 — 테스트 대상.
List<StopArrival> parseStopArrivals(Map<String, dynamic> json) {
  final out = <StopArrival>[];
  for (final e in tagoItems(json)) {
    final routeNo = e['routeno']?.toString().trim();
    final sec = _num(e['arrtime']);
    if (routeNo == null || routeNo.isEmpty || sec == null) continue;
    out.add(StopArrival(
      routeNo: routeNo,
      routeId: e['routeid']?.toString(),
      routeType: e['routetp']?.toString(),
      stopsAway: _num(e['arrprevstationcnt'])?.round(),
      arrivalSeconds: sec.round(),
      lowFloor: e['vehicletp']?.toString().contains('저상') ?? false,
    ));
  }
  out.sort((a, b) => a.arrivalSeconds.compareTo(b.arrivalSeconds));
  return out;
}

/// 받은 뒤 [elapsed]가 지났을 때 남은 시간 표시. 순수 함수 — 테스트 대상.
String formatArrivalIn(int arrivalSeconds, Duration elapsed) {
  final left = arrivalSeconds - elapsed.inSeconds;
  if (left < 60) return '곧 도착';
  return '${(left / 60).floor()}분 후';
}

/// 받은 뒤 [elapsed]가 지났을 때 아직 보여도 되는 도착. 지나간 차는 뺀다. null이면 묵어서
/// 지금은 모른다는 뜻이다(빈 목록 = 오는 버스 없음과 다르다). 순수 함수 — 테스트 대상.
List<StopArrival>? liveArrivals(List<StopArrival> list, Duration elapsed) {
  if (elapsed > kBusSnapshotMaxAge) return null;
  final live = [
    for (final a in list)
      if (a.arrivalSeconds - elapsed.inSeconds >= -60) a, // 예정보다 조금 늦는 차는 남긴다.
  ];
  return live.isEmpty && list.isNotEmpty ? null : live;
}

/// 거리 표시("120m", "1.2km"). 순수 함수 — 테스트 대상.
String formatStopDistance(double meters) {
  if (meters < 1000) return '${(meters / 10).round() * 10}m';
  return '${(meters / 1000).toStringAsFixed(1)}km';
}

/// 근처 정류장·도착 정보를 받는다. 결과는 메모리에만 둔다.
class NearbyStopService {
  NearbyStopService({
    required this.apiKey,
    String? routeApiKey,
    http.Client? client,
    Future<BusStaticDb?> Function()? staticDb,
  })  : routeApiKey = (routeApiKey == null || routeApiKey.isEmpty) ? apiKey : routeApiKey,
        _client = client ?? http.Client(),
        _loadDb = staticDb ?? BusStaticDb.load;

  final String apiKey;

  /// 청주 정적 DB. null이면(읽기 실패·테스트) 모든 도시를 API로 묻는다.
  final Future<BusStaticDb?> Function() _loadDb;

  /// 노선정보(BusRouteInfoInqireService) 전용 키 — 서비스별로 승인이 따로다. 없으면 [apiKey].
  final String routeApiKey;
  final http.Client _client;

  static const _base = 'https://apis.data.go.kr/1613000';
  static const _timeout = Duration(seconds: 6);

  final Map<String, (DateTime, List<StopArrival>)> _arrivalCache = {};
  (double, double, List<NearbyStop>)? _lastStops;

  Future<Map<String, dynamic>> _get(String path, Map<String, String> query) async {
    final key = path.startsWith('BusRouteInfoInqireService/') ? routeApiKey : apiKey;
    if (key.isEmpty) throw TagoApiException('BUS_API_KEY 없음');
    final uri = Uri.parse('$_base/$path').replace(queryParameters: {
      'serviceKey': key,
      '_type': 'json',
      ...query,
    });
    final res = await _client.get(uri).timeout(_timeout);
    if (res.statusCode != 200) throw TagoApiException('HTTP ${res.statusCode}');
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map) throw TagoApiException('JSON 아님');
    return body.cast<String, dynamic>();
  }

  /// 가까운 정류장들. 지난번 위치에서 [kNearbyRelocateMeters] 안이면 다시
  /// 묻지 않는다.
  Future<List<NearbyStop>> nearbyStops(double lat, double lng) async {
    final last = _lastStops;
    if (last != null &&
        distanceMeters(last.$1, last.$2, lat, lng) < kNearbyRelocateMeters) {
      return last.$3;
    }
    final json = await _get('BusSttnInfoInqireService/getCrdntPrxmtSttnList', {
      'gpsLati': '$lat',
      'gpsLong': '$lng',
      'numOfRows': '30',
    });
    final stops = parseNearbyStops(json, userLat: lat, userLng: lng);
    _lastStops = (lat, lng, stops);
    return stops;
  }

  /// 정류장에 오는 버스. 겹친 정류장([NearbyStop.sources])은 각자의 도시 코드로
  /// 물어 합친다. [force]가 아니면 [kNearbyArrivalMinGap] 안에서는 지난 값을
  /// 준다. 돌려주는 시각은 그 값을 받은 때다.
  Future<(DateTime, List<StopArrival>)> arrivals(NearbyStop stop, {bool force = false}) =>
      arrivalsFor(stop.ref, force: force);

  /// [arrivals]와 같은 일을 검색·즐겨찾기 정류장([BusStopRef])으로 한다.
  Future<(DateTime, List<StopArrival>)> arrivalsFor(BusStopRef stop, {bool force = false}) async {
    final cached = _arrivalCache[stop.nodeId];
    final now = DateTime.now();
    if (!force && cached != null && now.difference(cached.$1) < kNearbyArrivalMinGap) {
      return cached;
    }
    final lists = await Future.wait([
      for (final src in stop.sources)
        _get('ArvlInfoInqireService/getSttnAcctoArvlPrearngeInfoList', {
          'cityCode': '${src.cityCode}',
          'nodeId': src.nodeId,
          'numOfRows': '100',
        }).then((j) => [for (final a in parseStopArrivals(j)) a.withCity(src.cityCode)]),
    ]);
    final merged = [for (final l in lists) ...l]
      ..sort((a, b) => a.arrivalSeconds.compareTo(b.arrivalSeconds));
    final result = (now, merged);
    _arrivalCache[stop.nodeId] = result;
    return result;
  }

  // ---- 아무 정류장·노선 조회(2026-12-13) ----
  // 오류는 삼키지 않는다(한도 초과가 "결과 없음"으로 읽히면 안 된다).

  final Map<String, (DateTime, List<BusLocation>)> _vehicleCache = {};

  /// 여러 출처를 한꺼번에 묻고 일부만 실패하면 성공한 것만 쓴다. 전부 실패하면 첫 예외.
  Future<List<T>> _gather<T>(List<Future<List<T>>> jobs) async {
    final out = <T>[];
    Object? firstError;
    for (final r in await Future.wait([
      for (final j in jobs) j.then<Object>((v) => v, onError: (Object e) => e),
    ])) {
      if (r is List<T>) {
        out.addAll(r);
      } else {
        firstError ??= r;
      }
    }
    if (out.isEmpty && firstError != null) throw firstError;
    return out;
  }

  /// 캐시에는 TAGO 원본 item을 두고 읽을 때 다시 해석한다(원본 그대로라 파서가 바뀌어도 캐시가 맞는다).
  static Map<String, dynamic> _wrap(List items) => {
        'response': {
          'header': {'resultCode': '00'},
          'body': {'items': {'item': items}},
        },
      };

  /// 검색 때 API로 물을 도시. 정적 DB가 있으면 청주는 DB로 찾으니 뺀다.
  static List<int> _remoteCities(BusStaticDb? db) =>
      [for (final c in kBusSearchCities) if (db == null || c != kCheongjuCityCode) c];

  /// 로컬 결과가 있으면 원격 실패는 삼키고 로컬만 돌려준다(한도 때문에 검색이 전부 비지 않게).
  Future<List<T>> _remoteOrThrowIfNoLocal<T>(int localCount, Future<List<T>> Function() remote) async {
    try {
      return await remote();
    } catch (e) {
      if (localCount == 0) rethrow;
      return const [];
    }
  }

  /// 이름(숫자만이면 정류장 번호)으로 청주·세종 정류장을 찾는다. 청주 이름 검색은
  /// 정적 DB로 하고(호출 없음), 세종과 번호 검색은 API로 한다.
  Future<List<BusStopRef>> searchStops(String query) async {
    final q = query.trim();
    final byNo = RegExp(r'^\d+$').hasMatch(q);
    final db = byNo ? null : await _loadDb();
    final local = db?.searchStops(q) ?? const <BusStopRef>[];
    final cities = byNo ? kBusSearchCities : _remoteCities(db);
    final remote = cities.isEmpty
        ? const <BusStopRef>[]
        : await _remoteOrThrowIfNoLocal(local.length, () => _gather([
            for (final city in cities)
              _get('BusSttnInfoInqireService/getSttnNoList', {
                'cityCode': '$city',
                if (byNo) 'nodeNo': q else 'nodeNm': q,
                'numOfRows': '50',
              }).then((j) => parseStopSearch(j, city)),
          ]));
    return rankStopSearch(mergeSameStops([...local, ...remote]), q);
  }

  /// 노선 번호로 찾는다. 번호꼴이 아니면 묻지 않는다. 청주는 정적 DB, 세종은 API.
  Future<List<BusRouteRef>> searchRoutes(String routeNo) async {
    final q = routeNo.trim();
    if (!RegExp(r'^[0-9A-Za-z-]{1,6}$').hasMatch(q)) return const [];
    final db = await _loadDb();
    final local = db?.searchRoutes(q) ?? const <BusRouteRef>[];
    final cities = _remoteCities(db);
    final remote = cities.isEmpty
        ? const <BusRouteRef>[]
        : await _remoteOrThrowIfNoLocal(local.length, () => _gather([
            for (final city in cities)
              _get('BusRouteInfoInqireService/getRouteNoList', {
                'cityCode': '$city',
                'routeNo': q,
                'numOfRows': '50',
              }).then((j) => parseRouteList(j, city)),
          ]));
    // 부분 일치로 오는 값(1513 등)은 뺀다.
    return [for (final r in [...local, ...remote]) if (r.routeNo.startsWith(q)) r];
  }

  /// 정류장을 지나는 노선. 청주 정류장은 정적 DB에서 바로 읽고(DB에 없으면 API),
  /// 나머지 도시만 API로 묻는다(7일 캐시, routeId로 중복 제거).
  Future<List<BusRouteRef>> stopRoutes(BusStopRef stop) async {
    final db = await _loadDb();
    final local = <BusRouteRef>[];
    final remoteSources = <StopSource>[];
    for (final src in stop.sources) {
      final l = db != null && src.cityCode == kCheongjuCityCode
          ? db.routesOfStop(src.nodeId)
          : const <BusRouteRef>[];
      if (l.isEmpty) {
        remoteSources.add(src);
      } else {
        local.addAll(l);
      }
    }
    final remote = remoteSources.isEmpty
        ? const <BusRouteRef>[]
        : await _stopRoutesRemote(stop, remoteSources);
    final seen = <String>{};
    return [
      for (final r in [...local, ...remote])
        if (seen.add(r.routeId)) r,
    ];
  }

  Future<List<BusRouteRef>> _stopRoutesRemote(BusStopRef stop, List<StopSource> sources) async {
    final key = 'bus_stop_routes_${stop.nodeId}';
    final hit = await JsonCache.load(key, maxAge: kBusLookupCacheAge);
    final raw = <Map<String, dynamic>>[];
    if (hit is List) {
      for (final e in hit) {
        if (e is Map && e['c'] is int && e['i'] is Map) {
          raw.add({'c': e['c'], 'i': (e['i'] as Map).cast<String, dynamic>()});
        }
      }
    }
    if (raw.isEmpty) {
      var partial = false;
      raw.addAll(await _gather([
        for (final src in sources)
          _get('BusSttnInfoInqireService/getSttnThrghRouteList', {
            'cityCode': '${src.cityCode}',
            'nodeid': src.nodeId,
            'numOfRows': '100',
          }).then((j) => [
                for (final i in tagoItems(j)) {'c': src.cityCode, 'i': i},
              ]).catchError((Object e) {
                partial = true;
                throw e;
              }),
      ]));
      // 일부 도시가 실패한 값·빈 값은 7일 동안 굳히지 않는다.
      if (!partial && raw.isNotEmpty) await JsonCache.save(key, raw);
    }
    final seen = <String>{};
    return [
      for (final e in raw)
        for (final r in parseRouteList(_wrap([e['i']]), e['c'] as int))
          if (seen.add(r.routeId)) r,
    ];
  }

  /// 노선이 지나는 정류장 전부(양방향, 7일 캐시). 못 받으면 청주 노선은 앱에 든 자료를 준다.
  Future<List<RouteStop>> routeStops(BusRouteRef route) async {
    final key = 'bus_route_stops_${route.cityCode}_${route.routeId}';
    final hit = await JsonCache.load(key, maxAge: kBusLookupCacheAge);
    List<Map<String, dynamic>> items;
    if (hit is List && hit.isNotEmpty) {
      items = [for (final e in hit) if (e is Map) e.cast<String, dynamic>()];
    } else {
      try {
        items = tagoItems(await _get('BusRouteInfoInqireService/getRouteAcctoThrghSttnList', {
          'cityCode': '${route.cityCode}',
          'routeId': route.routeId,
          'numOfRows': '300',
        }));
      } catch (_) {
        // 노선정보는 승인을 따로 받는 서비스라 키가 없을 수 있다. 청주 노선은 앱에 든 자료로 보여 준다.
        final own = kRouteStopsSnapshot[route.routeId] ??
            (await _loadDb())?.stopsOfRoute(route.routeId) ??
            const <RouteStop>[];
        if (own.isEmpty) rethrow;
        return own;
      }
      if (items.isNotEmpty) await JsonCache.save(key, items);
    }
    return [for (final e in items) RouteStop.fromJson(e)];
  }

  /// 노선의 지금 차 위치. [force]가 아니면 [kRouteVehicleMinGap] 안엔 지난 값.
  Future<(DateTime, List<BusLocation>)> routeVehicles(BusRouteRef route, {bool force = false}) async {
    final key = '${route.cityCode}_${route.routeId}';
    final cached = _vehicleCache[key];
    final now = DateTime.now();
    if (!force && cached != null && now.difference(cached.$1) < kRouteVehicleMinGap) {
      return cached;
    }
    final json = await _get('BusLcInfoInqireService/getRouteAcctoBusLcList', {
      'cityCode': '${route.cityCode}',
      'routeId': route.routeId,
      'numOfRows': '100',
    });
    final result = (now, [for (final e in tagoItems(json)) BusLocation.fromJson(e)]);
    _vehicleCache[key] = result;
    return result;
  }

  void dispose() {
    try {
      _client.close();
    } catch (e) {
      debugPrint('NearbyStopService.dispose: $e');
    }
  }
}
