import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/ad_service.dart';
import 'package:knue_mate/home_widgets.dart';
import 'package:knue_mate/club_event_alert_service.dart'
    show kClubEventCheckTask;
import 'package:knue_mate/keyword_alert_service.dart' show kNoticeCheckTask;
import 'package:knue_mate/meal_widget.dart';
import 'package:knue_mate/widget_preview.dart'
    show kWidgetOnWallpaperTransparency, kWidgetTintDark, kWidgetTintLight;

/// iOS Info.plist / AppDelegate.swift / Android MainActivity.kt / Dart 쪽에
/// 각각 따로 타이핑된 "서로 같아야 하는" 문자열 식별자들이 실제로 일치하는지
/// 검증한다.
///
/// 이 테스트가 왜 있는지: AppDelegate.swift가 BGTaskScheduler 식별자를 두
/// 함수로 중복 등록해 앱을 켤 때마다 크래시하는 버그가 실제로 배포됐었다
/// (1.4.0/42, 실기기 크래시 리포트로 확인). flutter analyze도 컴파일러도
/// "여러 파일에 흩어진 문자열 상수가 서로 맞아야 한다"는 종류의 실수는
/// 잡아주지 못한다 — 이 테스트가 그 안전망이다.
void main() {
  late String appDelegate;
  late String infoPlist;
  late String mainActivity;
  late String androidManifest;

  setUpAll(() {
    appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    infoPlist = File('ios/Runner/Info.plist').readAsStringSync();
    androidManifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    mainActivity = File(
      'android/app/src/main/kotlin/com/knue/knuemate/MainActivity.kt',
    ).readAsStringSync();
  });

  group('BGTaskScheduler 식별자 일관성', () {
    // lib/main.dart가 Workmanager().registerPeriodicTask()에 직접 리터럴로
    // 넘기는 식별자 — 상수로 뽑혀있지 않아 여기 그대로 적어둔다.
    const mealWidgetTaskId = 'meal_widget_update_task';
    const widgetUpdateTaskId = 'widget_update';

    final dartTaskIds = {
      mealWidgetTaskId,
      widgetUpdateTaskId,
      kNoticeCheckTask,
      kClubEventCheckTask,
    };

    test('AppDelegate.swift가 register()한 식별자 집합이 Dart 쪽과 정확히 같다', () {
      final registered = RegExp(
        r'registerPeriodicTask\(withIdentifier:\s*"([^"]+)"',
      ).allMatches(appDelegate).map((m) => m.group(1)!).toSet();

      expect(
        registered,
        equals(dartTaskIds),
        reason:
            'AppDelegate.swift의 registerPeriodicTask(withIdentifier:) 목록과 '
            'Dart 쪽에서 실제로 쓰는 식별자 집합이 어긋났습니다. 한쪽만 '
            '고치면 iOS에서 등록 안 된 식별자를 submit()하다 조용히 실패하거나, '
            '같은 식별자를 두 번 register()해서 앱이 시작 시 SIGABRT로 '
            '크래시할 수 있습니다.',
      );
    });

    test('Info.plist의 BGTaskSchedulerPermittedIdentifiers도 정확히 같다', () {
      final arrayMatch = RegExp(
        r'<key>BGTaskSchedulerPermittedIdentifiers</key>\s*<array>(.*?)</array>',
        dotAll: true,
      ).firstMatch(infoPlist);
      expect(arrayMatch, isNotNull, reason: 'Info.plist에서 배열을 못 찾았습니다.');

      final declared = RegExp(
        r'<string>([^<]+)</string>',
      ).allMatches(arrayMatch!.group(1)!).map((m) => m.group(1)!).toSet();

      expect(
        declared,
        equals(dartTaskIds),
        reason:
            'Info.plist에 선언 안 된 식별자를 register()하면 iOS가 그 자리에서 '
            'SIGABRT로 크래시합니다.',
      );
    });
  });

  group('AdMob 광고 단위 ID', () {
    // 콘솔에서 손으로 복사해 오는 값이라 틀려도 컴파일은 된다. 틀리면
    // 광고가 안 나가거나(수익 0) 남의 계정으로 나간다.
    //
    // 상수가 private이라 소스를 그대로 읽는다 — 이 파일이 이미 네이티브
    // 소스를 그렇게 읽고 있다.
    late String adService;
    late String interstitialService;

    setUpAll(() {
      adService = File('lib/ad_service.dart').readAsStringSync();
      interstitialService = File(
        'lib/interstitial_ad_service.dart',
      ).readAsStringSync();
    });

    String realId(String source, String name) {
      final m = RegExp("$name\\s*=\\s*'([^']*)'").firstMatch(source);
      expect(m, isNotNull, reason: '$name 상수를 못 찾았습니다.');
      return m!.group(1)!;
    }

    /// 앱 ID에서 뽑은 게시자 번호. 광고 단위도 같은 번호여야 한다.
    String publisherOf(String id) =>
        RegExp(r'ca-app-pub-(\d+)').firstMatch(id)!.group(1)!;

    test('앱 ID는 ~, 광고 단위 ID는 / 를 쓴다', () {
      // 둘을 바꿔 붙여넣는 실수가 가장 흔하다. 모양이 다르므로 잡을 수 있다.
      expect(
        RegExp(r'ca-app-pub-\d+~\d+').hasMatch(androidManifest),
        isTrue,
        reason: 'AndroidManifest.xml의 APPLICATION_ID가 앱 ID 모양이 아닙니다.',
      );
      expect(
        RegExp(r'ca-app-pub-\d+~\d+').hasMatch(infoPlist),
        isTrue,
        reason: 'Info.plist의 GADApplicationIdentifier가 앱 ID 모양이 아닙니다.',
      );

      for (final entry in {
        'ad_service._androidRealNativeId': realId(
          adService,
          '_androidRealNativeId',
        ),
        'ad_service._iosRealNativeId': realId(adService, '_iosRealNativeId'),
        'interstitial._androidRealId': realId(
          interstitialService,
          '_androidRealId',
        ),
        'interstitial._iosRealId': realId(interstitialService, '_iosRealId'),
      }.entries) {
        expect(
          RegExp(r'^ca-app-pub-\d+/\d+$').hasMatch(entry.value),
          isTrue,
          reason:
              '${entry.key}가 광고 단위 ID 모양이 아닙니다("${entry.value}"). '
              '앱 ID(~)를 잘못 붙여넣었거나 비어 있습니다 — 비어 있으면 '
              '릴리스 빌드에서 그 광고가 아예 안 나갑니다.',
        );
      }
    });

    test('광고 단위가 전부 우리 게시자 번호다', () {
      final publisher = publisherOf(
        RegExp(r'ca-app-pub-\d+~\d+').firstMatch(infoPlist)!.group(0)!,
      );
      for (final id in [
        realId(adService, '_androidRealNativeId'),
        realId(adService, '_iosRealNativeId'),
        realId(interstitialService, '_androidRealId'),
        realId(interstitialService, '_iosRealId'),
      ]) {
        expect(
          publisherOf(id),
          publisher,
          reason: '광고 단위 $id 의 게시자 번호가 앱 ID와 다릅니다.',
        );
      }
    });

    test('구글 테스트 단위를 실제 ID 자리에 두지 않았다', () {
      // 테스트 ID로 배포하면 광고는 나가는데 수익이 0이라, 한참 뒤에야 안다.
      const googleTestPublisher = '3940256099942544';
      for (final id in [
        realId(adService, '_androidRealNativeId'),
        realId(adService, '_iosRealNativeId'),
        realId(interstitialService, '_androidRealId'),
        realId(interstitialService, '_iosRealId'),
      ]) {
        expect(id.contains(googleTestPublisher), isFalse, reason: id);
      }
    });

    test('전면 광고와 네이티브 광고가 서로 다른 단위다', () {
      expect(
        {
          realId(adService, '_androidRealNativeId'),
          realId(adService, '_iosRealNativeId'),
          realId(interstitialService, '_androidRealId'),
          realId(interstitialService, '_iosRealId'),
        }.length,
        4,
        reason:
            '광고 단위 ID 네 개 중 겹치는 것이 있습니다 — 형식이 다른 단위를 '
            '같은 ID로 요청하면 노 필로 조용히 안 뜹니다.',
      );
    });
  });

  group('AdMob 네이티브 광고 팩토리 ID 일관성', () {
    final dartFactoryIds = {
      AdService.nativeAdFactoryId(false),
      AdService.nativeAdFactoryId(true),
    };

    test('iOS AppDelegate.swift의 factoryId가 Dart와 정확히 같다', () {
      final iosIds = RegExp(
        r'factoryId:\s*"([^"]+)"',
      ).allMatches(appDelegate).map((m) => m.group(1)!).toSet();

      expect(
        iosIds,
        equals(dartFactoryIds),
        reason:
            'iOS의 factoryId 문자열이 lib/ad_service.dart의 '
            'nativeAdFactoryId()와 어긋났습니다 — 어긋나면 NativeAd(...)가 '
            '그 factoryId를 못 찾아 광고가 크래시 없이 조용히 항상 안 뜹니다.',
      );
    });

    test('Android MainActivity.kt의 factoryId가 Dart와 정확히 같다', () {
      final androidIds = RegExp(
        r'private val \w+ = "([^"]+)"',
      ).allMatches(mainActivity).map((m) => m.group(1)!).toSet();

      expect(
        androidIds,
        equals(dartFactoryIds),
        reason:
            'Android의 factoryId 문자열이 lib/ad_service.dart의 '
            'nativeAdFactoryId()와 어긋났습니다.',
      );
    });
  });

  // 광고 카드는 네이티브가 그린다. 예전엔 흰색으로 굳어 있어 어두운 화면에서 혼자
  // 하얬고, 아이폰은 제목까지 흰 글자라 안 보였다(2027-01-02).
  group('광고 카드가 앱의 밝기를 따른다', () {
    String read(String path) => File(path).readAsStringSync();
    const res = 'android/app/src/main/res';

    test('Dart가 넘기는 값을 iOS·Android가 같은 이름으로 읽는다', () {
      expect(read('lib/native_ad_card.dart'), contains("customOptions: {'dark': "));
      expect(
        read('android/app/src/main/kotlin/com/knue/knuemate/NativeAdFactoryImpl.kt'),
        contains('customOptions?.get("dark")'),
      );
      expect(
        read('ios/Runner/NativeAdFactoryImpl.swift'),
        contains('customOptions?["dark"]'),
      );
    });

    test('Android 색마다 밝은 값과 어두운 값이 있다', () {
      Set<String> names(String dir) => RegExp(
        r'<color name="(\w+)"',
      ).allMatches(read('$res/$dir/colors.xml')).map((m) => m.group(1)!).toSet();

      expect(names('values-night'), names('values'));
      for (final f in [
        'layout/native_ad_layout',
        'layout/native_ad_layout_compact',
        'drawable/native_ad_card_bg',
        'drawable/native_ad_icon_bg',
        'drawable/native_ad_cta_bg',
      ]) {
        expect(
          read('$res/$f.xml'),
          isNot(contains('"#')),
          reason: '$f에 직접 적은 색은 어두운 화면에서 안 바뀐다',
        );
      }
    });
  });

  group('공지·버스 위젯 식별자·키 일관성', () {
    String read(String p) => File(p).readAsStringSync();
    const iosDir = 'ios/MealWidget';

    test('iOS 버스 위젯 kind·키가 Dart와 같고 번들에 들어 있다', () {
      final bus = read('$iosDir/BusWidget.swift');
      expect(bus, contains('kind: String = "$kIosBusWidgetKind"'));
      expect(bus, contains('"$kWidgetBusTimetableKey"'));
      expect(read('$iosDir/MealWidget.swift'), contains('BusWidget()'));
    });

    test('iOS 버스 "곧 떠나는 차" 위젯 kind가 Dart와 같고 번들에 들어 있다', () {
      expect(read('$iosDir/BusWidget.swift'),
          contains('kind: String = "$kIosBusNextWidgetKind"'));
      expect(read('$iosDir/MealWidget.swift'), contains('BusNextWidget()'));
    });

    test('iOS 공지 위젯 kind·키가 Dart와 같고 번들에 들어 있다', () {
      final notice = read('$iosDir/NoticeWidget.swift');
      expect(notice, contains('kind: String = "$kIosNoticeWidgetKind"'));
      for (final key in [
        kWidgetNoticeRowsKey,
        kWidgetNoticeBoardsKey,
        kWidgetNoticeFeedBaseKey,
        kWidgetNoticeDirectKey,
      ]) {
        expect(notice, contains('"$key"'), reason: key);
      }
      // 수집 파일 주소는 https일 때만 받는다(학교·아무 주소로 가지 않게).
      expect(notice, contains('hasPrefix("https://")'));
      expect(read('$iosDir/MealWidget.swift'), contains('NoticeWidget()'));
    });

    // home_widget 0.8.1(iOS)은 쿼리에 homeWidget이 있는 URL만 Dart로 넘긴다
    // (HomeWidgetPlugin.isWidgetUrl). 없으면 위젯을 눌러도 탭 이동·공지 열기가
    // 조용히 안 된다.
    test('iOS 위젯 URL에는 모두 homeWidget 쿼리가 있다', () {
      for (final f in Directory(iosDir).listSync().whereType<File>()) {
        if (!f.path.endsWith('.swift')) continue;
        final urls = RegExp(r'"(knuemate://[^"]*)"')
            .allMatches(f.readAsStringSync())
            .map((m) => m.group(1)!);
        for (final u in urls) {
          expect(u, contains('homeWidget'), reason: '${f.path}: $u');
        }
      }
    });

    const ktDir = 'android/app/src/main/kotlin/com/knue/knuemate';

    // 식단 위젯이 스스로 끼니를 넘기는 한 주치(lib/meal_widget.dart). 키와 문구가
    // 세 곳에서 같아야 앱 화면·iOS·Android가 같은 글을 보여 준다.
    test('식단 위젯 한 주치 키·문구가 Dart·Swift·Kotlin에서 같다', () {
      final swift = read('$iosDir/MealWidget.swift');
      final kotlin = read('$ktDir/MealWidgetProvider.kt');
      String lit(String s) => s.replaceAll('\n', r'\n');
      for (final src in [swift, kotlin]) {
        expect(src, contains('"$kMealWeekJsonKey"'));
        expect(src, contains('"$kMealWidgetSourceKey"'));
        expect(src, contains('"${lit(kMealWidgetNoMenu)}"'));
        expect(src, contains('"${lit(kMealWidgetNoData)}"'));
        expect(src, contains(mealWidgetClosedText(true).substring(2)));
      }
      // 식당 바꾸기 버튼(3단계): iOS는 위젯 확장 안 AppIntent, Android는 브로드캐스트.
      expect(swift, contains('Button(intent: ToggleMealSourceIntent())'));
      expect(kotlin, contains('ACTION_TOGGLE'));
      expect(read('android/app/src/main/res/layout/home_widget_layout.xml'),
          contains('@+id/meal_toggle'));
    });

    test('Android 버스 위젯이 Manifest에 있고 키가 Dart와 같다', () {
      expect(androidManifest, contains('android:name=".BusWidgetProvider"'));
      expect(kAndroidBusWidget, 'com.knue.knuemate.BusWidgetProvider');
      expect(read('$ktDir/BusWidgetProvider.kt'),
          contains('"$kWidgetBusTimetableKey"'));
    });

    test('Android 버스 "곧 떠나는 차" 위젯이 Manifest에 있다', () {
      expect(androidManifest, contains('android:name=".BusNextWidgetProvider"'));
      expect(androidManifest, contains('@xml/bus_next_widget_info'));
      expect(kAndroidBusNextWidget, 'com.knue.knuemate.BusNextWidgetProvider');
      expect(read('$ktDir/BusNextWidgetProvider.kt'),
          contains('class BusNextWidgetProvider : BusWidgetProvider()'));
    });

    // 잠금화면 위젯(4단계, iOS 16+): 곧 떠나는 차·식단에만 붙인다. 잠금화면 화면도
    // containerBackground를 거쳐야 iOS 17에서 "배경 API를 쓰라"는 빈 위젯이 안 된다.
    test('잠금화면 위젯은 곧 떠나는 차·식단에 있고 배경을 비워 둔다', () {
      final bus = read('$iosDir/BusWidget.swift');
      final meal = read('$iosDir/MealWidget.swift');
      expect(bus, contains('lock: [.inline, .circular, .rectangular]'));
      expect(meal, contains('lock: [.inline, .rectangular]'));
      for (final src in [bus, meal]) {
        expect(src, contains('family.isAccessory'));
        expect(src, contains('.widgetBackground(Color.clear)'));
      }
      // 노선별 버스·공지는 잠금화면에 없다(같은 내용이 두 번 뜨지 않게).
      expect(RegExp(r'lock: \[').allMatches(bus).length, 1);
      expect(read('$iosDir/NoticeWidget.swift'), isNot(contains('lock: [')));
    });

    // 글자·여백 규칙(2단계 디자인 정리) — iOS WidgetType·WidgetSpace와
    // Android widget_dimens.xml이 같은 값이어야 두 기기 위젯이 같아 보인다.
    test('위젯 글자·여백 규칙이 iOS·Android에서 같다', () {
      final swift = read('ios/MealWidget/WidgetShared.swift');
      final xml = read('android/app/src/main/res/values/widget_dimens.xml');
      const names = {
        'headerLarge': 'widget_text_header_large',
        'headerSmall': 'widget_text_header_small',
        'emphasis': 'widget_text_emphasis',
        'emphasisSub': 'widget_text_emphasis_sub',
        'body': 'widget_text_body',
        'sub': 'widget_text_sub',
        'caption': 'widget_text_caption',
        'padding': 'widget_padding',
      };
      names.forEach((ios, android) {
        final a = RegExp('static let $ios: CGFloat = (\\d+)').firstMatch(swift)?[1];
        final b = RegExp('name="$android">(\\d+)(sp|dp)<').firstMatch(xml)?[1];
        expect(a, isNotNull, reason: ios);
        expect(a, b, reason: '$ios ↔ $android');
      });
      // 레이아웃·Swift 화면 코드에 글자 크기 숫자를 직접 쓰지 않는다.
      for (final f in [
        'home_widget_layout.xml',
        'bus_widget_layout.xml',
        'notice_widget_layout.xml',
      ]) {
        expect(read('android/app/src/main/res/layout/$f'),
            isNot(matches(RegExp(r'textSize="\d'))), reason: f);
      }
      for (final f in ['MealWidget', 'BusWidget', 'NoticeWidget']) {
        expect(read('$iosDir/$f.swift'),
            isNot(matches(RegExp(r'\.system\(size: \d'))), reason: f);
      }
    });

    // 투명 위젯에서 글씨를 진하게 바꾸는 기준 — 두 기기에서 같아야 한다.
    test('위젯 "배경화면 위 글씨" 투명도 기준이 iOS·Android에서 같다', () {
      final swift = RegExp(r'kWidgetOnWallpaperTransparency = ([0-9.]+)')
          .firstMatch(read('ios/MealWidget/WidgetShared.swift'))?[1];
      final kotlin = RegExp(r'ON_WALLPAPER_TRANSPARENCY = ([0-9.]+)f')
          .firstMatch(read('$ktDir/WidgetTheme.kt'))?[1];
      expect(swift, isNotNull);
      expect(kotlin, swift);
      // 설정 화면 미리보기(lib/widget_preview.dart)도 같은 기준이어야 한다.
      expect('$kWidgetOnWallpaperTransparency', swift);
    });

    // iOS 위젯 바탕 스타일 — 키·섞는 비율·회색 값이 Dart(lib/widget_preview.dart)와 같아야 한다.
    test('iOS 위젯 바탕(bgStyle)이 Dart와 같다', () {
      final swift = read('ios/MealWidget/WidgetShared.swift');
      expect(swift, contains('forKey: "bgStyle"'));
      expect(read('lib/constants.dart'), contains("saveWidgetData<int>('bgStyle'"));
      double num(String name) =>
          double.parse(RegExp('let $name = ([0-9.]+)').firstMatch(swift)![1]!);
      expect(num('kWidgetTintLight'), kWidgetTintLight);
      expect(num('kWidgetTintDark'), kWidgetTintDark);
      for (final v in ['31.0 / 255.0', '44.0 / 255.0', '46.0 / 255.0', '242.0 / 255.0', '247.0 / 255.0']) {
        expect(swift, contains(v), reason: v);
      }
    });

    // 노선 막대 색 — iOS kBusRouteColorIndex와 Kotlin ROUTE_COLOR_INDEX가 같아야 한다.
    test('버스 노선 색 순서가 iOS·Android에서 같다', () {
      final swift = RegExp(r'kBusRouteColorIndex = \[([0-9, ]+)\]')
          .firstMatch(read('$iosDir/BusWidget.swift'))?[1];
      final kotlin = RegExp(r'ROUTE_COLOR_INDEX = intArrayOf\(([0-9, ]+)\)')
          .firstMatch(read('$ktDir/BusWidgetProvider.kt'))?[1];
      expect(swift, isNotNull);
      expect(kotlin?.replaceAll(' ', ''), swift?.replaceAll(' ', ''));
    });

    test('Android 공지 위젯이 Manifest에 있고 키가 Dart와 같다', () {
      expect(androidManifest, contains('android:name=".NoticeWidgetProvider"'));
      expect(kAndroidNoticeWidget, 'com.knue.knuemate.NoticeWidgetProvider');
      expect(read('$ktDir/NoticeWidgetProvider.kt'),
          contains('"$kWidgetNoticeRowsKey"'));
    });

    // 게시판 색은 Swift·Kotlin에 따로 적혀 있다 — 같은 게시판이 두 기기에서
    // 다른 색이면 안 되므로 (라이트, 다크) 쌍 목록이 같아야 한다.
    test('공지 위젯 게시판 색이 iOS·Android에서 같다', () {
      List<String> pairs(String src, RegExp re) =>
          re.allMatches(src).map((m) => '${m[1]}/${m[2]}'.toUpperCase()).toList();
      final swift = pairs(read('$iosDir/NoticeWidget.swift'),
          RegExp(r'\(0x([0-9A-Fa-f]{6}), 0x([0-9A-Fa-f]{6})\)'));
      final kotlin = pairs(read('$ktDir/NoticeWidgetProvider.kt'),
          RegExp(r'0x([0-9A-Fa-f]{6}) to 0x([0-9A-Fa-f]{6})'));
      expect(swift.length, kNoticeBoardColorCount);
      expect(kotlin, swift);
      expect(swift.toSet().length, swift.length, reason: '색이 겹친다');
    });

    test('공지 위젯 최대 줄 수가 Dart·iOS·Android에서 같다', () {
      expect(read('$iosDir/NoticeWidget.swift'),
          contains('let kNoticeWidgetMaxRows = $kNoticeWidgetMaxRows'));
      final layout =
          read('android/app/src/main/res/layout/notice_widget_layout.xml');
      expect(RegExp(r'@\+id/notice_row_\d+').allMatches(layout).length,
          kNoticeWidgetMaxRows);
      expect(read('$ktDir/NoticeWidgetProvider.kt'),
          contains('"$kWidgetNoticeBoardsKey"'));
    });

    test('위젯 강조색 키를 iOS·Android가 Dart와 같은 이름으로 읽는다', () {
      for (final key in [kWidgetAccentLightKey, kWidgetAccentDarkKey]) {
        expect(read('$iosDir/WidgetShared.swift'), contains('"$key"'));
        expect(read('$ktDir/WidgetTheme.kt'), contains('"$key"'));
      }
      expect(read('$ktDir/NoticeWidgetProvider.kt'),
          contains('"$kWidgetNoticeCollectedAtKey"'));
    });

    test('Android 위젯 팔레트·2열 메뉴·공지 머리글 구조가 iOS와 맞는다', () {
      final themeKt = read('$ktDir/WidgetTheme.kt');
      for (final hex in ['#1F1F1F', '#CCCCCC', '#333333', '#8E8E8E', '#8C8C8C']) {
        expect(themeKt, contains(hex), reason: hex);
      }
      final mealXml = read('android/app/src/main/res/layout/home_widget_layout.xml');
      expect(mealXml, contains('@+id/widget_menu_col2'));
      expect(mealXml, contains('@+id/meal_side_toggle'));
      // 긴 메뉴를 한 줄에 줄여 넣는 비율
      expect(read('$iosDir/MealWidget.swift'), contains('.minimumScaleFactor(0.8)'));
      expect(read('$ktDir/MealWidgetProvider.kt'), contains('MENU_MIN_SCALE = 0.8f'));
    });
  });
}
