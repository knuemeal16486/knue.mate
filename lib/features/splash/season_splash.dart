import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../anniversary.dart';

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
/// 1st Anniversary · Merry Christmas · Welcome(개강).
enum SplashSpecial { anniversary, christmas, welcome }

/// 1주년 글씨를 보여 주는 기간(1주년 카드 기간의 처음 며칠).
const Duration kAnniversarySplashSpan = Duration(days: 7);

/// 애셋 글씨가 "1st"라서, 카드 설정을 이듬해에 다시 써도 이 뒤로는 안 나온다.
final DateTime kFirstAnniversaryUntil = DateTime(2027, 7);

/// 오늘이 특별한 날이면 그 종류, 아니면 null. 순수 함수 — 테스트 대상.
///
/// 1주년 날짜는 코드에 적지 않는다 — 홈 1주년 카드와 같은 원격 설정
/// (`app_settings/anniversary`)의 `startAt`을 따르므로 배포 없이 정하고 옮긴다.
SplashSpecial? splashSpecialOf(
  DateTime now, {
  AnniversaryConfig anniversary = AnniversaryConfig.none,
}) {
  final start = anniversary.startAt;
  if (start != null &&
      isAnniversaryCardVisible(anniversary, now) &&
      now.isBefore(start.add(kAnniversarySplashSpan)) &&
      now.isBefore(kFirstAnniversaryUntil)) {
    return SplashSpecial.anniversary;
  }
  return switch ((now.month, now.day)) {
    (12, 24) || (12, 25) => SplashSpecial.christmas, // 홈 성탄 인사말과 같은 날
    (3, 2) => SplashSpecial.welcome,
    _ => null,
  };
}

String splashAssetOf(
  SplashSeason season, {
  required bool isDark,
  SplashSpecial? special,
}) =>
    'assets/splash/splash_${special?.name ?? season.name}_'
    '${isDark ? 'dark' : 'light'}.webp';

/// 애셋 한 장의 프레임 수(33ms씩 1회 재생). 특별한 날은 글자가 길어 조금 더 길다.
/// 애셋을 다시 만들면 같이 고친다 — 테스트가 맞춰 본다.
int splashFrameCountOf(SplashSpecial? special) => special == null ? 53 : 61;

/// 앱을 켤 때 계절 로고와 계절 이름을 손글씨로 한 번 쓰고 걷히는 덮개.
///
/// [child](앱 화면)는 처음부터 밑에 떠 있어서 식단·공지 로딩을 늦추지 않는다.
/// 화면을 누르면 바로 건너뛰고, '동작 줄이기'가 켜져 있으면 아예 나오지 않는다.
class SeasonSplash extends StatefulWidget {
  final Widget child;

  /// 테스트용. 비우면 지금 시각.
  final DateTime? now;

  const SeasonSplash({super.key, required this.child, this.now});

  @override
  State<SeasonSplash> createState() => _SeasonSplashState();
}

class _SeasonSplashState extends State<SeasonSplash> {
  static const Duration _hold = Duration(milliseconds: 250);
  static const Duration _fade = Duration(milliseconds: 220);

  /// 그림을 못 읽거나 기기가 느려도 이 시간이 지나면 무조건 걷는다.
  static const Duration _maxWait = Duration(milliseconds: 3700);

  late final DateTime _now = widget.now ?? DateTime.now();
  late final SplashSeason _season = splashSeasonOf(_now);

  /// 설정은 runApp 전에 기기 캐시에서 읽어 둔 값이다(main.dart) — 여기서 기다리지 않는다.
  late final SplashSpecial? _special = splashSpecialOf(
    _now,
    anniversary: AnniversarySettings.config.value,
  );
  late final Timer _safety;
  Timer? _holdTimer;
  bool _leaving = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _safety = Timer(_maxWait, _leave);
  }

  @override
  void dispose() {
    _safety.cancel();
    _holdTimer?.cancel();
    super.dispose();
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
      children: [widget.child, if (show) _buildCover(context)],
    );
  }

  Widget _buildCover(BuildContext context) {
    // 앱 테마가 아니라 시스템 밝기를 따른다 — 바로 앞의 네이티브 화면과 바탕이 이어진다.
    final isDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final width = math.min(MediaQuery.sizeOf(context).width * 0.7, 300.0);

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
            if (mounted && _leaving) setState(() => _done = true);
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: ColoredBox(
              color: isDark ? const Color(0xFF0D0D0F) : Colors.white,
              child: Center(
                child: Image.asset(
                  splashAssetOf(_season, isDark: isDark, special: _special),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
