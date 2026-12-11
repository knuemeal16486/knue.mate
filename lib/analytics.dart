import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'constants.dart';

/// 사용 통계(Firebase Analytics).
///
/// 처음엔 **어느 탭을 봤는지**만 셌다 — "식단만 보고 끈다"가 감인지 숫자인지
/// 알려고 넣었다(2026-11-15). 2026-12-11에 핵심 행동 이벤트 6종을 더했다
/// (CLAUDE.md "사용 통계" 표). 이름·학번·위치·자유 입력 글은 보내지 않는다. 여기에
/// 이벤트를 더하면 스토어의 데이터 수집 고지와 개인정보처리방침도 같이 본다.
///
/// 통계는 앱 기능이 아니므로 어떤 실패도 화면으로 올라가면 안 된다 — 전부
/// 삼킨다. Firebase가 안 떠 있으면(테스트, 초기화 시간 초과) 아무 일도 안 한다.
class AppAnalytics {
  AppAnalytics._();

  static bool get _ready => Firebase.apps.isNotEmpty;

  /// 앱이 켜질 때 한 번. 개발 빌드는 세지 않는다 — 개발자 한 명이 하루에
  /// 여는 횟수가 학생 수십 명 몫이라 숫자가 흐려진다. 설정이 기기에 남으므로
  /// 같은 기기에 배포 빌드를 깔면 여기서 다시 켜진다.
  static Future<void> initialize() async {
    if (!_ready) return;
    try {
      await FirebaseAnalytics.instance
          .setAnalyticsCollectionEnabled(!kDebugMode);
    } catch (e) {
      debugPrint('Analytics 초기화 건너뜀: $e');
    }
  }

  /// 하단 탭 하나를 보기 시작했다. 탭을 눌러 옮겼을 때, 앱을 처음 켰을 때,
  /// 백그라운드에서 돌아왔을 때 부른다(돌아올 때는 탭을 누르지 않으므로
  /// 따로 안 세면 "식단 탭을 켜 둔 채 매일 다시 여는 사람"이 빠진다).
  static void logTab(AppTab tab) {
    if (!_ready) return;
    try {
      FirebaseAnalytics.instance
          .logScreenView(screenName: analyticsScreenName(tab))
          .catchError((Object e) => debugPrint('Analytics 기록 실패: $e'));
    } catch (e) {
      debugPrint('Analytics 기록 실패: $e');
    }
  }

  /// 이 실행에서 이미 센 것(세션당 1회 이벤트). 앱이 꺼지면 비워진다.
  static final Set<String> _seenThisSession = {};

  /// 식단 탭에 식단이 그려졌다. 식당·날짜마다 실행당 한 번만 센다.
  static void logMealView(MealSource source, MealType type, DateTime date) {
    if (!firstTimeThisSession(_seenThisSession, mealViewKey(source, date))) {
      return;
    }
    _log('meal_view', {
      'cafeteria': analyticsCafeteria(source),
      'meal_slot': type.stdKey,
    });
  }

  static void logBusAlarmSet(String route) =>
      _log('bus_alarm_set', {'route': route});

  /// 공지 글을 열었다. 게시판 그룹만 보낸다(글 제목·링크는 보내지 않는다).
  static void logNoticeOpen(String group) =>
      _log('notice_open', {'board_group': analyticsBoardGroup(group)});

  /// 자취방 제보 성공. [kind]는 `price`(시세) 또는 `phone`(연락처).
  static void logHousingReport(String kind) =>
      _log('housing_report_submit', {'kind': kind});

  /// 스폰서 카드가 화면에 50% 이상 1초 넘게 보였다. 스폰서마다 실행당 한 번.
  static void logSponsorImpression(String sponsorId, String placement) {
    if (!firstTimeThisSession(_seenThisSession, 'sponsor|$sponsorId')) return;
    _log('sponsor_impression', {
      'sponsor_id': sponsorId,
      'placement': placement,
    });
  }

  static void logSponsorClick(String sponsorId, String placement) =>
      _log('sponsor_click', {'sponsor_id': sponsorId, 'placement': placement});

  static void _log(String name, Map<String, Object> parameters) {
    if (!_ready) return;
    try {
      FirebaseAnalytics.instance
          .logEvent(name: name, parameters: parameters)
          .catchError((Object e) => debugPrint('Analytics 기록 실패: $e'));
    } catch (e) {
      debugPrint('Analytics 기록 실패: $e');
    }
  }
}

/// [seen]에 [key]가 처음 들어가면 true(그리고 넣는다). 세션당 1회 판정.
/// 순수 함수 — 테스트 대상.
bool firstTimeThisSession(Set<String> seen, String key) => seen.add(key);

/// `meal_view`를 세는 단위 — 식당과 날짜(시각은 무시).
String mealViewKey(MealSource source, DateTime date) =>
    'meal|${source.name}|${date.year}-${date.month}-${date.day}';

/// 통계에 찍히는 식당 값. 고정이다(바꾸면 집계가 끊긴다).
String analyticsCafeteria(MealSource source) {
  switch (source) {
    case MealSource.a:
      return 'dorm';
    case MealSource.b:
      return 'staff';
  }
}

/// 통계에 찍히는 게시판 그룹(MAIN·DEPT …를 소문자로). 비면 `unknown`.
String analyticsBoardGroup(String group) {
  final g = group.trim().toLowerCase();
  return g.isEmpty ? 'unknown' : g;
}

/// 통계에 찍히는 화면 이름. 탭의 한글 이름(`label`)은 바꿀 수 있어도 이 값은
/// 바꾸지 않는다 — 바꾸면 그날부터 다른 화면으로 집계돼 추세가 끊긴다.
String analyticsScreenName(AppTab tab) {
  switch (tab) {
    case AppTab.home:
      return 'tab_home';
    case AppTab.meal:
      return 'tab_meal';
    case AppTab.bus:
      return 'tab_bus';
    case AppTab.run:
      return 'tab_run';
    case AppTab.map:
      return 'tab_map';
    case AppTab.settings:
      return 'tab_settings';
  }
}
