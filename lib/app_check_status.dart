import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// App Check(진짜 앱에서 온 요청인지 확인) 상태를 관리자 메뉴에서 본다.
///
/// 강제(Enforce)를 켜기 전에 iOS 릴리스가 실제로 토큰을 받는지 확인하려고 둔다
/// (2026-12-11). 토큰 값 자체는 어디에도 보여 주지 않는다.
enum AppCheckState { off, ok, failed }

/// 이 빌드가 App Check를 켜는지. 릴리스 빌드에서만 켠다 — 스토어 서명이 아닌
/// 개발 빌드는 토큰을 못 받아 요청만 늦어진다. `--dart-define=APP_CHECK=true`로
/// 개발 빌드에서도 켤 수 있다.
const bool kAppCheckEnabled =
    bool.fromEnvironment('APP_CHECK', defaultValue: kReleaseMode) && !kIsWeb;

/// 켜다 실패했을 때의 오류 글(토큰 아님). 관리자 메뉴가 보여 준다.
String? appCheckActivateError;

/// 관리자 메뉴에 띄울 글. 순수 함수 — 테스트 대상.
String appCheckStateLabel(AppCheckState s) {
  switch (s) {
    case AppCheckState.off:
      return '꺼짐(개발 빌드)';
    case AppCheckState.ok:
      return '받음';
    case AppCheckState.failed:
      return '실패';
  }
}

/// 토큰을 실제로 받아 본다(값은 버린다).
Future<AppCheckState> checkAppCheckToken() async {
  if (!kAppCheckEnabled) return AppCheckState.off;
  try {
    final token = await FirebaseAppCheck.instance
        .getToken()
        .timeout(const Duration(seconds: 10));
    return (token != null && token.isNotEmpty)
        ? AppCheckState.ok
        : AppCheckState.failed;
  } catch (e) {
    appCheckActivateError ??= '$e';
    return AppCheckState.failed;
  }
}
