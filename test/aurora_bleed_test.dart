import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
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
