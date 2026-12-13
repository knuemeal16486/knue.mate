import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/bus_favorite_stops.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/nearby_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _s = BusStopRef(
  nodeId: 'CJB1',
  name: '오송역',
  nodeNo: '1234',
  sources: [(cityCode: 33010, nodeId: 'CJB1')],
);

class _Svc extends NearbyStopService {
  int calls = 0;
  _Svc() : super(apiKey: 'x');
  @override
  Future<(DateTime, List<StopArrival>)> arrivalsFor(BusStopRef stop, {bool force = false}) async {
    calls++;
    return (
      DateTime.now(),
      [
        const StopArrival(routeNo: '747', routeType: null, stopsAway: 5, arrivalSeconds: 660, lowFloor: false),
        const StopArrival(routeNo: '511', routeType: null, stopsAway: 2, arrivalSeconds: 180, lowFloor: false),
      ]
    );
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('toggle 두 번 → 추가 후 제거', () async {
    expect(await FavoriteStops.toggle(_s), isTrue);
    expect(await FavoriteStops.contains('CJB1'), isTrue);
    expect((await FavoriteStops.load()).single.name, '오송역');
    expect(await FavoriteStops.toggle(_s), isFalse);
    expect(await FavoriteStops.load(), isEmpty);
  });

  test('깨진 저장값은 빈 목록', () async {
    for (final v in ['not json', '[{"x":1}]']) {
      SharedPreferences.setMockInitialValues({FavoriteStops.key: v});
      expect(await FavoriteStops.load(), isEmpty);
    }
  });

  test('설정 초기화에도 즐겨찾기는 남는다', () async {
    await FavoriteStops.toggle(_s);
    await PreferencesService.resetSettings();
    expect(await FavoriteStops.load(), hasLength(1));
  });

  testWidgets('즐겨찾기가 없으면 아무것도 안 그리고 호출도 없다', (tester) async {
    final svc = _Svc();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FavoriteStopsSection(isDark: false, service: svc))));
    await tester.pumpAndSettle();
    expect(find.byType(InkWell), findsNothing);
    expect(svc.calls, 0);
  });

  testWidgets('즐겨찾기 줄에 이름과 빠른 순 도착 요약', (tester) async {
    await FavoriteStops.toggle(_s);
    final svc = _Svc();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FavoriteStopsSection(isDark: false, service: svc))));
    await tester.pumpAndSettle();
    expect(find.text('오송역'), findsOneWidget);
    expect(find.text('511 3분 · 747 11분'), findsOneWidget);
  });
}
