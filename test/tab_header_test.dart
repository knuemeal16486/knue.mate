import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/bus_screen.dart';
import 'package:knue_mate/campus_map_screen.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/features/map/map3d_screen.dart';
import 'package:knue_mate/meal_screen.dart';
import 'package:knue_mate/settings_screen.dart';
import 'package:knue_mate/ui_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _snow = KnueWeatherInfo(temp: -2, weatherCode: 73, windSpeed: 5);
const _rain = KnueWeatherInfo(temp: 14, weatherCode: 63, windSpeed: 5);
const _coldClear = KnueWeatherInfo(temp: -2, weatherCode: 0, windSpeed: 5);

/// 내리거나 날릴 것이 하나도 없는 날.
const _calm = KnueWeatherInfo(temp: 18, weatherCode: 0, windSpeed: 3);

const _width = 390.0;

/// 화면을 그린다. 앱 글꼴 파일이 없어 google_fonts가 내는 오류만 여기서 삼킨다.
Future<void> _pump(
  WidgetTester tester, {
  Widget? widget,
  Duration wait = Duration.zero,
}) => runZonedGuarded(
  () =>
      widget == null ? tester.pump(wait) : tester.pumpWidget(widget, duration: wait),
  (error, stack) {
    if (!'$error'.contains('GoogleFonts')) Error.throwWithStackTrace(error, stack);
  },
)!;

/// 화면을 그림으로 떠서 점 하나의 색을 읽는다.
Future<Color Function(double x, double y)> _shoot(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  final bytes = (await tester.runAsync<ByteData>(() async {
    return (await (await boundary.toImage()).toByteData())!;
  }))!;
  return (x, y) {
    final at = (y.round() * _width.round() + x.round()) * 4;
    return Color.fromARGB(
      255,
      bytes.getUint8(at),
      bytes.getUint8(at + 1),
      bytes.getUint8(at + 2),
    );
  };
}

Future<void> _open(
  WidgetTester tester,
  Widget home, {
  Brightness brightness = Brightness.light,
}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(_width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => currentWeatherNotifier.value = null);
  await _pump(
    tester,
    widget: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: brightness, primaryColor: themeColor.value),
        home: home,
      ),
    ),
  );
  await _pump(tester, wait: const Duration(milliseconds: 500));
}

/// 조회 재시도 타이머를 흘려보낸다.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 30));
}

double _gap(Color a, Color b) =>
    (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();

/// 이 점이 머리글보다 바로 아래 본문의 색에 가까운가(= 모서리가 깎였나).
bool Function(double x, double y) _pageShows(
  Color Function(double x, double y) at,
  Rect header,
) {
  final page = at(1, header.bottom + 4);
  final bar = at(195, header.bottom - 6);
  expect(_gap(page, bar), greaterThan(.5), reason: '머리글에 색이 있다');
  return (x, y) => _gap(at(x, y), page) < _gap(at(x, y), bar);
}

void main() {
  final tabs = <String, Widget Function()>{
    '식단(오늘)': () => const TodayMealPage(),
    '식단(주간)': () => const WeeklyMealPage(),
    '식단(월간)': () => const MonthlyMealPage(),
    '버스': () => const BusAppScreen(previewBuses: [], previewNearby: ([], [])),
    '설정': () => const SettingsPage(),
  };
  for (final MapEntry(key: name, value: build) in tabs.entries) {
    testWidgets('$name 탭 머리글은 홈처럼 아래 모서리가 둥글다', (tester) async {
      await _open(tester, build());
      final header = tester.getRect(find.byType(AppBar));
      for (final weather in [null, _calm]) {
        currentWeatherNotifier.value = weather;
        await _pump(tester);
        final isPage = _pageShows(await _shoot(tester), header);
        for (final x in [1.0, _width - 2]) {
          expect(isPage(x, header.bottom - 2), isTrue, reason: '모서리 $x');
          expect(isPage(x, header.top + 2), isFalse, reason: '위쪽 $x');
        }
        // 많이 깎으면 얇은 막대가 두꺼워 보인다.
        expect(isPage(12, header.bottom - 3), isFalse, reason: '곡률');
      }
      await _close(tester);
    });
  }

  testWidgets('배경을 따로 안 주는 화면(내 시간표·정류장…)도 아래 모서리가 둥글다', (tester) async {
    await _open(
      tester,
      // 글꼴 오류를 삼키는 _pump 안에서 테마를 만든다.
      Builder(
        builder: (_) => Theme(
          data: ThemeData(appBarTheme: KnueTokens.appBarTheme(themeColor.value)),
          child: Scaffold(appBar: AppBar(title: const Text('내 시간표'))),
        ),
      ),
    );
    final header = tester.getRect(find.byType(AppBar));
    final isPage = _pageShows(await _shoot(tester), header);
    for (final x in [1.0, _width - 2]) {
      expect(isPage(x, header.bottom - 2), isTrue, reason: '모서리 $x');
      expect(isPage(x, header.top + 2), isFalse, reason: '위쪽 $x');
    }
    await _close(tester);
  });

  // 예전엔 접히면 색이 사라져 흰 제목이 본문 글씨와 겹쳤다.
  testWidgets('식단 머리글은 접혀도 색과 둥근 모서리가 남는다', (tester) async {
    await _open(tester, const TodayMealPage());
    final before = tester.getRect(find.byType(AppBar)).height;
    await tester.dragFrom(const Offset(195, 700), const Offset(0, -500));
    await _pump(tester, wait: const Duration(milliseconds: 300));
    final header = tester.getRect(find.byType(AppBar));
    expect(header.height, lessThan(before - 100));
    final isPage = _pageShows(await _shoot(tester), header);
    expect(isPage(1, header.bottom - 2), isTrue);
    expect(isPage(60, header.bottom - 6), isFalse);
    await _close(tester);
  });

  testWidgets('접힌 식단 머리글에서 안 보이는 식당 단추는 눌리지 않는다', (tester) async {
    await _open(tester, const TodayMealPage());
    await tester.dragFrom(const Offset(195, 700), const Offset(0, -500));
    await _pump(tester, wait: const Duration(milliseconds: 300));
    final header = tester.getRect(find.byType(AppBar));
    for (var y = header.top + 2; y < header.bottom; y += 6) {
      await tester.tapAt(Offset(230, y));
      await _pump(tester, wait: const Duration(milliseconds: 300));
      expect(
        find.text('선택식 상시 메뉴 · 가격 보기', skipOffstage: false),
        findsNothing,
        reason: '$y에서 교직원 식당으로 바뀌었다',
      );
    }
    await _close(tester);
  });

  testWidgets('캠퍼스맵 위쪽 막대도 아래 모서리가 둥글다', (tester) async {
    // 밝은 화면에선 막대와 바탕이 둘 다 흰색이라 어두운 화면에서 가른다.
    await _open(tester, const CampusMapScreen(), brightness: Brightness.dark);
    final bar = tester.getRect(
      find.ancestor(of: find.text('캠퍼스맵'), matching: find.byType(ClipRRect)),
    );
    expect(bar.top, 0);
    final at = await _shoot(tester);
    final page = at(1, bar.bottom + 4);
    expect(at(1, bar.bottom - 2), page);
    expect(at(40, bar.bottom - 4), isNot(page));
    // 3D 지도는 막대 뒤를 하늘색으로 깐다. 비치면 막대까지 밝아진다.
    expect(at(40, bar.bottom - 4), const Color(0xFF1C1C1E));
    await _close(tester);
  });

  testWidgets('3D 지도는 어두운 화면에서도 막대 뒤가 하늘색이라 둥근 모서리가 보인다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Map3dScreen(
          data: () => const {},
          revision: ValueNotifier(0),
          route: (_, _) => null,
          onClose: (_) {},
        ),
      ),
    );
    // 여기엔 웹뷰가 없어 지도가 열리기 전에 바탕색만 본다.
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      const Color(0xFFCFE3E8),
    );
    await _close(tester);
  });

  Finder particlesIn(Type screen) => find.descendant(
    of: find.descendant(
      of: find.byType(screen),
      matching: find.byType(WeatherParticlesOverlay),
    ),
    matching: find.byType(CustomPaint),
  );

  testWidgets('설정 머리글에 눈·비가 날씨를 받는 대로 나온다', (tester) async {
    await _open(tester, const SettingsPage());
    expect(particlesIn(SettingsPage), findsNothing);
    for (final weather in [_snow, _rain]) {
      currentWeatherNotifier.value = weather;
      await _pump(tester);
      expect(particlesIn(SettingsPage), findsOneWidget);
    }
    await _close(tester);
  });

  testWidgets('캠퍼스맵 위쪽 막대에 눈·비만 내리고 흰 바탕에서도 보인다', (tester) async {
    await _open(tester, const CampusMapScreen());
    final plain = await _shoot(tester);

    // 바람·낙엽까지 그리면 추운 겨울엔 지도 위에서 쉬지 않고 돈다.
    currentWeatherNotifier.value = _coldClear;
    await _pump(tester);
    expect(particlesIn(CampusMapScreen), findsNothing);

    for (final weather in [_snow, _rain]) {
      currentWeatherNotifier.value = weather;
      await _pump(tester);
      await _pump(tester, wait: const Duration(seconds: 1));
      final at = await _shoot(tester);
      var seen = 0;
      for (var y = 0.0; y < 104; y++) {
        for (var x = 0.0; x < _width; x++) {
          if ((at(x, y).r - plain(x, y).r).abs() > .1) seen++;
        }
      }
      expect(seen, greaterThan(60), reason: weather.emoji);
    }

    // 눈이 내려도 검색 단추는 그대로 눌린다.
    await tester.tap(find.byIcon(Icons.search_rounded).first);
    await _pump(tester, wait: const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.search_off_rounded), findsOneWidget);
    await _close(tester);
  });
}
