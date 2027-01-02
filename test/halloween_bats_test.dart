import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/splash/halloween_bats.dart';

void main() {
  // 보통 폰, 작은 폰, 눕힌 폰, 태블릿.
  const screens = [
    Size(390, 844),
    Size(320, 568),
    Size(844, 390),
    Size(1024, 1366),
  ];
  const frame = 1 / 60;

  /// 시작 화면과 같은 로고 너비.
  double logoOf(Size screen) => math.min(screen.width * 0.7, 300);

  /// 박쥐가 차지하는 네모. 날개를 편 길이만큼 넉넉하게 잡는다.
  Rect box(BatPose bat) =>
      Rect.fromCenter(center: bat.at, width: bat.span, height: bat.span * 0.6);

  void forAll(void Function(Size screen, int bat, String reason) check) {
    for (final screen in screens) {
      for (var i = 0; i < kBatCount; i++) {
        check(screen, i, '$screen $i번째 박쥐');
      }
    }
  }

  test('모두 화면 밖에서 날아 들어온다', () {
    forAll((screen, i, reason) {
      BatPose at(double t) => batPoseAt(i, t, screen, logoOf(screen));
      expect(
        box(at(0)).overlaps(Offset.zero & screen),
        isFalse,
        reason: reason,
      );
      expect(
        [
          for (var t = 0.0; t < 3; t += frame) at(t).at,
        ].any((Offset.zero & screen).contains),
        isTrue,
        reason: reason,
      );
    });
  });

  test('날아가다 갑자기 건너뛰거나 커지지 않는다', () {
    forAll((screen, i, reason) {
      for (var t = 0.0; t < 6; t += frame) {
        final a = batPoseAt(i, t, screen, logoOf(screen));
        final b = batPoseAt(i, t + frame, screen, logoOf(screen));
        expect(
          (b.at - a.at).distance,
          lessThan(screen.longestSide * 0.04),
          reason: '$reason $t초',
        );
        expect((b.span - a.span).abs(), lessThan(8), reason: '$reason $t초');
      }
    });
  });

  // 화면을 나눠 쓰면 창이 로고보다 낮을 수 있다. 크기가 음수면 박쥐가 뒤집힌다.
  test('창이 로고보다 낮아도 크기는 0보다 크다', () {
    const window = Size(390, 200);
    for (var i = 0; i < kBatCount; i++) {
      for (var t = 0.0; t < 4; t += 0.1) {
        final span = batPoseAt(i, t, window, logoOf(window)).span;
        expect(span, greaterThan(0), reason: '$i번째 $t초');
      }
    }
  });

  test('글씨가 써진 뒤 박쥐끼리 겹치지 않는다', () {
    for (final screen in screens.take(2)) {
      final logo = logoOf(screen);
      for (var t = 2.2; t < 6; t += frame) {
        final poses = [
          for (var i = 0; i < kBatCount; i++) batPoseAt(i, t, screen, logo),
        ].where((b) => box(b).overlaps(Offset.zero & screen)).toList();
        for (final (i, a) in poses.indexed) {
          for (final b in poses.skip(i + 1)) {
            expect(
              (a.at - b.at).distance,
              greaterThan((a.span + b.span) * 0.35),
              reason: '$screen ${t.toStringAsFixed(2)}초 ${a.at} ${b.at}',
            );
          }
        }
      }
    }
  });

  // 달 가장자리에 걸친 박쥐가 두 색으로 갈라지지 않게 한 마리는 늘 한 색이다.
  test('달에 들어가면 검어지고 나오면 밝아진다', () {
    expect(moonShade(0, 50, 30), 1);
    expect(moonShade(50, 50, 30), 0.5);
    expect(moonShade(70, 50, 30), 0);
  });

  test('1초에 세 번 넘게 퍼덕인다', () {
    forAll((screen, i, reason) {
      double phase(double t) => batPoseAt(i, t, screen, logoOf(screen)).phase;
      final beats = (phase(3) - phase(0)) / (2 * math.pi);
      expect(beats, greaterThan(9), reason: reason);
    });
  });

  // 글씨는 2초쯤에 다 써진다. 그 뒤로는 읽을 수 있게 비켜 준다.
  test('글씨가 다 써진 뒤에는 글자 앞을 막지 않고, 셋은 곁에 남아 퍼덕인다', () {
    for (final screen in screens) {
      final width = logoOf(screen), height = width * 660 / 720;
      final logo = Rect.fromCenter(
        center: screen.center(Offset.zero),
        width: width,
        height: height,
      );
      Rect part(double l, double t, double r, double b) => Rect.fromLTRB(
        logo.left + l * width,
        logo.top + t * height,
        logo.left + r * width,
        logo.top + b * height,
      );
      final words = [
        part(0.22, 0.03, 0.86, 0.30), // KNUE
        part(0.04, 0.34, 0.99, 0.77), // Mate
        part(0.09, 0.83, 0.94, 0.99), // Happy Halloween
      ];
      // 눕힌 폰은 위아래가 좁아 닿지만 않으면 된다.
      final gap = screen.width < screen.height ? width * 0.01 : 0.0;
      for (var t = 2.2; t < 6; t += frame) {
        final poses = [
          for (var i = 0; i < kBatCount; i++) batPoseAt(i, t, screen, width),
        ];
        for (final (i, bat) in poses.indexed.where((p) => p.$2.front)) {
          expect(
            words.any(box(bat).inflate(gap).overlaps),
            isFalse,
            reason: '$screen $i번째 $t초',
          );
        }
        if (t < 4.7) continue; // 떠도는 무리가 다 지나간 뒤
        expect(
          poses.where((b) => (Offset.zero & screen).contains(b.at)),
          hasLength(3),
          reason: '$screen $t초',
        );
      }
    }
  });
}
