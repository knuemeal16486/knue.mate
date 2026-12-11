import Flutter
import UIKit
import flutter_local_notifications // [추가 1]
import workmanager_apple // [수정]
import google_mobile_ads
import AppTrackingTransparency

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // [추가 2] 포그라운드에서도 알림 배너 표시 설정
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { (registry) in
        GeneratedPluginRegistrant.register(with: registry)
    }

    // 워크매니저 플러그인 등록
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
        GeneratedPluginRegistrant.register(with: registry)
    }

    // [추가] BGTaskScheduler에 Info.plist에 등록한 식별자를 사용하도록 등록 (이 코드가 없으면 앱이 강제종료됨)
    //
    // 주의: 같은 식별자로 BGTaskScheduler.register()를 두 번 부르면 즉시 SIGABRT로
    // 크래시한다 — 실제 프로덕션 크래시 리포트(1.4.0/42)로 확인됨. Workmanager().
    // registerPeriodicTask()는 workmanager_apple 내부에서 BGAppRefreshTaskRequest를
    // submit하므로(registerBGProcessingTask가 다루는 BGProcessingTask 타입이 아님),
    // 식별자당 registerPeriodicTask(withIdentifier:frequency:)만 한 번씩 불러야 한다.
    WorkmanagerPlugin.registerPeriodicTask(withIdentifier: "meal_widget_update_task", frequency: NSNumber(value: 6 * 60 * 60))
    WorkmanagerPlugin.registerPeriodicTask(withIdentifier: "widget_update", frequency: NSNumber(value: 6 * 60 * 60))
    WorkmanagerPlugin.registerPeriodicTask(withIdentifier: "knue_club_event_check_task", frequency: NSNumber(value: 2 * 60 * 60))
    // 1시간(lib/keyword_alert_service.dart의 kNoticeCheckInterval과 같게). 학교가 아니라 수집 파일을 본다.
    WorkmanagerPlugin.registerPeriodicTask(withIdentifier: "knue_notice_check_task", frequency: NSNumber(value: 60 * 60))

    // [추가 3] iOS 10 이상에서 알림 센터 대리자 설정 (필요시)
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// UIScene 라이프사이클(iOS 27.2 / iPhone Duo 필수) 대응:
  /// 암묵적 FlutterEngine 초기화 시점에 플러그인·네이티브 광고 팩토리·ATT 채널을 등록한다.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    // GeneratedPluginRegistrant.register(with:)가 먼저 돌아야 FLTGoogleMobileAdsPlugin
    // 인스턴스가 registry에 publish된다. registerNativeAdFactory는 그 인스턴스를
    // valuePublishedByPlugin:으로 찾으므로 반드시 register(with:) → registerNativeAdFactory 순서를 지킨다.
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // 스폰서(Firestore sponsors 컬렉션)가 없을 때 대체로 보여줄 네이티브 광고 팩토리.
    // Dart 쪽 lib/ad_service.dart의 NativeAd(factoryId: ...)와 짝이다 —
    // 전체 크기(홈 탭)와 압축형(식단·버스·설정 탭) 둘 다 등록한다.
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
      engineBridge.pluginRegistry,
      factoryId: "listTile",
      nativeAdFactory: NativeAdFactoryImpl(isCompact: false)
    )
    FLTGoogleMobileAdsPlugin.registerNativeAdFactory(
      engineBridge.pluginRegistry,
      factoryId: "listTile_compact",
      nativeAdFactory: NativeAdFactoryImpl(isCompact: true)
    )

    // 앱 추적 투명성(ATT) 권한 요청 브릿지. Info.plist의
    // NSUserTrackingUsageDescription과 짝 — Dart lib/att_service.dart가
    // "requestTrackingAuthorization"을 호출하면 시스템 팝업을 띄운다.
    let attChannel = FlutterMethodChannel(
      name: "com.knue.knuemate/att",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    attChannel.setMethodCallHandler { call, result in
      guard call.method == "requestTrackingAuthorization" else {
        result(FlutterMethodNotImplemented)
        return
      }
      if #available(iOS 14, *) {
        ATTrackingManager.requestTrackingAuthorization { status in
          DispatchQueue.main.async {
            result(status.rawValue)
          }
        }
      } else {
        result(-1)
      }
    }
  }
}
