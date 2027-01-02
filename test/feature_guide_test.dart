import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/guide/feature_guide.dart';
import 'package:knue_mate/features/guide/feature_guide_screen.dart';
import 'package:knue_mate/legal_tips.dart' show keepKoreanWords;
import 'package:knue_mate/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 설정 → 모든 기능 톺아보기(2027-01-02).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<GuideItem> items(List<GuideSection> guide) => [
    for (final s in guide) ...s.items,
  ];
  String textOf(GuideItem e) => '${e.title}\n${e.how}\n${e.note ?? ''}';

  final android = guideFor(TargetPlatform.android, map3d: true);
  final ios = guideFor(TargetPlatform.iOS, map3d: true);

  // 단추 이름을 바꾸고 도움말을 안 고치면 여기서 잡힌다. 주석이나 다른 문장에 섞인
  // 글자는 치지 않게 따옴표(웹 화면은 꺾쇠)째로 찾는다. 같은 이름이 여러 곳에 있으면
  // 한 곳만 바꾼 것은 못 잡는다.
  test("설명에 '…'로 적은 단추 이름이 실제로 앱에 있다", () {
    // 화면에서 앞뒤에 날짜나 설명이 붙는 이름.
    const joined = {'개인 일정 추가', '물어보기', '날짜에 맞춤', '앱에서 이 집 열기'};
    final source = StringBuffer();
    for (final dir in ['lib', 'ios/MealWidget', 'assets/map3d']) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        if (f is! File || f.path.contains('features/guide/')) continue;
        if (!RegExp(r'\.(dart|swift|html)$').hasMatch(f.path)) continue;
        source.write(f.readAsStringSync());
      }
    }
    final code = source.toString();
    final missing = [
      for (final e in items(kFeatureGuide))
        for (final m in RegExp(r"'([^']+)'").allMatches(textOf(e)))
          if (!(joined.contains(m[1])
              ? code.contains(m[1]!)
              : RegExp('[\'"`>]${RegExp.escape(m[1]!)}[\'"`<]').hasMatch(code)))
            '${e.title}: ${m[1]}',
    ];
    expect(missing, isEmpty);
  });

  test('같은 제목이 두 번 나오지 않는다', () {
    for (final guide in [android, ios]) {
      final titles = items(guide).map((e) => e.title).toList();
      expect(titles.toSet().length, titles.length);
    }
  });

  test('관리자 기능은 적지 않는다', () {
    for (final e in items(kFeatureGuide)) {
      expect(
        textOf(e),
        isNot(matches(RegExp('관리자|개발자 모드|비밀번호'))),
        reason: e.title,
      );
    }
  });

  // App Store 심사 지침 2.3.10: 앱 안에 다른 기기 이름을 적지 않는다.
  test('아이폰에는 안드로이드 이야기가 나오지 않는다', () {
    for (final e in items(ios)) {
      expect(
        textOf(e),
        isNot(matches(RegExp('안드로이드|Android'))),
        reason: e.title,
      );
    }
    expect(items(ios).map((e) => e.title), contains('잠금화면 위젯'));
    expect(items(android).map((e) => e.title), isNot(contains('잠금화면 위젯')));
  });

  test('3D 지도가 없는 빌드에서는 3D 설명이 빠진다', () {
    final without = items(guideFor(TargetPlatform.android, map3d: false));
    expect(without.where((e) => textOf(e).contains('3D')), isEmpty);
    expect(
      without.length,
      lessThan(items(guideFor(TargetPlatform.android, map3d: true)).length),
    );
  });

  group('찾기', () {
    test('빈칸이면 전부, 낱말은 모두 맞아야 하고 묶음 이름으로도 찾는다', () {
      expect(searchGuide(android, '  '), android);
      final alarm = searchGuide(android, '버스 알람');
      expect(items(alarm).map((e) => e.title), contains('출발 알람'));
      for (final s in alarm) {
        for (final e in s.items) {
          final all = '${s.title}${textOf(e)}';
          expect(all.contains('버스') && all.contains(RegExp('알[람림]')), isTrue);
        }
      }
      expect(items(searchGuide(android, 'd-DAY')), isNotEmpty);
      expect(searchGuide(android, '없는기능이름'), isEmpty);
    });

    test('띄어 쓰든 붙여 쓰든, 알람이라 하든 알림이라 하든 찾는다', () {
      for (final (query, title) in [
        ('길 찾기', '길찾기'),
        ('버스알람', '출발 알람'),
        ('버스즐겨찾기', '노선 즐겨찾기'),
        ('졸업학점', '졸업까지 남은 학점'),
        ('알람', '식사 시간 알림'),
        ('키워드알람', '키워드 알림'),
        ('다크모드', '다크 모드와 앱 색'),
        ('디데이', 'D-day(디데이) 만들기'),
        ('이스터에그', '손글씨 시작 화면'),
      ]) {
        expect(
          items(searchGuide(android, query)).map((e) => e.title),
          contains(title),
          reason: query,
        );
      }
    });
  });

  testWidgets('설정 맨 위에서 열린다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.tap(find.text('모든 기능 톺아보기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(FeatureGuideScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('화살표로 펼치고, 찾으면 걸러지고, 지우면 돌아온다', (tester) async {
    Finder shown(String s) => find.text(keepKoreanWords(s));
    await tester.pumpWidget(const MaterialApp(home: FeatureGuideScreen()));
    // 처음엔 묶음만 보인다. 하나라도 펼쳐 두면 나머지가 화면 밖으로 밀린다.
    expect(shown('손글씨 시작 화면'), findsNothing);
    // 줄을 누르면 차례로 해보기가 시작되므로, 읽기만 할 사람은 화살표로 펼친다.
    await tester.tap(find.byTooltip('숨은 이스터에그 펼치기'));
    await tester.pumpAndSettle();
    expect(shown('손글씨 시작 화면'), findsOneWidget);
    await tester.tap(find.byTooltip('숨은 이스터에그 접기'));
    await tester.pumpAndSettle();
    expect(shown('손글씨 시작 화면'), findsNothing);
    await tester.tap(find.byTooltip('숨은 이스터에그 펼치기'));
    await tester.pumpAndSettle();

    expect(shown('출발 알람'), findsNothing);
    await tester.enterText(find.byType(TextField), '버스 알람');
    await tester.pump();
    expect(shown('출발 알람'), findsOneWidget);
    expect(find.text('숨은 이스터에그'), findsNothing);

    await tester.enterText(find.byType(TextField), '없는기능이름');
    await tester.pump();
    expect(find.text('찾는 기능이 없어요'), findsOneWidget);

    await tester.tap(find.byTooltip('검색어 지우기'));
    await tester.pump();
    expect(shown('손글씨 시작 화면'), findsOneWidget, reason: '펼쳐 둔 것은 그대로');
    expect(find.text('없는기능이름'), findsNothing);
  });

  testWidgets('낱말을 바꾸면 결과를 맨 위부터 보여 준다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: FeatureGuideScreen()));
    await tester.enterText(find.byType(TextField), '지도');
    await tester.pump();
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.drag(list, const Offset(0, -600));
    await tester.pumpAndSettle();
    double at() => tester.state<ScrollableState>(list).position.pixels;
    expect(at(), greaterThan(0));

    await tester.enterText(find.byType(TextField), '버스');
    await tester.pump();
    expect(at(), 0);
  });

  testWidgets('화면 읽기가 기능을 하나씩 따로 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: FeatureGuideScreen()));
    await tester.enterText(find.byType(TextField), '시작 화면');
    await tester.pump();
    final label = tester
        .getSemantics(find.text(keepKoreanWords('손글씨 시작 화면')))
        .label;
    expect(label, contains('손글씨로 써져요'));
    expect(label, isNot(contains('특별한 날 시작 화면')));
    handle.dispose();
  });

  testWidgets('작은 화면에서 글자를 크게 키워도 넘치지 않는다', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 90000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const FeatureGuideScreen(),
      ),
    );
    expect(tester.takeException(), isNull, reason: '묶음 줄');
    await tester.enterText(find.byType(TextField), '요'); // 모든 설명에 들어 있다
    await tester.pump();
    final all = items(guideFor(TargetPlatform.android, map3d: false));
    expect(find.text(keepKoreanWords(all.last.title)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
