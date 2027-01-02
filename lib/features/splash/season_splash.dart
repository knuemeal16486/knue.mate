import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'halloween_bats.dart';

/// 계절. [name]이 애셋 파일 이름에 그대로 쓰인다.
enum SplashSeason { spring, summer, autumn, winter }

/// 3~5월 봄, 6~8월 여름, 9~11월 가을, 12~2월 겨울. 순수 함수 — 테스트 대상.
SplashSeason splashSeasonOf(DateTime date) => switch (date.month) {
  >= 3 && <= 5 => SplashSeason.spring,
  >= 6 && <= 8 => SplashSeason.summer,
  >= 9 && <= 11 => SplashSeason.autumn,
  _ => SplashSeason.winter,
};

/// 계절 이름 대신 다른 글씨를 쓰는 날. [name]이 애셋 파일 이름에 그대로 쓰인다.
/// 1st Anniversary · Happy Halloween · Merry Christmas · Welcome(개강).
enum SplashSpecial { anniversary, halloween, christmas, welcome }

/// 오늘이 특별한 날이면 그 종류, 아니면 null. 순수 함수 — 테스트 대상.
SplashSpecial? splashSpecialOf(DateTime now) =>
    switch ((now.year, now.month, now.day)) {
      (2027, 1, _) => SplashSpecial.anniversary, // 글씨가 "1st"라 이 달뿐이다
      (_, 10, 31) => SplashSpecial.halloween,
      (_, 12, 24) || (_, 12, 25) => SplashSpecial.christmas, // 홈 성탄 인사말과 같은 날
      (_, 3, 2) => SplashSpecial.welcome,
      _ => null,
    };

String splashAssetOf(
  SplashSeason season, {
  required bool isDark,
  SplashSpecial? special,
}) =>
    'assets/splash/splash_${special?.name ?? season.name}_'
    '${isDark ? 'dark' : 'light'}.webp';

/// 애셋 한 장의 프레임 수(1회 재생). 특별한 날은 글자가 길어 조금 더 길고,
/// 1주년은 로고 위로 케이크가 떨어진다. 애셋을 다시 만들면 같이 고친다 — 테스트가 맞춰 본다.
int splashFrameCountOf(SplashSpecial? special) => switch (special) {
  null => 53,
  SplashSpecial.anniversary => 86,
  _ => 61,
};

/// 앱을 켤 때 계절 로고와 계절 이름을 손글씨로 한 번 쓰고 걷히는 덮개.
///
/// [child](앱 화면)는 처음부터 밑에 떠 있어서 식단·공지 로딩을 늦추지 않는다.
/// 화면을 누르면 바로 건너뛰고, '동작 줄이기'가 켜져 있으면 아예 나오지 않는다.
class SeasonSplash extends StatefulWidget {
  final Widget child;

  /// 톺아보기와 테스트에서 다른 날의 그림을 볼 때. 비우면 지금 시각.
  final DateTime? now;

  /// 다 걷힌 뒤.
  final VoidCallback? onDone;

  const SeasonSplash({super.key, required this.child, this.now, this.onDone});

  @override
  State<SeasonSplash> createState() => _SeasonSplashState();
}

class _SeasonSplashState extends State<SeasonSplash> {
  static const Duration _fade = Duration(milliseconds: 220);

  late final DateTime _now = widget.now ?? DateTime.now();
  late final SplashSeason _season = splashSeasonOf(_now);

  late final SplashSpecial? _special = splashSpecialOf(_now);

  /// 글씨를 다 쓰고 걷히기까지. 할로윈은 박쥐가 날아다니는 것을 조금 더 보여 준다.
  late final Duration _hold = Duration(
    milliseconds: _special == SplashSpecial.halloween ? 1300 : 250,
  );
  late final Timer _safety;
  Timer? _holdTimer;
  bool _leaving = false;
  bool _done = false;
  String? _asset;

  @override
  void initState() {
    super.initState();
    // 그림을 못 읽거나 기기가 느려도 이 시간이 지나면 무조건 걷는다.
    // 한 장에 보통 33~50ms, 느린 폰은 70ms까지 걸린다.
    _safety = Timer(
      _hold + Duration(milliseconds: 400 + 70 * splashFrameCountOf(_special)),
      _leave,
    );
  }

  @override
  void dispose() {
    _safety.cancel();
    _holdTimer?.cancel();
    _forget();
    super.dispose();
  }

  /// 한 번만 도는 그림은 기억에 남아 있으면 다음에 다 쓴 마지막 장만 나온다(그날 톺아보기에서 다시 틀 때).
  void _forget() {
    if (_asset case final asset?) unawaited(AssetImage(asset).evict());
    _asset = null;
  }

  void _leave() {
    if (!mounted || _leaving) return;
    setState(() => _leaving = true);
  }

  @override
  Widget build(BuildContext context) {
    final show = !_done && !MediaQuery.disableAnimationsOf(context);
    // 덮개가 사라져도 child의 자리(Stack 첫째)가 그대로라 앱 상태가 유지된다.
    return Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        // 덮인 동안 밑은 불러오기만 하고 그리지 않는다. 같이 그리면 느린 폰에선
        // 그림이 절반도 나오기 전에 제한 시간이 된다.
        Visibility.maintain(visible: !show || _leaving, child: widget.child),
        if (show) _buildCover(context),
      ],
    );
  }

  Widget _buildCover(BuildContext context) {
    // 앱 테마가 아니라 시스템 밝기를 따른다 — 바로 앞의 네이티브 화면과 바탕이 이어진다.
    final isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final width = math.min(MediaQuery.sizeOf(context).width * 0.7, 300.0);
    final logo = Center(
      child: Image.asset(
        _asset = splashAssetOf(_season, isDark: isDark, special: _special),
        width: width,
        excludeFromSemantics: true,
        frameBuilder: (context, image, frame, _) {
          if (frame != null && frame >= splashFrameCountOf(_special) - 1) {
            _holdTimer ??= Timer(_hold, _leave);
          }
          return image;
        },
        errorBuilder: (context, error, stackTrace) {
          _holdTimer ??= Timer(Duration.zero, _leave);
          return const SizedBox.shrink();
        },
      ),
    );

    return IgnorePointer(
      ignoring: _leaving,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _leave,
        child: AnimatedOpacity(
          opacity: _leaving ? 0 : 1,
          duration: _fade,
          curve: Curves.easeOut,
          onEnd: () {
            if (!mounted || !_leaving) return;
            setState(() => _done = true);
            _forget();
            widget.onDone?.call();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: ColoredBox(
              color: isDark ? const Color(0xFF0D0D0F) : Colors.white,
              child: _special == SplashSpecial.halloween
                  ? HalloweenBats(logoWidth: width, isDark: isDark, child: logo)
                  : logo,
            ),
          ),
        ),
      ),
    );
  }
}
