import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/bus_favorite_stops.dart';
import 'package:knue_mate/bus_static_db.dart';
import 'package:knue_mate/bus_stop_search_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:knue_mate/bus_model.dart';
import 'package:knue_mate/bus_route_live_screen.dart';
import 'package:knue_mate/bus_stop_screen.dart';
import 'package:knue_mate/nearby_stop.dart';
import 'package:knue_mate/ui_utils.dart';

const _stop = BusStopRef(
  nodeId: 'CJB1',
  name: '오송역',
  nodeNo: '1234',
  sources: [(cityCode: 33010, nodeId: 'CJB1')],
);

const _r511 = BusRouteRef(routeId: 'R511', routeNo: '511', cityCode: 33010);
const _rB1 = BusRouteRef(routeId: 'RB1', routeNo: 'B1', cityCode: 33010);
const _arr511 = StopArrival(
    routeNo: '511', routeId: 'R511', routeType: null, stopsAway: 3, arrivalSeconds: 300, lowFloor: true);

RouteStop _rs(String id, int ord, int ud, {String? name}) => RouteStop(
    nodeId: id, nodeName: name ?? '정류장$id', nodeNo: '9$ord', nodeOrd: ord, upDownCd: ud);

BusLocation _veh(int ord, String no) =>
    BusLocation(nodeId: 'x', nodeOrd: ord, nodeNm: 'x', vehicleno: no);

class _FailService extends NearbyStopService {
  _FailService() : super(apiKey: 'x');
  @override
  Future<List<BusRouteRef>> stopRoutes(BusStopRef stop) async => throw TagoApiException('22 LIMITED_NUMBER');
  @override
  Future<(DateTime, List<StopArrival>)> arrivalsFor(BusStopRef stop, {bool force = false}) async =>
      throw TagoApiException('22 LIMITED_NUMBER');
}

class _CountFailService extends _FailService {
  int arrivalCalls = 0;
  @override
  Future<(DateTime, List<StopArrival>)> arrivalsFor(BusStopRef stop, {bool force = false}) async {
    arrivalCalls++;
    throw TagoApiException('22 LIMITED_NUMBER');
  }
}

class _StubService extends NearbyStopService {
  _StubService() : super(apiKey: 'x');
  @override
  Future<List<RouteStop>> routeStops(BusRouteRef route) async => [_rs('a', 1, 0), _rs('b', 2, 0)];
  @override
  Future<(DateTime, List<BusLocation>)> routeVehicles(BusRouteRef route, {bool force = false}) async =>
      (DateTime.now(), <BusLocation>[]);
}

/// 25분 전에 받은 값만 준다 — 그 뒤로 새로 받지 못한 것과 같다.
class _OldService extends NearbyStopService {
  final List<BusRouteRef> routes;
  _OldService(this.routes) : super(apiKey: 'x');
  @override
  Future<List<BusRouteRef>> stopRoutes(BusStopRef stop) async => routes;
  @override
  Future<(DateTime, List<StopArrival>)> arrivalsFor(BusStopRef stop, {bool force = false}) async =>
      (DateTime.now().subtract(const Duration(minutes: 25)), const [_arr511]);
}

/// 정류장 목록(60곳)은 기기에서 바로, 차 위치는 서버에서 늦게 온다.
class _SlowVehicleService extends NearbyStopService {
  _SlowVehicleService() : super(apiKey: 'x');
  @override
  Future<List<RouteStop>> routeStops(BusRouteRef route) async => [for (var i = 1; i <= 60; i++) _rs('s$i', i, 0)];
  @override
  Future<(DateTime, List<BusLocation>)> routeVehicles(BusRouteRef route, {bool force = false}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return (DateTime.now(), <BusLocation>[]);
  }
}

Widget _wrap(Widget w) => MaterialApp(home: w);

/// 앱 색을 검정으로 고른 학생의 화면 — 위쪽 막대가 검고 그 위 글자가 희다.
Widget _wrapBlackBar(Widget w) => MaterialApp(
  theme: ThemeData(
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      titleTextStyle: TextStyle(color: Colors.white, fontSize: 20),
    ),
  ),
  home: w,
);

/// 실제로 칠해지는 글자색.
Color _ink(WidgetTester tester, String text) => tester
    .widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText)).first)
    .text
    .style!
    .color!;

void main() {
  // 위젯 테스트 안에서는 큰 에셋이 읽히지 않아 먼저 읽어 둔다.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await BusStaticDb.load();
  });

  group('BusStopScreen', () {
    testWidgets('preview: 도착 줄 뒤에 도착 없는 노선, 배지 색', (tester) async {
      await tester.pumpWidget(_wrap(const BusStopScreen(
        stop: _stop,
        preview: ([_r511, _rB1], [_arr511]),
      )));
      await tester.pump();
      expect(find.text('511'), findsOneWidget);
      expect(find.text('B1'), findsOneWidget);
      expect(find.text('도착 정보 없음'), findsOneWidget);
      expect(find.text('정류장 번호 1234 · 청주'), findsOneWidget);
      final primary = Theme.of(tester.element(find.text('511'))).colorScheme.primary;
      expect(tester.widget<Text>(find.text('511')).style!.color, primary);
      expect(tester.widget<Text>(find.text('B1')).style!.color, KnueTokens.caption(false));
      expect(tester.getTopLeft(find.text('511')).dy < tester.getTopLeft(find.text('B1')).dy, isTrue);
    });

    testWidgets('줄 탭 → 노선 화면(focusNodeId = 정류장)', (tester) async {
      await tester.pumpWidget(_wrap(BusStopScreen(
        stop: _stop,
        service: _StubService(),
        preview: const ([_r511], [_arr511]),
      )));
      await tester.pump();
      await tester.tap(find.text('511'));
      await tester.pumpAndSettle();
      final s = tester.widget<BusRouteLiveScreen>(find.byType(BusRouteLiveScreen));
      expect(s.focusNodeId, _stop.nodeId);
    });

    testWidgets('경유 노선에 없는 도착은 도착의 도시 코드로 연다', (tester) async {
      await tester.pumpWidget(_wrap(BusStopScreen(
        stop: _stop,
        service: _StubService(),
        preview: const (<BusRouteRef>[], [
          StopArrival(
              routeNo: 'B1', routeId: 'SJB9', routeType: null, stopsAway: 2, arrivalSeconds: 100, lowFloor: false, cityCode: 12),
        ]),
      )));
      await tester.pump();
      await tester.tap(find.text('B1'));
      await tester.pumpAndSettle();
      expect(tester.widget<BusRouteLiveScreen>(find.byType(BusRouteLiveScreen)).route.cityCode, 12);
    });

    testWidgets('겹친 정류장에서 세종 노선을 열면 세종 쪽 정류장 id를 강조한다', (tester) async {
      const merged = BusStopRef(
        nodeId: 'CJB1',
        name: '터미널',
        sources: [(cityCode: 33010, nodeId: 'CJB1'), (cityCode: 12, nodeId: 'SJB7')],
      );
      expect(focusNodeIdForRoute(merged, 12), 'SJB7');
      expect(focusNodeIdForRoute(merged, 33010), 'CJB1');
      expect(focusNodeIdForRoute(_stop, 12), 'CJB1'); // 맞는 도시가 없으면 자기 id
      await tester.pumpWidget(_wrap(BusStopScreen(
        stop: merged,
        service: _StubService(),
        preview: const (<BusRouteRef>[], [
          StopArrival(
              routeNo: 'B1', routeId: 'SJB9', routeType: null, stopsAway: 2, arrivalSeconds: 100, lowFloor: false, cityCode: 12),
        ]),
      )));
      await tester.pump();
      await tester.tap(find.text('B1'));
      await tester.pumpAndSettle();
      expect(tester.widget<BusRouteLiveScreen>(find.byType(BusRouteLiveScreen)).focusNodeId, 'SJB7');
    });

    testWidgets('실패 뒤에도 10초 틱마다 다시 부르지 않는다(20초 간격)', (tester) async {
      final svc = _CountFailService();
      await tester.pumpWidget(_wrap(BusStopScreen(stop: _stop, service: svc)));
      await tester.pump();
      expect(svc.arrivalCalls, 1);
      await tester.pump(const Duration(seconds: 10));
      expect(svc.arrivalCalls, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('둘 다 실패하고 캐시도 없으면 빈 카드 없이 오류 글만', (tester) async {
      await tester.pumpWidget(_wrap(BusStopScreen(stop: _stop, service: _FailService())));
      await tester.pump();
      await tester.pump();
      expect(find.byType(KnueCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('묵은 도착 정보는 곧 도착으로도, 오는 버스 없음으로도 보이지 않는다', (tester) async {
      await tester.pumpWidget(_wrap(BusStopScreen(stop: _stop, service: _OldService(const [_r511]))));
      await tester.pump();
      await tester.pump();
      expect(find.text('곧 도착'), findsNothing);
      expect(find.text('도착 정보 없음'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await tester.pumpWidget(_wrap(BusStopScreen(stop: _stop, service: _OldService(const []))));
      await tester.pump();
      await tester.pump();
      expect(find.text('곧 도착'), findsNothing);
      expect(find.text('지금 이 정류장으로 오는 버스 정보가 없어요.'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('한도 오류 문구', (tester) async {
      await tester.pumpWidget(_wrap(BusStopScreen(stop: _stop, service: _FailService())));
      await tester.pump();
      await tester.pump();
      expect(find.text('오늘 버스 조회 한도에 걸렸어요. 자정에 풀려요.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('BusRouteLiveScreen', () {
    testWidgets('방향 토글·초기 방향·강조·차량', (tester) async {
      await tester.pumpWidget(_wrap(BusRouteLiveScreen(
        route: _r511,
        focusNodeId: 'x1',
        preview: (
          [
            _rs('p', 1, 0, name: '가'), _rs('q', 2, 0, name: '나'),
            _rs('x1', 3, 1, name: '다'), _rs('r', 4, 1, name: '라'),
          ],
          [_veh(2, '1111'), _veh(99, '9999')],
        ),
      )));
      await tester.pump();
      final dirs = splitRouteDirections([
        _rs('p', 1, 0, name: '가'), _rs('q', 2, 0, name: '나'),
        _rs('x1', 3, 1, name: '다'), _rs('r', 4, 1, name: '라'),
      ]);
      expect(dirs.length, 2);
      for (final d in dirs) {
        expect(find.text(d.label), findsWidgets);
      }
      // 초기 선택은 focus 정류장이 든 둘째 방향.
      expect(find.byKey(const Key('focus-stop')), findsOneWidget);
      expect(find.text('1111'), findsNothing); // 첫 방향의 차
      await tester.tap(find.text(dirs[0].label));
      await tester.pump();
      expect(find.text('1111'), findsOneWidget);
      expect(find.text('9999'), findsNothing);
      expect(find.byKey(const Key('focus-stop')), findsNothing);
    });

    testWidgets('맨 아래 갱신 글자가 폰의 손잡이 줄에 깔리지 않는다', (tester) async {
      tester.view.padding = FakeViewPadding(bottom: 34 * tester.view.devicePixelRatio);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(BusRouteLiveScreen(route: _r511, preview: ([_rs('p', 1, 0)], const []))));
      await tester.pump();
      final screen = tester.getSize(find.byType(MaterialApp)).height;
      expect(tester.getRect(find.textContaining('갱신')).bottom, lessThanOrEqualTo(screen - 34));
    });

    testWidgets('정류장 목록이 비면 안내와 다시 시도', (tester) async {
      await tester.pumpWidget(_wrap(const BusRouteLiveScreen(route: _r511, preview: (<RouteStop>[], <BusLocation>[]))));
      await tester.pump();
      expect(find.text('노선 정보를 못 받았어요.'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
    });

    testWidgets('차 위치가 늦게 와도 보던 정류장까지 내려가 있다', (tester) async {
      await tester.pumpWidget(_wrap(BusRouteLiveScreen(
        route: _r511,
        focusNodeId: 's40',
        service: _SlowVehicleService(),
      )));
      await tester.pump(); // 정류장 목록은 바로 온다
      await tester.pump(const Duration(milliseconds: 400)); // 차 위치까지 온다
      await tester.pump();
      expect(find.byKey(const Key('focus-stop')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  // 막대 바탕은 앱 색이라, 흰 카드에 맞춘 회색·검정 글자는 묻힌다.
  group('위쪽 막대의 글자는 막대 글자색을 따른다', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    final readable = greaterThan(0.6); // 검은 막대 위에서 또렷한 밝기

    testWidgets('정류장 화면의 둘째 줄과 켜진 별', (tester) async {
      await FavoriteStops.toggle(_stop);
      await tester.pumpWidget(_wrapBlackBar(const BusStopScreen(stop: _stop, preview: ([_r511], [_arr511]))));
      await tester.pumpAndSettle();
      expect(_ink(tester, '정류장 번호 1234 · 청주').computeLuminance(), readable);
      expect(tester.widget<Icon>(find.byIcon(Icons.star_rounded)).color, isNull);
    });

    testWidgets('노선 화면의 양 끝 정류장', (tester) async {
      await tester.pumpWidget(_wrapBlackBar(BusRouteLiveScreen(
        route: const BusRouteRef(routeId: 'R', routeNo: '747', cityCode: 33010, startName: '오송역', endName: '터미널'),
        preview: ([_rs('p', 1, 0)], const []),
      )));
      await tester.pump();
      expect(_ink(tester, '오송역 ↔ 터미널').computeLuminance(), readable);
    });

    testWidgets('검색칸의 안내와 입력한 글자', (tester) async {
      await tester.pumpWidget(_wrapBlackBar(BusStopSearchScreen(service: _SearchService())));
      await tester.pump();
      expect(_ink(tester, '정류장·버스 번호 검색').computeLuminance(), readable);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.style.color!.computeLuminance(), readable);
      expect(field.cursorColor.computeLuminance(), readable);
    });
  });

  group('검색·즐겨찾기', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('글자 입력은 호출 0건, 제출하면 정류장 1회·숫자면 노선 1회', (tester) async {
      final svc = _SearchService();
      await tester.pumpWidget(_wrap(BusStopSearchScreen(service: svc)));
      await tester.enterText(find.byType(TextField), '511');
      await tester.pump();
      expect(svc.stopCalls + svc.routeCalls, 0);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(svc.stopCalls, 1);
      expect(svc.routeCalls, 1);
      expect(find.text('511'), findsWidgets);
    });

    testWidgets('이름이 같은 정류장은 검색 줄에도 정류장 화면 제목에도 어느 쪽인지 적힌다', (tester) async {
      final svc = NearbyStopService(
        apiKey: 'x',
        client: MockClient((_) async =>
            http.Response('{"response":{"header":{"resultCode":"00"},"body":{"items":""}}}', 200)),
      );
      await tester.pumpWidget(_wrap(BusStopSearchScreen(service: svc)));
      await tester.enterText(find.byType(TextField), '탑연삼거리');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('월곡초등학교 방면 · 청주'), findsOneWidget);
      await tester.tap(find.text('궁평3리 방면 · 청주'));
      await tester.pumpAndSettle();
      expect(find.byType(BusStopScreen), findsOneWidget);
      expect(find.text('궁평3리 방면 · 청주'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('결과 없음 문구', (tester) async {
      final svc = _SearchService(empty: true);
      await tester.pumpWidget(_wrap(BusStopSearchScreen(service: svc)));
      await tester.enterText(find.byType(TextField), '없는곳');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('청주·세종 정류장과 버스만 찾을 수 있어요.'), findsOneWidget);
    });

    testWidgets('정류장 결과 → 정류장 화면, 노선 결과 → 노선 화면', (tester) async {
      final svc = _SearchService();
      await tester.pumpWidget(_wrap(BusStopSearchScreen(service: svc)));
      await tester.enterText(find.byType(TextField), '511');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('오송역'));
      await tester.pumpAndSettle();
      expect(find.byType(BusStopScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('511').first);
      await tester.pumpAndSettle();
      final screen = tester.widget<BusRouteLiveScreen>(find.byType(BusRouteLiveScreen));
      expect(screen.focusNodeId, isNull);
    });

    testWidgets('정류장 화면 별 버튼 → 즐겨찾기에 들어간다', (tester) async {
      await tester.pumpWidget(_wrap(const BusStopScreen(stop: _stop, preview: ([_r511], [_arr511]))));
      await tester.tap(find.byIcon(Icons.star_border_rounded));
      await tester.pumpAndSettle();
      expect(await FavoriteStops.contains('CJB1'), isTrue);
    });
  });
}

class _SearchService extends NearbyStopService {
  final bool empty;
  int stopCalls = 0, routeCalls = 0;
  _SearchService({this.empty = false}) : super(apiKey: 'x');
  @override
  Future<List<BusStopRef>> searchStops(String q) async {
    stopCalls++;
    return empty ? const [] : [_stop];
  }

  @override
  Future<List<BusRouteRef>> searchRoutes(String q) async {
    routeCalls++;
    return empty ? const [] : [_r511];
  }

  @override
  Future<List<RouteStop>> routeStops(BusRouteRef route) async => [_rs('a', 1, 0)];
  @override
  Future<(DateTime, List<BusLocation>)> routeVehicles(BusRouteRef route, {bool force = false}) async =>
      (DateTime.now(), <BusLocation>[]);
  @override
  Future<List<BusRouteRef>> stopRoutes(BusStopRef stop) async => [_r511];
  @override
  Future<(DateTime, List<StopArrival>)> arrivalsFor(BusStopRef stop, {bool force = false}) async =>
      (DateTime.now(), <StopArrival>[]);
}
