import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'constants.dart';
import 'features/motion/knue_motion.dart';

export 'features/motion/knue_motion.dart';

/// 앱 전역의 절제된 햅틱 피드백 헬퍼.
class KnueHaptics {
  KnueHaptics._();

  static void selection() => HapticFeedback.selectionClick();
  static void light() => HapticFeedback.lightImpact();
  static void medium() => HapticFeedback.mediumImpact();
}

/// 누르면 살짝 작아졌다가 돌아오는(Scale-down) 마이크로 인터랙션을 제공하는 래퍼 위젯.
class AnimatedScaleButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double scaleFactor;
  final Duration duration;
  final String? semanticLabel;

  const AnimatedScaleButton({
    super.key,
    required this.child,
    required this.onTap,
    this.scaleFactor = 0.95,
    this.duration = const Duration(milliseconds: 150),
    this.semanticLabel,
  });

  @override
  State<AnimatedScaleButton> createState() => _AnimatedScaleButtonState();
}

class _AnimatedScaleButtonState extends State<AnimatedScaleButton> {
  bool _pressed = false;

  void _onTapDown(TapDownDetails details) {
    setState(() => _pressed = true);
  }

  void _onTapUp(TapUpDetails details) {
    setState(() => _pressed = false);
    widget.onTap();
  }

  void _onTapCancel() {
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final disableMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: disableMotion ? null : _onTapDown,
        onTapUp: disableMotion ? (_) => widget.onTap() : _onTapUp,
        onTapCancel: disableMotion ? null : _onTapCancel,
        child: disableMotion
            ? widget.child
            : KnueSpringScale(
                scale: _pressed ? widget.scaleFactor : 1.0,
                motion: KnueMotion.snappy,
                child: widget.child,
              ),
      ),
    );
  }
}

/// 부드러운 글래스모피즘(유리 질감)을 제공하는 컨테이너
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double blur;
  final double opacity;
  final BorderRadiusGeometry borderRadius;
  final EdgeInsetsGeometry padding;
  final BoxBorder? border;

  const GlassContainer({
    super.key,
    required this.child,
    this.blur = 15.0,
    this.opacity = 0.15,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.padding = const EdgeInsets.all(16),
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary로 감싼다 — BackdropFilter를 스크롤되는 리스트 안에서
    // 그대로 쓰면(감싸지 않으면) 안드로이드 실기기에서 스크롤할 때 컴포지터가
    // 블러의 저장 레이어 경계를 못 따라가 그 아래 내용이 빈 사각형으로 남는
    // 고질적인 문제가 있다(Chrome/데스크톱에선 재현 안 됨 — 렌더링 경로가
    // 다르다). RepaintBoundary가 이 레이어를 형제 위젯의 리페인트와 분리해
    // 그 오염을 막는다.
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: opacity),
              borderRadius: borderRadius,
              border:
                  border ??
                  Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 1.0,
                  ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 애플 위젯 스타일의 고급스러운 상단바 배경 (미세한 그라디언트 + 은은한 테두리)
class AppleAppBarFlexibleSpace extends StatelessWidget {
  final Color themeColor;
  final bool isDark;
  final BorderRadiusGeometry? borderRadius;
  final bool hasBottomBorder;

  /// 넣으면 홈처럼 날씨 빛깔과 눈·비가 나온다.
  final KnueWeatherInfo? weather;

  const AppleAppBarFlexibleSpace({
    super.key,
    required this.themeColor,
    this.isDark = false,
    this.borderRadius = KnueTokens.headerRadius,
    this.hasBottomBorder = true,
    this.weather,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: KnueWeatherAtmosphere.headerGradient(
          themeColor,
          isDark,
          weather,
        ),
        border: hasBottomBorder
            ? Border(
                bottom: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.15)
                      : Colors.black.withValues(alpha: 0.08),
                  width: 0.8,
                ),
              )
            : null,
      ),
      // 그릴 입자가 없으면 크기가 0이라, 채워 두지 않으면 색까지 함께 사라진다.
      child: weather == null
          ? null
          : SizedBox.expand(child: WeatherParticlesOverlay(weather: weather)),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 청람 디자인 토큰 — 앱 전체 2색 체계의 단일 출처
//
// 주색은 사용자가 고르는 themeColor(constants.dart) 하나, 보조색은 여기 있는
// 웜 앰버 하나다. 보조색은 "시간이 얽힌 긴급 신호"(D-3 이내 D-Day, 제공중 상태,
// 실시간 라이브 dot, 산책로)에만 쓴다. 그 외의 유채색 하드코딩은 금지 —
// 기능마다 다른 원색을 깔면 무지개 슈퍼앱 인상이 되므로 여기로 수렴시킨다.
// ═══════════════════════════════════════════════════════════════════════════
/// 헤더 그라디언트를 위로 늘린 상자에 다시 맞춘다. 순수 함수 — 테스트 대상.
///
/// iPhone은 맨 위에서 더 당기면 화면이 튕기며 헤더가 아래로 밀리고, 그 위
/// 빈틈에 배경색(흰색)이 보였다. 그 빈틈을 헤더 뒤에 깐 상자로 채우는데,
/// 헤더 그라디언트는 대각선이라 단색으로 채우면 이음매가 보인다. 화면 좌표로
/// 헤더와 **같은 그라디언트**가 되게 시작·끝 정렬값을 옮긴다.
///
/// [overscroll]: 당겨서 헤더가 밀려 내려간 거리. [headerHeight]: 헤더 높이.
/// [boxHeight]: 뒤에 깐 상자 높이(화면 맨 위부터).
Alignment stretchedHeaderAlignment(
  Alignment a, {
  required double overscroll,
  required double headerHeight,
  required double boxHeight,
}) {
  if (boxHeight <= 0) return a;
  // 헤더 안의 정렬값 a.y(-1..1)를 화면 y로, 다시 상자 안의 정렬값으로.
  final y = overscroll + (a.y + 1) / 2 * headerHeight;
  return Alignment(a.x, 2 * y / boxHeight - 1);
}

/// [gradient]를 [stretchedHeaderAlignment]로 옮긴 사본. 선형이 아니면 그대로.
Gradient stretchedHeaderGradient(
  Gradient gradient, {
  required double overscroll,
  required double headerHeight,
  required double boxHeight,
}) {
  if (gradient is! LinearGradient) return gradient;
  Alignment move(AlignmentGeometry g) => stretchedHeaderAlignment(
    g.resolve(TextDirection.ltr),
    overscroll: overscroll,
    headerHeight: headerHeight,
    boxHeight: boxHeight,
  );
  return LinearGradient(
    begin: move(gradient.begin),
    end: move(gradient.end),
    colors: gradient.colors,
    stops: gradient.stops,
    tileMode: gradient.tileMode,
  );
}

class KnueTokens {
  KnueTokens._();

  /// 앱 기본 글꼴 패밀리 이름.
  ///
  /// 위젯은 테마(textTheme)에서 글꼴을 물려받지만, **Canvas에 직접 그리는
  /// 글자(TextPainter)는 테마를 안 탄다** — 지정 안 하면 그 부분만 기본
  /// 글씨체(Roboto)로 나온다. 지도 라벨처럼 직접 그리는 곳은 이 값을 쓴다.
  /// GoogleFonts가 런타임에 등록한 패밀리 이름을 그대로 가져온다.
  /// 한 번만 구한다(처음 쓸 때). 예전엔 getter라 부를 때마다
  /// GoogleFonts.notoSansKr()로 TextStyle을 새로 만들고 글꼴 로딩 상태를
  /// 확인했다 — 빌드마다 여러 번 불리는 값인데 늘 같은 이름이다.
  static final String? fontFamily = GoogleFonts.notoSansKr().fontFamily;

  /// 보조색(웜 앰버). 시간 긴급 신호 전용.
  static const Color warmLight = Color(0xFFD97706);
  static const Color warmDark = Color(0xFFFBBF24);
  static Color warm(bool isDark) => isDark ? warmDark : warmLight;

  /// 카드 서피스.
  static const Color surfaceDark = Color(0xFF1C1C1E);
  static const Color surfaceLight = Colors.white;
  static Color surface(bool isDark) => isDark ? surfaceDark : surfaceLight;

  /// 오로라 '배경 자세히 보기' 모드일 때 카드를 반투명하게 만든 서피스.
  /// Android 실기기 BackdropFilter 빈 사각형 이슈를 피하기 위해 알파 블렌딩만 쓴다.
  static Color cardSurface(bool isDark, {bool peek = false}) => peek
      ? surface(isDark).withValues(alpha: isDark ? 0.56 : 0.58)
      : surface(isDark);

  static Color cardSurfaceOf(BuildContext context, bool isDark) =>
      cardSurface(isDark, peek: AuroraScope.peekOf(context));

  /// 화면 배경 (홈/리스트 계열).
  static const Color bgDark = Color(0xFF000000);
  static const Color bgLight = Color(0xFFF2F2F7);
  static Color bg(bool isDark) => isDark ? bgDark : bgLight;

  /// 헤어라인(0.5px 보더) 컬러.
  static const Color hairlineDark = Color(0xFF2C2C2E);
  static const Color hairlineLight = Color(0xFFE5E5EA);
  static Color hairline(bool isDark) => isDark ? hairlineDark : hairlineLight;

  /// 보조 텍스트(캡션) 컬러.
  static const Color captionDark = Color(0xFF8E8E93);
  static const Color captionLight = Color(0xFF6E6E73);
  static Color caption(bool isDark) => isDark ? captionDark : captionLight;

  /// 화면 맨 위 머리글의 아래 모서리. 홈과 나머지 탭이 같은 모양이다.
  /// 28이던 것을 줄였다 — 얇은 막대를 그만큼 깎으면 두꺼워 보인다.
  static const BorderRadius headerRadius = BorderRadius.vertical(
    bottom: Radius.circular(18),
  );

  /// 표준 라운드.
  static const double radiusCard = 14;
  static const double radiusSheet = 16;

  /// 이중 소프트 섀도 — 카드가 떠 보이지 않게 아주 옅은 두 겹.
  /// 반투명 카드(peek)에서는 내부가 탁해지지 않게 외곽(outer) 그림자만 사용한다.
  static List<BoxShadow> cardShadow(bool isDark, {bool peek = false}) => peek
      ? [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.045),
            blurRadius: 12,
            blurStyle: BlurStyle.outer,
          ),
        ]
      : [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.02),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ];

  static List<BoxShadow> cardShadowOf(BuildContext context, bool isDark) =>
      cardShadow(isDark, peek: AuroraScope.peekOf(context));

  /// 시각·D-Day·평점 등 숫자에 일괄 적용 — 자리수가 바뀌어도 폭이 안 흔들린다.
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  /// 테마색 헤더 위 흰 글씨에 얹는 **아주 옅은 그림자**.
  ///
  /// 글자 가장자리만 살짝 눌러 배경에서 떠 보이게 하는 용도다. 모든 테마색에
  /// 같은 세기를 쓴다.
  ///
  /// 한때 배경이 밝을수록 그림자를 진하게 하는 방식을 썼는데(노랑에서 알파
  /// 0.66까지), 밝은 색에서 글자마다 검은 테두리가 둘린 것처럼 보여 오히려
  /// 지저분했다. 밝은 테마색에서 글씨가 흐린 건 팔레트의 선명함을 택한 대가로
  /// 받아들이고, 그림자는 어디서나 "있는 듯 없는 듯"한 선을 지킨다.
  static const double _shadowAlpha = 0.22;

  static List<Shadow> get headerTextShadow => [
    // 넓게 퍼지는 겹 — 글자 주변을 은은히 눌러준다.
    Shadow(
      color: Color.fromRGBO(0, 0, 0, _shadowAlpha),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
    // 좁은 겹 — 글자 가장자리를 또렷하게 만든다.
    Shadow(color: Color.fromRGBO(0, 0, 0, _shadowAlpha * 0.7), blurRadius: 1),
  ];

  /// 테마색(CTA·헤더·선택 알약) 위에 올리는 전경색(텍스트/아이콘).
  /// 노랑·라임·앰버처럼 밝은 테마색 위에서는 진한 잉크색을 써서 팔레트의
  /// 선명함을 지키면서도 WCAG AA 이상 대비를 확보한다.
  static Color onAccent(Color seed) =>
      seed.computeLuminance() > 0.52 ? const Color(0xFF1C1C1E) : Colors.white;

  /// 헤더 배경([seed]) 위 전경색에 어울리는 그림자.
  /// 어두운 잉크 전경일 때는 그림자를 끄고, 흰 글씨일 때만 옅은 그림자를 깐다.
  static List<Shadow> headerShadows(Color seed) =>
      onAccent(seed) == Colors.white ? headerTextShadow : const [];

  /// 식단·버스·설정 등 메인 탭 최상단 AppBar 타이틀의 단일 표준 스타일.
  /// 모든 탭에서 폰트 크기(20), 굵기(w800), 자간(-0.4), 밝은 테마색 대비를 일치시킨다.
  static TextStyle appBarTitleStyle(Color seed) => GoogleFonts.notoSansKr(
    color: onAccent(seed),
    fontSize: 20,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    shadows: headerShadows(seed),
  );

  /// 위쪽 막대의 기본 모습(앱 테마). [AppleAppBarFlexibleSpace]를 안 주는 화면은 이대로 보인다.
  static AppBarTheme appBarTheme(Color seed) {
    final ink = onAccent(seed);
    return AppBarTheme(
      backgroundColor: seed,
      foregroundColor: ink,
      iconTheme: IconThemeData(color: ink, size: 22),
      elevation: 0,
      scrolledUnderElevation: 0,
      // iOS는 AppBar 제목을 가운데로 보내는 게 기본이라, 화면마다
      // 따로 끄던 것을 여기서 한 번에 끈다(안 끈 화면이 8개 있었다).
      centerTitle: false,
      titleSpacing: 16,
      titleTextStyle: appBarTitleStyle(seed),
      shape: const RoundedRectangleBorder(borderRadius: headerRadius),
    );
  }

  /// 카드/배경 위에서 테마색을 **글씨·아이콘·링크**로 쓸 때의 대비 보정색.
  /// - 라이트 모드에서 노랑/라임/시안 같은 밝은 색은 명도를 낮춰 흰 카드 위에서 또렷하게.
  /// - 다크 모드에서 파랑/검정/갈색 같은 어두운 색은 명도를 올려 어두운 카드 위에서 또렷하게.
  static Color accentForeground(Color seed, bool isDark) {
    final lum = seed.computeLuminance();
    if (isDark) {
      if (lum >= 0.24) return seed;
      final hsl = HSLColor.fromColor(seed);
      if (hsl.saturation < 0.08) {
        return const Color(0xFFE5E5EA);
      }
      return hsl
          .withLightness(math.max(hsl.lightness, 0.68))
          .withSaturation((hsl.saturation * 0.92).clamp(0.0, 1.0))
          .toColor();
    } else {
      if (lum <= 0.28) return seed;
      var hsl = HSLColor.fromColor(seed);
      var out = hsl.withLightness(math.min(hsl.lightness, 0.34)).toColor();
      while (out.computeLuminance() > 0.24 && hsl.lightness > 0.16) {
        hsl = hsl.withLightness((hsl.lightness - 0.04).clamp(0.16, 1.0));
        out = hsl.toColor();
      }
      return out;
    }
  }

  // ── 카테고리 식별색 ──────────────────────────────────────────────────
  //
  // 아이콘을 전부 테마색 하나로 칠했더니 목록이 단조로워, 게시판처럼 "종류가
  // 여럿인 것"에만 고정색을 준다. 원색이 아니라 채도를 낮춘 잉크 톤이라
  // 서로 구분은 되면서도 한 가족으로 읽힌다 — 기능마다 원색을 박아 무지개가
  // 됐던 예전 방식으로 돌아가지 않기 위한 선이다.
  //
  // 규칙: 같은 게시판은 언제나 같은 색(이름 기반이라 순서가 바뀌어도 고정).
  static const List<Color> _categoryLight = [
    Color(0xFF4A6FA5), // slate blue
    Color(0xFF2E7D74), // teal
    Color(0xFF96603C), // clay
    Color(0xFF7A4F80), // plum
    Color(0xFF5A7A3C), // moss
    Color(0xFF8C6239), // bronze
    Color(0xFF53519E), // indigo
    Color(0xFF94506A), // mauve
  ];

  static const List<Color> _categoryDark = [
    Color(0xFF8AAAD8),
    Color(0xFF6FBFB4),
    Color(0xFFC89A78),
    Color(0xFFB98FBE),
    Color(0xFF9BC177),
    Color(0xFFC7A175),
    Color(0xFF9895DE),
    Color(0xFFC98CA4),
  ];

  /// 학생들이 실제로 즐겨찾기하는 주요 게시판은 색을 손으로 지정한다.
  /// (해시에 맡기면 기본 즐겨찾기인 대학소식/학사공지가 겹칠 수 있다.)
  static const Map<String, int> _categoryOverrides = {
    '대학소식': 0,
    '학사공지': 6,
    '장학금': 4,
    '등록금': 5,
    '학점교류': 1,
    '청람소양': 7,
    '교환학생': 1,
    '행사세미나': 3,
    '채용공고': 2,
    '입찰공고': 5,
    '학생지원': 0,
    '임용안내': 6,
    '취업정보': 2,
    '도서관일반': 2,
    '도서관학술': 5,
    '신문방송사': 3,
    // 홈 "빠른 실행" 5종 — 한 줄에 나란히 놓이므로 해시에 맡기지 않고
    // 반드시 서로 다른 색이 되도록 못 박는다.
    '공연·행사': 3,
    '자취방': 1,
    '법률상식': 2,
    '캠퍼스런': 4,
    '학사': 4, // 홈 빠른 메뉴에서 캠퍼스런 자리를 이어받았다.
    '교직원 연락처': 0,
  };

  /// 게시판·카테고리 이름 → 고정 식별색.
  /// 지정되지 않은 이름(학과 게시판 등)은 이름 해시로 자동 배정되므로,
  /// 게시판이 늘어나도 손볼 필요가 없다.
  /// 잉크 팔레트에서 [index]번째 색. 게시판처럼 이름이 아니라 고정된 분류
  /// (학사일정 종류 등)에 색을 붙일 때 쓴다.
  static Color inkAt(int index, bool isDark) {
    final palette = isDark ? _categoryDark : _categoryLight;
    return palette[index % palette.length];
  }

  static Color categoryColor(String name, bool isDark) {
    final palette = isDark ? _categoryDark : _categoryLight;
    final fixed = _categoryOverrides[name];
    if (fixed != null) return palette[fixed % palette.length];
    // 문자 코드 합 — 같은 이름이면 항상 같은 색.
    var h = 0;
    for (final unit in name.codeUnits) {
      h = (h + unit * 31) & 0x7fffffff;
    }
    return palette[h % palette.length];
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 펄(진주) 테마 — 테마색을 단색이 아니라 미묘한 광택으로 보여준다.
//
// themeColor의 타입은 그대로 Color다(앱 전역이 이 값 하나에 의존한다).
// 여기서는 "색이 넓게 깔리는 표면"에만 그라데이션을 입힌다 — 헤더, 앱바,
// 설정의 색상 스와치. 아이콘·텍스트 같은 작은 요소는 단색 그대로가 선명하다.
//
// ⚠️ 마음에 안 들면 [kPearlTheme]만 false로 두면 즉시 예전 단색/2단 그라데이션
//    으로 돌아간다. 호출부는 하나도 건드릴 필요 없다.
// ═══════════════════════════════════════════════════════════════════════════

/// 펄 효과 on/off. false면 모든 헬퍼가 기존 단색 계열 값을 그대로 돌려준다.
const bool kPearlTheme = true;

class KnuePearl {
  KnuePearl._();

  /// 씨드 색에서 "빛 받은 쪽" 색을 만든다. 광택의 정체는 밝기보다 **색상 회전**
  /// 이다 — 흰색을 섞으면 그냥 바래지만, 색상을 돌리면 진주처럼 어른거린다.
  ///
  /// 밝기는 기존 공식(흰색 8% 혼합)의 밝기를 넘지 않도록 잡아둔다. 팔레트에
  /// 노랑(#FDD835)처럼 이미 흰 글씨 대비가 1.4:1밖에 안 되는 색이 있어서,
  /// 광택을 넣느라 밝기를 더 올리면 헤더 글씨가 읽히지 않는다.
  static Color highlight(Color seed, {double intensity = 1.0}) {
    final hsl = HSLColor.fromColor(seed);
    final candidate = hsl
        .withHue((hsl.hue + 14 * intensity) % 360)
        .withSaturation((hsl.saturation - 0.06 * intensity).clamp(0.0, 1.0))
        // 남은 여유(1-lightness)에 비례해 올린다 — 이미 밝은 색은 조금만.
        .withLightness(
          (hsl.lightness + 0.14 * intensity * (1.0 - hsl.lightness)).clamp(
            0.0,
            1.0,
          ),
        )
        .toColor();
    return _capLuminance(candidate, seed);
  }

  /// [candidate]의 밝기가 기존 공식의 상한을 넘으면 [seed] 쪽으로 되돌려 맞춘다.
  /// 색상 회전은 최대한 살리면서 밝기만 깎기 위해 이분 탐색을 쓴다.
  static Color _capLuminance(Color candidate, Color seed) {
    final ceiling = Color.lerp(seed, Colors.white, 0.08)!.computeLuminance();
    if (candidate.computeLuminance() <= ceiling) return candidate;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 6; i++) {
      final mid = (lo + hi) / 2;
      final probe = Color.lerp(seed, candidate, mid)!;
      if (probe.computeLuminance() > ceiling) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return Color.lerp(seed, candidate, lo)!;
  }

  /// 그늘진 쪽. 색상을 차가운 쪽으로 돌리고 채도를 살짝 올려 깊이를 준다.
  static Color shade(Color seed, {double intensity = 1.0}) {
    final hsl = HSLColor.fromColor(seed);
    return hsl
        .withHue((hsl.hue - 12 * intensity + 360) % 360)
        .withSaturation((hsl.saturation + 0.05 * intensity).clamp(0.0, 1.0))
        .withLightness((hsl.lightness - 0.13 * intensity).clamp(0.0, 1.0))
        .toColor();
  }

  /// 헤더·앱바용 그라데이션. 대각선으로 흘러 넓은 면에서 광택으로 읽힌다.
  /// [kPearlTheme]가 false면 기존 2단(흰색 8% / 어두운색 8%) 공식 그대로.
  static LinearGradient headerGradient(Color seed, bool isDark) {
    if (!kPearlTheme) {
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(seed, Colors.white, 0.08)!,
          Color.lerp(
            seed,
            isDark ? Colors.black : const Color(0xFF0F172A),
            0.08,
          )!,
        ],
      );
    }
    // 다크 모드에서는 광택을 약하게 — 어두운 화면에서 밝은 띠가 튀지 않게.
    final k = isDark ? 0.65 : 1.0;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        highlight(seed, intensity: k),
        seed,
        shade(seed, intensity: k),
      ],
      stops: const [0.0, 0.52, 1.0],
    );
  }

  /// 설정 화면의 동그란 색상 스와치용. 헤더보다 광택을 세게 줘서
  /// 고를 때 색의 성격이 한눈에 보이게 한다.
  static LinearGradient swatchGradient(Color seed) {
    if (!kPearlTheme) {
      return LinearGradient(colors: [seed, seed]);
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        highlight(seed, intensity: 1.25),
        seed,
        shade(seed, intensity: 1.15),
      ],
      stops: const [0.0, 0.55, 1.0],
    );
  }

  /// 스와치 위에 겹치는 하이라이트 반사. 진주 특유의 "빛 고인 점"을 만든다.
  static RadialGradient sheen() => RadialGradient(
    center: const Alignment(-0.45, -0.55),
    radius: 0.9,
    colors: [
      Colors.white.withValues(alpha: kPearlTheme ? 0.42 : 0.0),
      Colors.white.withValues(alpha: 0.0),
    ],
    stops: const [0.0, 1.0],
  );
}

/// 날씨(비, 바람, 눈, 기온 등)에 따라 헤더와 카드의 앰비언스를 은은하게 조색하는 유틸리티
class KnueWeatherAtmosphere {
  KnueWeatherAtmosphere._();

  /// 날씨 감응형 헤더 그라데이션
  static LinearGradient headerGradient(
    Color seed,
    bool isDark,
    KnueWeatherInfo? weather,
  ) {
    if (weather == null) {
      return KnuePearl.headerGradient(seed, isDark);
    }

    Color tintColor;
    double tintStrength;

    if (weather.isThunderstorm) {
      // 뇌우: 묵직한 딥 인디고 폭풍 틴트
      tintColor = const Color(0xFF312E81);
      tintStrength = isDark ? 0.22 : 0.16;
    } else if (weather.isRaining) {
      // 비: 촉촉한 청록·아쿠아 틴트
      tintColor = const Color(0xFF06B6D4);
      tintStrength = isDark ? 0.12 : 0.08;
    } else if (weather.isSnowing) {
      // 눈: 포근한 스노우 화이트/아이스 틴트
      tintColor = const Color(0xFFE0F2FE);
      tintStrength = isDark ? 0.14 : 0.10;
    } else if (weather.isColdOrWindy) {
      // 바람/추위: 맑고 쌀쌀한 쿨 실버 블루 틴트
      tintColor = const Color(0xFF94A3B8);
      tintStrength = isDark ? 0.10 : 0.06;
    } else if (weather.isHot) {
      // 무더위: 따뜻한 앰버 썬 틴트
      tintColor = const Color(0xFFF59E0B);
      tintStrength = isDark ? 0.08 : 0.05;
    } else if (weather.isSunny) {
      // 맑음: 싱그러운 골든 틴트
      tintColor = const Color(0xFFFEF08A);
      tintStrength = isDark ? 0.06 : 0.04;
    } else {
      return KnuePearl.headerGradient(seed, isDark);
    }

    final baseHighlight = KnuePearl.highlight(
      seed,
      intensity: isDark ? 0.65 : 1.0,
    );
    final baseShade = KnuePearl.shade(seed, intensity: isDark ? 0.65 : 1.0);

    final tintedHighlight = Color.lerp(baseHighlight, tintColor, tintStrength)!;
    final tintedSeed = Color.lerp(seed, tintColor, tintStrength * 0.5)!;
    final tintedShade = Color.lerp(baseShade, tintColor, tintStrength * 0.7)!;

    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [tintedHighlight, tintedSeed, tintedShade],
      stops: const [0.0, 0.52, 1.0],
    );
  }

  /// 날씨에 따른 히어로 타일 테두리 컬러
  static Color tileBorderColor(KnueWeatherInfo? weather) {
    if (weather == null) return Colors.white.withValues(alpha: 0.22);
    if (weather.isThunderstorm) {
      return const Color(0xFFA5B4FC).withValues(alpha: 0.42); // 뇌우 인디고 스파크 테두리
    } else if (weather.isRaining) {
      return const Color(0xFF67E8F9).withValues(alpha: 0.38); // 아쿠아 이슬 테두리
    } else if (weather.isSnowing) {
      return const Color(0xFFF8FAFC).withValues(alpha: 0.45); // 프로스트 테두리
    } else if (weather.isColdOrWindy) {
      return const Color(0xFFE2E8F0).withValues(alpha: 0.36); // 쿨 실버 윈드 테두리
    } else if (weather.isHot || weather.isSunny) {
      return const Color(0xFFFEF08A).withValues(alpha: 0.30); // 썬샤인 테두리
    }
    return Colors.white.withValues(alpha: 0.22);
  }

  /// 날씨에 따른 히어로 타일 내부 미세 그라디언트/틴트
  static LinearGradient tileGradient(KnueWeatherInfo? weather) {
    if (weather == null) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0.08),
        ],
      );
    }
    if (weather.isThunderstorm) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFFA5B4FC).withValues(alpha: 0.20),
          Colors.white.withValues(alpha: 0.08),
          const Color(0xFF312E81).withValues(alpha: 0.14),
        ],
      );
    } else if (weather.isRaining) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFF06B6D4).withValues(alpha: 0.22),
          Colors.white.withValues(alpha: 0.08),
          const Color(0xFF3B82F6).withValues(alpha: 0.12),
        ],
      );
    } else if (weather.isSnowing) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFFE0F2FE).withValues(alpha: 0.24),
          Colors.white.withValues(alpha: 0.10),
        ],
      );
    } else if (weather.isColdOrWindy) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFF94A3B8).withValues(alpha: 0.20),
          Colors.white.withValues(alpha: 0.07),
          const Color(0xFFCBD5E1).withValues(alpha: 0.14),
        ],
      );
    } else if (weather.isHot || weather.isSunny) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFFFDE047).withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0.08),
        ],
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: 0.16),
        Colors.white.withValues(alpha: 0.08),
      ],
    );
  }
}

enum _WeatherParticleKind { thunderstorm, rain, snow, wind }

/// 벚꽃잎을 날리는 기간(3/25~4/14). 순수 함수 — 테스트 대상.
/// 청주 벚꽃은 해마다 며칠씩 달라서 앞뒤를 넉넉히 잡았다.
bool isCherryBlossomSeason(DateTime date) =>
    (date.month == 3 && date.day >= 25) || (date.month == 4 && date.day <= 14);

/// 헤더 터치 시 날씨별 인터랙티브 파문/효과를 발생시키기 위한 이벤트 모델.
class WeatherBurst {
  final Offset position;
  final DateTime createdAt;
  final int seed;

  const WeatherBurst({
    required this.position,
    required this.createdAt,
    required this.seed,
  });
}

/// 입자 하나의 초기 상태. 애니메이션은 [WeatherParticlesOverlay]가 컨트롤러
/// 하나로 전부 몰아 돌리고(입자마다 AnimationController를 두면 무겁다),
/// 각 입자는 [phase]로 서로 어긋난 시작점을 가진다.
///
/// [speed]는 20초 루프(`progress: 0..1`)에서 정확히 정수 바퀴를 돌도록
/// 정수 값을 사용해 루프 경계에서 위치가 뚝 끊기지 않게 한다.
class _WeatherParticle {
  final double x; // 0..1, 가로 위치(비·눈·낙엽) 또는 세로 위치(바람)
  final double phase; // 0..1, 루프 안에서 어디서 시작하는지
  final double speed; // 정수 바퀴/20초
  final double size; // 길이(비·바람) 또는 반지름(눈) 또는 잎 길이(낙엽), 논리 픽셀
  final double opacity;
  final double drift; // 눈/낙엽 좌우 흔들림 폭 또는 바람 굽이 진폭
  final int layer; // 0: 원경/바람리본, 1: 근경/낙엽, 2: 합성 바람·돌풍 입자
  final double rotation; // 초기 각도(라디안)
  final double rotSpeed; // 1루프당 회전량(라디안, 2π의 정수배)
  final int variant; // 색상·모양 변주 (0..3)

  const _WeatherParticle({
    required this.x,
    required this.phase,
    required this.speed,
    required this.size,
    required this.opacity,
    this.drift = 0,
    this.layer = 0,
    this.rotation = 0,
    this.rotSpeed = 0,
    this.variant = 0,
  });

  factory _WeatherParticle.windGust(
    math.Random rng, {
    required bool strong,
    int layer = 0,
  }) {
    final minSpd = strong ? 7 : 3;
    final maxSpd = strong ? 12 : 5;
    return _WeatherParticle(
      x: 0.14 + rng.nextDouble() * 0.72,
      phase: rng.nextDouble(),
      speed: (minSpd + rng.nextInt(maxSpd - minSpd + 1)).toDouble(),
      size: (strong ? 150 : 120) + rng.nextDouble() * (strong ? 110 : 80),
      opacity: (strong ? 0.14 : 0.09) + rng.nextDouble() * 0.06,
      drift: (strong ? 6 : 3.5) + rng.nextDouble() * (strong ? 6 : 3.5),
      layer: layer,
      variant: rng.nextInt(4),
    );
  }

  factory _WeatherParticle.random(
    math.Random rng,
    _WeatherParticleKind kind, {
    WeatherPrecipIntensity intensity = WeatherPrecipIntensity.light,
    bool strongWind = false,
    int layer = 0,
  }) {
    switch (kind) {
      case _WeatherParticleKind.thunderstorm:
        final isNear = layer == 1;
        final spd = (isNear ? 35 : 32) + rng.nextInt(isNear ? 10 : 8);
        return _WeatherParticle(
          x: rng.nextDouble(),
          phase: rng.nextDouble(),
          speed: spd.toDouble(),
          size: (isNear ? 20 : 16) + rng.nextDouble() * 7,
          opacity: (isNear ? 0.30 : 0.17) + rng.nextDouble() * 0.14,
          layer: layer,
          variant: rng.nextInt(4),
        );
      case _WeatherParticleKind.rain:
        final isNear = layer == 1;
        if (intensity == WeatherPrecipIntensity.drizzle) {
          final spd = (isNear ? 16 : 14) + rng.nextInt(5);
          return _WeatherParticle(
            x: rng.nextDouble(),
            phase: rng.nextDouble(),
            speed: spd.toDouble(),
            size: (isNear ? 9.0 : 7.0) + rng.nextDouble() * 3.5,
            opacity: (isNear ? 0.20 : 0.14) + rng.nextDouble() * 0.10,
            layer: layer,
            variant: rng.nextInt(4),
          );
        }
        if (intensity == WeatherPrecipIntensity.heavy) {
          final spd = (isNear ? 34 : 30) + rng.nextInt(isNear ? 9 : 7);
          return _WeatherParticle(
            x: rng.nextDouble(),
            phase: rng.nextDouble(),
            speed: spd.toDouble(),
            size: (isNear ? 20 : 16) + rng.nextDouble() * 6,
            opacity: (isNear ? 0.30 : 0.17) + rng.nextDouble() * 0.14,
            layer: layer,
            variant: rng.nextInt(4),
          );
        }
        final isMod = intensity == WeatherPrecipIntensity.moderate;
        final minSpd = isMod ? (isNear ? 26 : 24) : (isNear ? 24 : 22);
        final spd = minSpd + rng.nextInt(7);
        return _WeatherParticle(
          x: rng.nextDouble(),
          phase: rng.nextDouble(),
          speed: spd.toDouble(),
          size: (isMod ? 15 : 13) + rng.nextDouble() * 6,
          opacity: (isNear ? 0.28 : 0.16) + rng.nextDouble() * 0.13,
          layer: layer,
          variant: rng.nextInt(4),
        );
      case _WeatherParticleKind.snow:
        final isNear = layer == 1;
        final isHeavy = intensity == WeatherPrecipIntensity.heavy;
        final minSpd = isHeavy ? (isNear ? 4 : 3) : (isNear ? 3 : 2);
        final spd = minSpd + rng.nextInt(2);
        final dir = rng.nextBool() ? 1 : -1;
        return _WeatherParticle(
          x: rng.nextDouble(),
          phase: rng.nextDouble(),
          speed: spd.toDouble(),
          size: (isHeavy ? (isNear ? 3.0 : 1.7) : (isNear ? 2.4 : 1.3)) +
              rng.nextDouble() * 1.3,
          opacity: (isNear ? 0.45 : 0.22) + rng.nextDouble() * 0.24,
          drift: (isNear ? 10 : 6) + rng.nextDouble() * (isHeavy ? 12 : 9),
          layer: layer,
          rotation: rng.nextDouble() * math.pi * 2,
          rotSpeed: dir * (2 + rng.nextInt(3)) * math.pi * 2,
          variant: rng.nextInt(4),
        );
      case _WeatherParticleKind.wind:
        if (layer == 0) {
          return _WeatherParticle.windGust(rng, strong: strongWind, layer: 0);
        }
        if (layer == 2) {
          // 바람에 실려 떠다니는 미세 공기 입자(Air motes)
          final minSpd = strongWind ? 8 : 4;
          final span = strongWind ? 6 : 3;
          return _WeatherParticle(
            x: rng.nextDouble(),
            phase: rng.nextDouble(),
            speed: (minSpd + rng.nextInt(span)).toDouble(),
            size: 0.9 + rng.nextDouble() * 0.8,
            opacity: 0.16 + rng.nextDouble() * 0.16,
            layer: 2,
            variant: rng.nextInt(4),
          );
        }
        // 바람에 날려 떨어지는 낙엽 (살랑바람 vs 강풍 속도·회전 분기)
        final spd = (strongWind ? 5 : 2) + rng.nextInt(strongWind ? 4 : 2);
        final dir = rng.nextBool() ? 1 : -1;
        return _WeatherParticle(
          x: rng.nextDouble(),
          phase: rng.nextDouble(),
          speed: spd.toDouble(),
          size: (strongWind ? 7.5 : 6.8) + rng.nextDouble() * 3.8,
          opacity: (strongWind ? 0.48 : 0.40) + rng.nextDouble() * 0.24,
          drift: (strongWind ? 18 : 11) + rng.nextDouble() * 12,
          layer: 1,
          rotation: rng.nextDouble() * math.pi * 2,
          rotSpeed: dir * ((strongWind ? 4 : 2) + rng.nextInt(3)) * math.pi * 2,
          variant: rng.nextInt(4),
        );
    }
  }
}

/// 날씨에 맞춰 헤더 위에 은은하게 얹는 파티클(뇌우·번개/비/눈/바람·낙엽) 애니메이션.
/// [KnueWeatherAtmosphere]가 이미 배경 색·그라디언트를 날씨에 맞게 조색하는데,
/// 그 위에 강수 강도·풍속·터치 파문까지 반영한 생동감 있는 연출을 얹는다.
///
/// 입자 하나하나를 위젯으로 만들지 않고 CustomPainter 하나로 직접 그린다 —
/// 위젯 트리 방식보다 훨씬 가볍다. 날씨가 없거나 맑음/흐림이면
/// 애니메이션 컨트롤러를 멈추고 SizedBox.shrink를 반환한다.
class WeatherParticlesOverlay extends StatefulWidget {
  final KnueWeatherInfo? weather;
  final ValueListenable<WeatherBurst?>? burstNotifier;

  /// 테스트용(벚꽃 철 판정). 비우면 지금 시각.
  final DateTime? now;

  /// 눈·비·바람 색. 흰 바탕에선 흰 눈이 안 보여서 따로 준다.
  final Color color;

  const WeatherParticlesOverlay({
    super.key,
    required this.weather,
    this.burstNotifier,
    this.now,
    this.color = Colors.white,
  });

  @override
  State<WeatherParticlesOverlay> createState() =>
      _WeatherParticlesOverlayState();
}

class _WeatherParticlesOverlayState extends State<WeatherParticlesOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _rng = math.Random();
  _WeatherParticleKind? _kind;
  WeatherPrecipIntensity _intensity = WeatherPrecipIntensity.none;
  bool _strongWind = false;
  bool _hasComposableWind = false;

  /// 벚꽃 철이면 낙엽 대신 꽃잎을 그리고, 바람 없는 날에도 몇 장 날린다.
  bool _petals = false;
  WeatherBurst? _activeBurst;
  List<_WeatherParticle> _particles = const [];

  @override
  void initState() {
    super.initState();
    // 긴 주기로 반복시키고(실제 낙하 속도는 입자별 speed가 결정) 진행률만
    // 0→1로 계속 순환시킨다 — 배터리를 아끼려고 입자마다 컨트롤러를 두지 않는다.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    );
    widget.burstNotifier?.addListener(_onBurst);
    _activeBurst = widget.burstNotifier?.value;
    _rebuild();
  }

  @override
  void didUpdateWidget(covariant WeatherParticlesOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.burstNotifier != widget.burstNotifier) {
      oldWidget.burstNotifier?.removeListener(_onBurst);
      widget.burstNotifier?.addListener(_onBurst);
      _activeBurst = widget.burstNotifier?.value;
    }
    final w = widget.weather;
    final newKind = _kindFor(w);
    final newIntensity = w?.precipIntensity ?? WeatherPrecipIntensity.none;
    final newStrongWind = w?.isStrongWind ?? false;
    final newComposableWind = (w?.windSpeed ?? 0) >= 14.0;
    if (newKind != _kind ||
        _isPetalSeason != _petals ||
        newIntensity != _intensity ||
        newStrongWind != _strongWind ||
        newComposableWind != _hasComposableWind) {
      _rebuild();
    }
  }

  void _onBurst() {
    if (!mounted) return;
    setState(() {
      _activeBurst = widget.burstNotifier?.value;
    });
  }

  _WeatherParticleKind? _kindFor(KnueWeatherInfo? w) {
    if (w == null) return null;
    if (w.isThunderstorm) return _WeatherParticleKind.thunderstorm;
    if (w.isSnowing) return _WeatherParticleKind.snow;
    if (w.isRaining) return _WeatherParticleKind.rain;
    if (w.isColdOrWindy || w.isBreezy) return _WeatherParticleKind.wind;
    if (_isPetalSeason) return _WeatherParticleKind.wind;
    return null; // 맑음/흐림/더위는 굳이 입자를 안 더한다 — 은은해야 하니까.
  }

  bool get _isPetalSeason =>
      isCherryBlossomSeason(widget.now ?? DateTime.now());

  void _rebuild() {
    final w = widget.weather;
    final kind = _kindFor(w);
    final intensity = w?.precipIntensity ?? WeatherPrecipIntensity.none;
    final strongWind = w?.isStrongWind ?? false;
    final composableWind = (w?.windSpeed ?? 0) >= 14.0;

    // 입자가 있을 때만 돌린다. 예전엔 맑은 날(아무것도 안 그림)에도 계속 돌아서
    // 홈 탭을 보는 내내 매 화면 갱신마다 프레임을 요청했다(배터리·버벅임).
    if (kind == null) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
    setState(() {
      _kind = kind;
      _intensity = intensity;
      _strongWind = strongWind;
      _hasComposableWind = composableWind;
      _petals = _isPetalSeason;
      if (kind == null) {
        _particles = const [];
        return;
      }
      switch (kind) {
        case _WeatherParticleKind.rain:
          final (farCount, nearCount) = switch (intensity) {
            WeatherPrecipIntensity.drizzle => (18, 22),
            WeatherPrecipIntensity.moderate => (20, 30),
            WeatherPrecipIntensity.heavy => (22, 36),
            _ => (18, 24),
          };
          _particles = [
            for (var i = 0; i < farCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                intensity: intensity,
                layer: 0,
              ),
            for (var i = 0; i < nearCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                intensity: intensity,
                layer: 1,
              ),
            if (composableWind)
              for (var i = 0; i < 3; i++)
                _WeatherParticle.windGust(_rng, strong: strongWind, layer: 2),
          ];
          break;
        case _WeatherParticleKind.thunderstorm:
          _particles = [
            for (var i = 0; i < 22; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                intensity: WeatherPrecipIntensity.heavy,
                layer: 0,
              ),
            for (var i = 0; i < 40; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                intensity: WeatherPrecipIntensity.heavy,
                layer: 1,
              ),
            if (composableWind)
              for (var i = 0; i < 3; i++)
                _WeatherParticle.windGust(_rng, strong: strongWind, layer: 2),
          ];
          break;
        case _WeatherParticleKind.snow:
          final (farCount, nearCount) = switch (intensity) {
            WeatherPrecipIntensity.heavy => (26, 20),
            WeatherPrecipIntensity.moderate => (20, 12),
            _ => (14, 8),
          };
          _particles = [
            for (var i = 0; i < farCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                intensity: intensity,
                layer: 0,
              ),
            for (var i = 0; i < nearCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                intensity: intensity,
                layer: 1,
              ),
            if (composableWind)
              for (var i = 0; i < 3; i++)
                _WeatherParticle.windGust(_rng, strong: strongWind, layer: 2),
          ];
          break;
        case _WeatherParticleKind.wind:
          final calm = !(w!.isColdOrWindy || w.isBreezy);
          final (gustCount, leafCount, moteCount) = strongWind
              ? (5, 14, 14)
              : calm
              ? (0, 7, 0) // 바람 없는 벚꽃 철 — 꽃잎 몇 장만
              : (3, 6, 6);
          _particles = [
            for (var i = 0; i < gustCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                strongWind: strongWind,
                layer: 0,
              ),
            for (var i = 0; i < leafCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                strongWind: strongWind,
                layer: 1,
              ),
            for (var i = 0; i < moteCount; i++)
              _WeatherParticle.random(
                _rng,
                kind,
                strongWind: strongWind,
                layer: 2,
              ),
          ];
          break;
      }
    });
  }

  @override
  void dispose() {
    widget.burstNotifier?.removeListener(_onBurst);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kind;
    if (kind == null || _particles.isEmpty) return const SizedBox.shrink();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return const SizedBox.shrink();
    }
    final w = widget.weather;
    // 헤더 콘텐츠(텍스트·버튼)의 탭을 가로채면 안 되고, 자주 다시 그리는
    // 레이어라 RepaintBoundary로 나머지 트리와 리페인트를 분리한다.
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _WeatherParticlePainter(
              particles: _particles,
              progress: _controller.value,
              kind: kind,
              intensity: _intensity,
              windSpeed: w?.windSpeed ?? 0,
              windFactor: w?.windFactor ?? 0,
              burst: _activeBurst,
              petals: _petals,
              color: widget.color,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _WeatherParticlePainter extends CustomPainter {
  final List<_WeatherParticle> particles;
  final double progress;
  final _WeatherParticleKind kind;
  final WeatherPrecipIntensity intensity;
  final double windSpeed;
  final double windFactor;
  final WeatherBurst? burst;

  /// 참이면 낙엽 자리에 벚꽃잎을 그린다.
  final bool petals;
  final Color color;

  static const List<Color> _petalColors = [
    Color(0xFFFFCBDB), // 벚꽃 분홍
    Color(0xFFFFEAF0), // 거의 흰 분홍
    Color(0xFFFFB3CB), // 조금 진한 분홍
    Color(0xFFFFF5F8), // 흰 꽃잎
  ];

  static const List<Color> _autumnLeafColors = [
    Color(0xFFF27D63), // 단풍 코랄 레드
    Color(0xFFF7B955), // 은행 앰버 골드
    Color(0xFFE58A54), // 테라코타 오렌지
    Color(0xFFFCE07E), // 밝은 옐로우 리프
  ];

  static const List<(double start, double xNorm, int seed)> _lightningWindows = [
    (0.14, 0.22, 0),
    (0.51, 0.76, 1),
    (0.82, 0.54, 2),
  ];

  _WeatherParticlePainter({
    required this.particles,
    required this.progress,
    required this.kind,
    this.intensity = WeatherPrecipIntensity.light,
    this.windSpeed = 0,
    this.windFactor = 0,
    this.burst,
    this.petals = false,
    required this.color,
  });

  List<Color> get _leafColors => petals ? _petalColors : _autumnLeafColors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (kind) {
      case _WeatherParticleKind.thunderstorm:
        _paintThunderstorm(canvas, size);
        break;
      case _WeatherParticleKind.rain:
        _paintRain(canvas, size);
        break;
      case _WeatherParticleKind.snow:
        _paintSnow(canvas, size);
        break;
      case _WeatherParticleKind.wind:
        _paintWind(canvas, size);
        break;
    }
    if (burst != null) {
      _paintBurst(canvas, size, burst!);
    }
  }

  void _paintWindRibbons(
    Canvas canvas,
    Size size, {
    required int layerFilter,
    double alphaScale = 1.0,
  }) {
    final bandPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    final slipPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    for (final p in particles) {
      if (p.layer != layerFilter) continue;
      final t = (progress * p.speed + p.phase) % 1.0;
      final fade = math.sin(t * math.pi).clamp(0.0, 1.0);
      if (fade <= 0.01) continue;

      final travel = size.width + p.size * 2;
      final headX = t * travel - p.size;
      final tailX = headX - p.size;
      if ((headX - tailX).abs() < 1.0) continue;

      final baseY = p.x * size.height;
      final camber = p.drift * math.sin(progress * math.pi * 4 + p.phase * 6);
      final midX = (tailX + headX) * 0.5;
      final path = Path()
        ..moveTo(tailX, baseY)
        ..quadraticBezierTo(midX, baseY + camber, headX, baseY);

      final rect = Rect.fromLTRB(
        tailX,
        baseY - 24,
        headX,
        baseY + 24,
      );
      final baseAlpha = p.opacity * fade * alphaScale;

      // 1. 넓고 부드러운 공기 흐름 띠 (Soft Air Band)
      bandPaint
        ..strokeWidth = 16.0 + (p.variant % 3) * 7.0
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            color.withValues(alpha: baseAlpha * 0.36),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect);
      canvas.drawPath(path, bandPaint);

      // 2. 양 끝이 투명하게 사라지는 얇은 기류선 (Feathered Slipstream)
      slipPaint.shader = LinearGradient(
        colors: [
          Colors.transparent,
          color.withValues(alpha: baseAlpha * 0.72),
          Colors.transparent,
        ],
        stops: const [0.0, 0.62, 1.0],
      ).createShader(rect);
      canvas.drawPath(path, slipPaint);
    }
  }

  void _paintRain(Canvas canvas, Size size, {bool heavy = false}) {
    final isDrizzle = !heavy && intensity == WeatherPrecipIntensity.drizzle;
    final baseSlant = heavy
        ? 0.22
        : isDrizzle
        ? 0.08
        : 0.14;
    final slant = baseSlant + windFactor * 0.36;
    final tailPaint = Paint()..strokeCap = StrokeCap.round;
    final headPaint = Paint()..strokeCap = StrokeCap.round;
    final splashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final mistDotPaint = Paint()..style = PaintingStyle.fill;

    for (final p in particles) {
      if (p.layer == 2) continue;
      final isNear = p.layer == 1;
      final t = (progress * p.speed + p.phase) % 1.0;
      final travel = size.height + p.size * 2;
      final headY = t * travel - p.size;
      final spanX = size.width + 48;
      final rawX = p.x * size.width + headY * slant;
      final headX = ((rawX + 24) % spanX + spanX) % spanX - 24;

      final tailLen = p.size * 0.55;
      final midX = headX - tailLen * slant;
      final midY = headY - tailLen;
      final topX = headX - p.size * slant;
      final topY = headY - p.size;

      tailPaint
        ..strokeWidth = isDrizzle
            ? 0.75
            : isNear
            ? 1.3
            : 0.85
        ..color = color.withValues(alpha: p.opacity * 0.52);
      canvas.drawLine(Offset(topX, topY), Offset(midX, midY), tailPaint);

      headPaint
        ..strokeWidth = isDrizzle
            ? (isNear ? 1.1 : 0.8)
            : isNear
            ? 1.65
            : 1.1
        ..color = color.withValues(alpha: p.opacity);
      canvas.drawLine(Offset(midX, midY), Offset(headX, headY), headPaint);

      // 근경 빗방울이 하단에 닿을 때 물방울 파문 (강우일수록 선명, 보슬비는 생략)
      if (!isDrizzle && isNear && t > 0.91 && size.height > 20) {
        final s = ((t - 0.91) / 0.09).clamp(0.0, 1.0);
        final alpha = ((1.0 - s) * p.opacity * (heavy ? 1.15 : 0.95)).clamp(
          0.0,
          1.0,
        );
        if (alpha > 0.01) {
          splashPaint.color = color.withValues(alpha: alpha);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(headX, size.height - 3),
              width: 3.5 + s * (heavy ? 11.0 : 8.5),
              height: 1.4 + s * (heavy ? 2.6 : 2.0),
            ),
            splashPaint,
          );
          if (heavy || intensity == WeatherPrecipIntensity.heavy) {
            mistDotPaint.color = color.withValues(alpha: alpha * 0.75);
            final bounceY = size.height - 4 - math.sin(s * math.pi) * 6.5;
            canvas.drawCircle(
              Offset(headX - 3 - s * 4, bounceY),
              0.9,
              mistDotPaint,
            );
            canvas.drawCircle(
              Offset(headX + 3 + s * 4, bounceY + 0.5),
              0.85,
              mistDotPaint,
            );
          }
        }
      }
    }

    if (windSpeed >= 14.0) {
      _paintWindRibbons(canvas, size, layerFilter: 2, alphaScale: 0.85);
    }
  }

  void _paintThunderstorm(Canvas canvas, Size size) {
    _paintRain(canvas, size, heavy: true);

    const window = 0.048; // ~0.96초
    for (final (start, xNorm, seed) in _lightningWindows) {
      final delta = (progress - start + 1.0) % 1.0;
      if (delta > window) continue;
      final local = delta / window; // 0..1

      // 이중 깜빡임(Double-flicker) 강도 곡선
      final double intensity;
      if (local < 0.18) {
        intensity = (local / 0.08).clamp(0.0, 1.0);
      } else if (local < 0.25) {
        intensity = 1.0 - ((local - 0.18) / 0.07) * 0.80;
      } else if (local < 0.35) {
        intensity = 0.20 + ((local - 0.25) / 0.07).clamp(0.0, 1.0) * 0.65;
      } else {
        intensity = (0.85 * (1.0 - (local - 0.35) / 0.65)).clamp(0.0, 1.0);
      }
      if (intensity <= 0.01) continue;

      _drawLightningBolt(
        canvas,
        size,
        xNorm * size.width,
        seed,
        intensity,
        heightRatio: 0.68 + (seed % 3) * 0.06,
      );
    }
  }

  void _drawLightningBolt(
    Canvas canvas,
    Size size,
    double anchorX,
    int seed,
    double intensity, {
    double startY = 0.0,
    double heightRatio = 0.72,
  }) {
    final flashCenter = Offset(anchorX, startY + size.height * 0.15);
    final flashRadius = math.max(size.width, size.height) * 0.72;
    final flashRect = Rect.fromCircle(
      center: flashCenter,
      radius: flashRadius,
    );
    final flashPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: intensity * 0.22),
          const Color(0xFFC7D2FE).withValues(alpha: intensity * 0.09),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(flashRect);
    canvas.drawRect(Offset.zero & size, flashPaint);

    final mainPath = Path()..moveTo(anchorX, startY);
    final forkPath = Path();
    final totalH = size.height * heightRatio;
    const segs = 7;
    var curX = anchorX;
    var curY = startY;
    for (var i = 1; i <= segs; i++) {
      final frac = i / segs;
      final jitter =
          math.sin((i * 2.3 + seed * 1.7) * 2.1) * (size.width * 0.045);
      curX = anchorX + jitter;
      curY = startY + totalH * frac;
      mainPath.lineTo(curX, curY);

      if (i == 2 || i == 4) {
        final dir = (i == 2 ? -1.0 : 1.0) * (seed.isEven ? 1.0 : -1.0);
        var fx = curX;
        var fy = curY;
        forkPath.moveTo(fx, fy);
        for (var b = 1; b <= 3; b++) {
          fx += dir * (10.0 + b * 4.5);
          fy += totalH * 0.085;
          forkPath.lineTo(fx, fy);
        }
      }
    }

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF93C5FD).withValues(alpha: intensity * 0.26)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(mainPath, glowPaint);

    final corePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFF0F7FF).withValues(alpha: intensity * 0.85);
    canvas.drawPath(mainPath, corePaint);

    final forkGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF93C5FD).withValues(alpha: intensity * 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawPath(forkPath, forkGlow);

    final forkCore = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFF0F7FF).withValues(alpha: intensity * 0.65);
    canvas.drawPath(forkPath, forkCore);
  }

  void _paintSnow(Canvas canvas, Size size) {
    final fillPaint = Paint()..style = PaintingStyle.fill;
    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final crystalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final windDrift = windFactor * 36.0;

    for (final p in particles) {
      if (p.layer == 2) continue;
      final t = (progress * p.speed + p.phase) % 1.0;
      final y = t * (size.height + p.size * 2) - p.size;
      final rawX =
          p.x * size.width +
          t * windDrift +
          math.sin(t * 2 * math.pi + p.phase * 10) * p.drift;
      final spanX = size.width + 24;
      final x = (rawX % spanX + spanX) % spanX - 12;

      if (p.layer == 0) {
        fillPaint.color = color.withValues(alpha: p.opacity);
        canvas.drawCircle(Offset(x, y), p.size, fillPaint);
        if (p.size > 2.4) {
          haloPaint.color = color.withValues(alpha: p.opacity * 0.35);
          canvas.drawCircle(Offset(x, y), p.size + 1.1, haloPaint);
        }
      } else {
        _drawSnowCrystal(
          canvas,
          Offset(x, y),
          p.size * 1.45,
          p.rotation + progress * p.rotSpeed,
          p.opacity,
          crystalPaint,
        );
      }
    }

    if (windSpeed >= 14.0) {
      _paintWindRibbons(canvas, size, layerFilter: 2, alphaScale: 0.72);
    }
  }

  void _drawSnowCrystal(
    Canvas canvas,
    Offset center,
    double radius,
    double angle,
    double opacity,
    Paint crystalPaint,
  ) {
    crystalPaint
      ..strokeWidth = 0.95
      ..color = color.withValues(alpha: opacity);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    for (var i = 0; i < 3; i++) {
      final a = i * math.pi / 3;
      final dx = math.cos(a) * radius;
      final dy = math.sin(a) * radius;
      canvas.drawLine(Offset(-dx, -dy), Offset(dx, dy), crystalPaint);

      final bx = math.cos(a) * (radius * 0.58);
      final by = math.sin(a) * (radius * 0.58);
      final bLen = radius * 0.32;
      for (final sgn in const [-1.0, 1.0]) {
        final a1 = a + 0.55;
        final a2 = a - 0.55;
        canvas.drawLine(
          Offset(bx * sgn, by * sgn),
          Offset(
            bx * sgn + math.cos(a1) * bLen * sgn,
            by * sgn + math.sin(a1) * bLen * sgn,
          ),
          crystalPaint,
        );
        canvas.drawLine(
          Offset(bx * sgn, by * sgn),
          Offset(
            bx * sgn + math.cos(a2) * bLen * sgn,
            by * sgn + math.sin(a2) * bLen * sgn,
          ),
          crystalPaint,
        );
      }
    }
    canvas.restore();
  }

  void _paintWind(Canvas canvas, Size size) {
    final leafFill = Paint()..style = PaintingStyle.fill;
    final veinPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round;
    final motePaint = Paint()..style = PaintingStyle.fill;

    // 1. 부드러운 공기 기류 띠 (layer == 0)
    _paintWindRibbons(canvas, size, layerFilter: 0);

    // 2. 바람을 타고 흐르는 미세 공기 입자 (layer == 2)
    for (final p in particles) {
      if (p.layer != 2) continue;
      final t = (progress * p.speed + p.phase) % 1.0;
      final travel = size.width + 24;
      final x = t * travel - 12;
      final y =
          p.x * size.height +
          math.sin(t * math.pi * 2 + p.phase * 8) * 5.0;
      final fade = math.sin(t * math.pi).clamp(0.0, 1.0);
      if (fade <= 0.01) continue;
      motePaint.color = color.withValues(alpha: p.opacity * fade);
      canvas.drawCircle(Offset(x, y), p.size, motePaint);
    }

    // 3. 바람에 날리며 떨어지는 가을 낙엽 (layer == 1)
    for (final p in particles) {
      if (p.layer != 1) continue;
      final t = (progress * p.speed + p.phase) % 1.0;
      final sweepX = size.width * (0.35 + windFactor * 0.45);
      final rawX =
          p.x * size.width +
          t * sweepX +
          math.sin(t * 2 * math.pi * 1.5 + p.phase * 10) * p.drift;
      final spanX = size.width + 40;
      final x = ((rawX + 20) % spanX + spanX) % spanX - 20;
      final y = t * (size.height + 32) - 16 + math.cos(t * math.pi * 4) * 3.0;

      final edgeFade = (math.sin(t * math.pi) * 1.6).clamp(0.0, 1.0);
      // 꽃잎은 색이 옅어서 낙엽만큼 투명하면 머리글 바탕에 묻힌다.
      final alpha = math.min(1.0, p.opacity + (petals ? 0.28 : 0)) * edgeFade;
      if (alpha <= 0.01) continue;

      final leafColor = _leafColors[p.variant % _leafColors.length];
      final tumble =
          0.38 +
          0.62 * math.cos(progress * 2 * math.pi * 3 + p.phase * 12).abs();
      _drawLeaf(
        canvas,
        Offset(x, y),
        p.size,
        p.rotation + progress * p.rotSpeed,
        tumble,
        leafColor.withValues(alpha: alpha),
        alpha,
        leafFill,
        veinPaint,
      );
    }
  }

  void _drawLeaf(
    Canvas canvas,
    Offset center,
    double size,
    double angle,
    double tumbleScaleX,
    Color fillColor,
    double alpha,
    Paint leafFill,
    Paint veinPaint,
  ) {
    if (petals) {
      _drawPetal(canvas, center, size, angle, tumbleScaleX, fillColor, leafFill);
      return;
    }
    final halfLen = size * 0.5;
    final halfWid = size * 0.28;
    final leafPath = Path()
      ..moveTo(-halfLen, 0)
      ..quadraticBezierTo(0, -halfWid * 1.35, halfLen, 0)
      ..quadraticBezierTo(0, halfWid * 1.35, -halfLen, 0)
      ..close();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(tumbleScaleX, 1.0);
    leafFill.color = fillColor;
    canvas.drawPath(leafPath, leafFill);
    veinPaint.color = Colors.white.withValues(alpha: alpha * 0.55);
    canvas.drawLine(
      Offset(-halfLen * 0.72, 0),
      Offset(halfLen * 0.72, 0),
      veinPaint,
    );
    canvas.restore();
  }

  /// 끝이 살짝 파인 벚꽃잎 한 장.
  void _drawPetal(
    Canvas canvas,
    Offset center,
    double size,
    double angle,
    double tumbleScaleX,
    Color color,
    Paint fill,
  ) {
    final h = size * 0.52;
    final w = size * 0.40;
    final path = Path()
      ..moveTo(0, h)
      ..cubicTo(-w * 1.15, h * 0.35, -w * 1.05, -h * 0.75, -w * 0.32, -h)
      ..lineTo(0, -h * 0.68)
      ..lineTo(w * 0.32, -h)
      ..cubicTo(w * 1.05, -h * 0.75, w * 1.15, h * 0.35, 0, h)
      ..close();
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(tumbleScaleX, 1.0);
    fill.color = color;
    canvas.drawPath(path, fill);
    canvas.restore();
  }

  void _paintBurst(Canvas canvas, Size size, WeatherBurst b) {
    final ageMs = DateTime.now().difference(b.createdAt).inMilliseconds;
    final age = ageMs / 850.0;
    if (age < 0.0 || age > 1.0) return;

    final fade = (1.0 - age).clamp(0.0, 1.0);
    final pos = Offset(
      b.position.dx.clamp(0.0, size.width),
      b.position.dy.clamp(0.0, size.height),
    );

    switch (kind) {
      case _WeatherParticleKind.rain:
        final ripple = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15;
        for (var i = 0; i < 2; i++) {
          final t = (age - i * 0.16).clamp(0.0, 1.0);
          if (t <= 0) continue;
          final a = (1.0 - t) * 0.42;
          ripple.color = color.withValues(alpha: a);
          canvas.drawOval(
            Rect.fromCenter(
              center: pos,
              width: 8 + t * 44,
              height: 4 + t * 18,
            ),
            ripple,
          );
        }
        final drop = Paint()..style = PaintingStyle.fill;
        for (var i = 0; i < 4; i++) {
          final dir = (i - 1.5) * 0.55;
          final dx = dir * age * 28;
          final dy = -math.sin(age * math.pi) * 16 + age * 8;
          drop.color = color.withValues(alpha: fade * 0.55);
          canvas.drawCircle(pos + Offset(dx, dy), 1.35, drop);
        }
        break;
      case _WeatherParticleKind.thunderstorm:
        final boltIntensity = fade * (age < 0.35 ? 1.0 : 0.7);
        _drawLightningBolt(
          canvas,
          size,
          pos.dx,
          b.seed,
          boltIntensity,
          startY: math.max(0.0, pos.dy - 36),
          heightRatio: 0.42,
        );
        break;
      case _WeatherParticleKind.snow:
        final crystalPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 6; i++) {
          final a = (i / 6) * math.pi * 2 + b.seed * 0.5;
          final dist = 6 + age * (24 + (i % 2) * 10);
          final p = pos + Offset(math.cos(a) * dist, math.sin(a) * dist + age * 8);
          _drawSnowCrystal(
            canvas,
            p,
            3.2 * (1.0 - age * 0.35),
            a + age * 3.0,
            fade * 0.72,
            crystalPaint,
          );
        }
        break;
      case _WeatherParticleKind.wind:
        final airPuff = Paint()
          ..style = PaintingStyle.fill
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
          ..color = color.withValues(alpha: fade * 0.18);
        canvas.drawOval(
          Rect.fromCenter(
            center: pos + Offset(age * (28 + windFactor * 26), -age * 4),
            width: 28 + age * 52,
            height: 12 + age * 14,
          ),
          airPuff,
        );

        final leafFill = Paint()..style = PaintingStyle.fill;
        final veinPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 3; i++) {
          final offset = Offset(
            age * (26 + i * 14 + windFactor * 24),
            (i - 1) * 10 + math.sin(age * math.pi * 2 + i) * 7,
          );
          final color =
              _leafColors[(b.seed + i) % _leafColors.length];
          _drawLeaf(
            canvas,
            pos + offset,
            7.5 + (i % 2) * 1.8,
            age * (4.0 + i),
            0.5 + 0.5 * math.cos(age * 6 + i).abs(),
            color.withValues(alpha: fade * 0.75),
            fade * 0.75,
            leafFill,
            veinPaint,
          );
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _WeatherParticlePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.kind != kind ||
      oldDelegate.intensity != intensity ||
      oldDelegate.windSpeed != windSpeed ||
      oldDelegate.petals != petals ||
      oldDelegate.burst != burst;
}

/// 섹션 캡션 헤더. 좌측 타이틀 + 우측 선택적 액션("전체보기" 등).
/// 액션 색은 themeColor를 따른다 — iOS 블루(0xFF007AFF) 하드코딩 금지.
class KnueSectionHeader extends StatelessWidget {
  final String title;
  final String? actionText;
  final VoidCallback? onAction;
  final Color? actionColor;

  const KnueSectionHeader({
    super.key,
    required this.title,
    this.actionText,
    this.onAction,
    this.actionColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rawColor = actionColor ?? Theme.of(context).primaryColor;
    final color = KnueTokens.accentForeground(rawColor, isDark);
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 4, bottom: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
                // 카드 밖 글자라 오로라 불빛 위에 바로 놓인다. 캡션 색은 거기서 대비가 3.4까지 떨어진다.
                color: isDark ? KnueTokens.captionDark : const Color(0xFF58585D),
              ),
            ),
          ),
          if (actionText != null && onAction != null)
            Semantics(
              button: true,
              excludeSemantics: true,
              label: '$title $actionText',
              child: GestureDetector(
                onTap: () {
                  KnueHaptics.selection();
                  onAction!();
                },
                behavior: HitTestBehavior.opaque,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 36, minWidth: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actionText!,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded, size: 15, color: color),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 표준 카드 셸: 서피스 + 헤어라인 + 이중 소프트 섀도 + 라운드 14.
/// 홈/식단/버스에 제각각 복붙되어 있던 BoxDecoration의 단일 출처.
class KnueCard extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? radius;

  const KnueCard({
    super.key,
    required this.child,
    required this.isDark,
    this.padding,
    this.margin,
    this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: KnueTokens.cardSurfaceOf(context, isDark),
        borderRadius: BorderRadius.circular(radius ?? KnueTokens.radiusCard),
        border: Border.all(color: KnueTokens.hairline(isDark), width: 0.5),
        boxShadow: KnueTokens.cardShadowOf(context, isDark),
      ),
      child: child,
    );
  }
}

/// 상태 캡슐. 기본은 그레이스케일, [warm]일 때만 보조색(앰버) —
/// "제공중", 임박 D-Day, 라이브 신호처럼 지금 시간에 얽힌 것만 warm으로 켠다.
class KnueStatusChip extends StatelessWidget {
  final String label;
  final bool warm;
  final bool isDark;

  const KnueStatusChip({
    super.key,
    required this.label,
    required this.isDark,
    this.warm = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = warm ? KnueTokens.warm(isDark) : KnueTokens.caption(isDark);
    final bg = warm
        ? KnueTokens.warm(isDark).withValues(alpha: isDark ? 0.16 : 0.10)
        : (isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: fg,
        ),
      ),
    );
  }
}

/// 은은하게 맥동하는 스켈레톤 박스. 로딩 스피너 대신 콘텐츠 자리를 미리 잡아
/// 화면이 덜컹이지 않게 한다. (버스 탭의 정적 shimmer 박스를 일반화)
class KnueSkeleton extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  final bool isDark;

  const KnueSkeleton({
    super.key,
    required this.width,
    required this.height,
    required this.isDark,
    this.radius = 8,
  });

  @override
  State<KnueSkeleton> createState() => _KnueSkeletonState();
}

class _KnueSkeletonState extends State<KnueSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.isDark
        ? const Color(0xFF2A2A2A)
        : const Color(0xFFEEEEEE);
    final hi = widget.isDark
        ? const Color(0xFF3A3A3A)
        : const Color(0xFFF7F7F7);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(base, hi, _c.value),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// 실시간 데이터 옆에 붙는 라이브 인디케이터 — 앰버 점이 은은하게 맥동한다.
class KnueLiveDot extends StatefulWidget {
  final bool isDark;
  const KnueLiveDot({super.key, required this.isDark});

  @override
  State<KnueLiveDot> createState() => _KnueLiveDotState();
}

class _KnueLiveDotState extends State<KnueLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final warm = KnueTokens.warm(widget.isDark);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(shape: BoxShape.circle, color: warm),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: warm.withValues(alpha: 0.45 + 0.55 * _c.value),
        ),
      ),
    );
  }
}

/// 앱 공용 분할 세그먼트 컨트롤 (연락처·법률상식·설정 등에서 통일).
class KnueSegmentedControl<T> extends StatelessWidget {
  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final Color accentColor;
  final bool isDark;
  final EdgeInsetsGeometry margin;
  const KnueSegmentedControl({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    required this.accentColor,
    required this.isDark,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  @override
  Widget build(BuildContext context) {
    final fg = KnueTokens.accentForeground(accentColor, isDark);
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFE9E9EE),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: items.map((item) {
          final active = item.value == selected;
          return Expanded(
            child: Semantics(
              button: true,
              selected: active,
              label: item.label,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (active) return;
                  KnueHaptics.selection();
                  onChanged(item.value);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration: BoxDecoration(
                    color: active
                        ? (isDark ? const Color(0xFF3A3A3C) : Colors.white)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8.5),
                    boxShadow: active
                        ? [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isDark ? 0.3 : 0.07),
                              blurRadius: 6,
                              offset: const Offset(0, 1.5),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active
                              ? fg
                              : (isDark ? Colors.white60 : Colors.black54),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 앱 공용 검색창 (공지·연락처·법률상식 등에서 통일).
class KnueSearchBar extends StatelessWidget {
  final TextEditingController? controller;
  final String query;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final Color accentColor;
  final bool isDark;
  final EdgeInsetsGeometry padding;

  const KnueSearchBar({
    super.key,
    this.controller,
    required this.query,
    required this.hintText,
    required this.onChanged,
    this.onClear,
    required this.accentColor,
    required this.isDark,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 8),
  });

  @override
  Widget build(BuildContext context) {
    final focusColor = KnueTokens.accentForeground(accentColor, isDark);
    final borderColor = KnueTokens.hairline(isDark);
    return Padding(
      padding: padding,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(
            fontSize: 13.5,
            color: KnueTokens.caption(isDark),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: KnueTokens.caption(isDark),
          ),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: '검색어 지우기',
                  onPressed: () {
                    controller?.clear();
                    if (onClear != null) {
                      onClear!();
                    } else {
                      onChanged('');
                    }
                  },
                ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          filled: true,
          fillColor: KnueTokens.surface(isDark),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor, width: 0.8),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor, width: 0.8),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: focusColor, width: 1.4),
          ),
        ),
      ),
    );
  }
}

/// 앱 공용 빈 상태 뷰.
class KnueEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isDark;

  const KnueEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final fg = KnueTokens.accentForeground(primary, isDark);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: KnueTokens.caption(isDark)),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: fg),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 앱 공용 오류 상태 뷰.
class KnueErrorState extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback onRetry;
  final bool isDark;

  const KnueErrorState({
    super.key,
    this.title = '불러오지 못했어요',
    this.subtitle = '네트워크 연결을 확인한 뒤 다시 시도해 주세요',
    required this.onRetry,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: isDark ? 0.16 : 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.wifi_off_rounded,
                size: 28,
                color: Colors.redAccent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  color: KnueTokens.caption(isDark),
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('다시 시도'),
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: KnueTokens.onAccent(primary),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// 오로라 블리드 배경 (시안 A) — 헤더 컬러·날씨빛이 본문으로 번지고 터치·스크롤에 반응
// ═══════════════════════════════════════════════════════════════════════════

/// 오로라가 켜진 화면 서브트리에만 반투명 카드('배경 자세히 보기') 모드를 전파한다.
class AuroraScope extends InheritedWidget {
  final bool peekCards;

  const AuroraScope({
    super.key,
    required this.peekCards,
    required super.child,
  });

  static bool peekOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuroraScope>()?.peekCards ??
      false;

  @override
  bool updateShouldNotify(AuroraScope oldWidget) =>
      oldWidget.peekCards != peekCards;
}

/// 오로라 주색 보정. 순수 함수 — 테스트 대상.
/// 다크 모드의 블랙이나 라이트 모드의 노랑처럼 바탕에 묻히는 색을 부드럽게 살린다.
Color effectiveAuroraAccent(Color seed, bool isDark) {
  final lum = seed.computeLuminance();
  if (isDark && lum < 0.08) return const Color(0xFF94A3B8);
  if (!isDark && lum > 0.65) {
    return Color.lerp(seed, const Color(0xFFB45309), 0.30)!;
  }
  return seed;
}

/// 0에서 [span]까지 갔다가 되돌아온다. 나머지(%)만 쓰면 끝에서 처음으로 한 번에 뛰어
/// 배경이 번쩍인다. 순수 함수 — 테스트 대상.
double auroraSway(double x, double span) =>
    span - (x % (2 * span) - span).abs();

/// 날씨별 오로라 보조색. 순수 함수 — 테스트 대상.
Color auroraWeatherTint(
  KnueWeatherInfo? weather,
  Color accent,
  bool isDark, {
  DateTime? now,
}) {
  if (weather != null) {
    if (weather.isThunderstorm) return const Color(0xFF4F46E5);
    if (weather.isRaining) return const Color(0xFF06B6D4);
    if (weather.isSnowing) {
      return isDark ? const Color(0xFFBAE6FD) : const Color(0xFF38BDF8);
    }
    if (weather.isColdOrWindy || weather.isBreezy) {
      return isCherryBlossomSeason(now ?? DateTime.now())
          ? const Color(0xFFF472B6)
          : const Color(0xFF94A3B8);
    }
    if (weather.isHot) return const Color(0xFFFB923C);
    if (weather.isSunny) {
      return isDark ? const Color(0xFFFDE047) : const Color(0xFFF59E0B);
    }
  }
  final hsl = HSLColor.fromColor(accent);
  return hsl.withHue((hsl.hue + 28.0) % 360.0).toColor();
}

class _AuroraBloom {
  final Offset position;
  final DateTime createdAt;

  const _AuroraBloom({required this.position, required this.createdAt});
}

/// 홈·식단·버스 화면의 본문을 감싸 오로라 블리드 배경, 스크롤 패럴랙스,
/// 터치/드래그 라이트 블룸, 그리고 선택적 반투명 카드 스코프를 제공한다.
class AuroraBleedShell extends StatefulWidget {
  final Widget child;

  const AuroraBleedShell({super.key, required this.child});

  @override
  State<AuroraBleedShell> createState() => _AuroraBleedShellState();
}

class _AuroraBleedShellState extends State<AuroraBleedShell>
    with SingleTickerProviderStateMixin {
  static const int _bloomDurationMs = 1450;

  late final AnimationController _bloomController;
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0.0);
  final List<_AuroraBloom> _blooms = <_AuroraBloom>[];
  Offset? _pointerPos;
  DateTime? _lastPointerAt;

  late final Listenable _settingsListenable;

  @override
  void initState() {
    super.initState();
    _bloomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _bloomDurationMs),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          _blooms.clear();
          _pointerPos = null;
          _lastPointerAt = null;
        }
      });
    _settingsListenable = Listenable.merge([
      auroraBgEnabled,
      auroraBgIntensity,
      auroraPeekCards,
      themeColor,
      currentWeatherNotifier,
    ]);
  }

  @override
  void dispose() {
    _bloomController.dispose();
    _scrollOffset.dispose();
    super.dispose();
  }

  void _spawnBloom(Offset localPos, {required bool isMove}) {
    if (!auroraBgEnabled.value) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    final now = DateTime.now();
    if (isMove && _blooms.isNotEmpty) {
      if ((_blooms.last.position - localPos).distance < 68) {
        // 시각은 새로 적지 않는다. 적으면 파문이 끝날 때 밝은 채로 툭 꺼진다.
        _pointerPos = localPos;
        return;
      }
    }
    _blooms.removeWhere(
      (b) => now.difference(b.createdAt).inMilliseconds > _bloomDurationMs,
    );
    _blooms.add(_AuroraBloom(position: localPos, createdAt: now));
    if (_blooms.length > 6) {
      _blooms.removeAt(0);
    }
    _pointerPos = localPos;
    _lastPointerAt = now;
    _bloomController.forward(from: 0);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return false;
    // 머리글과 본문이 따로 움직이는 화면(식단)에서는 둘의 위치가 다르다. 위치를 그대로
    // 쓰면 바뀌는 순간 배경이 뛰므로 움직인 만큼만 더한다.
    if (notification is ScrollUpdateNotification &&
        notification.metrics.axis == Axis.vertical) {
      _scrollOffset.value += notification.scrollDelta ?? 0;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final isDark = baseTheme.brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: _settingsListenable,
      builder: (context, child) {
        final enabled = auroraBgEnabled.value;
        final peek = enabled && auroraPeekCards.value;
        final intensity = auroraBgIntensity.value.clamp(0.3, 1.6);
        final accent = effectiveAuroraAccent(themeColor.value, isDark);
        final tint = auroraWeatherTint(
          currentWeatherNotifier.value,
          accent,
          isDark,
        );

        // 늘 Theme으로 감싼다. 켰을 때만 감싸면 본문이 새로 만들어져 보던 자리를 잃는다.
        final themedChild = Theme(
          data: peek
              ? baseTheme.copyWith(
                  cardColor: KnueTokens.cardSurface(isDark, peek: true),
                )
              : baseTheme,
          child: child!,
        );

        return AuroraScope(
          peekCards: peek,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: enabled
                ? (e) => _spawnBloom(e.localPosition, isMove: false)
                : null,
            onPointerMove: enabled
                ? (e) => _spawnBloom(e.localPosition, isMove: true)
                : null,
            child: NotificationListener<ScrollNotification>(
              onNotification: enabled ? _onScrollNotification : null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (enabled)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _bloomController,
                              _scrollOffset,
                            ]),
                            builder: (context, _) => CustomPaint(
                              painter: _AuroraBleedPainter(
                                accent: accent,
                                weatherTint: tint,
                                isDark: isDark,
                                intensity: intensity,
                                scrollOffset: _scrollOffset.value,
                                blooms: _blooms,
                                pointerPos: _pointerPos,
                                lastPointerAt: _lastPointerAt,
                                bloomDurationMs: _bloomDurationMs,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  themedChild,
                ],
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _AuroraBleedPainter extends CustomPainter {
  final Color accent;
  final Color weatherTint;
  final bool isDark;
  final double intensity;
  final double scrollOffset;
  final List<_AuroraBloom> blooms;
  final Offset? pointerPos;
  final DateTime? lastPointerAt;
  final int bloomDurationMs;

  _AuroraBleedPainter({
    required this.accent,
    required this.weatherTint,
    required this.isDark,
    required this.intensity,
    required this.scrollOffset,
    required this.blooms,
    required this.pointerPos,
    required this.lastPointerAt,
    required this.bloomDurationMs,
  });

  /// 본문은 머리글 밑에서 시작하지만, 둥근 머리글 모서리 뒤까지 칠한다.
  Rect _area(Size size) => Rect.fromLTRB(
    0,
    -KnueTokens.headerRadius.bottomLeft.y,
    size.width,
    size.height,
  );

  void _drawRadialBlob(
    Canvas canvas,
    Size size, {
    required Offset center,
    required double radius,
    required Color color,
    required double alpha,
  }) {
    final a = alpha.clamp(0.0, 0.65);
    if (a <= 0.005 || radius <= 1.0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: a),
          color.withValues(alpha: (a * 0.42).clamp(0.0, 0.40)),
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // 불빛마다 제 크기만 칠하고 밖으로 나가는 것은 여기서 자른다.
    canvas.clipRect(_area(size));
    final w = size.width;
    final h = size.height;
    final scrollShift = scrollOffset * 0.26;
    final orbit = scrollOffset * 0.006;

    // 1. 상단 헤더 컬러가 본문으로 끊기지 않고 흘러내리는 미세 워시
    final topWashRect = Rect.fromLTWH(0, 0, w, h * 0.42);
    final topWash = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accent.withValues(
            alpha: ((isDark ? 0.16 : 0.10) * intensity).clamp(0.0, 0.35),
          ),
          accent.withValues(alpha: 0.0),
        ],
      ).createShader(topWashRect);
    canvas.drawRect(_area(Size(w, h * 0.42)), topWash);

    // 2. 스크롤 패럴랙스 + 완만한 궤도 유영 오로라 광원 3개
    final blended = Color.lerp(accent, weatherTint, 0.55) ?? accent;
    _drawRadialBlob(
      canvas,
      size,
      center: Offset(
        w * 0.22 + math.sin(orbit) * 28,
        h * 0.26 - auroraSway(scrollShift, 130) + math.cos(orbit * 0.85) * 18,
      ),
      radius: w * 0.66,
      color: accent,
      alpha: (isDark ? 0.28 : 0.18) * intensity,
    );
    _drawRadialBlob(
      canvas,
      size,
      center: Offset(
        w * 0.84 + math.cos(orbit * 0.9) * 24,
        h * 0.56 + auroraSway(scrollShift * 0.3, 90) - 45 + math.sin(orbit * 0.7) * 22,
      ),
      radius: w * 0.60,
      color: weatherTint,
      alpha: (isDark ? 0.24 : 0.16) * intensity,
    );
    _drawRadialBlob(
      canvas,
      size,
      center: Offset(
        w * 0.42 + math.sin(orbit * 0.75 + 2.0) * 32,
        h * 0.86 + math.cos(orbit * 0.8 + 1.0) * 18,
      ),
      radius: w * 0.56,
      color: blended,
      alpha: (isDark ? 0.20 : 0.13) * intensity,
    );

    final now = DateTime.now();

    // 3. 터치·드래그 포인터 광원 헤일로
    if (pointerPos != null && lastPointerAt != null) {
      final pAge =
          now.difference(lastPointerAt!).inMilliseconds / bloomDurationMs;
      if (pAge >= 0 && pAge < 1.0) {
        _drawRadialBlob(
          canvas,
          size,
          center: pointerPos!,
          radius: 130,
          color: weatherTint,
          alpha: (1.0 - pAge) * (isDark ? 0.24 : 0.20) * intensity,
        );
      }
    }

    // 4. 탭/드래그 라이트 블룸 파문
    for (final b in blooms) {
      final age = now.difference(b.createdAt).inMilliseconds / bloomDurationMs;
      if (age < 0 || age >= 1.0) continue;
      final radius = 18.0 + age * 195.0;
      final a = ((1.0 - age) * (isDark ? 0.36 : 0.28) * intensity).clamp(
        0.0,
        0.55,
      );
      if (a <= 0.005) continue;
      final rect = Rect.fromCircle(center: b.position, radius: radius);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: a),
            weatherTint.withValues(alpha: a * 0.55),
            weatherTint.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect);
      canvas.drawRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraBleedPainter oldDelegate) => true;
}

