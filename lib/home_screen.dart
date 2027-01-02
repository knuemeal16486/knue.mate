import 'dart:async';

import 'analytics.dart';
import 'anniversary.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'academic_guide_screen.dart';
import 'bus_model.dart';
import 'bus_route_data.dart';
import 'bus_service.dart';
import 'bus_timetable_data.dart';
import 'calendar_screen.dart';
import 'club_event_model.dart';
import 'club_event_service.dart';
import 'club_events_screen.dart';
import 'constants.dart';
import 'day_watch.dart';
import 'favorite_service.dart';
import 'housing_screen.dart';
import 'legal_tips_screen.dart';
import 'notice_alert_settings_screen.dart';
import 'notice_feed.dart';
import 'notice_model.dart';
import 'notice_screen.dart';
import 'firebase_sync_service.dart';
import 'meal_rating.dart';
import 'meal_widget.dart' show mealItemsOf;
import 'notice_service.dart';
import 'offline_cache.dart';
import 'root_screen.dart';
import 'schedule_model.dart';
import 'staff_contacts_screen.dart';
import 'native_ad_card.dart';
import 'ui_utils.dart';
import 'features/home/greeting_text.dart';
import 'features/home/home_hero_tile.dart';
import 'features/refresh/ink_refresh.dart';
import 'features/timetable/next_class_card.dart';
import 'features/timetable/timetable_screen.dart';
import 'campus_map_screen.dart';
import 'quick_action_grid.dart';

/// 앱으로 돌아왔을 때 날씨와 공지까지 다시 받을지. 순수 함수 — 테스트 대상.
bool homeNeedsFullRefresh(DateTime lastFullLoad, DateTime now) =>
    now.difference(lastFullLoad) >= const Duration(minutes: 30);

/// 홈 대시보드 (Apple Inset Grouped & Settings Aesthetic)
/// 애플 설정(Settings) 및 iOS 기본 앱 특유의 절제된 심플함,
/// 정교한 스퀘어클(Squircle) 시스템 아이콘, 인셋 그룹(Inset Grouped) 레이아웃을
/// 완벽하게 반영한 미니멀하고 직관적인 홈 화면.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _scraper = KnueScraper();

  // 맨 위에서 더 당겼을 때(iPhone 바운스) 헤더 위 빈틈을 헤더 색으로 채운다.
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<double> _overscroll = ValueNotifier<double>(0);

  // 빠른 실행 칸이 떨리는(순서 바꾸기) 중인가 — 머리글의 "완료"가 같이 본다.
  final ValueNotifier<bool> _quickEditing = ValueNotifier<bool>(false);

  /// 새로 고치는 동안 InkRefresh가 내용을 더 내린 거리. 바운스와 합쳐 빈틈을 채운다.
  final ValueNotifier<double> _refreshShift = ValueNotifier<double>(0);
  final GlobalKey _heroKey = GlobalKey();

  void _onScroll() {
    final o = -_scroll.offset;
    _overscroll.value = o > 0 ? o : 0;
  }

  // 식단 상태
  bool _mealLoading = true;
  bool _mealError = false;
  MealType _nextMealType = MealType.breakfast;
  List<String> _nextMealItems = const [];
  MealSource _currentMealSource = MealSource.a;

  /// 다음 끼니의 평가 집계. Firestore가 막혀 있으면 null로 남고, 그때는
  /// 카드에 아무것도 표시하지 않는다(빈 자리를 만들지 않기 위해).
  MealRatingSummary? _mealRating;

  // 버스 상태
  bool _busLoading = true;
  bool _busError = false;
  String _busLabel = "운행 종료";
  String _busRemainingHint = "";

  /// 지금 _busLabel이 어느 노선 얘기인지("513" 등). null이면 운행 종료라
  /// 특정 노선을 안 가리킨다. 칩 문구(routeLabels)를 그 노선에 맞게 고르는 데 쓴다.
  String? _busRoute;

  /// 실시간 도착 정보를 띄우고 있는지. false면 시간표 기반 안내(_busRemainingHint).
  bool _busRealtime = false;

  /// 실시간 모드에서 남은 시간의 기준 정류장이 어디인지(직행=교원대, 경유=탑연삼거리).
  bool _busIsDirect = true;

  /// 실시간 모드일 때 방향별 다음 차. 기준 정류장은 노선 종류에 따라
  /// 탑연삼거리(경유) 또는 교원대(직행)다.
  BusArrival? _busUpNext;
  BusArrival? _busDownNext;

  // 키워드 알림 상태
  bool _keywordLoading = true;
  bool _keywordError = false;
  List<Notice> _keywordMatches = const [];

  // 공지 미리보기 상태
  bool _noticeLoading = true;
  bool _noticeError = false;
  List<Notice> _favNotices = const [];

  // 일정 상태
  bool _upcomingLoading = true;
  bool _upcomingError = false;
  List<CalendarEvent> _upcomingAcademic = const [];
  List<DdayItem> _upcomingDdays = const [];

  // 동아리 행사 상태
  bool _clubLoading = true;
  bool _clubError = false;
  List<ClubEvent> _clubEvents = const [];

  // 강내면 실시간 날씨. 받아 오는 것은 홈이지만 다른 탭과 같은 값을 본다.
  KnueWeatherInfo? get _weather => currentWeatherNotifier.value;
  final ValueNotifier<WeatherBurst?> _weatherBurst = ValueNotifier(null);
  DateTime _lastBurstAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _burstSeed = 0;

  void _emitWeatherBurst(Offset pos) {
    if (_weather == null) return;
    final now = DateTime.now();
    if (now.difference(_lastBurstAt).inMilliseconds < 220) return;
    _lastBurstAt = now;
    _weatherBurst.value = WeatherBurst(
      position: pos,
      createdAt: now,
      seed: ++_burstSeed,
    );
  }

  // Firebase 실시간 홈 문구 오버라이드 (`app_settings/home_greeting`)
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _greetingSub;
  String? _remoteGreeting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DayWatch.today.addListener(_onNewDay);
    PreferencesService.ddayItems.addListener(_onDdaysChanged);
    _currentMealSource = defaultSourceNotifier.value;
    _refreshAll();
    _scroll.addListener(_onScroll);
    _subscribeRemoteGreeting();

    // 리스너 연결.
    // 각 카드는 캐시를 먼저 그리고 네트워크 갱신은 뒤에서 돈다. 갱신이 끝나면
    // revision이 올라오고, 그때 최신 데이터로 다시 그린다.
    defaultSourceNotifier.addListener(_onSourceChanged);
    NoticeCache.revision.addListener(_onNoticeCacheUpdated);
    PreferencesService.favoriteBoards.addListener(_onNoticeCacheUpdated);
    PreferencesService.noticeKeywords.addListener(_onNoticeCacheUpdated);
    ClubEventCache.revision.addListener(_loadClubEvents);
    MealCache.revision.addListener(_loadMeal);
    CalendarCache.revision.addListener(_loadUpcoming);
    FavoriteService.favoritesNotifier.addListener(_onBusFavoritesChanged);
    currentWeatherNotifier.addListener(_onWeather);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    DayWatch.today.removeListener(_onNewDay);
    PreferencesService.ddayItems.removeListener(_onDdaysChanged);
    _greetingSub?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _overscroll.dispose();
    _quickEditing.dispose();
    _refreshShift.dispose();
    _weatherBurst.dispose();
    defaultSourceNotifier.removeListener(_onSourceChanged);
    NoticeCache.revision.removeListener(_onNoticeCacheUpdated);
    PreferencesService.favoriteBoards.removeListener(_onNoticeCacheUpdated);
    PreferencesService.noticeKeywords.removeListener(_onNoticeCacheUpdated);
    ClubEventCache.revision.removeListener(_loadClubEvents);
    MealCache.revision.removeListener(_loadMeal);
    CalendarCache.revision.removeListener(_loadUpcoming);
    FavoriteService.favoritesNotifier.removeListener(_onBusFavoritesChanged);
    currentWeatherNotifier.removeListener(_onWeather);
    super.dispose();
  }

  void _onWeather() => setState(() {});

  DateTime _loadedAt = DateTime.now();

  /// 날씨와 공지까지 불러온 때. [_loadedAt]은 돌아올 때마다 바뀌어 같이 쓸 수 없다.
  DateTime _fullLoadedAt = DateTime.now();

  /// 앱으로 돌아오면 끼니와 버스를 지금 기준으로 다시 본다. 잠깐 나갔다 온 것은 넘긴다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_loadedAt) < const Duration(minutes: 1)) return;
    _loadedAt = now;
    _loadMeal(quiet: true);
    _loadBus(quiet: true);
    if (!homeNeedsFullRefresh(_fullLoadedAt, now)) return;
    _fullLoadedAt = now;
    _loadWeather();
    _loadNoticePreview();
  }

  /// 날이 바뀌면 인사말·날짜·식단·일정을 모두 새 날로 바꾼다.
  void _onNewDay() {
    if (!mounted) return;
    _loadedAt = DateTime.now();
    setState(() {
      _greeting = pickGreeting(
        DateTime.now(),
        weather: _weather,
        phase: _academicPhase,
      );
    });
    _subscribeRemoteGreeting();
    _refreshAll();
  }

  void _onDdaysChanged() {
    if (!mounted) return;
    setState(() {
      _upcomingDdays = homeDdays(
        PreferencesService.ddayItems.value,
        DateTime.now(),
      );
    });
  }

  void _subscribeRemoteGreeting({int retryCount = 0}) {
    if (Firebase.apps.isEmpty) {
      if (retryCount < 3) {
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted && _greetingSub == null) {
            _subscribeRemoteGreeting(retryCount: retryCount + 1);
          }
        });
      }
      return;
    }
    _greetingSub?.cancel();
    _greetingSub = FirebaseFirestore.instance
        .collection('app_settings')
        .doc('home_greeting')
        .snapshots()
        .listen(
          (snap) {
            if (!mounted) return;
            final next = parseRemoteHomeGreeting(snap.data(), DateTime.now());
            if (next != _remoteGreeting) {
              setState(() => _remoteGreeting = next);
            }
          },
          onError: (Object e) {
            debugPrint('home_greeting 구독 오류: $e');
          },
        );
  }

  void _onBusFavoritesChanged() {
    if (mounted) _loadBus();
  }

  void _onSourceChanged() {
    _currentMealSource = defaultSourceNotifier.value;
    _loadMeal();
  }

  void _onNoticeCacheUpdated() {
    _loadKeywordAlerts();
    _loadNoticePreview();
  }

  /// 사용자가 직접 당겨서 새로고침할 때. 갱신 제한을 풀어 즉시 다시 받아온다.
  Future<void> _pullToRefresh() async {
    RefreshThrottle.reset();
    await _refreshAll(force: true);
  }

  /// [force]: 사용자가 당겨서 새로 고쳤다. 공지는 기기에 저장된 간격 제한
  /// (게시판마다 30분)이 있어서, 이걸 안 넘기면 당겨도 안 바뀐다.
  Future<void> _refreshAll({bool force = false}) async {
    _fullLoadedAt = DateTime.now();
    await Future.wait([
      _loadMeal(),
      _loadBus(),
      _loadKeywordAlerts(),
      _loadNoticePreview(force: force),
      _loadUpcoming(),
      _loadClubEvents(),
      _loadWeather(),
    ]);
  }

  // ---------------------------------------------------------------------
  // 데이터 로딩 로직
  // ---------------------------------------------------------------------

  /// 홈 카드가 보여 줄 끼니 — 위젯과 같은 규칙(`widgetMealSlot`).
  ({MealType type, DateTime date}) _resolveNextMeal(DateTime now) {
    final slot = widgetMealSlot(defaultSourceNotifier.value, now);
    return (
      type: slot.type,
      date: slot.isTomorrow ? now.add(const Duration(days: 1)) : now,
    );
  }

  Future<void> _loadMeal({bool quiet = false}) async {
    if (mounted) {
      setState(() {
        _mealLoading = !quiet;
        _mealError = false;
      });
    }
    try {
      final now = DateTime.now();
      final source = defaultSourceNotifier.value;
      final next = _resolveNextMeal(now);
      final fetch = await fetchMealResult(next.date, source);
      final result = fetch.data;
      final meals = (result is Map ? result['meals'] : null) as Map?;
      // 옛 공용 캐시는 한국어 키(중식 등)라 키를 가리지 않고 읽는다.
      final items = mealItemsOf(meals, next.type);
      if (!mounted) return;
      setState(() {
        _nextMealType = next.type;
        _nextMealItems = items;
        _mealLoading = false;
        _mealError = fetch.failed;
      });
      // 별점은 식단이 그려진 뒤에 따로 채운다 — 이걸 기다리느라 카드가
      // 늦게 뜨면 안 된다.
      _loadMealRating(next.date, source, next.type);
    } catch (e) {
      if (mounted) {
        setState(() {
          _mealLoading = false;
          _mealError = true;
        });
      }
    }
  }

  Future<void> _loadMealRating(
    DateTime date,
    MealSource source,
    MealType type,
  ) async {
    final summary = await FirebaseSyncService.getMealRatingSummary(
      date: date,
      source: source,
      mealType: type,
    );
    if (!mounted) return;
    setState(() => _mealRating = summary);
  }

  Future<void> _loadBus({bool quiet = false}) async {
    if (mounted) {
      setState(() {
        _busLoading = !quiet;
        _busError = false;
      });
    }
    try {
      final favorites = FavoriteService.favoritesNotifier.value;

      // 1) 고정해둔 노선이 있으면 실시간 위치를 먼저 본다. 탑연삼거리 경유
      //    노선은 시간표만으론 쓸모가 없다 — 청주에서 출발해 오는 차라
      //    "지금 어디쯤인지"가 곧 탈 수 있느냐를 가른다.
      //    fetchAllBuses()는 메모리·Firestore 공용 문서를 차례로 타므로
      //    버스 탭과 캐시를 공유한다(홈 때문에 API를 더 두드리지 않는다).
      if (favorites.isNotEmpty) {
        // 실시간 조회 실패(키 누락·네트워크·API 장애)는 여기서 삼키고 아래
        // 시간표 안내로 넘어간다. fetchAllBuses()는 키가 없으면 예외를
        // 던지는데, 그걸 그대로 위로 올리면 홈 타일이 시간표를 보여줄 수
        // 있는 상황에서도 "불러오기 실패"만 뜬다.
        BusSummary? picked;
        try {
          final all = await BusService().fetchAllBuses();
          picked = pickHomeBusSummary(all, favorites);
        } catch (e) {
          debugPrint("홈 타일 실시간 버스 조회 실패, 시간표로 대체: $e");
        }
        if (picked != null) {
          if (!mounted) return;
          setState(() {
            _busRoute = picked!.number;
            _busLabel = "${picked.number}번";
            _busRealtime = true;
            _busIsDirect = picked.isDirect;
            _busUpNext = picked.nextArrivalTowards(BusDirection.outbound);
            _busDownNext = picked.nextArrivalTowards(BusDirection.inbound);
            _busRemainingHint = "";
            _busLoading = false;
          });
          return;
        }
      }

      // 2) 실시간으로 잡히는 차가 없으면(운행 전/후) 시간표로 안내한다.
      //    고정한 노선이 없으면 기존처럼 513/514/518 중 가장 빠른 것
      //    (913은 방향 규칙이 달라 기본 후보엔 안 넣는다).
      final now = DateTime.now();
      final isWeekday = now.weekday <= 5;
      final timetableCandidates = favorites.isNotEmpty
          ? favorites.where(BusTimetableData.schedules.containsKey).toList()
          : const ["513", "514", "518"];

      String? best;
      String? bestRoute;
      for (final route in timetableCandidates) {
        final t = BusTimetableData.getNextBusTime(route, true, isWeekday);
        if (t != null && (best == null || t.compareTo(best) < 0)) {
          best = t;
          bestRoute = route;
        }
      }
      if (!mounted) return;
      setState(() {
        _busRealtime = false;
        _busUpNext = null;
        _busDownNext = null;
        if (best != null && bestRoute != null) {
          _busRoute = bestRoute;
          _busLabel = "$bestRoute번";
          _busRemainingHint = "$best 출발";
        } else if (timetableCandidates.isEmpty) {
          // 고정한 노선이 모두 시간표가 없는 노선(탑연삼거리 경유)이다. 운행이
          // 끝났는지 알 수 없으므로 끝났다고 하지 않는다.
          _busRoute = favorites.first;
          _busLabel = "${favorites.first}번";
          _busRemainingHint = "지금 도착 정보가 없어요";
        } else {
          _busRoute = null;
          _busLabel = "운행 종료";
          final first = BusTimetableData.firstBusOf(
            timetableCandidates,
            now.add(const Duration(days: 1)),
          );
          _busRemainingHint = first == null ? "" : "내일 첫차 $first";
        }
        _busLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _busLoading = false;
          _busError = true;
        });
      }
    }
  }

  Future<void> _loadKeywordAlerts() async {
    if (mounted) {
      setState(() {
        _keywordLoading = true;
        _keywordError = false;
      });
    }
    try {
      final cached = await NoticeCache.load() ?? [];
      final keywords = PreferencesService.noticeKeywords.value;
      final favBoards = PreferencesService.favoriteBoards.value;
      final matches = keywords.isEmpty
          ? <Notice>[]
          : cached
                .where(
                  (n) => favBoards.isEmpty || favBoards.contains(n.category),
                )
                .where(
                  (n) => keywords.any(
                    (kw) => n.title.toLowerCase().contains(kw.toLowerCase()),
                  ),
                )
                .take(3)
                .toList();
      if (!mounted) return;
      setState(() {
        _keywordMatches = matches;
        _keywordLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _keywordLoading = false;
          _keywordError = true;
        });
      }
    }
  }

  Future<void> _loadNoticePreview({bool force = false}) async {
    if (mounted) {
      setState(() {
        _noticeLoading = _favNotices.isEmpty;
        _noticeError = false;
      });
    }
    try {
      var favBoards = PreferencesService.favoriteBoards.value.toSet();
      if (favBoards.isEmpty) favBoards = kDefaultFavoriteBoards;

      // 1. 오프라인 캐시에서 먼저 즉시 로드
      final cached = await NoticeCache.load();
      if (cached != null && cached.isNotEmpty && mounted) {
        final cachedFiltered = cached
            .where((n) => favBoards.contains(n.category))
            .take(4)
            .toList();
        if (cachedFiltered.isNotEmpty) {
          setState(() {
            _favNotices = cachedFiltered;
            _noticeLoading = false;
          });
        }
      }

      // 2. 수집 파일에서 바뀐 게시판을 받아 캐시에 합친다
      await NoticeFeed.refresh(directScope: favBoards, force: force);
      final fetched = await NoticeCache.load() ?? const <Notice>[];
      final filtered = fetched
          .where((n) => favBoards.contains(n.category))
          .take(4)
          .toList();

      if (!mounted) return;
      setState(() {
        if (filtered.isNotEmpty) {
          _favNotices = filtered;
        }
        _noticeLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _noticeLoading = false;
          if (_favNotices.isEmpty) {
            _noticeError = true;
          }
        });
      }
    }
  }

  Future<void> _loadUpcoming() async {
    if (mounted) {
      setState(() {
        _upcomingLoading = true;
        _upcomingError = false;
      });
    }
    try {
      final now = DateTime.now();
      // 이번 달만 보면 **월말마다 카드가 빈다** — 9월 28일에 9월 일정은 이미
      // 다 지났는데 10월 것은 안 가져오니까. "다가오는" 카드니 다음 달까지
      // 본다. (DateTime이 month+1=13을 이듬해 1월로 정규화해 주므로 연말도
      // 그대로 넘어간다.) 두 달 모두 캐시가 있어 대개 네트워크를 안 탄다.
      final nextMonth = DateTime(now.year, now.month + 1);
      final months = await Future.wait([
        _scraper.fetchCalendarEvents(now.year, now.month),
        _scraper.fetchCalendarEvents(nextMonth.year, nextMonth.month),
      ]);

      if (!mounted) return;
      setState(() {
        _upcomingAcademic = upcomingAcademicEvents([
          ...months[0],
          ...months[1],
        ], now);
        _upcomingDdays = homeDdays(PreferencesService.ddayItems.value, now);
        _upcomingLoading = false;
      });
      unawaited(_loadAcademicPhase());
    } catch (e) {
      if (mounted) {
        setState(() {
          _upcomingLoading = false;
          _upcomingError = true;
        });
      }
    }
  }

  /// 인사말에 쓸 학사 시기. 방금 채워진 기기 캐시만 읽는다 — 새 요청 없음.
  Future<void> _loadAcademicPhase() async {
    try {
      final now = DateTime.now();
      final year = await CalendarCache.load(academicYearOf(now.year, now.month));
      if (!mounted || year == null) return;
      final phase = academicPhaseOf(year.events, now);
      if (phase == _academicPhase) return;
      setState(() {
        _academicPhase = phase;
        _greeting = pickGreeting(now, weather: _weather, phase: phase);
      });
    } catch (e) {
      debugPrint('home_screen 학사 시기 확인 실패: $e');
    }
  }

  Future<void> _loadClubEvents() async {
    if (mounted) {
      setState(() {
        _clubLoading = true;
        _clubError = false;
      });
    }
    try {
      final all = await ClubEventService.fetchAll();
      final now = DateTime.now();
      // 직접 `(endDate ?? startDate).isAfter(now)`로 거르면, 시각 없이 등록된
      // 행사는 끝이 그 날 0시가 되어 **정작 행사 당일에 홈에서 사라진다.**
      // 모델의 hasEnded가 그 날 자정까지로 봐 주므로 그걸 쓴다.
      final upcoming = all.where((e) => !e.hasEnded(now)).toList();
      // 정렬도 행사 탭과 같은 기준으로 — 오늘 열리는 행사가 맨 위에 온다.
      upcoming.sort((a, b) => ClubEvent.compareForList(a, b, now));
      if (!mounted) return;
      setState(() {
        _clubEvents = upcoming.take(3).toList();
        _clubLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _clubLoading = false;
          _clubError = true;
        });
      }
    }
  }

  Future<void> _loadWeather() async {
    try {
      final info = await fetchGangnaeWeather();
      if (!mounted || info == null) return;
      currentWeatherNotifier.value = info;
      setState(() {
        _greeting = pickGreeting(
          DateTime.now(),
          weather: info,
          phase: _academicPhase,
        );
      });
    } catch (e) {
      debugPrint('home_screen 날씨 불러오기 실패: $e');
    }
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: themeColor,
      builder: (context, color, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
          backgroundColor: KnueTokens.bg(isDark),
          body: AuroraBleedShell(
            child: Stack(
              children: [
              // 당긴 만큼 헤더 색이 위로 이어진다(아래에서 헤더가 덮는다).
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _buildOverscrollBackdrop(color, isDark),
              ),
              InkRefresh(
                onRefresh: _pullToRefresh,
                // 테마색 머리글 위라 계절 색 대신 머리글 글씨 색으로 쓴다.
                color: KnueTokens.onAccent(color),
                topInset: MediaQuery.paddingOf(context).top,
                extraShift: _refreshShift,
                child: SingleChildScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. 브랜드 히어로 헤더 (청람 그라디언트 + 오늘의 브리핑)
                      //    — 청람밥상/청람버스 헤더와 같은 색 공식을 써서 첫 화면부터
                      //    같은 앱이라는 감각을 만든다.
                      _buildHeroHeader(color, isDark),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1주년 카드 — app_settings/anniversary 기간에만 보인다.
                            const AnniversaryHomeCard(),

                            // 2. 주요 서비스 빠른 실행 (테마색 단일 톤)
                            ValueListenableBuilder<bool>(
                              valueListenable: _quickEditing,
                              builder: (_, editing, _) => KnueSectionHeader(
                                title: editing ? "빠른 실행 · 끌어서 옮기기" : "빠른 실행",
                                actionText: editing ? "완료" : null,
                                actionColor: color,
                                onAction: editing ? () => _quickEditing.value = false : null,
                              ),
                            ),
                            _buildQuickActionsGrid(color, isDark),
                            const SizedBox(height: 22),

                            // 다음 수업 — 시간표가 있을 때만(비었으면 안내 한 줄, 방학엔 숨김)
                            NextClassCard(accent: color, isDark: isDark),

                            // 3. 학사일정 및 D-Day
                            KnueSectionHeader(
                              title: "학사일정 & D-DAY",
                              actionText: "전체보기",
                              actionColor: color,
                              onAction: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const CalendarScreen(),
                                ),
                              ),
                            ),
                            _buildUpcomingInsetGroup(color, isDark),
                            const SizedBox(height: 20),

                            // 스폰서 / 추천 네이티브 카드
                            const KnueNativeAdCard(placement: 'home'),
                            const SizedBox(height: 22),

                            // 4. 키워드 맞춤 알림
                            KnueSectionHeader(
                              title: "키워드 알림",
                              actionText: "설정",
                              actionColor: color,
                              onAction: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const NoticeAlertSettingsScreen(),
                                ),
                              ),
                            ),
                            _buildKeywordInsetGroup(color, isDark),
                            const SizedBox(height: 22),

                            // 5. 청람 공지사항
                            KnueSectionHeader(
                              title: "청람 공지사항",
                              actionText: "전체보기",
                              actionColor: color,
                              onAction: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const NoticeScreen(),
                                ),
                              ),
                            ),
                            _buildNoticeInsetGroup(color, isDark),
                            const SizedBox(height: 22),

                            // 6. 자취방 시세 제보 독려 카드
                            KnueSectionHeader(
                              title: '자취방 시세 제보',
                              actionText: '지도 열기',
                              actionColor: color,
                              onAction: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const HousingScreen(),
                                ),
                              ),
                            ),
                            _buildHousingCurationCard(color, isDark),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            ),
          ),
        );
      },
    );
  }

  /// 헤더 뒤에 까는 상자. 당기지 않았으면 높이 0(그리지 않는다). 헤더 아래쪽
  /// 둥근 모서리가 이 상자를 드러내지 않게 헤더 절반까지만 깐다.
  Widget _buildOverscrollBackdrop(Color color, bool isDark) {
    return AnimatedBuilder(
      animation: Listenable.merge([_overscroll, _refreshShift]),
      builder: (context, _) {
        final o = _overscroll.value + _refreshShift.value;
        if (o <= 0) return const SizedBox.shrink();
        final rb = _heroKey.currentContext?.findRenderObject();
        final headerHeight = (rb is RenderBox && rb.hasSize)
            ? rb.size.height
            : 200.0;
        final boxHeight = o + headerHeight / 2;
        return SizedBox(
          height: boxHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: stretchedHeaderGradient(
                KnueWeatherAtmosphere.headerGradient(color, isDark, _weather),
                overscroll: o,
                headerHeight: headerHeight,
                boxHeight: boxHeight,
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // 1. 애플 스타일 헤더 (iOS Large Title & Date Caption)
  // ---------------------------------------------------------------------

  Widget _buildHeroHeader(Color color, bool isDark) {
    return Container(
      key: _heroKey,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // 청람밥상 앱바와 같은 펄 공식 + 날씨 앰비언트(비, 바람, 눈 등) 미세 조색
        gradient: KnueWeatherAtmosphere.headerGradient(color, isDark, _weather),
        borderRadius: KnueTokens.headerRadius,
      ),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _emitWeatherBurst(e.localPosition),
        child: Stack(
          children: [
            Positioned.fill(
              child: WeatherParticlesOverlay(
                weather: _weather,
                burstNotifier: _weatherBurst,
              ),
            ),
            _buildHeroHeaderContent(color, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroHeaderContent(Color color, bool isDark) {
    final now = DateTime.now();
    final dateStr = DateFormat('M월 d일 EEEE', 'ko_KR').format(now);
    final onBrand = KnueTokens.onAccent(color);
    final shadows = KnueTokens.headerShadows(color);
    return SafeArea(
      bottom: false,
      // 헤더 안의 모든 글씨·아이콘에 테마 대비에 맞는 전경색과 그림자를 건다.
      // 노랑·라임처럼 밝은 색에서는 진한 잉크색으로 자동 전환되어 또렷하다.
      child: DefaultTextStyle.merge(
        style: TextStyle(color: onBrand, shadows: shadows),
        child: IconTheme.merge(
          data: IconThemeData(color: onBrand, shadows: shadows),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          dateStr,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            color: onBrand.withValues(alpha: 0.9),
                            shadows: shadows,
                          ),
                        ),
                        if (_weather != null)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: onBrand.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: onBrand.withValues(alpha: 0.24),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  "${_weather!.emoji} ",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: onBrand.withValues(alpha: 0.95),
                                  ),
                                ),
                                KnueFlipNumber(
                                  key: const ValueKey('tour-temp'),
                                  value: _weather!.temp.round(),
                                  suffix: "°",
                                  textStyle: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: onBrand.withValues(alpha: 0.95),
                                    fontFeatures: KnueTokens.tabularFigures,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: onBrand.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        "KNUE Mate",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: onBrand.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                GreetingText(
                  key: const ValueKey('tour-greeting'),
                  _remoteGreeting ?? _greeting,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    color: onBrand,
                    shadows: shadows,
                  ),
                ),
                const SizedBox(height: 16),
                // 오늘의 브리핑 — 식단/버스 요약을 반투명 타일로 헤더 안에 담는다.
                // IntrinsicHeight(2패스 레이아웃) 대신 텍스트 스케일에 맞춘
                // 단일 패스 높이를 써서 스크롤 프레임 드롭과 글꼴 확대 오버플로를 방지한다.
                Builder(
                  builder: (context) {
                    final textScale = MediaQuery.textScalerOf(
                      context,
                    ).scale(1.0).clamp(1.0, 1.45);
                    final tileHeight = 166.0 * textScale;
                    return SizedBox(
                      height: tileHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: KnueEntrance(
                              staggerIndex: 0,
                              child: HomeHeroTile(
                                icon: Icons.restaurant_menu_rounded,
                                title: "오늘의 식단",
                                chip:
                                    "${_nextMealType.label} · ${_currentMealSource.shortLabel}",
                                footer: "식단 상세",
                                extra: _buildHeroMealRating(onBrand, shadows),
                                weather: _weather,
                                foregroundColor: onBrand,
                                textShadows: shadows,
                                onTap: () =>
                                    RootNavigationScreen.switchTab(AppTab.meal),
                                body: _buildHeroMealBody(onBrand),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: KnueEntrance(
                              staggerIndex: 1,
                              child: HomeHeroTile(
                                icon: Icons.directions_bus_rounded,
                                title: "다음 버스",
                                // 실시간일 땐 남은 시간이 "어느 정류장 기준"인지가
                                // 제일 중요하다(탑연삼거리 경유 노선은 교원대가 아니라
                                // 탑연삼거리 도착 시간이다). 시간표 모드에선 노선의
                                // 경유지 설명(가경동·성안길 등)을 그대로 쓴다.
                                chip: _busRoute == null
                                    ? ""
                                    : _busRealtime
                                    ? (_busIsDirect ? "교원대 기준" : "탑연삼거리 기준")
                                    : (BusRouteData.routeLabels[_busRoute] ??
                                          ""),
                                footer: "실시간 위치",
                                weather: _weather,
                                foregroundColor: onBrand,
                                textShadows: shadows,
                                onTap: () => RootNavigationScreen.switchTab(
                                  AppTab.bus,
                                  subTabIndex: 1,
                                ),
                                body: _buildHeroBusBody(onBrand),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 식단 타일의 별점 줄. 평가가 하나도 없거나 불러오지 못했으면 아무것도
  /// 그리지 않는다 — "0.0점" 같은 표시가 오히려 오해를 부른다.
  Widget? _buildHeroMealRating(Color onBrand, List<Shadow> shadows) {
    final s = _mealRating;
    if (s == null || !s.hasRatings) return null;
    final style = s.majorityStyle;
    return Row(
      children: [
        Icon(Icons.star_rounded, size: 13, color: onBrand),
        const SizedBox(width: 3),
        Text(
          s.average.toStringAsFixed(1),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: onBrand,
            fontFeatures: KnueTokens.tabularFigures,
            shadows: shadows,
          ),
        ),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            style == null ? "· ${s.count}명" : "· ${style.label}",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: onBrand.withValues(alpha: 0.8),
              fontFeatures: KnueTokens.tabularFigures,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroMealBody(Color onBrand) {
    if (_mealLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 10,
              width: 82,
              decoration: BoxDecoration(
                color: onBrand.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 10,
              width: 62,
              decoration: BoxDecoration(
                color: onBrand.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      );
    }
    if (_mealError) {
      return Text(
        "불러오기 실패 · 당겨서 새로고침",
        style: TextStyle(fontSize: 11, color: onBrand.withValues(alpha: 0.78)),
      );
    }
    if (_nextMealItems.isEmpty) {
      return Text(
        "등록된 식단 없음",
        style: TextStyle(
          fontSize: 11.5,
          color: onBrand.withValues(alpha: 0.72),
        ),
      );
    }
    return Text(
      _nextMealItems.take(3).join('\n'),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11.5,
        height: 1.45,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        color: onBrand,
      ),
    );
  }

  Widget _buildHeroBusBody(Color onBrand) {
    if (_busLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 14,
              width: 58,
              decoration: BoxDecoration(
                color: onBrand.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 10,
              width: 92,
              decoration: BoxDecoration(
                color: onBrand.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      );
    }
    if (_busError) {
      return Text(
        "불러오기 실패 · 당겨서 새로고침",
        style: TextStyle(fontSize: 11, color: onBrand.withValues(alpha: 0.78)),
      );
    }
    if (_busRealtime) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _busLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: onBrand,
              fontFeatures: KnueTokens.tabularFigures,
            ),
          ),
          const SizedBox(height: 3),
          // 화살표(↑↓) 대신 행선지 — 노선마다 "상행"의 뜻이 달라 화살표로는
          // 어느 쪽인지 알 수 없었다.
          _buildHeroBusDirectionRow(
            busDirectionLabel(_busRoute ?? '', BusDirection.outbound),
            _busUpNext,
            onBrand,
          ),
          const SizedBox(height: 2),
          _buildHeroBusDirectionRow(
            busDirectionLabel(_busRoute ?? '', BusDirection.inbound),
            _busDownNext,
            onBrand,
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _busLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 19,
            height: 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: onBrand,
            fontFeatures: KnueTokens.tabularFigures,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _busRemainingHint,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.25,
            fontWeight: FontWeight.w500,
            color: onBrand.withValues(alpha: 0.8),
            fontFeatures: KnueTokens.tabularFigures,
          ),
        ),
      ],
    );
  }

  /// 실시간 타일의 방향 한 줄: "↑ 4분 · 석소".
  /// 그 방향으로 오는 차가 없으면 흐리게 "-"만 남겨, 두 줄 높이를 유지한다
  /// (한쪽만 있을 때 타일 높이가 들쭉날쭉하지 않게).
  Widget _buildHeroBusDirectionRow(
    String label,
    BusArrival? arrival,
    Color onBrand,
  ) {
    final faded = onBrand.withValues(alpha: 0.48);
    if (arrival == null) {
      return Row(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10.5, height: 1.25, color: faded),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              "운행 없음",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, height: 1.25, color: faded),
            ),
          ),
        ],
      );
    }

    final mins = arrival.estimatedMinutes.round();
    final timeText = arrival.remainStops == 0
        ? "곧 도착"
        : (mins < 1 ? "곧 도착" : "$mins분");

    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: onBrand,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          timeText,
          style: TextStyle(
            fontSize: 12,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: onBrand,
            fontFeatures: KnueTokens.tabularFigures,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            arrival.currentStopName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: onBrand.withValues(alpha: 0.78),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // 2. 주요 서비스 빠른 실행 — 테마색 단일 톤 (2색 체계)
  // ---------------------------------------------------------------------

  Widget _buildQuickActionsGrid(Color themeClr, bool isDark) {
    // 공연·행사 캡션: 예정 행사 수를 라벨 아래 그레이로만 — 뱃지 금지.
    final String clubCaption = _clubLoading
        ? "확인 중"
        : _clubError
        ? "확인 실패"
        : _clubEvents.isEmpty
        ? "예정 없음"
        : "행사 ${_clubEvents.length}건";

    QuickAction item(IconData icon, String label, String caption, VoidCallback onTap, {String? tintKey}) =>
        QuickAction(
          label,
          _buildQuickActionItem(
            icon: icon,
            tint: KnueTokens.categoryColor(tintKey ?? label, isDark),
            label: label,
            caption: caption,
            isDark: isDark,
            onTap: onTap,
          ),
        );
    void push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

    // 두 줄, 기본 순서: 윗줄은 신입생이 첫 주에 가장 찾는 것(시간표·강의실·학사·연락처).
    // 꾹 누르면 떨리고 끌어서 순서를 바꾼다(quick_action_grid.dart). id는 이름이라 이름을 바꾸면 그 칸만 맨 뒤로 간다.
    // 게시판과 같은 잉크 팔레트로 칸끼리만 구분되게 한다.
    return KnueCard(
      isDark: isDark,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: QuickActionGrid(
        editing: _quickEditing,
        actions: [
          item(Icons.calendar_view_week_rounded, "시간표", "다음 수업", () => push(const TimetableScreen())),
          // 지도 탭 검색창에서 "자연관 302"를 치면 그 층이 열린다.
          item(Icons.meeting_room_rounded, "강의실", "건물·층 찾기", () {
            if (!RootNavigationScreen.switchTab(AppTab.map)) push(const CampusMapScreen());
          }),
          item(Icons.school_rounded, "학사", "졸업·규정", () => push(const AcademicGuideScreen())),
          item(Icons.phone_in_talk_rounded, "연락처", "교직원·과사무실",
              () => push(const StaffContactsScreen()), tintKey: '교직원 연락처'),
          item(Icons.campaign_rounded, "공지", "학교·학과", () => push(const NoticeScreen())),
          item(Icons.festival_rounded, "공연·행사", clubCaption, () => push(const ClubEventsScreen())),
          item(Icons.apartment_rounded, "자취방", "월세·연락처", () => push(const HousingScreen())),
          item(Icons.balance_rounded, "법률상식", "계약·알바·생활", () => push(const LegalTipsScreen())),
        ],
      ),
    );
  }

  Widget _buildQuickActionItem({
    required IconData icon,
    required Color tint,
    required String label,
    required String caption,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return AnimatedScaleButton(
      onTap: onTap,
      scaleFactor: 0.92,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              // 잉크 워시 배경 + 같은 색 아이콘 — 원색 스쿼클보다 훨씬 잔잔하다.
              color: tint.withValues(alpha: isDark ? 0.18 : 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: tint),
          ),
          const SizedBox(height: 7),
          // 다섯 칸이 되면서 좁은 폰에선 "공연·행사"가 칸보다 넓어질 수 있다.
          // 캡션과 같은 이유로 접히지 않고 줄어들게 한다.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
                color: isDark
                    ? const Color(0xFFE5E5EA)
                    : const Color(0xFF1C1C1E),
              ),
            ),
          ),
          const SizedBox(height: 1),
          // 긴 캡션("교직원·과사무실")도 좁은 폰에서 두 줄로 접히지 않고 칸에
          // 맞게 한 줄로 줄어들게 한다 — 접히면 옆 버튼들과 높이가 어긋난다.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              caption,
              maxLines: 1,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
                color: KnueTokens.caption(isDark),
                fontFeatures: KnueTokens.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 4. 학사일정 & D-Day (Inset Grouped)
  // ---------------------------------------------------------------------

  Widget _buildUpcomingInsetGroup(Color themeClr, bool isDark) {
    return KnueCard(
      key: const ValueKey('tour-upcoming'),
      isDark: isDark,
      child: _upcomingLoading
          ? const _AppleLoading()
          : _upcomingError
          ? _AppleErrorRetry(onRetry: _loadUpcoming)
          : Column(
              children: [
                // D-Day 목록
                if (_upcomingDdays.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _upcomingDdays.map((d) {
                        final left = d.daysLeft(DateTime.now());
                        // 2색 체계: 임박(D-3 이내)만 보조색(앰버)으로 켠다.
                        final urgent = left >= 0 && left <= 3;
                        final warmClr = KnueTokens.warm(isDark);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: urgent
                                ? warmClr.withValues(
                                    alpha: isDark ? 0.16 : 0.10,
                                  )
                                : (isDark
                                      ? const Color(0xFF2C2C2E)
                                      : const Color(0xFFF2F2F7)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatDday(left),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  fontFeatures: KnueTokens.tabularFigures,
                                  color: urgent ? warmClr : themeClr,
                                ),
                              ),
                              const SizedBox(width: 5),
                              // 제목이 길면 카드 밖으로 넘치지 않게 줄인다.
                              Flexible(
                                child: Text(
                                  d.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF1C1C1E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (_upcomingAcademic.isNotEmpty)
                    Divider(
                      height: 0.5,
                      thickness: 0.5,
                      color: isDark
                          ? const Color(0xFF2C2C2E)
                          : const Color(0xFFE5E5EA),
                    ),
                ],

                // 학사 일정 목록
                if (_upcomingAcademic.isEmpty && _upcomingDdays.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Center(
                      child: Text(
                        "예정된 일정이 없습니다",
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF8E8E93),
                        ),
                      ),
                    ),
                  )
                else if (_upcomingAcademic.isNotEmpty)
                  ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _upcomingAcademic.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 0.5,
                      indent: 48,
                      thickness: 0.5,
                      color: isDark
                          ? const Color(0xFF2C2C2E)
                          : const Color(0xFFE5E5EA),
                    ),
                    itemBuilder: (context, index) {
                      final event = _upcomingAcademic[index];
                      final dateStr =
                          "${event.startDate.month}/${event.startDate.day}";
                      return InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                CalendarScreen(initialDate: event.startDate),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              _TintSquircle(
                                icon: Icons.event_note_rounded,
                                tint: KnueTokens.accentForeground(
                                  themeClr,
                                  isDark,
                                ),
                                isDark: isDark,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  event.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF000000),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                dateStr,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: KnueTokens.tabularFigures,
                                  color: KnueTokens.caption(isDark),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: isDark
                                    ? const Color(0xFF48484A)
                                    : const Color(0xFFC7C7CC),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
    );
  }

  // ---------------------------------------------------------------------
  // 5. 키워드 맞춤 알림 (Inset Grouped)
  // ---------------------------------------------------------------------

  Widget _buildKeywordInsetGroup(Color themeClr, bool isDark) {
    final registeredKeywords = PreferencesService.noticeKeywords.value;

    return KnueCard(
      isDark: isDark,
      child: _keywordLoading
          ? const _AppleLoading()
          : _keywordError
          ? _AppleErrorRetry(onRetry: _loadKeywordAlerts)
          : (registeredKeywords.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        _TintSquircle(
                          icon: Icons.notifications_active_rounded,
                          tint: themeClr,
                          isDark: isDark,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "관심 키워드 등록",
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF000000),
                                ),
                              ),
                              Text(
                                "장학, 수강신청 등 키워드 알림 받기",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? const Color(0xFF8E8E93)
                                      : const Color(0xFF8E8E93),
                                ),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            KnueHaptics.selection();
                            showModalBottomSheet(
                              context: context,
                              backgroundColor: Colors.transparent,
                              isScrollControlled: true,
                              builder: (_) => KeywordSheet(color: themeClr),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: themeClr,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              "등록",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: KnueTokens.onAccent(themeClr),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : (_keywordMatches.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: Center(
                            child: Text(
                              "일치하는 새로운 키워드 공지가 없습니다",
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF8E8E93),
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _keywordMatches.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 0.5,
                            indent: 48,
                            thickness: 0.5,
                            color: isDark
                                ? const Color(0xFF2C2C2E)
                                : const Color(0xFFE5E5EA),
                          ),
                          itemBuilder: (context, index) {
                            final notice = _keywordMatches[index];
                            return _buildSettingsNoticeRow(
                              notice: notice,
                              // 게시판마다 고정 식별색 — 어느 게시판 글인지
                              // 제목을 읽기 전에 색으로 먼저 구분된다.
                              iconColor: KnueTokens.categoryColor(
                                notice.category,
                                isDark,
                              ),
                              icon: Icons.notifications_rounded,
                              isDark: isDark,
                              onTap: () => _openNoticeUrl(notice),
                            );
                          },
                        ))),
    );
  }

  // ---------------------------------------------------------------------
  // 6. 청람 공지사항 (Inset Grouped)
  // ---------------------------------------------------------------------

  Widget _buildNoticeInsetGroup(Color themeClr, bool isDark) {
    return KnueCard(
      isDark: isDark,
      child: _noticeLoading
          ? const _AppleLoading()
          : _noticeError
          ? _AppleErrorRetry(onRetry: _loadNoticePreview)
          : (_favNotices.isEmpty
                ? InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const NoticeScreen()),
                    ),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 18,
                        horizontal: 16,
                      ),
                      child: Row(
                        children: [
                          _TintSquircle(
                            icon: Icons.campaign_rounded,
                            tint: themeClr,
                            isDark: isDark,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "공지사항 바로가기",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF000000),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "대학소식, 학사공지 등 실시간 확인하기",
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? const Color(0xFF8E8E93)
                                        : const Color(0xFF8E8E93),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: isDark ? Colors.white38 : Colors.black26,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _favNotices.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 0.5,
                      indent: 48,
                      thickness: 0.5,
                      color: isDark
                          ? const Color(0xFF2C2C2E)
                          : const Color(0xFFE5E5EA),
                    ),
                    itemBuilder: (context, index) {
                      final notice = _favNotices[index];
                      return _buildSettingsNoticeRow(
                        notice: notice,
                        iconColor: KnueTokens.categoryColor(
                          notice.category,
                          isDark,
                        ),
                        icon: Icons.campaign_rounded,
                        isDark: isDark,
                        onTap: () => _openNoticeUrl(notice),
                      );
                    },
                  )),
    );
  }

  Widget _buildSettingsNoticeRow({
    required Notice notice,
    required Color iconColor,
    required IconData icon,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            _TintSquircle(icon: icon, tint: iconColor, isDark: isDark),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          // 뱃지도 아이콘과 같은 게시판 색을 옅게 깔아,
                          // 둘이 한 덩어리로 읽히게 한다.
                          color: iconColor.withValues(
                            alpha: isDark ? 0.20 : 0.11,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          notice.category,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: iconColor,
                          ),
                        ),
                      ),
                      if (notice.isNew) ...[
                        const SizedBox(width: 5),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            // 새 공지 = 시간 신호이므로 보조색(앰버).
                            color: KnueTokens.warm(isDark),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    notice.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : const Color(0xFF000000),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: isDark ? const Color(0xFF48484A) : const Color(0xFFC7C7CC),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 헬퍼 메소드
  // ---------------------------------------------------------------------

  Future<void> _openNoticeUrl(Notice notice) async {
    final url = notice.link;
    if (url.isNotEmpty) AppAnalytics.logNoticeOpen(notice.group);
    if (url.isEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NoticeScreen()),
      );
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NoticeScreen()),
      );
    }
  }

  /// 이번 접속에 쓸 인사말. 날씨가 로드되면 날씨 맞춤형 멘트로 업데이트된다.
  String _greeting = pickGreeting(DateTime.now());
  AcademicPhase _academicPhase = AcademicPhase.none;

  String _formatDday(int left) {
    if (left == 0) return "D-DAY";
    return left > 0 ? "D-$left" : "D+${-left}";
  }

  // -----------------------------------------------------------------------
  // 6. 자취방 시세 제보 독려 카드
  // -----------------------------------------------------------------------

  Widget _buildHousingCurationCard(Color themeClr, bool isDark) {
    final accentFg = KnueTokens.accentForeground(themeClr, isDark);
    final onBrand = KnueTokens.onAccent(themeClr);

    return AnimatedScaleButton(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HousingScreen()),
      ),
      scaleFactor: 0.98,
      semanticLabel: '살고 계신 자취방 시세 제보하러 가기',
      child: KnueCard(
        isDark: isDark,
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentFg.withValues(alpha: isDark ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.apartment_rounded, size: 21, color: accentFg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      KnueStatusChip(
                        label: '익명 · 30초 완료',
                        isDark: isDark,
                        warm: true,
                      ),
                      Text(
                        '학우 참여 프로젝트',
                        style: TextStyle(
                          fontSize: 11,
                          color: KnueTokens.caption(isDark),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '살고 계신 자취방 시세를 알려주세요!',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '원룸·1.5룸·2룸 실제 보증금과 월세 제보가 다음 학기 집을 구하는 학우들에게 큰 도움이 돼요.',
                    style: TextStyle(
                      fontSize: 12,
                      color: KnueTokens.caption(isDark),
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 360px 폭에선 버튼과 안내 글이 한 줄에 다 들어가지 않는다.
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: themeClr,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_note_rounded,
                              size: 15,
                              color: onBrand,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '시세 제보하러 가기',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: onBrand,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '지도에서 건물 터치 ›',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: KnueTokens.caption(isDark),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// 컴포넌트: 테마색 워시 스쿼클 아이콘 (2색 체계)
// — 원색 배경 + 흰 아이콘이던 iOS 설정st 스쿼클을, 틴트 워시 배경 + 틴트
//   아이콘으로 바꿔 어떤 테마색에서도 무지개가 생기지 않게 한다.
// ===========================================================================

class _TintSquircle extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final bool isDark;

  const _TintSquircle({
    required this.icon,
    required this.tint,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: Icon(icon, size: 16, color: tint)),
    );
  }
}

// ===========================================================================
// 컴포넌트: 로딩 및 에러
// ===========================================================================

class _AppleLoading extends StatelessWidget {
  const _AppleLoading();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        children: [
          Row(
            children: [
              KnueSkeleton(width: 28, height: 28, radius: 8, isDark: isDark),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KnueSkeleton(
                      width: 140,
                      height: 11,
                      radius: 5,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 6),
                    KnueSkeleton(
                      width: double.infinity,
                      height: 12,
                      radius: 5,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              KnueSkeleton(width: 28, height: 28, radius: 8, isDark: isDark),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KnueSkeleton(
                      width: 110,
                      height: 11,
                      radius: 5,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 6),
                    KnueSkeleton(
                      width: double.infinity,
                      height: 12,
                      radius: 5,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AppleErrorRetry extends StatelessWidget {
  final VoidCallback onRetry;
  const _AppleErrorRetry({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded, size: 14),
          label: const Text("불러오기 실패 · 다시 시도", style: TextStyle(fontSize: 12)),
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFFFF3B30),
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 24),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    );
  }
}
