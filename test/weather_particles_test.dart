// 비/눈/바람 파티클 오버레이가 각 날씨 상태에서 예외 없이 그려지는지 확인한다.
// 날씨 시뮬레이터 토글을 없앤 뒤로는 실제 기기에서 비·눈 상태를 손으로
// 만들어 볼 방법이 없어서, 이 테스트가 유일한 회귀 방지선이다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_screen.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/ui_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// CustomPaint는 Material 위젯 내부에서도 흔히 쓰여서 find.byType(CustomPaint)를
/// 화면 전체에 걸면 이 오버레이가 그린 것인지 알 수 없다. 오버레이 자손으로
/// 범위를 좁힌다.
Finder _particlePaint() => find.descendant(
      of: find.byType(WeatherParticlesOverlay),
      matching: find.byType(CustomPaint),
    );

/// 벚꽃 철(3/25~4/14)엔 맑은 날에도 꽃잎이 날린다 — 테스트 돌리는 날짜에 결과가
/// 흔들리지 않게 평소 날짜를 준다.
final _ordinaryDay = DateTime(2026, 6, 1);

Future<void> pumpOverlay(
  WidgetTester tester,
  KnueWeatherInfo? weather, {
  DateTime? now,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 300,
          height: 150,
          child: WeatherParticlesOverlay(
            weather: weather,
            now: now ?? _ordinaryDay,
          ),
        ),
      ),
    ),
  );
  // 진행률이 실제로 움직이는지까지 본다 — 한 프레임만 보면 정적 렌더만 검증된다.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('비 오는 날 예외 없이 그려진다', (tester) async {
    await pumpOverlay(
      tester,
      const KnueWeatherInfo(temp: 16, weatherCode: 61, windSpeed: 8),
    );
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsOneWidget);
  });

  testWidgets('눈 오는 날 예외 없이 그려진다', (tester) async {
    await pumpOverlay(
      tester,
      const KnueWeatherInfo(temp: -3, weatherCode: 71, windSpeed: 10),
    );
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsOneWidget);
  });

  testWidgets('바람·한파일 때 예외 없이 그려진다', (tester) async {
    await pumpOverlay(
      tester,
      const KnueWeatherInfo(temp: 4, weatherCode: 2, windSpeed: 25),
    );
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsOneWidget);
  });

  testWidgets('맑은 날은 입자를 그리지 않는다(SizedBox.shrink)', (tester) async {
    await pumpOverlay(
      tester,
      const KnueWeatherInfo(temp: 21, weatherCode: 0, windSpeed: 5),
    );
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsNothing);
  });

  testWidgets('날씨 정보가 없어도(null) 안전하다', (tester) async {
    await pumpOverlay(tester, null);
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsNothing);
  });

  testWidgets('날씨가 비→맑음으로 바뀌면 입자가 사라진다', (tester) async {
    const rainy = KnueWeatherInfo(temp: 16, weatherCode: 61, windSpeed: 8);
    const sunny = KnueWeatherInfo(temp: 21, weatherCode: 0, windSpeed: 5);
    await pumpOverlay(tester, rainy);
    expect(_particlePaint(), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 150,
            child: WeatherParticlesOverlay(weather: sunny, now: _ordinaryDay),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsNothing);
  });

  test('KnueWeatherInfo.isThunderstorm는 뇌우 코드(95~99)만 참이다', () {
    for (final code in const [95, 96, 99]) {
      expect(
        KnueWeatherInfo(temp: 20, weatherCode: code, windSpeed: 12).isThunderstorm,
        isTrue,
      );
    }
    for (final code in const [61, 71, 0]) {
      expect(
        KnueWeatherInfo(temp: 20, weatherCode: code, windSpeed: 12).isThunderstorm,
        isFalse,
      );
    }
  });

  testWidgets('뇌우·번개 날에 번개 섬광 구간(2.8s~3.5s)까지 예외 없이 그려진다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 150,
            child: WeatherParticlesOverlay(
              weather: KnueWeatherInfo(temp: 21, weatherCode: 95, windSpeed: 20),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2850));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsOneWidget);
  });

  testWidgets('따뜻한 강풍(16°C, 풍속 22)일 때 바람과 낙엽이 예외 없이 그려진다', (tester) async {
    await pumpOverlay(
      tester,
      const KnueWeatherInfo(temp: 16, weatherCode: 2, windSpeed: 22),
    );
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsOneWidget);
  });

  testWidgets('접근성 애니메이션 끄기(disableAnimations)일 땐 입자를 그리지 않는다', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 150,
              child: WeatherParticlesOverlay(
                weather: KnueWeatherInfo(temp: 16, weatherCode: 61, windSpeed: 10),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(_particlePaint(), findsNothing);
  });

  test('KnueWeatherInfo 강도·풍속 분류(isDrizzle/isHeavyRain/isHeavySnow/isBreezy/isStrongWind/windFactor)', () {
    const drizzle = KnueWeatherInfo(temp: 15, weatherCode: 51, windSpeed: 6);
    expect(drizzle.isDrizzle, isTrue);
    expect(drizzle.isRaining, isTrue);
    expect(drizzle.precipIntensity, WeatherPrecipIntensity.drizzle);

    const heavyRain = KnueWeatherInfo(temp: 17, weatherCode: 65, windSpeed: 28);
    expect(heavyRain.isHeavyRain, isTrue);
    expect(heavyRain.isStrongWind, isTrue);
    expect(heavyRain.precipIntensity, WeatherPrecipIntensity.heavy);
    expect(heavyRain.windFactor, closeTo(0.8, 0.01));

    const heavySnow = KnueWeatherInfo(temp: -5, weatherCode: 75, windSpeed: 24);
    expect(heavySnow.isHeavySnow, isTrue);
    expect(heavySnow.precipIntensity, WeatherPrecipIntensity.heavy);

    const breeze = KnueWeatherInfo(temp: 18, weatherCode: 1, windSpeed: 13);
    expect(breeze.isBreezy, isTrue);
    expect(breeze.isStrongWind, isFalse);
    expect(breeze.precipIntensity, WeatherPrecipIntensity.none);

    const calm = KnueWeatherInfo(temp: 20, weatherCode: 0, windSpeed: 2);
    expect(calm.isBreezy, isFalse);
    expect(calm.isStrongWind, isFalse);
    expect(calm.windFactor, 0.0);
  });

  testWidgets('보슬비·강우+강풍·살랑바람·강풍·함박눈 및 터치 버스트가 예외 없이 그려진다', (tester) async {
    const cases = [
      KnueWeatherInfo(temp: 15, weatherCode: 51, windSpeed: 6), // 보슬비
      KnueWeatherInfo(temp: 17, weatherCode: 65, windSpeed: 28), // 폭우+강풍
      KnueWeatherInfo(temp: 18, weatherCode: 1, windSpeed: 13), // 살랑바람
      KnueWeatherInfo(temp: 14, weatherCode: 2, windSpeed: 30), // 강풍·낙엽
      KnueWeatherInfo(temp: -5, weatherCode: 75, windSpeed: 24), // 함박눈+강풍
      KnueWeatherInfo(temp: 21, weatherCode: 95, windSpeed: 24), // 뇌우
    ];

    final burst = ValueNotifier<WeatherBurst?>(null);
    addTearDown(burst.dispose);

    for (var i = 0; i < cases.length; i++) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 150,
              child: WeatherParticlesOverlay(
                weather: cases[i],
                burstNotifier: burst,
              ),
            ),
          ),
        ),
      );
      burst.value = WeatherBurst(
        position: const Offset(120, 75),
        createdAt: DateTime.now(),
        seed: i + 1,
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 450));
      expect(tester.takeException(), isNull);
      expect(_particlePaint(), findsOneWidget);
    }
  });

  testWidgets('청람버스 상단 헤더에도 비/맑음 날씨에 따라 입자 오버레이가 반영된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => currentWeatherNotifier.value = null);

    currentWeatherNotifier.value = const KnueWeatherInfo(
      temp: 16,
      weatherCode: 61,
      windSpeed: 8,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: BusAppScreen(previewBuses: [], initialTab: 0),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.byType(WeatherParticlesOverlay), findsOneWidget);
    expect(_particlePaint(), findsOneWidget);

    currentWeatherNotifier.value = const KnueWeatherInfo(
      temp: 21,
      weatherCode: 0,
      windSpeed: 5,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // 벚꽃 철에 테스트를 돌리면 맑은 날에도 꽃잎이 있다.
    expect(
      _particlePaint(),
      isCherryBlossomSeason(DateTime.now()) ? findsOneWidget : findsNothing,
    );
  });

  test('벚꽃 철은 3월 25일부터 4월 14일까지다', () {
    expect(isCherryBlossomSeason(DateTime(2027, 3, 24)), isFalse);
    expect(isCherryBlossomSeason(DateTime(2027, 3, 25)), isTrue);
    expect(isCherryBlossomSeason(DateTime(2027, 4, 14)), isTrue);
    expect(isCherryBlossomSeason(DateTime(2027, 4, 15)), isFalse);
    expect(isCherryBlossomSeason(DateTime(2026, 10, 30)), isFalse);
  });

  testWidgets('벚꽃 철엔 맑은 날·바람 부는 날 모두 꽃잎이 예외 없이 그려진다', (tester) async {
    for (final wind in const [3.0, 12.0, 25.0]) {
      await pumpOverlay(
        tester,
        KnueWeatherInfo(temp: 16, weatherCode: 0, windSpeed: wind),
        now: DateTime(2027, 4, 3),
      );
      expect(tester.takeException(), isNull);
      expect(_particlePaint(), findsOneWidget, reason: '풍속 $wind');
    }
  });
}
