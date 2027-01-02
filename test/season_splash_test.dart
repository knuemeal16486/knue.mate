import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/motion/knue_motion.dart';
import 'package:knue_mate/features/splash/halloween_bats.dart';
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

  test('할로윈·성탄절·개강일만 다른 글씨를 쓴다', () {
    expect(splashSpecialOf(DateTime(2027, 10, 30, 23, 59)), isNull);
    expect(splashSpecialOf(DateTime(2027, 10, 31)), SplashSpecial.halloween);
    expect(
      splashSpecialOf(DateTime(2031, 10, 31, 23, 59)),
      SplashSpecial.halloween,
    );
    expect(splashSpecialOf(DateTime(2027, 11, 1)), isNull);
    expect(splashSpecialOf(DateTime(2026, 12, 23)), isNull);
    expect(splashSpecialOf(DateTime(2026, 12, 24)), SplashSpecial.christmas);
    expect(
      splashSpecialOf(DateTime(2026, 12, 25, 23)),
      SplashSpecial.christmas,
    );
    expect(splashSpecialOf(DateTime(2026, 12, 26)), isNull);
    expect(splashSpecialOf(DateTime(2027, 3, 1)), isNull);
    expect(splashSpecialOf(DateTime(2027, 3, 2)), SplashSpecial.welcome);
    expect(splashSpecialOf(DateTime(2027, 3, 3)), isNull);
  });

  test('1주년은 2027년 1월에만 나온다', () {
    expect(splashSpecialOf(DateTime(2026, 12, 31, 23, 59)), isNull);
    expect(splashSpecialOf(DateTime(2027, 1, 1)), SplashSpecial.anniversary);
    expect(
      splashSpecialOf(DateTime(2027, 1, 31, 23, 59)),
      SplashSpecial.anniversary,
    );
    expect(splashSpecialOf(DateTime(2027, 2, 1)), isNull);
    // 글씨가 "1st"라 이듬해 1월엔 나오면 안 된다.
    expect(splashSpecialOf(DateTime(2028, 1, 15)), isNull);
  });

  /// 애니메이션 WebP의 장마다 보여 줄 시간(ms)과 반복 횟수.
  (List<int>, int?) readWebp(String path) {
    final bytes = File(path).readAsBytesSync();
    final data = ByteData.sublistView(bytes);
    final durations = <int>[];
    int? loops;
    // RIFF 머리(12바이트) 뒤로 '이름 4 + 길이 4 + 내용(짝수로 맞춤)'이 이어진다.
    for (var p = 12; p + 8 <= bytes.length;) {
      final tag = String.fromCharCodes(bytes, p, p + 4);
      final size = data.getUint32(p + 4, Endian.little);
      if (tag == 'ANMF') {
        durations.add(data.getUint32(p + 20, Endian.little) & 0xFFFFFF);
      }
      if (tag == 'ANIM') loops = data.getUint16(p + 12, Endian.little);
      p += 8 + size + (size & 1);
    }
    return (durations, loops);
  }

  test('애셋의 프레임 수가 코드와 같고 한 번만 재생된다', () {
    for (final (path, count) in assets) {
      final (durations, loops) = readWebp(path);
      expect(durations, hasLength(count), reason: path);
      expect(loops, 1, reason: path);
    }
  });

  // 33ms로 적으면 화면 갱신(33.3ms)을 아슬아슬하게 놓쳐 50ms로 늘어난다.
  test('1주년·할로윈 그림은 25ms로 적어 실제로 33ms마다 넘어간다', () {
    final made = RegExp('anniversary|halloween');
    for (final (path, _) in assets.where((a) => made.hasMatch(a.$1))) {
      expect(readWebp(path).$1.toSet(), {25}, reason: path);
    }
  });

  Widget app({bool reduceMotion = false}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: SeasonSplash(now: DateTime(2027, 7), child: child!),
    ),
    home: const Text('홈'),
  );

  // 이 그림만 투명하지 않다. 시작 화면 바탕색만 바꾸면 로고 둘레에 네모가 보인다.
  testWidgets('1주년 그림에 칠한 바탕이 시작 화면 바탕과 같다', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(platformBrightness: brightness),
            child: SeasonSplash(now: DateTime(2027, 1, 15), child: child!),
          ),
          home: const SizedBox(),
        ),
      );
      final cover = tester
          .widget<ColoredBox>(
            find
                .ancestor(
                  of: find.byType(Image),
                  matching: find.byType(ColoredBox),
                )
                .first,
          )
          .color
          .toARGB32();
      final path = splashAssetOf(
        SplashSeason.winter,
        isDark: brightness == Brightness.dark,
        special: SplashSpecial.anniversary,
      );
      final corner = (await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(
          File(path).readAsBytesSync(),
        );
        final frame = await codec.getNextFrame();
        return (await frame.image.toByteData())!.buffer.asUint8List(0, 4);
      }))!;
      for (final (i, shift) in [16, 8, 0].indexed) {
        expect(corner[i], closeTo((cover >> shift) & 0xFF, 2), reason: path);
      }
      expect(corner[3], 255, reason: path);
    }
  });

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

  // 느린 폰에서 밑의 홈 화면까지 매번 같이 그리면 그림이 끝나기 전에 제한 시간이 온다.
  testWidgets('덮인 동안 밑의 화면은 그리지 않고, 걷히기 시작하면 그린다', (tester) async {
    final under = _CountPaint();
    await tester.pumpWidget(
      MaterialApp(
        home: SeasonSplash(
          now: DateTime(2026, 11, 20),
          child: CustomPaint(painter: under),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(under.count, 0);
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(under.count, greaterThan(0));
    await tester.pumpAndSettle();
  });

  testWidgets('아무 일이 없어도 제한 시간이 지나면 걷힌다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(Image), findsNothing);
  });

  // 가장 느린 조건(코어 하나, 그래픽 가속 없음)에서도 한 장에 70ms면 넘어갔다. 그래도 끝까지 다 보여 준다.
  testWidgets('제한 시간은 느린 화면에서 그림이 끝나는 것보다 길다', (tester) async {
    for (final (now, hold) in [
      (DateTime(2027, 1, 15), 250),
      (DateTime(2026, 12, 24), 250),
      (DateTime(2027, 10, 31), 1300), // 박쥐를 조금 더 본다
    ]) {
      final frames = splashFrameCountOf(splashSpecialOf(now));
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(now),
          builder: (context, child) => SeasonSplash(now: now, child: child!),
          home: const SizedBox(),
        ),
      );
      // 먼저 걷혔다면 사라지는 데 걸리는 시간(0.22초)까지 지나 있게 둔다.
      await tester.pump(Duration(milliseconds: frames * 70 + hold));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(Image), findsOneWidget, reason: '$frames장');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(Image), findsNothing, reason: '$frames장');
    }
  });

  testWidgets('박쥐는 할로윈에만 날고, 걷힐 때까지 퍼덕인다', (tester) async {
    Future<void> open(DateTime now) => tester.pumpWidget(
      MaterialApp(
        key: ValueKey(now),
        builder: (context, child) => SeasonSplash(now: now, child: child!),
        home: const SizedBox(),
      ),
    );
    for (final now in [DateTime(2027, 10, 30), DateTime(2026, 12, 25)]) {
      await open(now);
      expect(find.byType(HalloweenBats), findsNothing, reason: '$now');
    }
    await open(DateTime(2027, 10, 31));
    expect(find.byType(HalloweenBats), findsOneWidget);
    // 그림을 못 읽는 시험에서도 화면이 살아 움직이는지: 다음 장을 계속 청한다.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(HalloweenBats), findsNothing);
  });

  // 한 번만 도는 그림은 기억에 남아 있으면 다시 틀 때 다 쓴 마지막 장만 나온다.
  testWidgets('걷히면 그림을 잊어 다음에 처음부터 다시 쓴다', (tester) async {
    final cache = PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await tester.pumpWidget(app());
    // 첫 장은 화면을 그릴 때 나온다.
    for (var i = 0; i < 50 && cache.currentSize == 0; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(cache.currentSize, 1);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(cache.currentSize, 0);
    expect(cache.liveImageCount, 0);
  });

  // 사용자 결정(2027-01-02): 기기에서 '동작 줄이기'를 켜도 다 움직인다.
  testWidgets("기기의 '동작 줄이기'를 켜도 나온다", (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          disableAnimations: true,
          reduceMotion: true,
        );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => IgnoreReduceMotion(
          child: SeasonSplash(now: DateTime(2027, 7), child: child!),
        ),
        home: const Text('홈'),
      ),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(
      MediaQuery.disableAnimationsOf(
        tester.element(find.text('홈', skipOffstage: false)),
      ),
      isFalse,
    );
    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
  });

  // 글씨가 비치면 뒤로 나는 박쥐가 글자 안에 보인다.
  testWidgets('밝은 할로윈 글씨는 비치지 않는다', (tester) async {
    final alpha = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
        File('assets/splash/splash_halloween_light.webp').readAsBytesSync(),
      );
      late ui.Image last;
      for (var i = 0; i < codec.frameCount; i++) {
        last = (await codec.getNextFrame()).image;
      }
      final rgba = (await last.toByteData())!.buffer.asUint8List();
      return [for (var i = 3; i < rgba.length; i += 4) rgba[i]];
    }))!;
    final ink = alpha.where((a) => a > 100).length;
    final solid = alpha.where((a) => a > 235).length;
    expect(solid / ink, greaterThan(0.8));
  });

  testWidgets('동작 줄이기가 켜져 있으면 나오지 않는다', (tester) async {
    await tester.pumpWidget(app(reduceMotion: true));
    expect(find.byType(Image), findsNothing);
    expect(find.text('홈'), findsOneWidget);
  });
}

class _CountPaint extends CustomPainter {
  int count = 0;

  @override
  void paint(Canvas canvas, Size size) => count++;

  @override
  bool shouldRepaint(_CountPaint old) => false;
}
