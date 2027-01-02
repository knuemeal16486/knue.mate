// 가까운 정류장 카드 — 새로 받지 못한 채 묵은 도착 정보를 지금 것처럼 보이지 않는다(2027-01-02).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/nearby_stop.dart';
import 'package:knue_mate/nearby_stop_card.dart';

const _stop = NearbyStop(
  nodeId: 'CJB1',
  name: '오송역',
  nodeNo: '1234',
  sources: [(cityCode: 33010, nodeId: 'CJB1')],
  latitude: 36.62,
  longitude: 127.33,
  distanceMeters: 40,
);

StopArrival _arr(String no, int seconds) =>
    StopArrival(routeNo: no, routeType: null, stopsAway: 2, arrivalSeconds: seconds, lowFloor: false);

Future<void> _pump(WidgetTester tester, Duration ago, List<StopArrival> arrivals) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NearbyStopCard(
            isDark: false,
            preview: (
              const [_stop],
              arrivals,
            ),
            previewAt: DateTime.now().subtract(ago),
          ),
        ),
      ),
    );

void main() {
  const none = '지금 이 정류장으로 오는 버스 정보가 없어요.';

  testWidgets('25분 전에 받은 버스는 사라지고, 새로 못 받으면 그렇게 알린다', (tester) async {
    await _pump(tester, const Duration(minutes: 25), [for (var i = 1; i <= 7; i++) _arr('$i', i * 60)]);
    expect(find.text('곧 도착'), findsNothing);
    expect(find.text('2대 더 보기'), findsNothing);
    expect(find.text(none), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget); // 아직 받는 중

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (_) async => throw PlatformException(code: 'x'),
    );
    await tester.tap(find.byTooltip('새로 고침'));
    await tester.pump();
    await tester.pump();
    expect(find.text('버스 정보를 못 받았어요. 잠시 뒤 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text(none), findsNothing);
  });

  testWidgets('1분 전에 받은 목록에서는 지나간 버스만 빠진다', (tester) async {
    await _pump(tester, const Duration(seconds: 90), [_arr('513', 10), _arr('511', 600)]);
    expect(find.text('513'), findsNothing);
    expect(find.text('511'), findsOneWidget);
  });

  testWidgets('방금 받은 목록이 비었으면 오는 버스가 없는 것이다', (tester) async {
    await _pump(tester, Duration.zero, const []);
    expect(find.text(none), findsOneWidget);
  });
}
