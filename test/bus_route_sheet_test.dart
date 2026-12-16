// 버스 카드를 누르면 열리는 노선도 시트(2026-12-16). 정류장 줄의 InkWell 위에
// Material이 없어 열 때마다 "No Material widget found" 오류가 났고, 윗부분 글자에는
// 노란 밑줄이 그어졌다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_card.dart';
import 'package:knue_mate/bus_model.dart';
import 'package:knue_mate/bus_route_snapshot.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('노선도 시트가 오류 없이 열린다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // 노선 스냅샷에서 차 위치를 잡는다(test/bus_preview.dart와 같은 방법).
    final stop = kRouteStopsSnapshot[busRouteConfig('511')!.routeId]!
        .firstWhere((s) => s.nodeName == '고속버스터미널' && s.upDownCd == 0);
    final next = nextTargetFor(stop.nodeOrd, snapshotTargetsFor('511'))!;
    final bus = BusSummary(
      id: 511,
      number: '511',
      type: 'blue',
      direction: '탑연삼거리 하차',
      arrivals: [
        BusArrival(
          remainStops: next.ord - stop.nodeOrd,
          currentStopName: stop.nodeName,
          nodeOrd: stop.nodeOrd,
          direction: next.dir,
          estimatedMinutes: 12.9,
        ),
      ],
      congestion: 'normal',
      isDirect: false,
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [BusCard(bus: bus, direction: BusDirection.inbound)],
        ),
      ),
    ));
    await tester.tap(find.byType(BusCard));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    // 정류장 줄이 실제로 그려졌는지 — 빈 시트면 위 확인이 의미가 없다.
    expect(find.byType(InkWell), findsWidgets);
    // Material 밖의 글자는 MaterialApp의 경고용 글꼴(노란 겹밑줄)로 나온다.
    final warned = tester
        .widgetList<RichText>(find.byType(RichText))
        .where((t) => t.text.style?.decorationColor == const Color(0xFFFFFF00))
        .map((t) => t.text.toPlainText());
    expect(warned, isEmpty);
  });
}
