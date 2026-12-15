import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/splash/season_splash.dart';

void main() {
  test('달에 맞는 계절을 고른다', () {
    const expected = {
      1: SplashSeason.winter,
      2: SplashSeason.winter,
      3: SplashSeason.spring,
      5: SplashSeason.spring,
      6: SplashSeason.summer,
      8: SplashSeason.summer,
      9: SplashSeason.autumn,
      11: SplashSeason.autumn,
      12: SplashSeason.winter,
    };
    expected.forEach((month, season) {
      expect(splashSeasonOf(DateTime(2027, month)), season, reason: '$month월');
    });
  });

  test('사계절 × 라이트/다크 애셋이 모두 있다', () {
    for (final season in SplashSeason.values) {
      for (final isDark in [true, false]) {
        final path = splashAssetOf(season, isDark: isDark);
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    }
  });

  Widget app({bool reduceMotion = false}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: SeasonSplash(now: DateTime(2027, 7), child: child!),
    ),
    home: const Text('홈'),
  );

  testWidgets('누르면 바로 걷힌다', (tester) async {
    await tester.pumpWidget(app());
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('홈'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.text('홈'), findsOneWidget);
  });

  testWidgets('아무 일이 없어도 제한 시간이 지나면 걷힌다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('동작 줄이기가 켜져 있으면 나오지 않는다', (tester) async {
    await tester.pumpWidget(app(reduceMotion: true));
    expect(find.byType(Image), findsNothing);
    expect(find.text('홈'), findsOneWidget);
  });
}
