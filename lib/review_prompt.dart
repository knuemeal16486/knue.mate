import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 스토어 리뷰 요청(시스템 리뷰 창만). 보상·유도 문구는 넣지 않는다 — 양 스토어
/// 정책 위반이다. 평생 한 번만 묻는다(실제로 창을 띄울지는 OS가 정한다).
///
/// 조건: 1.7.0 이상, 첫 실행 아님, 식단을 본 날이 서로 다른 날로 3일 이상.
/// 기록은 기기에만 둔다(Firestore에 쓰지 않는다). 설정 초기화에도 지워지지
/// 않는다(`kSettingKeys`에 넣지 않았다).
class ReviewPrompt {
  ReviewPrompt._();

  static const _launchCountKey = 'review_launch_count';
  static const _mealDaysKey = 'review_meal_days';
  static const _askedKey = 'review_asked';

  /// 이번 실행이 이 기기의 첫 실행인지([recordLaunch]가 정한다).
  static bool _firstLaunch = true;
  static bool _busy = false;

  /// 앱이 켜질 때 한 번.
  static Future<void> recordLaunch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final count = (prefs.getInt(_launchCountKey) ?? 0) + 1;
      _firstLaunch = count <= 1;
      // 숫자 자체는 쓰지 않으니 2에서 멈춘다(매번 늘릴 필요 없음).
      if (count <= 2) await prefs.setInt(_launchCountKey, count);
    } catch (e) {
      debugPrint('ReviewPrompt: 실행 기록 실패: $e');
    }
  }

  /// 식단 탭에 식단이 그려졌다. 오늘을 적고, 조건이 맞으면 리뷰 창을 한 번 띄운다.
  static Future<void> onMealViewed(DateTime now) async {
    if (_busy) return;
    _busy = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) ?? false) return;
      final days = addViewDay(prefs.getStringList(_mealDaysKey) ?? const [], now);
      await prefs.setStringList(_mealDaysKey, days);
      final version = (await PackageInfo.fromPlatform()).version;
      if (!shouldAskForReview(
        appVersion: version,
        firstLaunch: _firstLaunch,
        mealViewDays: days.length,
        alreadyAsked: false,
      )) {
        return;
      }
      await prefs.setBool(_askedKey, true);
      final review = InAppReview.instance;
      if (await review.isAvailable()) await review.requestReview();
    } catch (e) {
      debugPrint('ReviewPrompt: 리뷰 요청 건너뜀: $e');
    } finally {
      _busy = false;
    }
  }
}

/// 식단을 본 날 목록에 [now]의 날짜를 더한다. 같은 날은 한 번, 최근 7개만 남긴다.
/// 순수 함수 — 테스트 대상.
List<String> addViewDay(List<String> days, DateTime now) {
  final today =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  if (days.contains(today)) return days;
  final next = [...days, today];
  return next.length > 7 ? next.sublist(next.length - 7) : next;
}

/// 리뷰를 물어볼지. 순수 함수 — 테스트 대상.
bool shouldAskForReview({
  required String appVersion,
  required bool firstLaunch,
  required int mealViewDays,
  required bool alreadyAsked,
}) =>
    !alreadyAsked &&
    !firstLaunch &&
    mealViewDays >= 3 &&
    isVersionAtLeast(appVersion, '1.7.0');

/// "1.7.0" 꼴 버전 비교. 읽을 수 없으면 false. 순수 함수 — 테스트 대상.
bool isVersionAtLeast(String version, String minimum) {
  List<int>? parse(String v) {
    final parts = v.split('+').first.split('.');
    final nums = parts.map(int.tryParse).toList();
    if (nums.isEmpty || nums.contains(null)) return null;
    return [for (var i = 0; i < 3; i++) i < nums.length ? nums[i]! : 0];
  }

  final a = parse(version.trim()), b = parse(minimum);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return true;
}
