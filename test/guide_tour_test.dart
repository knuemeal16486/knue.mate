import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/features/guide/feature_guide.dart';
import 'package:knue_mate/features/guide/feature_guide_screen.dart';
import 'package:knue_mate/features/guide/feature_tours.dart';
import 'package:knue_mate/features/guide/guide_tour.dart';
import 'package:knue_mate/features/guide/guide_tour_host.dart';
import 'package:knue_mate/features/splash/season_splash.dart';
import 'package:knue_mate/legal_tips.dart' show keepKoreanWords;
import 'package:knue_mate/root_screen.dart';

/// 톺아보기 '해보기'(2027-01-02): 실제 화면 위에서 누를 곳을 짚고, 누르면 넘어간다.
void main() {
  const item = GuideItem('연습', '설명 전체. 둘째 문장.', note: '덧붙임');

  test('학생이 한 일을 동작과 맞춰 본다', () {
    for (final (move, by, held, ok) in [
      (TourMove.tap, const Offset(3, 4), false, true),
      (TourMove.tap, const Offset(60, 0), false, false),
      (TourMove.hold, Offset.zero, true, true),
      (TourMove.hold, Offset.zero, false, false),
      (TourMove.left, const Offset(-90, 20), false, true),
      (TourMove.left, const Offset(90, 20), false, false),
      (TourMove.right, const Offset(90, 20), false, true),
      (TourMove.up, const Offset(10, -90), false, true),
      (TourMove.up, const Offset(-90, -50), false, false),
      (TourMove.down, const Offset(0, 90), false, true),
      (TourMove.look, Offset.zero, false, true),
      (TourMove.look, const Offset(0, -90), false, false),
      (TourMove.pinch, Offset.zero, false, false),
      (TourMove.wait, Offset.zero, false, false),
    ]) {
      expect(didTourMove(move, by, held: held), ok, reason: '$move $by $held');
    }
    expect(
      didTourMove(TourMove.down, const Offset(0, 90), far: 110),
      isFalse,
      reason: '새로 고침은 덜 당기면 안 된다',
    );
  });

  // ── 내용 ──

  final titles = {
    for (final s in kFeatureGuide)
      for (final e in s.items) e.title: e,
  };
  final code = StringBuffer();
  for (final dir in ['lib', 'assets/map3d', 'assets/academic']) {
    for (final f in Directory(dir).listSync(recursive: true)) {
      if (f is File &&
          !f.path.contains('features/guide/') &&
          RegExp(r'\.(dart|html|json)$').hasMatch(f.path)) {
        code.write(f.readAsStringSync());
      }
    }
  }
  final source = code.toString();

  test('해보기의 제목은 모두 톺아보기에 있다', () {
    expect(kFeatureTours.keys.where((t) => !titles.containsKey(t)), isEmpty);
  });

  // 단추 이름을 바꾸고 해보기를 안 고치면 여기서 잡힌다.
  test('짚어 주는 것이 모두 앱에 있다', () {
    final missing = <String>[];
    for (final MapEntry(key: title, value: tour) in kFeatureTours.entries) {
      for (final s in tour.steps) {
        final v = s.spot.value;
        final found = switch (s.spot.kind) {
          SpotKind.icon => true,
          SpotKind.key =>
            RegExp(
                  'Key\\([\'"]${RegExp.escape(v!)}[\'"]\\)',
                ).hasMatch(source) ||
                _madeKeys.any(v.startsWith) ||
                v == 'splash',
          SpotKind.web when RegExp(r'^[#.\[]').hasMatch(v!) => true,
          _ => source.contains(v!) || _madeTexts.contains(v),
        };
        if (!found) missing.add('$title: ${s.spot.kind.name} $v');
      }
    }
    expect(missing, isEmpty);
  });

  test("글 속의 '…'도 모두 앱에 있는 이름이다", () {
    final missing = <String>[];
    for (final MapEntry(key: title, value: tour) in kFeatureTours.entries) {
      for (final text in [
        ?tour.done,
        for (final s in tour.steps) ...[s.text, ?s.absent],
      ]) {
        for (final m in RegExp("'([^']+)'").allMatches(text)) {
          if (!source.contains(m[1]!) && !_madeTexts.contains(m[1])) {
            missing.add('$title: ${m[1]}');
          }
        }
        if (text.length > 75) missing.add('$title: 너무 길다 ${text.length}자');
      }
    }
    expect(missing, isEmpty);
  });

  test('아이폰에서 보이는 해보기에는 안드로이드라는 말이 없다', () {
    for (final MapEntry(key: title, value: tour) in kFeatureTours.entries) {
      if (titles[title]?.only == GuideOnly.android) continue;
      for (final s in tour.steps) {
        expect('${s.text}${s.absent}${tour.done}', isNot(contains('안드로이드')));
      }
    }
  });

  // ── 짚고 누르고 넘어가기 ──

  Future<void> open(WidgetTester tester, Widget body) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) =>
          GuideTourHost(key: GuideTourHost.hostKey, child: child!),
      home: Scaffold(key: RootNavigationScreen.navKey, body: body),
    ),
  );
  GuideTourHostState host() => GuideTourHost.hostKey.currentState!;
  // 물결이 계속 일어서 pumpAndSettle은 끝나지 않는다.
  Future<void> wait(WidgetTester tester, [int ms = 1000]) async {
    for (var t = 0; t < ms; t += 60) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Finder said(String s) => find.text(keepKoreanWords(s));
  void begin(List<TourStep> steps, {String? done}) =>
      host().start(item, test: GuideTour(TourFrom.home, steps, done: done));
  Finder button(String s) => find.widgetWithText(TextButton, s);
  Widget press(String s, VoidCallback f) =>
      TextButton(onPressed: f, child: Text(s));

  testWidgets('짚은 것만 눌리고, 누르면 다음으로 간다', (tester) async {
    final log = <String>[];
    await open(
      tester,
      Column(
        children: [
          const SizedBox(height: 80),
          press('가', () => log.add('가')),
          const SizedBox(height: 300),
          press('나', () => log.add('나')),
        ],
      ),
    );
    begin(const [
      TourStep(Spot.text('나'), '나를 누르세요.'),
      TourStep(Spot.text('가'), '가를 누르세요.'),
    ], done: '잘했어요.');
    await wait(tester);
    expect(said('나를 누르세요.'), findsOneWidget);
    await tester.tap(find.text('가'), warnIfMissed: false);
    await wait(tester, 200);
    expect(log, isEmpty, reason: '다른 곳은 막혀 있다');
    await tester.tap(find.text('나'));
    await wait(tester);
    expect(log, ['나'], reason: '진짜 단추가 눌린다');
    expect(said('가를 누르세요.'), findsOneWidget);
    await tester.tap(find.text('가'));
    await wait(tester);
    expect(log, ['나', '가']);
    // 다 하면 설명 전체가 나오고 화면은 다시 그대로 쓸 수 있다.
    expect(said('잘했어요.'), findsOneWidget);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    expect(said('덧붙임'), findsOneWidget);
    await tester.tap(find.text('나'));
    expect(log, ['나', '가', '나']);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(host().running, isFalse);
    expect(said('잘했어요.'), findsNothing);
  });

  testWidgets('화면이 밀린 순간 딴 곳을 누르면 한 것으로 치지 않는다', (tester) async {
    final log = <String>[];
    final top = ValueNotifier<double>(100);
    addTearDown(top.dispose);
    await open(
      tester,
      ValueListenableBuilder(
        valueListenable: top,
        builder: (_, height, _) => Column(
          children: [
            SizedBox(height: height),
            press('가', () => log.add('가')),
          ],
        ),
      ),
    );
    begin(const [
      TourStep(Spot.text('가'), '가를 누르세요.'),
      TourStep(Spot.text('나'), '나를 누르세요.'),
    ]);
    await wait(tester);
    final before = tester.getCenter(find.text('가'));
    top.value = 300;
    await tester.pump();
    await tester.tapAt(before);
    await tester.pump();
    expect(log, isEmpty);
    expect(said('가를 누르세요.'), findsOneWidget);

    await wait(tester);
    await tester.tap(find.text('가'));
    await tester.pump();
    expect(log, ['가']);
    expect(said('나를 누르세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('화면 밖에 있으면 목록을 움직여 데려온다', (tester) async {
    var tapped = 0;
    await open(
      tester,
      SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 2000),
            press('아래', () => tapped++),
            const SizedBox(height: 800),
          ],
        ),
      ),
    );
    begin(const [TourStep(Spot.text('아래'), '아래를 누르세요.')]);
    await wait(tester, 1500);
    await tester.tap(find.text('아래'));
    expect(tapped, 1);
    await wait(tester);
  });

  testWidgets('아직 안 만들어진 줄은 훑어 내려가 찾는다', (tester) async {
    final log = <int>[];
    await open(
      tester,
      ListView.builder(
        itemCount: 200,
        itemBuilder: (_, i) =>
            ListTile(title: Text('줄 $i'), onTap: () => log.add(i)),
      ),
    );
    begin(const [TourStep(Spot.text('줄 70'), '누르세요.')]);
    await wait(tester, 6000);
    await tester.tap(find.text('줄 70'));
    expect(log, [70]);
    await wait(tester);
  });

  testWidgets('이미 지나간 걸음은 다음 것이 보이면 건너뛴다', (tester) async {
    await open(tester, Center(child: press('둘째', () {})));
    begin(const [
      TourStep(Spot.text('처음 한 번만 묻는 창'), '첫째'),
      TourStep(Spot.text('둘째'), '둘째를 누르세요.'),
    ]);
    await wait(tester, 1500);
    expect(said('둘째를 누르세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('처음 한 번만 하는 걸음은 여러 개여도 한꺼번에 건너뛴다', (tester) async {
    await open(tester, Center(child: press('셋째', () {})));
    begin(const [
      TourStep(Spot.text('학과 고르기'), '첫째'),
      TourStep(Spot.text('저장'), '둘째'),
      TourStep(Spot.text('셋째'), '셋째를 누르세요.'),
    ]);
    await wait(tester, 1500);
    expect(said('셋째를 누르세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('글자를 적는 동안에는 다음 것이 보여도 기다린다', (tester) async {
    await open(tester, Center(child: press('늘 있는 것', () {})));
    begin(const [
      TourStep(Spot.text('결과'), '“도서관”을 적고 결과를 누르세요.'),
      TourStep(Spot.text('늘 있는 것'), '둘째'),
    ]);
    await wait(tester, 5000);
    expect(said('“도서관”을 적고 결과를 누르세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('기다리는 걸음은 화면을 막지 않고, 나타나면 저절로 넘어간다', (tester) async {
    final saved = ValueNotifier(false);
    await open(
      tester,
      ValueListenableBuilder(
        valueListenable: saved,
        builder: (_, done, _) => Column(
          children: [
            const SizedBox(height: 80),
            press('저장', () => saved.value = true),
            if (done) press('졸업요건', () {}),
          ],
        ),
      ),
    );
    begin(const [
      TourStep(Spot.text('졸업요건'), '학과를 고르고 저장하세요.', move: TourMove.wait),
      TourStep(Spot.text('졸업요건'), '졸업요건을 누르세요.'),
    ]);
    await wait(tester, 3000);
    expect(said('학과를 고르고 저장하세요.'), findsOneWidget);
    await tester.tap(find.text('저장'));
    await wait(tester);
    expect(said('졸업요건을 누르세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('건너뛰면 지금 보이는 걸음으로 가고, 없으면 마친다', (tester) async {
    await open(tester, Center(child: press('넷째', () {})));
    const late = '아직 없어요.';
    begin(const [
      TourStep(Spot.text('없는 것'), '하나', absent: late),
      TourStep(Spot.text('이어서 없는 것'), '둘', absent: late),
      TourStep(Spot.text('또 없는 것'), '셋', absent: late),
      TourStep(Spot.text('넷째'), '넷'),
      TourStep(Spot.text('그 안에 있는 것'), '다섯', absent: late),
    ]);
    await wait(tester, 4200);
    await tester.tap(button('건너뛰기'));
    await wait(tester);
    expect(said('넷'), findsOneWidget);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget, reason: '넷째를 안 눌렀으니 다섯째도 없다');
    host().stop();
  });

  testWidgets('끝내 없으면 까닭을 말하고, 화면은 막지 않는다', (tester) async {
    var tapped = 0;
    await open(tester, Center(child: press('아무거나', () => tapped++)));
    begin(const [TourStep(Spot.text('없는 것'), '누르세요.', absent: '지금은 버스가 없어요.')]);
    await wait(tester, 1000);
    expect(said('누르세요.'), findsOneWidget);
    await wait(tester, 3500);
    expect(said('지금은 버스가 없어요.'), findsOneWidget);
    await tester.tap(find.text('아무거나'));
    expect(tapped, 1);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('위에 창이 뜨면 그 창을 쓸 수 있게 비켜 준다', (tester) async {
    await open(tester, Center(child: press('밑', () {})));
    begin(const [TourStep(Spot.text('밑'), '밑을 누르세요.')]);
    await wait(tester);
    showDialog<void>(
      context: RootNavigationScreen.navKey.currentContext!,
      builder: (context) =>
          AlertDialog(content: press('닫기', () => Navigator.pop(context))),
    );
    await wait(tester);
    await tester.tap(find.text('닫기'));
    await wait(tester);
    expect(find.text('닫기'), findsNothing);
    await tester.tap(find.text('밑'));
    await wait(tester, 300);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('새로 열린 화면에서 이어진다', (tester) async {
    await open(
      tester,
      Builder(
        builder: (context) => Center(
          child: press(
            '열기',
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(
                  appBar: null,
                  body: Center(
                    child: Tooltip(message: '안쪽', child: Icon(Icons.add)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    begin(const [
      TourStep(Spot.text('열기'), '여세요.'),
      TourStep(Spot.tip('안쪽'), '보세요.', move: TourMove.look),
    ]);
    await wait(tester);
    await tester.tap(find.text('열기'));
    await wait(tester);
    expect(said('보세요.'), findsOneWidget);
    await tester.tap(find.text('다음'));
    await wait(tester, 300);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('꾹 누르기와 밀기는 그만큼 해야 넘어간다', (tester) async {
    var held = 0;
    await open(
      tester,
      Column(
        children: [
          const SizedBox(height: 60),
          GestureDetector(
            onLongPress: () => held++,
            child: const SizedBox(
              width: 200,
              height: 60,
              child: Center(child: Text('꾹')),
            ),
          ),
          const SizedBox(
            key: ValueKey('카드'),
            width: 300,
            height: 120,
            child: ColoredBox(color: Colors.amber),
          ),
        ],
      ),
    );
    begin(const [
      TourStep(Spot.text('꾹'), '꾹 누르세요.', move: TourMove.hold),
      TourStep(Spot.key('카드'), '왼쪽으로 미세요.', move: TourMove.left),
    ]);
    await wait(tester);
    await tester.tap(find.text('꾹'));
    await wait(tester, 300);
    expect(said('꾹 누르세요.'), findsOneWidget, reason: '톡 누른 것은 아니다');
    await tester.longPress(find.text('꾹'));
    await wait(tester);
    expect(held, 1);
    expect(said('왼쪽으로 미세요.'), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('카드')), const Offset(-120, 0));
    await wait(tester, 300);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('두 손가락으로 벌리기', (tester) async {
    await open(
      tester,
      const Center(
        child: SizedBox(
          key: ValueKey('판'),
          width: 400,
          height: 300,
          child: ColoredBox(color: Colors.teal),
        ),
      ),
    );
    begin(const [TourStep(Spot.key('판'), '벌리세요.', move: TourMove.pinch)]);
    await wait(tester);
    final c = tester.getCenter(find.byKey(const ValueKey('판')));
    final a = await tester.startGesture(c - const Offset(20, 0));
    final b = await tester.startGesture(c + const Offset(20, 0), pointer: 9);
    await b.moveBy(const Offset(90, 0));
    await b.up();
    await a.up();
    await wait(tester, 300);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('글자 사이를 이어 둔 글도, 그 글이 든 큰 단추도 찾는다', (tester) async {
    var tapped = 0;
    await open(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: InkWell(
          onTap: () => tapped++,
          child: SizedBox(
            width: 300,
            height: 90,
            child: Text(keepKoreanWords('오늘의 식단')),
          ),
        ),
      ),
    );
    begin(const [TourStep(Spot.text('오늘의 식단'), '누르세요.')]);
    await wait(tester);
    // 글자는 왼쪽 위 구석에 있지만 단추 아무 데나 눌러도 된다.
    await tester.tapAt(const Offset(500, 80));
    await wait(tester, 300);
    expect(tapped, 1);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('보기만 하라는 단추는 눌러도 앱에 닿지 않고 다음으로 간다', (tester) async {
    var sent = 0;
    await open(tester, Center(child: press('평가하기', () => sent++)));
    begin(const [TourStep(Spot.text('평가하기'), '보기만 하세요.', move: TourMove.look)]);
    await wait(tester);
    await tester.tap(find.text('평가하기'), warnIfMissed: false);
    await wait(tester, 300);
    expect(sent, 0);
    expect(said('설명 전체. 둘째 문장.'), findsOneWidget);
    host().stop();
  });

  testWidgets('늦게 나오는 것은 다음 단추가 보여도 기다린다', (tester) async {
    await open(tester, Center(child: press('저장한 공지', () {})));
    begin(const [
      TourStep(Spot.text('북마크'), '저장하세요.', absent: '아직 못 받았어요.'),
      TourStep(Spot.text('저장한 공지'), '여세요.'),
    ]);
    await wait(tester, 2000);
    expect(said('저장하세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('뒤로가기는 해보기부터 끝낸다', (tester) async {
    await open(tester, Center(child: press('가', () {})));
    begin(const [TourStep(Spot.text('가'), '누르세요.')]);
    await wait(tester);
    expect(host().stop(), isTrue);
    await tester.pump();
    expect(said('누르세요.'), findsNothing);
    expect(host().stop(), isFalse, reason: '안 하고 있으면 평소처럼 뒤로 간다');
  });

  testWidgets('계절 시작 화면을 누를 때마다 다음 계절로', (tester) async {
    await open(tester, const SizedBox());
    final seasons = titles['손글씨 시작 화면']!;
    host().start(
      seasons,
      test: const GuideTour(TourFrom.splash, [
        TourStep(Spot.key('splash'), '봄'),
        TourStep(Spot.key('splash'), '여름'),
      ]),
    );
    await wait(tester);
    DateTime? day() =>
        tester.widget<SeasonSplash>(find.byType(SeasonSplash)).now;
    expect(day()!.month, 4);
    await tester.tapAt(const Offset(400, 300));
    await wait(tester);
    expect(day()!.month, 7);
    expect(said('여름'), findsOneWidget);
    await tester.tapAt(const Offset(400, 300));
    await wait(tester);
    expect(find.byType(SeasonSplash), findsNothing);
    host().stop();
  });

  testWidgets('긴 해보기를 마치고 바로 시작 화면 해보기를 해도 첫 그림부터 나온다', (tester) async {
    await open(tester, Center(child: press('가', () {})));
    begin(const [
      TourStep(Spot.text('가'), '하나'),
      TourStep(Spot.text('가'), '둘'),
    ]);
    await wait(tester);
    await tester.tap(find.text('가'));
    await wait(tester);
    await tester.tap(find.text('가'));
    await wait(tester);
    expect(host().now.at, 2);
    host().start(
      item,
      test: const GuideTour(TourFrom.specialSplash, [
        TourStep(Spot.key('splash'), '할로윈'),
      ]),
    );
    await wait(tester);
    final splash = tester.widget<SeasonSplash>(find.byType(SeasonSplash));
    expect(splash.now!.month, 10);
    host().stop();
    await wait(tester, 100);
    expect(find.byType(SeasonSplash), findsNothing, reason: '그만두면 바로 걷힌다');
  });

  testWidgets('시작 화면 해보기에서 건너뛰면 다음 그림이 바로 나온다', (tester) async {
    await open(tester, Center(child: press('가', () {})));
    host().start(
      item,
      test: const GuideTour(TourFrom.splash, [
        TourStep(Spot.key('splash'), '봄'),
        TourStep(Spot.key('splash'), '여름'),
      ]),
    );
    await wait(tester);
    await tester.tap(find.text('건너뛰기'));
    await wait(tester, 300);
    expect(
      tester.widget<SeasonSplash>(find.byType(SeasonSplash)).now!.month,
      7,
    );
    host().stop();
    await tester.pumpAndSettle();
  });

  testWidgets('3D 지도가 안 열리면 까닭을 말하고 처음부터 다시 열어 볼 수 있다', (tester) async {
    await open(tester, Center(child: press('가', () {})));
    begin(const [
      TourStep(Spot.text('가'), '가를 누르세요.'),
      TourStep(Spot.web('#sn'), '계절을 누르세요.'),
      TourStep(Spot.web('봄'), '봄을 누르세요.'),
    ]);
    await wait(tester);
    await tester.tap(find.text('가'));
    await wait(tester, 2000);
    expect(said('계절을 누르세요.'), findsOneWidget);
    expect(find.text('지도를 여는 중이에요'), findsOneWidget);
    await wait(tester, 6000);
    expect(said('3D 지도를 열지 못했어요. 인터넷 연결을 확인하고 다시 열어 보세요.'), findsOneWidget);
    expect(find.text('지도를 여는 중이에요'), findsNothing);
    await tester.tap(find.text('다시 열기'));
    await wait(tester);
    expect(said('가를 누르세요.'), findsOneWidget);
    host().stop();
  });

  testWidgets('눈을 내려 보이고 끝나면 원래 날씨로 돌린다', (tester) async {
    const real = KnueWeatherInfo(temp: 21, weatherCode: 0, windSpeed: 1);
    currentWeatherNotifier.value = real;
    addTearDown(() => currentWeatherNotifier.value = null);
    await open(tester, const SizedBox());
    host().start(
      item,
      test: const GuideTour(TourFrom.snow, [TourStep(Spot.text('x'), '눈')]),
    );
    await wait(tester, 300);
    expect(currentWeatherNotifier.value!.temp, lessThan(0));
    // 홈이 그사이 진짜 날씨를 받아 와도 눈은 그치지 않는다.
    const fresh = KnueWeatherInfo(temp: 23, weatherCode: 0, windSpeed: 1);
    currentWeatherNotifier.value = fresh;
    expect(currentWeatherNotifier.value!.temp, lessThan(0));
    host().stop();
    expect(currentWeatherNotifier.value, same(fresh));
  });

  testWidgets('동작 줄이기에서는 시작 화면과 날씨 해보기를 빼고, 물결도 멈춘다', (tester) async {
    final splash = titles['손글씨 시작 화면']!;
    expect(tourOf(splash, still: false), isNotNull);
    expect(tourOf(splash, still: true), isNull);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(tester, Center(child: press('가', () {})));
    begin(const [TourStep(Spot.text('가'), '누르세요.')]);
    await wait(tester);
    expect(said('누르세요.'), findsOneWidget);
    await tester.tap(find.text('가'));
    await wait(tester, 300);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.hasScheduledFrame, isFalse);
    host().stop();
  });

  testWidgets('작은 화면에서 글자를 키워도 말풍선이 넘치지 않는다', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: GuideTourHost(key: GuideTourHost.hostKey, child: child!),
        ),
        home: Scaffold(
          key: RootNavigationScreen.navKey,
          body: Center(child: press('가', () {})),
        ),
      ),
    );
    final real = titles.values.firstWhere(
      (e) => kFeatureTours[e.title] != null,
    );
    host().start(
      real,
      test: const GuideTour(TourFrom.home, [
        TourStep(
          Spot.text('가'),
          '아주 긴 글을 넣어도 말풍선 안에서 밀어 볼 수 있어야 해요. 단추도 늘 보여야 하고요.',
        ),
      ], done: '마지막 글도 길게 적어 봅니다. 화면 밖으로 나가면 안 돼요.'),
    );
    await wait(tester);
    await tester.tap(find.text('가'));
    await wait(tester);
    expect(tester.takeException(), isNull);
    final screen = Offset.zero & const Size(320, 568);
    expect(
      screen.contains(
        tester.getRect(find.widgetWithText(TextButton, '목록')).center,
      ),
      isTrue,
    );
    host().stop();
  });

  // ── 묶음째 ──

  /// 셋 중 가운데 것은 해보기가 없다.
  const course = GuideSection('첫 묶음', Icons.star, [
    GuideItem('하나', '하나 설명.', note: '하나 덧붙임'),
    GuideItem('둘', '둘 설명.'),
    GuideItem('셋', '셋 설명.'),
  ]);
  void beginAll() {
    GuideTourHost.tours = const {
      '하나': GuideTour(TourFrom.home, [
        TourStep(Spot.text('가'), '가를 누르세요.'),
        TourStep(Spot.text('나'), '나를 누르세요.'),
      ]),
      '셋': GuideTour(TourFrom.home, [
        TourStep(Spot.text('다'), '다를 누르세요.'),
      ], done: '셋을 해봤어요.'),
    };
    addTearDown(() => GuideTourHost.tours = kFeatureTours);
    host().startAll(course);
  }

  Widget three() => Column(
    children: [
      const SizedBox(height: 60),
      for (final s in ['가', '나', '다']) press(s, () {}),
    ],
  );
  const closing = '첫 묶음 3가지를 모두 둘러봤어요.';

  testWidgets('묶음을 누르면 그 안의 것을 차례로 다 하고, 해보기가 없는 것은 설명을 보여 준다', (tester) async {
    await open(tester, three());
    beginAll();
    await wait(tester);
    expect(find.text('1/3 · 하나'), findsOneWidget);
    await tester.tap(find.text('가'));
    await wait(tester);
    await tester.tap(find.text('나'));
    await wait(tester, 300);
    expect(said('하나 설명.'), findsOneWidget);
    expect(said('하나 덧붙임'), findsOneWidget);
    // 아무것도 안 눌러도 읽을 만큼 있다가 넘어간다.
    await wait(tester, 1500);
    expect(said('하나 설명.'), findsOneWidget);
    await wait(tester, 2500);
    expect(find.text('2/3 · 둘'), findsOneWidget);
    expect(said('둘 설명.'), findsOneWidget);
    await wait(tester, 4000);
    expect(find.text('3/3 · 셋'), findsOneWidget);
    await tester.tap(find.text('다'));
    await wait(tester, 300);
    expect(said('셋을 해봤어요.'), findsOneWidget);
    expect(said(closing), findsOneWidget);
    // 다른 묶음까지 저절로 시작하지는 않는다.
    await wait(tester, 15000);
    expect(said(closing), findsOneWidget);
    host().stop();
  });

  testWidgets('묶음째 할 때 건너뛰면 남은 걸음을 두고 다음 기능으로 간다', (tester) async {
    await open(tester, three());
    beginAll();
    await wait(tester);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(find.text('2/3 · 둘'), findsOneWidget);
    await tester.tap(find.text('다음: 셋'));
    await wait(tester);
    expect(said('다를 누르세요.'), findsOneWidget);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(said(closing), findsOneWidget, reason: '마지막 것을 건너뛰면 묶음이 끝난다');
    host().stop();
  });

  testWidgets('보기만 하는 걸음에서도 기능을 통째로 건너뛸 수 있다', (tester) async {
    await open(tester, three());
    GuideTourHost.tours = const {
      '하나': GuideTour(TourFrom.home, [
        TourStep(Spot.text('가'), '가를 보세요.', move: TourMove.look),
        TourStep(Spot.text('나'), '나를 누르세요.'),
      ]),
    };
    addTearDown(() => GuideTourHost.tours = kFeatureTours);
    host().startAll(course);
    await wait(tester);
    expect(find.text('다음'), findsOneWidget);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(find.text('2/3 · 둘'), findsOneWidget);
    host().stop();
  });

  testWidgets('마친 화면을 만지면 저절로 넘어가지 않고 기다린다', (tester) async {
    await open(tester, three());
    beginAll();
    await wait(tester);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.text('가'));
    await wait(tester, 15000);
    expect(find.text('2/3 · 둘'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('다음: 셋'));
    await wait(tester, 300);
    expect(find.text('3/3 · 셋'), findsOneWidget);
    host().stop();
  });

  testWidgets('자판이나 권한 창이 떠 있는 동안에는 넘어가지 않는다', (tester) async {
    addTearDown(tester.view.reset);
    await open(tester, three());
    beginAll();
    await wait(tester);
    await tester.tap(button('건너뛰기'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await wait(tester, 8000);
    expect(find.text('2/3 · 둘'), findsOneWidget);
    tester.view.viewInsets = FakeViewPadding.zero;
    await wait(tester, 4000);
    expect(find.text('3/3 · 셋'), findsOneWidget, reason: '자판을 내리면 다시 흐른다');

    host().startAll(course, 1);
    await tester.pump();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await wait(tester, 8000);
    expect(find.text('2/3 · 둘'), findsOneWidget);
    host().stop();
  });

  for (final (name, features) in [
    ('동작 줄이기', const FakeAccessibilityFeatures(disableAnimations: true)),
    ('화면 읽기', const FakeAccessibilityFeatures(accessibleNavigation: true)),
  ]) {
    testWidgets('$name를 켜면 저절로 넘어가지 않는다', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = features;
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await open(tester, three());
      beginAll();
      await wait(tester);
      await tester.tap(button('건너뛰기'));
      await wait(tester, 15000);
      expect(find.text('2/3 · 둘'), findsOneWidget);
      host().stop();
    });
  }

  testWidgets('묶음째 하다 3D 지도가 안 열리면 다시 열거나 건너뛴다', (tester) async {
    await open(tester, three());
    GuideTourHost.tours = const {
      '셋': GuideTour(TourFrom.home, [TourStep(Spot.web('#sn'), '계절을 누르세요.')]),
    };
    addTearDown(() => GuideTourHost.tours = kFeatureTours);
    host().startAll(course, 2);
    await wait(tester, 8000);
    await tester.tap(find.text('다시 열기'));
    await wait(tester, 300);
    expect(find.text('3/3 · 셋'), findsOneWidget, reason: '하던 자리에서 다시 연다');
    await wait(tester, 8000);
    expect(find.text('다시 열기'), findsOneWidget);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    expect(said(closing), findsOneWidget);
    host().stop();
  });

  testWidgets('묶음을 마치면 다음 묶음을 이어서 할 수 있다', (tester) async {
    await open(tester, three());
    final [first, second, ...] = guideHere();
    host().startAll(first, first.items.length - 1);
    await wait(tester, 300);
    await tester.tap(button('건너뛰기'));
    await wait(tester, 300);
    await tester.tap(find.text('다음: ${second.title}'));
    await wait(tester, 300);
    expect(
      find.text('1/${second.items.length} · ${second.items.first.title}'),
      findsOneWidget,
    );
    host().stop();
  });

  // ── 톺아보기 화면 ──

  testWidgets('줄을 누르면 시작하고, 목록으로 돌아오면 그 줄이 보인다', (tester) async {
    final last = titles.values.lastWhere(
      (e) => tourOf(e, still: false) != null,
    );
    await tester.pumpWidget(MaterialApp(home: FeatureGuideScreen(back: last)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(said(last.title), findsOneWidget);
    expect(find.text('해보기'), findsWidgets);
    final screen = Offset.zero & const Size(800, 600);
    expect(screen.contains(tester.getCenter(said(last.title))), isTrue);
  });

  testWidgets('톺아보기에서 묶음을 누르면 그 자리에서 떠나 차례로 시작한다', (tester) async {
    await open(
      tester,
      Builder(
        builder: (context) => press(
          '톺아보기',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const FeatureGuideScreen()),
          ),
        ),
      ),
    );
    for (final (row, section) in [
      ('홈', guideHere()[1]),
      ('처음부터 해보기', guideHere().first),
    ]) {
      await tester.tap(find.text('톺아보기'));
      await wait(tester, 600);
      await tester.tap(find.text(row));
      await wait(tester, 600);
      expect(
        find.text('1/${section.items.length} · ${section.items.first.title}'),
        findsOneWidget,
      );
      expect(find.byType(FeatureGuideScreen), findsNothing);
      host().stop();
      await wait(tester, 6000); // 틀던 시작 화면이 걷힌다
    }
  });
}

/// 코드에서 이어 붙여 만드는 이름들. '메뉴 표시'는 Flutter가 ⋮ 단추에 붙이는 이름이다.
const _madeKeys = ['earned:', 'sem-', '시간표', 'tour-nearby-'];
const _madeTexts = {
  '15',
  '메뉴 표시',
  '뒤로',
  '학사일정 & D-DAY 전체보기',
  '청람 공지사항 전체보기',
  '키워드 알림 설정',
  '숨김 1개 해제',
  // 3D 지도의 검색 결과: 앞 딱지와 이름이 붙는다
  '장소정문',
  '3F302',
  '2F201',
};
