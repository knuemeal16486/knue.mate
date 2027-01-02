import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/features/guide/feature_tours.dart';
import 'package:knue_mate/features/guide/guide_tour.dart';
import 'package:knue_mate/features/map/map3d_screen.dart';
import 'package:knue_mate/housing_iso.dart';
import 'package:knue_mate/housing_list_view.dart';
import 'package:knue_mate/housing_service.dart';
import 'package:knue_mate/meal_favorites.dart';
import 'package:knue_mate/meal_favorites_sheet.dart';
import 'package:knue_mate/onboarding_screen.dart';
import 'package:knue_mate/root_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 해보기(2027-01-02)는 늘 같은 데서 시작하고, 학생이 전에 해 둔 것을 지우지 않는다.
void main() {
  /// 앱 글꼴 파일이 없어 google_fonts가 내는 오류만 삼킨다.
  Future<void> pump(WidgetTester tester, {Widget? widget, int ms = 0}) =>
      runZonedGuarded(
        () => widget == null
            ? tester.pump(Duration(milliseconds: ms))
            : tester.pumpWidget(widget),
        (error, stack) {
          if (!'$error'.contains('GoogleFonts')) {
            Error.throwWithStackTrace(error, stack);
          }
        },
      )!;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    MealCache.clearMemory();
  });

  // 누르면 학생이 모아 둔 것이 사라지거나, 알림이 바뀌거나, 남에게 보내진다.
  test('지우고 보내고 알림을 바꾸는 단추는 보기만 한다', () {
    const risky = {'북마크 해제', '추가', '평가하기', '새 학기 시작'};
    final seen = <String>{};
    for (final MapEntry(key: title, value: tour) in kFeatureTours.entries) {
      for (final s in tour.steps.where((s) => risky.contains(s.spot.value))) {
        seen.add(s.spot.value!);
        expect(s.move, TourMove.look, reason: '$title: ${s.spot.value}');
      }
    }
    expect(seen, risky);
  });

  testWidgets('하트는 아직 찜하지 않은 집의 것을 짚는다', (tester) async {
    const ring = [Offset.zero, Offset(20, 0), Offset(20, 20), Offset(0, 20)];
    await pump(
      tester,
      widget: MaterialApp(
        home: Scaffold(
          body: HousingListView(
            buildings: const [
              BaseBuilding(id: '가', officialName: '가빌', floors: 4, ring: ring),
              BaseBuilding(id: '나', officialName: '나빌', floors: 4, ring: ring),
            ],
            summaries: const {},
            overrides: const {},
            favoriteIds: const {'가'},
            filter: const HousingFilter(),
            selectedZone: null,
            onlyFavorites: false,
            searchQuery: '',
            sortType: HousingSortType.nameAsc,
            isDark: false,
            themeColor: Colors.blue,
            onSortChanged: (_) {},
            onTapBuilding: (_) {},
            onToggleFavorite: (_) {},
          ),
        ),
      ),
    );
    final heart = find.byKey(const ValueKey('tour-house-heart'));
    expect(
      find.descendant(
        of: heart,
        matching: find.byIcon(Icons.favorite_border_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('좋아하는 메뉴는 아직 고르지 않은 것을 짚고, 눌러도 자리가 그대로다', (tester) async {
    await MealFavorites.save({'가지나물'});
    await MealCache.save(DateTime.now(), MealSource.a, {
      'meals': {
        'lunch': ['가지나물', '나박김치', '닭갈비'],
      },
    });
    await pump(
      tester,
      widget: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMealFavoritesSheet(context),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    for (var i = 0; i < 10; i++) {
      await pump(tester, ms: 100);
    }
    final spot = find.byKey(const ValueKey('tour-fav-menu'));
    expect(
      find.descendant(of: spot, matching: find.text('나박김치')),
      findsOneWidget,
    );
    await tester.tap(spot);
    await pump(tester, ms: 300);
    expect(tester.widget<CheckboxListTile>(spot).value, isTrue);
  });

  testWidgets('식단 해보기는 탭에 무엇을 켜 뒀든 오늘의 지금 끼니에서 시작한다', (tester) async {
    // 처음 켠 사람에게 뜨는 안내 창이 탭을 가린다.
    SharedPreferences.setMockInitialValues({
      KnueOnboardingSheet.kDoneKey: true,
    });
    final tabs = PreferencesService.tabOrder.value;
    PreferencesService.tabOrder.value = [AppTab.meal, AppTab.settings];
    addTearDown(() => PreferencesService.tabOrder.value = tabs);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      widget: MaterialApp(
        home: RootNavigationScreen(key: RootNavigationScreen.navKey),
      ),
    );
    await pump(tester, ms: 500);
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await pump(tester, ms: 100);
      }
    }

    final bell = find.byTooltip('식사 시간 알림'); // '오늘'에만 있다
    expect(bell, findsOneWidget);
    await tester.tap(find.text('주간'));
    await settle();
    expect(bell, findsNothing);

    RootNavigationScreen.switchTab(AppTab.settings);
    await settle();
    RootNavigationScreen.switchTab(AppTab.meal);
    await settle();
    expect(bell, findsNothing, reason: '그냥 돌아오면 보던 화면이 그대로다');

    RootNavigationScreen.switchTab(AppTab.settings);
    await settle();
    RootNavigationScreen.switchTab(AppTab.meal, fresh: true);
    await settle();
    expect(bell, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('자취방에서 연 3D 지도를 닫아도 지도 탭의 것이 해보기에 잡힌다', (tester) async {
    final shown = ValueNotifier(true);
    final nav = GlobalKey<NavigatorState>();
    Widget map() => Map3dScreen(
      data: () => const {},
      revision: ValueNotifier(0),
      route: (_, _) => null,
      onClose: (_) {},
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, on, _) => TickerMode(enabled: on, child: map()),
        ),
      ),
    );
    expect(Map3dScreen.live, isTrue);
    shown.value = false; // 다른 탭으로
    await tester.pump();
    unawaited(nav.currentState!.push(MaterialPageRoute(builder: (_) => map())));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    shown.value = true; // 지도 탭으로 돌아온다
    await tester.pump();
    expect(Map3dScreen.live, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(Map3dScreen.live, isFalse);
  });
}
