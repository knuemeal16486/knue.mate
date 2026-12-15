import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/anniversary.dart';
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

  /// 앱이 쓰는 애셋 전부: (경로, 프레임 수).
  final assets = [
    for (final isDark in [true, false]) ...[
      for (final s in SplashSeason.values)
        (splashAssetOf(s, isDark: isDark), splashFrameCountOf(null)),
      for (final sp in SplashSpecial.values)
        (
          splashAssetOf(SplashSeason.winter, isDark: isDark, special: sp),
          splashFrameCountOf(sp),
        ),
    ],
  ];

  test('계절·특별한 날 × 라이트/다크 애셋이 모두 있다', () {
    for (final (path, _) in assets) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('성탄절·개강일만 다른 글씨를 쓴다', () {
    expect(splashSpecialOf(DateTime(2026, 12, 23)), isNull);
    expect(splashSpecialOf(DateTime(2026, 12, 24)), SplashSpecial.christmas);
    expect(splashSpecialOf(DateTime(2026, 12, 25, 23)), SplashSpecial.christmas);
    expect(splashSpecialOf(DateTime(2026, 12, 26)), isNull);
    expect(splashSpecialOf(DateTime(2027, 3, 1)), isNull);
    expect(splashSpecialOf(DateTime(2027, 3, 2)), SplashSpecial.welcome);
    expect(splashSpecialOf(DateTime(2027, 3, 3)), isNull);
  });

  test('1주년은 원격 설정의 시작일부터 일주일, 성탄절보다 먼저다', () {
    final c = AnniversaryConfig(
      enabled: true,
      startAt: DateTime(2026, 12, 21),
      endAt: DateTime(2027, 1, 20),
    );
    SplashSpecial? at(DateTime d) => splashSpecialOf(d, anniversary: c);
    expect(at(DateTime(2026, 12, 20, 23)), isNull);
    expect(at(DateTime(2026, 12, 21)), SplashSpecial.anniversary);
    expect(at(DateTime(2026, 12, 25)), SplashSpecial.anniversary);
    expect(at(DateTime(2026, 12, 28)), isNull);

    final off = AnniversaryConfig(startAt: c.startAt, endAt: c.endAt);
    expect(splashSpecialOf(DateTime(2026, 12, 21), anniversary: off), isNull);

    // 이듬해에 같은 설정을 다시 써도 "1st"는 안 나온다.
    final next = AnniversaryConfig(
      enabled: true,
      startAt: DateTime(2027, 12, 21),
      endAt: DateTime(2028, 1, 20),
    );
    expect(splashSpecialOf(DateTime(2027, 12, 21), anniversary: next), isNull);
  });

  test('애셋의 프레임 수가 코드와 같고 한 번만 재생된다', () {
    for (final (path, count) in assets) {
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
      expect(frames, count, reason: path);
      expect(loops, 1, reason: path);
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
