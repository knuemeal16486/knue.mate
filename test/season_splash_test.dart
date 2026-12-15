import 'dart:io';
import 'dart:typed_data';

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

  test('애셋의 프레임 수가 코드와 같고 한 번만 재생된다', () {
    for (final season in SplashSeason.values) {
      for (final isDark in [true, false]) {
        final path = splashAssetOf(season, isDark: isDark);
        final bytes = File(path).readAsBytesSync();
        final data = ByteData.sublistView(bytes);
        var frames = 0;
        int? loops;
        // RIFF 머리(12바이트) 뒤로 '이름 4 + 길이 4 + 내용(짝수로 맞춤)'이 이어진다.
        for (var p = 12; p + 8 <= bytes.length;) {
          final tag = String.fromCharCodes(bytes, p, p + 4);
          final size = data.getUint32(p + 4, Endian.little);
          if (tag == 'ANMF') frames++;
          if (tag == 'ANIM') loops = data.getUint16(p + 12, Endian.little);
          p += 8 + size + (size & 1);
        }
        expect(frames, kSplashFrameCount, reason: path);
        expect(loops, 1, reason: path);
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
    await tester.pump(const Duration(seconds: 4));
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
