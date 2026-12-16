// 당겨서 새로 고침(손글씨 M). "M이 다 써지면 놓았을 때 새로 고쳐진다"가 두 플랫폼
// 모두에서 맞는지 본다 — RefreshIndicator의 기준 거리가 Android와 iPhone이 다르다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/refresh/ink_refresh.dart';
import 'package:knue_mate/features/splash/season_splash.dart';

void main() {
  test('당긴 거리 → 진행률: Android는 화면의 1/4, iPhone은 1/6에서 다 찬다', () {
    expect(inkPullProgress(0, 600, bounces: false), 0);
    expect(inkPullProgress(-30, 600, bounces: false), 0);
    expect(inkPullProgress(75, 600, bounces: false), closeTo(0.5, 1e-9));
    expect(inkPullProgress(149, 600, bounces: false), lessThan(1));
    expect(inkPullProgress(150, 600, bounces: false), 1);
    expect(inkPullProgress(50, 600, bounces: true), closeTo(0.5, 1e-9));
    expect(inkPullProgress(100, 600, bounces: true), closeTo(1, 1e-9));
    expect(inkPullProgress(500, 600, bounces: true), 1);
    expect(inkPullProgress(50, 0, bounces: true), 0);
  });

  test('진행률 → 칸 번호', () {
    expect(inkFrameOf(0), -1);
    expect(inkFrameOf(0.001), 0);
    expect(inkFrameOf(0.5), 14);
    expect(inkFrameOf(1), kInkFrames - 1);
    expect(inkFrameOf(3), kInkFrames - 1);
  });

  test('불러오는 동안: 다 써진 채로 잠깐 있다가 처음부터 다시 쓴다', () {
    expect(inkLoopProgress(0), 1);
    expect(inkLoopProgress(0.2), 1);
    expect(inkLoopProgress(0.22), closeTo(0, 1e-9));
    expect(inkLoopProgress(0.61), closeTo(0.5, 1e-9));
    expect(inkLoopProgress(1), closeTo(1, 1e-9));
  });

  test('iPhone이 스스로 벌린 만큼은 빼고 내린다', () {
    expect(inkExtraShift(68, 0), 68);
    expect(inkExtraShift(68, 20), 48);
    expect(inkExtraShift(68, 120), 0);
  });

  test('계절·라이트/다크 색이 모두 있다', () {
    for (final s in SplashSeason.values) {
      for (final dark in [true, false]) {
        expect(inkSeasonColors(s, isDark: dark), hasLength(3));
      }
    }
  });

  testWidgets('애셋 크기가 코드의 칸 수·칸 크기와 맞는다', (tester) async {
    final size = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
        File(kInkSheetAsset).readAsBytesSync(),
      );
      final image = (await codec.getNextFrame()).image;
      return Size(image.width.toDouble(), image.height.toDouble());
    });
    expect(size!.width, kInkCell.width * kInkColumns);
    expect(size.height, kInkCell.height * (kInkFrames / kInkColumns));
  });

  Widget app(Future<void> Function() onRefresh, {bool reduceMotion = false}) =>
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduceMotion),
            child: Scaffold(
              body: InkRefresh(
                onRefresh: onRefresh,
                now: DateTime(2027, 4, 3),
                // RefreshIndicator 안은 느슨한 제약이라 그냥 두면 스크롤 뷰가 내용(300)만큼 줄어
                // 기준 거리가 바뀐다 — 화면(800×600)을 채운다.
                child: const SizedBox.expand(
                  child: SingleChildScrollView(
                    physics: AlwaysScrollableScrollPhysics(),
                    child: SizedBox(height: 300, child: Text('내용')),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  /// 놓은 뒤 새로 고침이 다 끝날 때까지. 반복 애니메이션이 있어 pumpAndSettle은 못 쓴다.
  Future<void> finish(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  const platforms = TargetPlatformVariant(<TargetPlatform>{
    TargetPlatform.android,
    TargetPlatform.iOS,
  });

  testWidgets('끝까지 당겼다 놓으면 한 번 새로 고치고 제자리로 돌아온다', (tester) async {
    var calls = 0;
    await tester.pumpWidget(app(() async => calls++));
    final rest = tester.getTopLeft(find.text('내용')).dy;

    final g = await tester.startGesture(const Offset(400, 150));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(calls, 0, reason: '놓기 전에는 새로 고치지 않는다');
    expect(
      tester.getTopLeft(find.text('내용')).dy - rest,
      greaterThanOrEqualTo(kInkGap - 1),
    );

    await g.up();
    await finish(tester);
    expect(calls, 1);
    expect(tester.getTopLeft(find.text('내용')).dy, closeTo(rest, 0.5));
    expect(tester.takeException(), isNull);
  }, variant: platforms);

  testWidgets('조금만 당기면 새로 고치지 않는다', (tester) async {
    var calls = 0;
    await tester.pumpWidget(app(() async => calls++));
    final rest = tester.getTopLeft(find.text('내용')).dy;
    await tester.timedDragFrom(
      const Offset(400, 150),
      const Offset(0, 80),
      const Duration(milliseconds: 300),
    );
    await finish(tester);
    expect(calls, 0);
    expect(tester.getTopLeft(find.text('내용')).dy, closeTo(rest, 0.5));
  }, variant: platforms);

  testWidgets('동작 줄이기가 켜져 있어도 새로 고쳐진다', (tester) async {
    var calls = 0;
    await tester.pumpWidget(app(() async => calls++, reduceMotion: true));
    await tester.fling(find.text('내용'), const Offset(0, 300), 1000);
    await finish(tester);
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
