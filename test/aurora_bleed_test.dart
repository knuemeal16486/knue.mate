import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/settings_screen.dart';
import 'package:knue_mate/ui_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _auroraPaint() => find.descendant(
      of: find.byType(AuroraBleedShell),
      matching: find.byType(CustomPaint),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    auroraBgEnabled.value = true;
    auroraBgIntensity.value = 1.0;
    auroraPeekCards.value = false;
    themeColor.value = const Color(0xFF2563EB);
    currentWeatherNotifier.value = null;
  });

  test('오로라 설정은 저장·로드·범위 클램핑·초기화가 동작한다', () async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.saveAuroraBgEnabled(false);
    await PreferencesService.saveAuroraBgIntensity(2.5);
    await PreferencesService.saveAuroraPeekCards(true);

    expect(auroraBgEnabled.value, isFalse);
    expect(auroraBgIntensity.value, 1.6);
    expect(auroraPeekCards.value, isTrue);

    auroraBgEnabled.value = true;
    auroraBgIntensity.value = 1.0;
    auroraPeekCards.value = false;
    await PreferencesService.loadSettings();

    expect(auroraBgEnabled.value, isFalse);
    expect(auroraBgIntensity.value, 1.6);
    expect(auroraPeekCards.value, isTrue);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(PreferencesService.keyAuroraBgIntensity, 0.05);
    await PreferencesService.loadSettings();
    expect(auroraBgIntensity.value, 0.3);

    await PreferencesService.resetSettings();
    expect(auroraBgEnabled.value, isTrue);
    expect(auroraBgIntensity.value, 1.0);
    expect(auroraPeekCards.value, isFalse);
    expect(prefs.containsKey(PreferencesService.keyAuroraBgEnabled), isFalse);
    expect(prefs.containsKey(PreferencesService.keyAuroraBgIntensity), isFalse);
    expect(prefs.containsKey(PreferencesService.keyAuroraPeekCards), isFalse);
  });

  test('effectiveAuroraAccent와 auroraWeatherTint는 명도·날씨에 맞게 색을 고른다', () {
    expect(
      effectiveAuroraAccent(const Color(0xFF000000), true),
      const Color(0xFF94A3B8),
    );
    expect(
      effectiveAuroraAccent(const Color(0xFFFDD835), false),
      isNot(const Color(0xFFFDD835)),
    );
    expect(
      effectiveAuroraAccent(const Color(0xFF2563EB), false),
      const Color(0xFF2563EB),
    );

    const accent = Color(0xFF2563EB);
    expect(
      auroraWeatherTint(
        const KnueWeatherInfo(temp: 14, weatherCode: 61, windSpeed: 5),
        accent,
        false,
      ),
      const Color(0xFF06B6D4),
    );
    expect(
      auroraWeatherTint(
        const KnueWeatherInfo(temp: -2, weatherCode: 71, windSpeed: 5),
        accent,
        true,
      ),
      const Color(0xFFBAE6FD),
    );
    expect(
      auroraWeatherTint(
        const KnueWeatherInfo(temp: 22, weatherCode: 0, windSpeed: 3),
        accent,
        false,
      ),
      const Color(0xFFF59E0B),
    );
    expect(
      auroraWeatherTint(
        const KnueWeatherInfo(temp: 20, weatherCode: 95, windSpeed: 15),
        accent,
        true,
      ),
      const Color(0xFF4F46E5),
    );
    expect(auroraWeatherTint(null, accent, false), isNot(accent));
  });

  // 카드 없이 바탕에 바로 쓰는 제목이라, 불빛 한가운데 놓이면 흐려 보였다.
  testWidgets('작은 회색 제목은 불빛 한가운데서도 읽힌다(밝은 화면)', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: KnueSectionHeader(title: '오늘의 식단')),
    );
    final ink = tester.widget<Text>(find.text('오늘의 식단')).style!.color!;
    // 검은 테마는 불빛도 검어서 기준을 못 채운다(3.9).
    for (final c in kColorPalette.where((c) => c != const Color(0xFF000000))) {
      final glow = Color.alphaBlend(
        effectiveAuroraAccent(c, false).withValues(alpha: 0.21), // 불빛 0.18 + 위쪽 물들임
        KnueTokens.bgLight,
      );
      expect(
        (glow.computeLuminance() + 0.05) / (ink.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
        reason: '$c',
      );
    }
  });

  test('배경 불빛은 얼마나 내려도 한 번에 뛰지 않고 되돌아온다', () {
    expect(auroraSway(0, 130), 0);
    expect(auroraSway(100, 130), 100);
    for (var x = -300.0; x < 1000; x++) {
      final at = auroraSway(x, 130);
      expect(at, inInclusiveRange(0, 130));
      expect((auroraSway(x + 1, 130) - at).abs(), lessThan(1.01), reason: '$x');
    }
  });

  testWidgets('머리글이 먼저 접히는 화면에서도 배경이 이어서 움직인다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AuroraBleedShell(
            child: NestedScrollView(
              headerSliverBuilder: (_, _) => const [
                SliverAppBar(expandedHeight: 240, pinned: true),
              ],
              body: ListView(children: const [SizedBox(height: 4000)]),
            ),
          ),
        ),
      ),
    );
    double at() =>
        (tester.widget<CustomPaint>(_auroraPaint()).painter as dynamic)
            .scrollOffset;
    final finger = await tester.startGesture(const Offset(400, 500));
    var last = at();
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(0, -20));
      await tester.pump();
      expect((at() - last).abs(), lessThan(30), reason: '$i번째');
      last = at();
    }
    expect(last, greaterThan(300));
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('천천히 끌면 손가락 빛이 파문과 함께 스러진다(밝은 채 꺼지지 않는다)', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AuroraBleedShell(child: SizedBox.expand())),
      ),
    );
    dynamic painter() =>
        tester.widget<CustomPaint>(_auroraPaint()).painter;
    final finger = await tester.startGesture(const Offset(200, 300));
    await tester.pump();
    final born = painter().lastPointerAt;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await finger.moveBy(const Offset(5, 0));
    await tester.pump(const Duration(milliseconds: 20));
    expect(painter().pointerPos.dx, 205);
    expect(painter().lastPointerAt, born);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('배경 설정을 바꿔도 보던 자리가 그대로다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AuroraBleedShell(
            child: ListView(children: const [SizedBox(height: 4000)]),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    double at() => tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    final before = at();
    expect(before, greaterThan(200));
    auroraPeekCards.value = true;
    await tester.pump();
    expect(at(), before, reason: '배경 자세히 보기를 켬');
    auroraBgEnabled.value = false;
    await tester.pump();
    expect(at(), before, reason: '오로라를 끔');
  });

  testWidgets('동작 줄이기를 켜면 화면을 내려도 배경이 움직이지 않는다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: AuroraBleedShell(
              child: ListView(children: const [SizedBox(height: 4000)]),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(
      (tester.widget<CustomPaint>(_auroraPaint()).painter as dynamic)
          .scrollOffset,
      0,
    );
  });

  testWidgets('화면 읽기가 배경 설정의 이름과 값을 읽는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final semantics = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(390, 6000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    for (final name in ['오로라 블리드', '배경 자세히 보기']) {
      final node = tester.getSemantics(find.text(name));
      expect(node.label, startsWith(name));
      expect(node, isSemantics(hasToggledState: true), reason: name);
    }
    // 합쳐진 값은 getSemanticsData에만 있다.
    final slider = tester
        .getSemantics(find.byType(Slider))
        .getSemanticsData();
    expect(slider.label, '배경 강도');
    expect(slider.value, '100%');
    semantics.dispose();
  });

  testWidgets('AuroraBleedShell은 터치 파문 후 정지하고 끄기/반투명 모드를 반영한다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AuroraBleedShell(
            child: Center(
              child: KnueCard(
                key: Key('sample-card'),
                isDark: false,
                child: SizedBox(width: 120, height: 60),
              ),
            ),
          ),
        ),
      ),
    );

    expect(_auroraPaint(), findsOneWidget);
    final boxNormal =
        tester.widget<Container>(find.descendant(
          of: find.byKey(const Key('sample-card')),
          matching: find.byType(Container),
        ));
    final decoNormal = boxNormal.decoration! as BoxDecoration;
    expect(decoNormal.color!.a, 1.0);

    // 터치 라이트 블룸 후 pumpAndSettle이 무한 루프 없이 끝나야 한다.
    await tester.tapAt(const Offset(200, 300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 배경 자세히 보기 켜기 -> 카드가 반투명해진다.
    auroraPeekCards.value = true;
    await tester.pump();
    final boxPeek =
        tester.widget<Container>(find.descendant(
          of: find.byKey(const Key('sample-card')),
          matching: find.byType(Container),
        ));
    final decoPeek = boxPeek.decoration! as BoxDecoration;
    expect(decoPeek.color!.a, lessThan(1.0));
    expect(decoPeek.boxShadow!.first.blurStyle, BlurStyle.outer);

    // 오로라 끄기 -> 배경 페인터 제거 + 카드 다시 불투명.
    auroraBgEnabled.value = false;
    await tester.pump();
    expect(_auroraPaint(), findsNothing);
    final boxOff =
        tester.widget<Container>(find.descendant(
          of: find.byKey(const Key('sample-card')),
          matching: find.byType(Container),
        ));
    final decoOff = boxOff.decoration! as BoxDecoration;
    expect(decoOff.color!.a, 1.0);
  });
}
