import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/building_levels.dart';
import 'package:knue_mate/features/map/floor_levels_ui.dart';

BuildingLevels _levels(int above, int below) => BuildingLevels(above, below, [
  for (var n = above; n >= 1; n--) Level(n, const []),
  for (var n = 1; n <= below; n++) Level(-n, const []),
]);

Widget _host(Widget child, {double width = 360, double height = 600}) =>
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: height,
            child: Align(alignment: Alignment.bottomLeft, child: child),
          ),
        ),
      ),
    );

void main() {
  group('층 줄', () {
    testWidgets('위층부터 아래로 놓이고, 누르면 층 번호를 알린다', (tester) async {
      final taps = <int>[];
      await tester.pumpWidget(
        _host(
          FloorRail(
            levels: _levels(3, 1),
            selected: 2,
            onTap: taps.add,
            isDark: false,
          ),
        ),
      );
      final ys = [
        for (final t in ['3', '2', '1', 'B1']) tester.getCenter(find.text(t)).dy,
      ];
      expect(ys, [...ys]..sort());
      await tester.tap(find.text('1'));
      await tester.tap(find.text('B1'));
      await tester.tap(find.text('2'));
      expect(taps, [1, -1, 2]);
    });

    testWidgets('고른 층을 화면 낭독기에 알린다', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          FloorRail(
            levels: _levels(3, 1),
            selected: -1,
            onTap: (_) {},
            isDark: true,
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('지하 1층')),
        matchesSemantics(
          label: '지하 1층',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('2층')),
        matchesSemantics(
          label: '2층',
          isButton: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('칸이 많으면 넘치지 않고 안에서 스크롤한다', (tester) async {
      final taps = <int>[];
      await tester.pumpWidget(
        _host(
          FloorRail(
            levels: _levels(12, 1),
            selected: null,
            onTap: taps.add,
            isDark: false,
          ),
          height: 200,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(FloorRail)).height, lessThanOrEqualTo(200));
      await tester.scrollUntilVisible(
        find.text('B1'),
        80,
        scrollable: find.descendant(
          of: find.byType(FloorRail),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('B1'));
      expect(taps, [-1]);
    });
  });

  group('층 줄 — 고른 층이 보이게', () {
    // 화면 미리보기에서 잡힌 문제: 다정관(13칸) 지하 1층으로 열면 고른 칸이 줄 밖에 있었다.
    testWidgets('처음부터 고른 칸이 줄 안에 보인다', (tester) async {
      await tester.pumpWidget(
        _host(
          FloorRail(
            levels: _levels(12, 1),
            selected: -1,
            onTap: (_) {},
            isDark: false,
          ),
          height: 200,
        ),
      );
      await tester.pump();
      expect(find.text('B1').hitTestable(), findsOneWidget);
    });

    testWidgets('밖에서 다른 층을 고르면 그 칸으로 옮긴다', (tester) async {
      Widget rail(int? selected) => _host(
        FloorRail(
          levels: _levels(12, 1),
          selected: selected,
          onTap: (_) {},
          isDark: false,
        ),
        height: 200,
      );
      await tester.pumpWidget(rail(null));
      await tester.pump();
      expect(find.text('12').hitTestable(), findsOneWidget);
      await tester.pumpWidget(rail(1));
      await tester.pump();
      expect(find.text('1').hitTestable(), findsOneWidget);
      // 보이는 칸을 고를 땐 줄이 움직이지 않는다(누른 칸이 손 밑에서 달아나지 않게).
      final before = tester.getCenter(find.text('1'));
      await tester.pumpWidget(rail(2));
      await tester.pump();
      expect(tester.getCenter(find.text('1')), before);
    });
  });

  // 층 목록은 화면이 build마다 새로 만든다. 그때마다 고른 칸으로 되돌리면, 줄을
  // 넘겨 다른 층을 찾는 중에 화면이 다시 그려질 때 줄이 튄다.
  testWidgets('층 줄: 손으로 넘긴 뒤 화면이 다시 그려져도 그 자리에 있다', (tester) async {
    Widget rail() => _host(
      FloorRail(
        levels: _levels(12, 1),
        selected: 12,
        onTap: (_) {},
        isDark: false,
      ),
      height: 200,
    );
    await tester.pumpWidget(rail());
    await tester.pump();
    await tester.drag(find.text('10'), const Offset(0, -250));
    await tester.pump();
    expect(find.text('12').hitTestable(), findsNothing);
    final visible = find.text('5').hitTestable().evaluate().length;
    await tester.pumpWidget(rail());
    await tester.pump();
    await tester.pump();
    expect(find.text('12').hitTestable(), findsNothing);
    expect(find.text('5').hitTestable().evaluate().length, visible);
  });

  group('층 카드', () {
    FloorLevelCard card(
      Level level, {
      String? highlight,
      VoidCallback? onClose,
      VoidCallback? onOpen,
      bool isDark = false,
    }) => FloorLevelCard(
      buildingName: '인문과학관',
      level: level,
      highlightRoom: highlight,
      onClose: onClose ?? () {},
      onOpenBuilding: onOpen ?? () {},
      isDark: isDark,
      maxHeight: 300,
    );

    testWidgets('제목·구역·호실을 보여 주고 닫기·건물 안내를 알린다', (tester) async {
      var closed = 0, opened = 0;
      await tester.pumpWidget(
        _host(
          card(
            const Level(3, [
              LevelSection('남자', ['301호', '302호']),
              LevelSection('여자', ['351호']),
            ]),
            onClose: () => closed++,
            onOpen: () => opened++,
          ),
        ),
      );
      expect(find.text('인문과학관 3층'), findsOneWidget);
      expect(find.text('남자'), findsOneWidget);
      expect(find.text('여자'), findsOneWidget);
      expect(find.text('302호'), findsOneWidget);
      await tester.tap(find.byTooltip('층 보기 닫기'));
      await tester.tap(find.text('건물 안내 보기'));
      expect((closed, opened), (1, 1));
    });

    testWidgets('호실이 없는 층은 안내 글', (tester) async {
      await tester.pumpWidget(_host(card(const Level(-1, []), isDark: true)));
      expect(find.text('인문과학관 지하 1층'), findsOneWidget);
      expect(find.text('이 층의 호실 정보가 아직 없어요'), findsOneWidget);
    });

    testWidgets('호실이 많아도 높이를 넘지 않고, 찾던 호실까지 스크롤한다', (tester) async {
      final rooms = [for (var i = 1; i <= 150; i++) '$i호 강의실'];
      await tester.pumpWidget(
        _host(card(Level(4, [LevelSection(null, rooms)]), highlight: '140호 강의실')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      final box = tester.getRect(find.byType(FloorLevelCard));
      expect(box.height, lessThanOrEqualTo(300));
      // 찾던 호실이 카드 안에 보인다.
      final row = tester.getRect(find.text('140호 강의실'));
      expect(row.top, greaterThanOrEqualTo(box.top));
      expect(row.bottom, lessThanOrEqualTo(box.bottom));
      // 굵게 강조된다.
      expect(
        tester.widget<Text>(find.text('140호 강의실')).style?.fontWeight,
        FontWeight.w700,
      );
      expect(
        tester.widget<Text>(find.text('139호 강의실')).style?.fontWeight,
        isNot(FontWeight.w700),
      );
    });

    // 화면 미리보기에서 잡힌 문제: 스크롤된 카드가 다른 층으로 바뀔 때 build 중에
    // 스크롤을 되돌리면, 스크롤 알림을 듣는 AppBar가 build 중 setState로 죽는다.
    testWidgets('층을 바꾸면 목록이 맨 위에서 시작한다 — 앱바가 있는 화면에서도', (tester) async {
      final rooms = [for (var i = 1; i <= 150; i++) '$i호 강의실'];
      Widget host(Level level, String? highlight) => MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('지도')),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: card(level, highlight: highlight),
          ),
        ),
      );
      await tester.pumpWidget(
        host(Level(4, [LevelSection(null, rooms)]), '140호 강의실'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('1호 강의실').hitTestable(), findsNothing);

      await tester.pumpWidget(host(Level(3, [LevelSection(null, rooms)]), null));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('인문과학관 3층'), findsOneWidget);
      expect(find.text('1호 강의실').hitTestable(), findsOneWidget);
    });

    testWidgets('좁은 화면(320)에서도 넘치지 않는다', (tester) async {
      await tester.pumpWidget(
        _host(
          card(
            const Level(2, [
              LevelSection(null, ['201 아주 긴 이름의 강의실과 준비실 그리고 연구실이 함께 있는 방']),
            ]),
          ),
          width: 320,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
