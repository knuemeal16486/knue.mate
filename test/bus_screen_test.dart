// 버스 탭 화면 — 날이 바뀔 때의 시간표, 다른 날 시간표의 알람, 즐겨찾기 도착 갱신(2027-01-02).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/bus_any_stop.dart';
import 'package:knue_mate/bus_favorite_stops.dart';
import 'package:knue_mate/bus_screen.dart';
import 'package:knue_mate/day_watch.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 시간표 한 벌이 다 보이는 긴 화면(테스트 글꼴은 글자가 넓어 폭도 넉넉히).
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(700, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('일요일 밤에 켜 둔 시간표가 월요일 아침엔 평일 것으로 바뀐다', (tester) async {
    _tall(tester);
    final before = DayWatch.today.value;
    addTearDown(() => DayWatch.today.value = before);
    Widget at(DateTime now) => MaterialApp(home: BusAppScreen(previewBuses: const [], previewNow: now));

    DayWatch.today.value = DateTime(2027, 1, 3);
    await tester.pumpWidget(at(DateTime(2027, 1, 3, 20)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('17분 남음'), findsOneWidget); // 휴일 20:17

    await tester.pumpWidget(at(DateTime(2027, 1, 4, 7, 20)));
    DayWatch.today.value = DateTime(2027, 1, 4);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('10분 남음'), findsOneWidget); // 평일 07:30
  });

  testWidgets('금요일에 휴일 시간표에서 맞춘 알람은 지난 시간이라고 막지 않는다', (tester) async {
    _tall(tester);
    await tester.pumpWidget(MaterialApp(
      home: BusAppScreen(previewBuses: const [], previewNow: DateTime(2027, 1, 8, 14)),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('휴일'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.descendant(
      of: find.ancestor(of: find.text('08:50'), matching: find.byType(Wrap)).first,
      matching: find.byIcon(Icons.notifications_none_rounded),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10분 전'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('이미 지난 시간입니다.'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('좁은 화면에서도 알람 창 제목이 넘치지 않는다', (tester) async {
    _tall(tester);
    await tester.pumpWidget(MaterialApp(
      home: BusAppScreen(previewBuses: const [], previewNow: DateTime(2027, 1, 8, 14)),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1)); // 다음 차 자리까지 저절로 내려간다.
    await tester.tap(find.descendant(
      of: find.ancestor(of: find.text('15:35'), matching: find.byType(Wrap)).first,
      matching: find.byIcon(Icons.notifications_none_rounded),
    ));
    await tester.pumpAndSettle();
    expect(find.text('513번 알람 설정 (15:35)'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 3000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('즐겨찾기 도착은 탭을 열어 둔 동안에도 다시 받는다', (tester) async {
    dotenv.loadFromString(envString: 'BUS_API_KEY=x');
    await FavoriteStops.toggle(const BusStopRef(
      nodeId: 'CJB1',
      name: '오송역',
      sources: [(cityCode: 33010, nodeId: 'CJB1')],
    ));
    var asked = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: BusAppScreen(initialTab: 1)));
      await tester.pump(const Duration(seconds: 1));
      expect(asked, 1);
      expect(find.text('511 5분'), findsNothing);

      // 공용 API 한도를 아끼려고 차 위치(30초)보다 드물게, 1분마다 묻는다.
      await tester.pump(const Duration(seconds: 30));
      expect(asked, 1);
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(asked, 2);
      expect(find.text('511 5분'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    }, () => MockClient((req) async {
      if (!req.url.path.contains('ArvlInfo') || req.url.queryParameters['nodeId'] != 'CJB1') {
        return http.Response('', 500);
      }
      if (++asked == 1) return http.Response('', 500); // 처음엔 못 받는다
      return http.Response(
        jsonEncode({
          'response': {
            'header': {'resultCode': '00'},
            'body': {
              'items': {
                'item': [
                  {'routeno': 511, 'routeid': 'R511', 'arrtime': 330, 'arrprevstationcnt': 3},
                ],
              },
            },
          },
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }));
  });
}
