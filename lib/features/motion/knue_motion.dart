import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:motor/motor.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// KNUE Mate 공용 모션 토큰 및 위젯 모음.
///
/// 5개 애니메이션 패키지의 역할을 명확히 분리해 앱 전체에서 일관되고 절제된
/// 스프링 물리·시트·전환·숫자 롤링 경험을 제공한다.
/// 모든 위젯은 시스템 '동작 줄이기(MediaQuery.disableAnimationsOf)'를 자동 존중한다.
class KnueMotion {
  KnueMotion._();

  /// 탭·카드 눌림·버튼 피드백용 경쾌한 쿠퍼티노 스프링.
  static const Motion snappy = CupertinoMotion.snappy();

  /// 탭 인디케이터·칩·레이아웃 전환용 부드러운 스프링.
  static const Motion smooth = CupertinoMotion.smooth();

  /// 북마크·즐겨찾기 팝 전용 탄성 스프링.
  static const Motion bouncy = CupertinoMotion.bouncy();
}

/// 아이폰의 '동작 줄이기'도 [MediaQuery.disableAnimationsOf]로 읽히게 한다.
///
/// iOS는 `reduceMotion`만 켜고 Flutter는 그것을 `disableAnimations`에 넣지 않는다.
/// shortcut: 앱을 켠 뒤에 바꾼 설정은 다음에 켤 때 따른다. 바로 따라야 하면 WidgetsBindingObserver를 붙인다.
class ObeyReduceMotion extends StatelessWidget {
  final Widget child;

  const ObeyReduceMotion({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final features = View.of(context).platformDispatcher.accessibilityFeatures;
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(
        disableAnimations: data.disableAnimations || features.reduceMotion,
      ),
      child: child,
    );
  }
}

/// `motor` 스프링 물리로 크기(scale)를 부드럽게 보간하는 위젯.
///
/// 중간에 목표값이 바뀌어도 뚝 끊기지 않고 현재 속도를 유지하며 자연스럽게 이어진다.
class KnueSpringScale extends StatelessWidget {
  final double scale;
  final Motion motion;
  final Widget child;

  const KnueSpringScale({
    super.key,
    required this.scale,
    this.motion = KnueMotion.snappy,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Transform.scale(scale: scale, child: child);
    }
    return SingleMotionBuilder(
      value: scale,
      motion: motion,
      builder: (context, animatedScale, child) {
        return Transform.scale(scale: animatedScale, child: child);
      },
      child: child,
    );
  }
}

/// `flutter_animate` 기반 절제된 카드·섹션 등장 모션.
///
/// 과도한 이동 없이 미세한 상승(`slideY: 0.035`)과 페이드로 고급스럽게 진입한다.
/// [staggerIndex]는 최대 5번까지만 지연을 누적해 긴 리스트가 답답해지지 않게 한다.
class KnueEntrance extends StatelessWidget {
  final Widget child;
  final int staggerIndex;
  final Duration duration;

  const KnueEntrance({
    super.key,
    required this.child,
    this.staggerIndex = 0,
    this.duration = const Duration(milliseconds: 240),
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final clampedIndex = staggerIndex.clamp(0, 5);
    final delay = Duration(milliseconds: clampedIndex * 38);
    return child
        .animate(delay: delay)
        .fadeIn(duration: duration, curve: Curves.easeOutCubic)
        .slideY(
          begin: 0.035,
          end: 0,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
  }
}

/// `animated_flip_counter` 기반 실시간 숫자 롤링 카운터.
///
/// 버스 도착 남은 분·기온·캠퍼스런 수치 등 값이 갱신될 때 숫자가 부드럽게 굴러간다.
class KnueFlipNumber extends StatelessWidget {
  final num value;
  final String? prefix;
  final String? suffix;
  final int fractionDigits;
  final TextStyle? textStyle;
  final Duration duration;

  const KnueFlipNumber({
    super.key,
    required this.value,
    this.prefix,
    this.suffix,
    this.fractionDigits = 0,
    this.textStyle,
    this.duration = const Duration(milliseconds: 280),
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (textStyle ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      final formatted = fractionDigits > 0
          ? value.toStringAsFixed(fractionDigits)
          : value.round().toString();
      return Text(
        '${prefix ?? ''}$formatted${suffix ?? ''}',
        style: effectiveStyle,
      );
    }
    return AnimatedFlipCounter(
      value: value,
      prefix: prefix,
      suffix: suffix,
      fractionDigits: fractionDigits,
      duration: duration,
      curve: Curves.easeOutCubic,
      textStyle: effectiveStyle,
    );
  }
}

/// `animations` 패키지 기반의 깔끔한 Fade-Through 화면·세그먼트 전환기.
class KnueFadeThroughSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;
  final Color fillColor;

  const KnueFadeThroughSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
    this.fillColor = Colors.transparent,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return PageTransitionSwitcher(
      duration: duration,
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        return FadeThroughTransition(
          animation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          fillColor: fillColor,
          child: child,
        );
      },
      child: child,
    );
  }
}

/// `smooth_sheets` 기반 애플 지도 감성의 스프링 모달 바텀시트 호출 헬퍼.
///
/// 내부 스크롤과 시트 드래그가 자연스럽게 연결되며, 아래로 스와이프해 부드럽게 닫힌다.
///
/// showModalBottomSheet와 달리 Material을 깔아 주지 않는다. 없으면 글자에 노란 밑줄이
/// 그어지고 앱 글꼴이 안 먹어서(노선도 시트가 그랬다) 여기서 투명하게 깐다.
Future<T?> showKnueSmoothSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool swipeDismissible = true,
  Color barrierColor = Colors.black54,
  bool useRootNavigator = false,
}) {
  return Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    ModalSheetRoute<T>(
      swipeDismissible: swipeDismissible,
      barrierColor: barrierColor,
      builder: (sheetContext) => Sheet(
        child: Material(
          type: MaterialType.transparency,
          child: builder(sheetContext),
        ),
      ),
    ),
  );
}
