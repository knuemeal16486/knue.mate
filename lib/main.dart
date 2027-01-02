import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'ad_service.dart';
import 'admin_auth_service.dart';
import 'analytics.dart';
import 'anniversary.dart';
import 'app_check_status.dart';
import 'review_prompt.dart';
import 'att_service.dart';
import 'interstitial_ad_service.dart';
import 'constants.dart';
import 'day_watch.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'meal_alarm_plan.dart';
import 'meal_favorites.dart';
import 'building_data.dart';
import 'package:workmanager/workmanager.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'features/guide/guide_tour_host.dart';
import 'features/splash/season_splash.dart';
import 'firebase_options.dart';
import 'root_screen.dart';
import 'ui_utils.dart';
import 'keyword_alert_service.dart';
import 'club_event_alert_service.dart';
import 'notice_feed.dart';
import 'home_widgets.dart';
import 'meal_widget.dart' show pushMealWidgetWeek;
import 'package:url_launcher/url_launcher.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint("Handling a background message: ${message.messageId}");
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      // 백그라운드 작업도 공용 캐시(daily_meals 등)에 쓰므로 로그인이 필요하다.
      // 로그인 상태는 기기에 저장돼 있어 보통은 그대로 복원된다.
      // 관리자 권한은 화면에서만 쓴다 — 여기서 확인하면 실행마다 읽기 1건이 든다.
      await _activateAppCheck();
      await AdminAuthService.ensureSignedIn();
      await PreferencesService.loadSettings();
      if (task == kNoticeCheckTask) {
        await KeywordAlertService.checkAndNotify();
      } else if (task == kClubEventCheckTask) {
        await ClubEventAlertService.checkAndNotify();
      } else {
        // 위젯 설정의 식당으로 받고, 캐시로 끝나도 위젯을 다시 쓴다.
        await fillUpcomingMeals(widgetSource.value);
        await refreshMealWidgetNow();
        await _replanMealAlerts();
      }
    } catch (e) {
      debugPrint("Workmanager error: $e");
    }
    return Future.value(true);
  });
}

class StartupErrorApp extends StatelessWidget {
  final Object error;
  final StackTrace stackTrace;
  const StartupErrorApp(this.error, this.stackTrace, {super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // 이 화면은 앱 테마가 만들어지기 전에 뜨므로 폰트를 직접 지정해야 한다.
      // 안 그러면 여기만 기본(Roboto) 글씨로 나온다.
      theme: ThemeData(
        useMaterial3: true,
        textTheme: GoogleFonts.notoSansKrTextTheme(
          ThemeData(brightness: Brightness.light).textTheme,
        ),
      ),
      home: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 48),
                const SizedBox(height: 16),
                const Text(
                  "앱 초기화 오류",
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "문제가 발생하여 앱을 시작할 수 없습니다.\n아래 내용을 개발자에게 전달해 주세요.",
                  style: TextStyle(color: Colors.grey[700]),
                ),
                const Divider(height: 32),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    "$error\n\n$stackTrace",
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 화면 한 조각이 깨졌을 때 그 자리에 보이는 것. 앱 전체 오류 화면을 끼워 넣지 않는다.
Widget brokenPart(FlutterErrorDetails details) {
  // 맨 바깥이 Container 같은 조립 위젯이면 안 된다. 상자를 못 받는 자리(목록 바로 밑 칸)에서
  // 이것도 깨지고, 깨진 자리에 또 이것을 그리기를 끝없이 되풀이해 앱이 멎는다.
  return ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 120),
    child: Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
      child: Text(
        kDebugMode ? '${details.exception}' : '이 부분을 표시하지 못했어요',
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: Colors.grey),
      ),
    ),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DayWatch.start();

  ErrorWidget.builder = brokenPart;

  try {
    // 1. 필수 로컬 데이터만 빠르게 로드(수십 ms)한 뒤 즉시 MyApp으로 진입한다.
    //    네트워크/Firebase/AdMob/권한 요청은 홈 화면 진입을 막지 않도록
    //    백그라운드로 옮겨 콜드 스타트 체감 시간(TTI)을 대폭 단축한다.
    try {
      await Future.wait([
        initializeDateFormatting('ko_KR', null).catchError((e) {
          debugPrint("DateFormatting warning: $e");
        }),
        dotenv.load(fileName: ".env").catchError((e) {
          debugPrint("dotenv load warning: $e");
        }),
        loadBuildingData().catchError((e) {
          debugPrint("loadBuildingData warning: $e");
        }),
        PreferencesService.loadSettings().catchError((e) {
          debugPrint("loadSettings warning: $e");
        }),
        loadAppVersion().catchError((e) {
          debugPrint("loadAppVersion warning: $e");
        }),
        NoticeFeedSettings.loadCached().catchError((e) {
          debugPrint("NoticeFeedSettings warning: $e");
        }),
        AnniversarySettings.loadCached(),
        ReviewPrompt.recordLaunch(),
      ]).timeout(
        const Duration(milliseconds: 900),
        onTimeout: () {
          debugPrint("로컬 데이터 로드 타임아웃(900ms 초과) - 즉시 메인 화면 진입");
          return [];
        },
      );
    } catch (e) {
      debugPrint("로컬 데이터 로드 예외: $e");
    }

    runApp(const MyApp());

    // 2. Firebase·네이티브 플러그인·백그라운드 작업은 첫 프레임 이후 비동기 초기화
    unawaited(_initializeServicesInBackground());
  } catch (e, stackTrace) {
    debugPrint("Native/Fatal Init Error: $e\n$stackTrace");
    runApp(StartupErrorApp(e, stackTrace));
  }
}

/// 첫 화면 진입을 막지 않고 Firebase·위젯·알림·광고·Workmanager를 순차/병렬 초기화한다.
Future<void> _initializeServicesInBackground() async {
  // 공용 설정(공지 수집 파일) 최신값 및 사용 통계는 Firebase 준비 뒤 갱신.
  final firebase = _initializeFirebase().whenComplete(() {
    unawaited(NoticeFeedSettings.refresh());
    unawaited(AnniversarySettings.refresh());
    unawaited(AppAnalytics.initialize());
  });
  try {
    await firebase.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        debugPrint("Firebase 초기화 타임아웃 - 계속 진행");
      },
    );
  } catch (e) {
    debugPrint("Firebase 초기화 예외: $e");
  }

  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    unawaited(
      Future.wait([
        _initializeHomeWidget().timeout(
          const Duration(seconds: 2),
          onTimeout: () => debugPrint("HomeWidget init 타임아웃"),
        ),
        // 꺼진 앱을 공지 알림으로 열었으면 그 글을 연다.
        NotificationService()
            .init()
            .then((_) => NotificationService().openLaunchNotice())
            .then((_) {
              // 식단 캐시가 바뀔 때마다 좋아하는 메뉴 알림을 다시 짠다.
              final refreshMealAlerts = oneAtATime(() async {
                await rescheduleFavoriteAlerts();
                await _rescheduleMealAlarmsIfOn();
              });

              MealCache.revision.addListener(refreshMealAlerts);
              DayWatch.today.addListener(refreshMealAlerts);
              DayWatch.today.addListener(loadFavoriteMeals);
              unawaited(firebase.then((_) => loadFavoriteMeals()));
              return refreshMealAlerts();
            })
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () => debugPrint("NotificationService init 타임아웃"),
            ),
        () async {
          try {
            await AttService.requestIfNeeded().timeout(
              const Duration(seconds: 2),
              onTimeout: () => debugPrint("AttService request 타임아웃"),
            );
            await AdService.initialize().timeout(
              const Duration(seconds: 3),
              onTimeout: () => debugPrint("AdService init 타임아웃"),
            );
            InterstitialAdService.preload();
          } catch (e) {
            debugPrint("AdService 초기화 에러: $e");
          }
        }(),
      ]).catchError((Object e) {
        debugPrint("플러그인 초기화 에러: $e");
        return <void>[];
      }),
    );

    unawaited(() async {
      try {
        await Workmanager().initialize(callbackDispatcher);
        await Workmanager().registerPeriodicTask(
          "meal_widget_update_task",
          "widget_update",
          // 끼니는 위젯이 스스로 넘긴다. 여기서는 새 식단만 받으면 된다.
          // iOS는 AppDelegate.swift에도 같은 값이 있다.
          frequency: const Duration(hours: 6),
          constraints: Constraints(networkType: NetworkType.connected),
          // 기본값(keep)이면 이미 등록된 기기는 옛 15분 간격을 그대로 쓴다.
          existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        );
        await KeywordAlertService.syncRegistration();
        await ClubEventAlertService.syncRegistration();
      } catch (e) {
        debugPrint("Workmanager 설정 에러: $e");
      }
    }());
  }
}

/// App Check(진짜 앱에서 온 요청인지 확인). 릴리스 빌드에서만 켠다 — 스토어
/// 서명이 아닌 개발 빌드는 토큰을 받지 못해 요청이 늦어진다.
Future<void> _activateAppCheck() async {
  if (!kAppCheckEnabled) return;
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleDeviceCheckProvider(),
    );
  } catch (e) {
    appCheckActivateError = '$e';
    debugPrint("App Check 켜기 실패: $e");
  }
}

/// 잡히지 않은 오류를 Crashlytics로 보낸다(앱이 죽는 네이티브 오류는 플러그인이 알아서 보낸다).
/// 개발 빌드는 보내지 않는다. 화면 오류는 앱이 죽은 게 아니므로 치명적(fatal)으로 세지 않는다.
void _initCrashlytics() {
  if (kIsWeb || Firebase.apps.isEmpty) return;
  try {
    final crashlytics = FirebaseCrashlytics.instance;
    unawaited(crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode));
    FlutterError.onError = crashlytics.recordFlutterError;
    PlatformDispatcher.instance.onError = (error, stack) {
      crashlytics.recordError(error, stack);
      return true;
    };
  } catch (e) {
    debugPrint("Crashlytics 켜기 실패: $e");
  }
}

Future<void> _initializeFirebase() async {
  try {
    // 시간을 여기서 끊지 않는다(부르는 쪽이 4초만 기다린다). 끊으면 느린 폰에서
    // 로그인·App Check·오류 기록이 그 실행 내내 빠진다.
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    _initCrashlytics();
    await _activateAppCheck();
    // 익명 로그인. Firestore 쓰기 규칙이 로그인을 요구하므로 제보·별점 같은
    // 기본 기능보다 먼저 끝나 있어야 한다. 실패해도 읽기는 되므로 앱은 뜬다.
    await AdminAuthService.initialize().timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        debugPrint("AdminAuthService.initialize 타임아웃");
      },
    );
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
      await _setupFirebaseMessaging().timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          debugPrint("_setupFirebaseMessaging 타임아웃");
        },
      );
    }
  } catch (e) {
    debugPrint("Firebase init error: $e");
  }
}

Future<void> _setupFirebaseMessaging() async {
  try {
    final messaging = FirebaseMessaging.instance;
    NotificationSettings settings;
    try {
      // 첫 부팅 직후 맥락 없는 OS 권한 팝업을 띄우지 않도록, 현재 권한 상태만
      // 먼저 조회한다(권한 요청은 사용자가 알림을 켤 때 맥락에 맞게 수행).
      settings = await messaging.getNotificationSettings().timeout(
        const Duration(seconds: 2),
      );
    } catch (e) {
      debugPrint("Firebase Messaging getNotificationSettings error: $e");
      return;
    }

    if (settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional) {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        try {
          final apnsToken = await messaging.getAPNSToken().timeout(
            const Duration(seconds: 2),
            onTimeout: () => null,
          );
          if (apnsToken == null) {
            debugPrint("APNS Token not yet available. FCM token might fail.");
            return;
          }
        } catch (e) {
          debugPrint("APNS Token fetch error: $e");
          return;
        }
      }

      try {
        final fcmToken = await messaging.getToken().timeout(
          const Duration(seconds: 2),
          onTimeout: () => null,
        );
        if (fcmToken != null) {
          final displayToken = fcmToken.length > 20
              ? fcmToken.substring(0, 20)
              : fcmToken;
          debugPrint("FCM Token: $displayToken...");
        }
      } on PlatformException catch (e) {
        debugPrint("FCM Token fetch PlatformException (Denied/Disabled): $e");
      } catch (e) {
        debugPrint("FCM Token fetch error: $e");
      }

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        if (message.notification != null) {
          NotificationService().showNotification(
            message.notification.hashCode,
            message.notification!.title ?? '알림',
            message.notification!.body ?? '',
          );
        }
      });
    } else {
      debugPrint(
        "FCM 알림 권한 없음 (status: ${settings.authorizationStatus}). 포그라운드 알림 비활성화.",
      );
    }
  } catch (e) {
    debugPrint("Firebase messaging setup error: $e");
  }
}

/// 위젯을 눌러 앱이 열렸을 때 이동할 탭.
///
/// 앱이 **꺼져 있다가** 위젯으로 열리는 경우, 이 값이 정해지는 시점이
/// RootNavigationScreen이 만들어지기 전이라 그 자리에서 탭을 바꿀 수 없다.
/// 그래서 여기 담아 두고, 첫 화면이 준비되면 그때 꺼내 쓴다.
AppTab? pendingWidgetTab;

void _handleWidgetUri(Uri? uri) {
  // iOS 공지 위젯 줄: 탭을 옮기지 않고 그 글만 브라우저로 연다.
  final link = noticeLinkFromWidgetUri(uri);
  if (link != null) {
    unawaited(
      launchUrl(
        Uri.parse(link),
        mode: LaunchMode.externalApplication,
      ).catchError((Object e) {
        debugPrint('위젯 공지 링크 열기 실패: $e');
        return false;
      }),
    );
    return;
  }
  final tab = widgetTabForUri(uri);
  if (tab == null) return;
  // 이미 떠 있는 앱이면 바로 옮기고, 아직이면 첫 화면이 가져가게 남겨 둔다.
  if (!RootNavigationScreen.switchTab(tab)) {
    pendingWidgetTab = tab;
  }
}

Future<void> _initializeHomeWidget() async {
  try {
    debugPrint("HomeWidget 초기화 시도...");
    await HomeWidget.setAppGroupId(kAppGroupId);
    unawaited(pushBusWidgetTimetable());
    unawaited(pushMealWidgetWeek());
    unawaited(pushNoticeWidget());
    // 위젯 머리글 색은 앱 테마 색을 따른다(무지개 모드의 날마다 바뀌는 색 포함).
    unawaited(pushWidgetAccent(themeColor.value));
    themeColor.addListener(() => unawaited(pushWidgetAccent(themeColor.value)));
    // 앱이 꺼져 있다가 위젯 탭으로 열린 경우.
    _handleWidgetUri(await HomeWidget.initiallyLaunchedFromHomeWidget());
    // 앱이 백그라운드에 있다가 위젯 탭으로 돌아온 경우.
    HomeWidget.widgetClicked.listen(_handleWidgetUri);
  } catch (e) {
    debugPrint("HomeWidget 초기화 건너뜀 (플랫폼 제약 가능성): $e");
  }
}

/// [TextTheme.apply]의 letterSpacingDelta는 모든 스타일에 letterSpacing이
/// 지정돼 있어야만 쓸 수 있다(null이면 assert 실패 → 앱 전체가 ErrorWidget으로
/// 대체된다). 웹 빌드의 타이포그래피는 일부 스타일의 letterSpacing이 null이라
/// 그대로 쓰면 시작하자마자 깨진다. null은 0으로 보고 델타를 직접 더한다.
TextTheme _applyLetterSpacingDelta(TextTheme base, double delta) {
  TextStyle? tighten(TextStyle? style) =>
      style?.copyWith(letterSpacing: (style.letterSpacing ?? 0) + delta);
  return base.copyWith(
    displayLarge: tighten(base.displayLarge),
    displayMedium: tighten(base.displayMedium),
    displaySmall: tighten(base.displaySmall),
    headlineLarge: tighten(base.headlineLarge),
    headlineMedium: tighten(base.headlineMedium),
    headlineSmall: tighten(base.headlineSmall),
    titleLarge: tighten(base.titleLarge),
    titleMedium: tighten(base.titleMedium),
    titleSmall: tighten(base.titleSmall),
    bodyLarge: tighten(base.bodyLarge),
    bodyMedium: tighten(base.bodyMedium),
    bodySmall: tighten(base.bodySmall),
    labelLarge: tighten(base.labelLarge),
    labelMedium: tighten(base.labelMedium),
    labelSmall: tighten(base.labelSmall),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 앱을 켜 둔 채 자정을 넘겼을 수 있으므로, 돌아올 때마다 오늘의 색을
    // 다시 확인한다. 무지개 모드가 꺼져 있으면 아무 일도 하지 않는다.
    if (state == AppLifecycleState.resumed) {
      PreferencesService.refreshRainbowColorIfNeeded();
    }
  }

  /// 톺아보기를 해보는 중이면 뒤로가기는 화면이 아니라 그것부터 끝낸다.
  @override
  Future<bool> didPopRoute() async =>
      GuideTourHost.hostKey.currentState?.stop() ?? false;

  /// 팝업(다이얼로그·바텀시트) 공통 모양.
  ///
  /// 화면마다 손으로 만든 팝업이 제각각이라 모서리 반경·배경색·버튼 모양이
  /// 다 달랐다. 여기서 한 번 정해두면 기본 AlertDialog/showModalBottomSheet를
  /// 쓰는 곳은 호출부를 안 고쳐도 같은 모양으로 맞춰진다.
  DialogThemeData _dialogTheme(bool isDark) => DialogThemeData(
    backgroundColor: KnueTokens.surface(isDark),
    surfaceTintColor: Colors.transparent,
    elevation: 12,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    titleTextStyle: GoogleFonts.notoSansKr(
      fontSize: 17,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
      color: isDark ? Colors.white : Colors.black87,
    ),
    contentTextStyle: GoogleFonts.notoSansKr(
      fontSize: 13.5,
      height: 1.5,
      letterSpacing: -0.2,
      color: isDark ? Colors.white70 : Colors.black87,
    ),
  );

  BottomSheetThemeData _bottomSheetTheme(bool isDark) => BottomSheetThemeData(
    backgroundColor: KnueTokens.surface(isDark),
    surfaceTintColor: Colors.transparent,
    elevation: 12,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    showDragHandle: true,
    dragHandleColor: isDark ? Colors.white24 : Colors.black26,
  );

  /// 팝업 하단 버튼. 기본 TextButton은 글씨가 얇고 터치 영역이 들쭉날쭉해서
  /// "취소/확인"이 본문보다 눈에 덜 들어왔다. 밝은/검정 테마색에서도 대비를 보정한다.
  TextButtonThemeData _textButtonTheme(Color seed, bool isDark) =>
      TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: KnueTokens.accentForeground(seed, isDark),
          textStyle: GoogleFonts.notoSansKr(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, child) {
        return ValueListenableBuilder<Color>(
          valueListenable: themeColor,
          builder: (context, color, child) {
            final onBrand = KnueTokens.onAccent(color);
            final appBarTitleStyle = KnueTokens.appBarTitleStyle(color);
            return MaterialApp(
              title: 'KNUE Mate',
              debugShowCheckedModeBanner: false,
              // 앱 글은 전부 한국어다. 폰 언어와 상관없이 날짜·시간 창도 한국어로 맞춘다.
              locale: const Locale('ko'),
              supportedLocales: const [Locale('ko')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.light,
                primaryColor: color,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: color,
                  primary: color,
                  onPrimary: onBrand,
                  secondary: color.withValues(alpha: 0.8),
                  brightness: Brightness.light,
                  surface: KnueTokens.surfaceLight,
                ),
                textTheme: _applyLetterSpacingDelta(
                  GoogleFonts.notoSansKrTextTheme(
                    ThemeData(brightness: Brightness.light).textTheme,
                  ),
                  -0.4,
                ),
                scaffoldBackgroundColor: KnueTokens.bgLight,
                cardColor: KnueTokens.surfaceLight,
                cardTheme: CardThemeData(
                  elevation: 0,
                  shadowColor: Colors.black.withValues(alpha: 0.04),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
                  ),
                  color: KnueTokens.surfaceLight,
                  surfaceTintColor: Colors.transparent,
                ),
                appBarTheme: AppBarTheme(
                  backgroundColor: color,
                  foregroundColor: onBrand,
                  iconTheme: IconThemeData(color: onBrand, size: 22),
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  // iOS는 AppBar 제목을 가운데로 보내는 게 기본이라, 화면마다
                  // 따로 끄던 것을 여기서 한 번에 끈다(안 끈 화면이 8개 있었다).
                  centerTitle: false,
                  titleSpacing: 16,
                  titleTextStyle: appBarTitleStyle,
                ),
                dialogTheme: _dialogTheme(false),
                bottomSheetTheme: _bottomSheetTheme(false),
                textButtonTheme: _textButtonTheme(color, false),
              ),
              darkTheme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.dark,
                primaryColor: color,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: color,
                  primary: color,
                  onPrimary: onBrand,
                  secondary: color.withValues(alpha: 0.8),
                  brightness: Brightness.dark,
                  surface: KnueTokens.surfaceDark,
                ),
                textTheme: _applyLetterSpacingDelta(
                  GoogleFonts.notoSansKrTextTheme(
                    ThemeData(brightness: Brightness.dark).textTheme,
                  ),
                  -0.4,
                ),
                scaffoldBackgroundColor: KnueTokens.bgDark,
                cardColor: KnueTokens.surfaceDark,
                cardTheme: CardThemeData(
                  elevation: 0,
                  shadowColor: Colors.black.withValues(alpha: 0.25),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
                  ),
                  color: KnueTokens.surfaceDark,
                  surfaceTintColor: Colors.transparent,
                ),
                appBarTheme: AppBarTheme(
                  backgroundColor: color,
                  foregroundColor: onBrand,
                  iconTheme: IconThemeData(color: onBrand, size: 22),
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  centerTitle: false,
                  titleSpacing: 16,
                  titleTextStyle: appBarTitleStyle,
                ),
                dialogTheme: _dialogTheme(true),
                bottomSheetTheme: _bottomSheetTheme(true),
                textButtonTheme: _textButtonTheme(color, true),
              ),
              themeMode: mode,
              // 홈 화면은 밑에서 먼저 뜨고, 그 위에 계절 로고가 한 번 써진 뒤 걷힌다.
              builder: (context, child) => SeasonSplash(
                child: GuideTourHost(
                  key: GuideTourHost.hostKey,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
              home: RootNavigationScreen(key: RootNavigationScreen.navKey),
            );
          },
        );
      },
    );
  }
}

/// 백그라운드에서 식단 알림을 이어 짠다. 알림은 받아 둔 7일치만 예약하므로,
/// 앱을 일주일 안 열면 여기서 새로 짜지 않는 한 끊긴다.
Future<void> _replanMealAlerts() async {
  final prefs = await SharedPreferences.getInstance();
  final mealOn = prefs.getBool('alarm_enabled') ?? false;
  final hasFavorites = (await MealFavorites.load()).isNotEmpty;
  if (!mealOn && !hasFavorites) return;
  final source = defaultSourceNotifier.value;
  if (source != widgetSource.value) {
    // 위젯과 다른 식당이면 그 식단도 받아 둔다(메뉴가 있으면 요청하지 않는다).
    await fillUpcomingMeals(source);
    await fetchMealAndWait(getWidgetTargetDate(source), source);
  }
  await loadFavoriteMeals();
  await NotificationService().init();
  await rescheduleFavoriteAlerts();
  await _rescheduleMealAlarmsIfOn();
}

/// 식단 알림을 켜 둔 기기만 식단 캐시로 다시 짠다(끄면 아무것도 안 예약한다).
Future<void> _rescheduleMealAlarmsIfOn() async {
  final prefs = await SharedPreferences.getInstance();
  if (!(prefs.getBool('alarm_enabled') ?? false)) return;
  await rescheduleMealAlarms(source: defaultSourceNotifier.value);
}
