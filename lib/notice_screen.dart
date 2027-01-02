import 'dart:async';

import 'analytics.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'constants.dart';
import 'features/notice/notice_bookmark_service.dart';
import 'keyword_alert_service.dart';
import 'notice_feed.dart';
import 'notice_model.dart';
import 'notice_service.dart';
import 'ui_utils.dart';

/// 청람공지 화면. 중앙 수집 파일(NoticeFeed)로 받은 전체 게시판 공지를 게시판
/// 그룹별로 모아 보여주고, 즐겨찾기 게시판/키워드 알림을 관리한다.
class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key});
  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen>
    with SingleTickerProviderStateMixin {
  final _scraper = KnueScraper();
  List<Notice> _notices = [];
  bool _loading = true;
  bool _loadInFlight = false; // 중복 새로고침(연타)이 서로 다른 결과로 캐시를 덮어쓰지 않도록
  String? _selectedCategory; // null = 전체
  DateTime? _lastUpdated;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  Timer? _searchDebounce;

  // ── 2단 탭(큰 탭 → 하위 탭) ───────────────────────────────────────────
  //
  // 큰 탭: "공지사항" / "대학/대학원". 하위 탭은 그 안의 학사안내·교류
  // 프로그램·캠퍼스 생활 또는 제1~4대학·대학원. noticeTabStructure(순서
  // 보장을 위해 keys를 한 번 뽑아둔다) 기준.
  late final List<String> _mainTabNames = KnueScraper.noticeTabStructure.keys
      .toList();
  late final TabController _mainTabController = TabController(
    length: _mainTabNames.length,
    vsync: this,
  );
  String? _selectedSubGroup; // null = 그 큰 탭 안에서 "전체"

  String get _currentMainTab => _mainTabNames[_mainTabController.index];

  Map<String, List<String>> get _currentSubGroups =>
      KnueScraper.noticeTabStructure[_currentMainTab]!;

  /// 지금 큰 탭(선택된 하위 탭이 있으면 그 안으)의 게시판 이름 전체.
  Set<String> get _currentTabCategories {
    if (_selectedSubGroup != null) {
      return _currentSubGroups[_selectedSubGroup]!.toSet();
    }
    return _currentSubGroups.values.expand((v) => v).toSet();
  }

  /// [category]가 속한 하위 탭 이름. 못 찾으면 null.
  String? _subGroupOf(String mainTab, String category) {
    for (final entry in KnueScraper.noticeTabStructure[mainTab]!.entries) {
      if (entry.value.contains(category)) return entry.key;
    }
    return null;
  }

  // ── 파생 상태 캐시 ────────────────────────────────────────────────────
  //
  // 아래 값들은 모두 (_notices, _selectedCategory, _searchQuery)에서만 나온다.
  // 예전에는 getter로 두어 **매 프레임마다** 공지 500건을 toLowerCase()로
  // 훑고, 게시판 50개를 정렬해 칩을 전부 다시 만들었다. 스크롤·타이핑 때
  // 눈에 띄게 버벅인 원인이라 입력이 바뀔 때만 계산하도록 바꿨다.
  List<Notice> _filtered = const [];
  bool _failedBoard = false;

  /// 마지막 받기가 실패했는지(수집 파일에 닿지 못했다).
  bool _syncFailed = false;

  /// 보고 있는 게시판들의 가장 오래된 마지막 수집 시각(수집 파일 기준).
  DateTime? _feedOldest;
  /// 제목 소문자 사본. 검색할 때마다 새로 만들지 않도록 미리 계산해 둔다.
  final Map<String, String> _lowerTitleCache = {};

  @override
  void initState() {
    super.initState();
    _load();
    NoticeBookmarkService.load();
    // 홈 화면·백그라운드 작업이 캐시를 새로 채우면 화면도 따라 바뀌도록 구독.
    NoticeCache.revision.addListener(_onCacheUpdated);
    // 홈 화면·백그라운드가 받은 수집 목록(마지막 수집 시각)도 바로 반영한다.
    NoticeFeed.boards.addListener(_onFeedBoardsChanged);
    _mainTabController.addListener(_onMainTabChanged);
    PreferencesService.favoriteBoards.addListener(_onFavoritesChanged);
  }

  @override
  void dispose() {
    PreferencesService.favoriteBoards.removeListener(_onFavoritesChanged);
    NoticeCache.revision.removeListener(_onCacheUpdated);
    NoticeFeed.boards.removeListener(_onFeedBoardsChanged);
    _mainTabController.removeListener(_onMainTabChanged);
    _mainTabController.dispose();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 큰 탭을 넘길 때: 하위 탭 선택은 초기화하고, "대학/대학원"으로 넘어간
  /// 거면 고정(즐겨찾기)해둔 학과가 있는지 봐서 있으면 바로 그 학과로
  /// 점프한다 — 학과 공지는 보통 자기 학과 하나만 보니, 제1~4대학을 매번
  /// 뒤지게 하고 싶지 않다.
  void _onMainTabChanged() {
    if (_mainTabController.indexIsChanging) return; // 스와이프 중간 값 무시
    setState(() {
      _selectedSubGroup = null;
      _selectedCategory = null;

      if (_currentMainTab == '대학/대학원') {
        final favBoards = PreferencesService.favoriteBoards.value;
        final deptCategories = _currentSubGroups.values.expand((v) => v);
        final pinned = favBoards.firstWhere(
          deptCategories.contains,
          orElse: () => '',
        );
        if (pinned.isNotEmpty) {
          _selectedSubGroup = _subGroupOf('대학/대학원', pinned);
          _selectedCategory = pinned;
        }
      }
      _recomputeDerived();
    });
    _load(); // 새로 보게 된 범위를 받는다
  }

  /// 학과를 ★로 고정하면 받는 범위가 달라진다([대학/대학원] 전체).
  void _onFavoritesChanged() {
    if (mounted) _load();
  }

  void _onFeedBoardsChanged() {
    if (mounted) setState(_recomputeDerived);
  }

  Future<void> _onCacheUpdated() async {
    if (_loadInFlight) return; // 직접 요청한 갱신 결과는 _load()가 이미 반영함
    final list = await NoticeCache.load();
    final ts = await NoticeCache.lastUpdated();
    if (mounted && list != null) {
      setState(() {
        _notices = list;
        _lastUpdated = ts;
        _recomputeDerived();
      });
    }
  }

  /// 타이핑할 때마다 500건을 훑으면 입력이 밀린다. 잠깐 멈췄을 때만 거른다.
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() {
        _searchQuery = value;
        _recomputeDerived();
      });
    });
  }

  /// 비상 직접 모드(NoticeFeedSettings.direct)일 때 학교에서 받을 게시판 —
  /// 보고 있는 범위만([noticeFetchScope]). 정보전산원이 "기기에서 직접 요청할
  /// 때는 선택한 게시판만" 받아 달라고 했다(2026-10-02). 평소(수집 파일)에는
  /// 쓰지 않는다 — 수집 파일엔 전체 게시판이 들어 있다.
  Set<String> get _fetchScope => noticeFetchScope(
        mainTab: _currentMainTab,
        subGroup: _selectedSubGroup,
        category: _selectedCategory,
        favorites: PreferencesService.favoriteBoards.value,
      );

  /// 받는 중에 탭·게시판을 또 바꿨는지. 끝나면 새 범위로 한 번 더 받는다.
  bool _loadAgain = false;

  /// 받아 둔 목록을 먼저 보여 주고 수집 파일에서 바뀐 게시판을 받는다
  /// (자동은 [kNoticeFeedAutoGap]마다). [force](당겨서 새로 고침)면 지금 받는다.
  Future<void> _load({bool force = false}) async {
    if (_loadInFlight) {
      _loadAgain = true;
      return;
    }
    _loadInFlight = true;
    setState(() => _loading = true);
    try {
      final cached = await NoticeCache.load();
      if (mounted && cached != null) {
        setState(() {
          _notices = cached;
          _recomputeDerived();
        });
      }
      final ok = await NoticeFeed.refresh(
        directScope: _fetchScope,
        force: force,
      );
      _syncFailed = !ok;
      final list = await NoticeCache.load() ?? <Notice>[];
      final ts = await NoticeCache.lastUpdated();
      if (mounted) {
        setState(() {
          _notices = list;
          _lastUpdated = ts;
          _loading = false;
          _recomputeDerived();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _recomputeDerived();
        });
      }
    } finally {
      _loadInFlight = false;
      if (_loadAgain && mounted) {
        _loadAgain = false;
        _load();
      }
    }
  }

  /// 실제로 크롤링되는 게시판 카테고리 이름 집합 (실패 게시판 판정에 사용).
  /// 'LINK:' 접두사가 붙은 게시판(예: 외부 카페 링크)은 의도적으로 크롤링 대상에서
  /// 제외되어 항상 0건을 반환하므로, 실패 판정 대상에서도 제외한다.
  Set<String> get _allCategories {
    final names = <String>{};
    for (final group in _scraper.boardGroups.values) {
      for (final entry in group.entries) {
        if (!entry.value.startsWith('LINK:')) {
          names.add(entry.key);
        }
      }
    }
    return names;
  }

  /// 크롤링하지 않고 외부 사이트로 넘기는 게시판의 주소.
  /// (초등교육과는 학과 공지를 다음 카페에서만 올린다.)
  String? _linkOnlyUrl(String? category) {
    if (category == null) return null;
    for (final group in _scraper.boardGroups.values) {
      final url = group[category];
      if (url != null && url.startsWith('LINK:')) return url.substring(5);
    }
    return null;
  }

  /// 선택된 카테고리(또는 전체) + 검색어로 걸러낸 공지 목록.
  /// 검색은 선택된 게시판 범위 안에서만 적용된다(MoA의 검색 범위 동작과 동일).
  /// 목록·배너를 다시 계산한다. 입력(_notices/_selectedCategory/_searchQuery)이
  /// 바뀌는 지점에서만 부르고, build에서는 결과만 읽는다.
  void _recomputeDerived() {
    // 게시판을 하나 고르지 않았으면(전체) 지금 보고 있는 큰 탭(+하위 탭)
    // 범위로 좁힌다 — "대학/대학원" 탭에서 아무것도 안 골랐는데 입찰공고
    // 같은 학사 공지까지 섞여 나오면 안 된다.
    final scope = _currentTabCategories;
    final base = _selectedCategory == null
        ? _notices.where((n) => scope.contains(n.category)).toList()
        : _notices.where((n) => n.category == _selectedCategory).toList();

    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) {
      _filtered = base;
    } else {
      _filtered = base.where((n) {
        final lower =
            _lowerTitleCache[n.title] ??= n.title.toLowerCase();
        return lower.contains(q);
      }).toList();
    }

    final viewing =
        _selectedCategory != null ? {_selectedCategory!} : scope;
    final feed = feedScopeStatus(NoticeFeed.boards.value, viewing);
    _feedOldest = feed.oldest;

    if (_loading) {
      _failedBoard = false;
    } else if (!NoticeFeedSettings.direct) {
      // 보고 있는 게시판인데 글이 하나도 없다: 수집기가 그 게시판을 아직 못
      // 받았거나, 이 기기가 수집 파일에 닿지 못했다. 수집기가 받았는데 글이
      // 없는 게시판(0건)은 실패가 아니다.
      final present = _notices.map((n) => n.category).toSet();
      _failedBoard = viewing.intersection(_allCategories).any(
            (c) =>
                !present.contains(c) &&
                (_syncFailed || feed.missing.contains(c)),
          );
    } else if (_selectedCategory != null) {
      // 직접 모드: 받으려 한 게시판이 0건이면 실패로 본다.
      // LINK 게시판은 크롤링 대상이 아니라 0건이 정상이다.
      _failedBoard = _linkOnlyUrl(_selectedCategory) == null &&
          !_notices.any((n) => n.category == _selectedCategory);
    } else {
      // 받으려고 한 게시판만 본다. 아직 열어 보지 않은 학과는 받은 적이
      // 없을 뿐이지 실패한 게 아니다.
      final present = _notices.map((n) => n.category).toSet();
      final attempted = _fetchScope.intersection(_allCategories);
      _failedBoard = attempted.any((c) => !present.contains(c));
    }
  }

  /// 지금 큰 탭(+하위 탭) 범위의 게시판 이름 목록. 즐겨찾기(고정)를 앞으로
  /// 배치한다. 범위가 하위 탭 하나(최대 11개)로 좁아져서 예전처럼 50개를
  /// 매번 다시 정렬하는 비용 걱정 없이 그냥 매번 새로 계산한다.
  List<String> _boardEntriesFor(List<String> favBoards) {
    final names = _currentTabCategories.toList();
    // 즐겨찾기를 앞으로. 나머지는 noticeTabStructure에 적힌 순서를 지키도록 안정 정렬.
    names.sort((a, b) {
      final aFav = favBoards.contains(a);
      final bFav = favBoards.contains(b);
      if (aFav != bFav) return aFav ? -1 : 1;
      return 0;
    });
    return names;
  }

  Future<void> _openNotice(Notice notice) async {
    final uri = Uri.tryParse(notice.link);
    if (uri == null) return;
    AppAnalytics.logNoticeOpen(notice.group);
    try {
      // 인앱 브라우저(SFSafariViewController / Chrome Custom Tabs)로 열어
      // 공지를 읽고 뒤로가기로 앱에 매끄럽게 복귀할 수 있게 한다.
      final launched = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        // 실행 실패는 조용히 무시 (외부 브라우저 부재 등)
      }
    }
  }

  void _toggleFavoriteBoard(String category) {
    final current = List<String>.from(PreferencesService.favoriteBoards.value);
    if (current.contains(category)) {
      current.remove(category);
    } else {
      current.add(category);
    }
    PreferencesService.saveFavoriteBoards(current);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: themeColor,
      builder: (context, color, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final onBrand = KnueTokens.onAccent(color);
        return Scaffold(
          backgroundColor: KnueTokens.bg(isDark),
          appBar: AppBar(
            title: const Text("청람공지"),
            backgroundColor: Colors.transparent,
            flexibleSpace: AppleAppBarFlexibleSpace(
              themeColor: color,
              isDark: isDark,
            ),
            iconTheme: IconThemeData(color: onBrand),
            actions: [
              ValueListenableBuilder<List<Notice>>(
                valueListenable: NoticeBookmarkService.bookmarks,
                builder: (context, saved, _) => IconButton(
                  onPressed: () => _showBookmarksSheet(context),
                  tooltip: "저장한 공지",
                  icon: Badge(
                    isLabelVisible: saved.isNotEmpty,
                    label: Text('${saved.length}'),
                    child: Icon(
                      saved.isNotEmpty
                          ? Icons.bookmarks_rounded
                          : Icons.bookmarks_outlined,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _showKeywordSheet(context, color),
                icon: const Icon(Icons.notifications_outlined),
                tooltip: "키워드 관리",
              ),
              IconButton(
                onPressed: () {
                  KnueHaptics.light();
                  _load(force: true);
                },
                icon: const Icon(Icons.refresh),
                tooltip: "새로고침",
              ),
            ],
            bottom: TabBar(
              controller: _mainTabController,
              // '대학/대학원'만으로는 우리 과 공지가 여기 있는 줄 몰라서(신입생 점검, 2026-12-18) 보이는 이름만 바꾼다.
              tabs: _mainTabNames.map((name) => Tab(text: name == '대학/대학원' ? '학과·대학원' : name)).toList(),
              indicatorColor: onBrand,
              indicatorWeight: 2.5,
              indicatorSize: TabBarIndicatorSize.label,
              dividerColor: Colors.transparent,
              labelColor: onBrand,
              unselectedLabelColor: onBrand.withValues(alpha: 0.65),
              labelStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: Column(
            children: [
              KnueSearchBar(
                controller: _searchCtrl,
                query: _searchQuery,
                hintText: _selectedCategory == null
                    ? "전체 공지에서 제목 검색"
                    : "$_selectedCategory에서 제목 검색",
                onChanged: _onSearchChanged,
                onClear: () {
                  _searchDebounce?.cancel();
                  setState(() {
                    _searchQuery = "";
                    _recomputeDerived();
                  });
                },
                accentColor: color,
                isDark: isDark,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              ),
              _buildSubGroupChips(color, isDark),
              _buildBoardChips(color),
              if (_failedBoard) _buildFailureBanner(isDark),
              if (!NoticeFeedSettings.direct &&
                  isFeedStale(_feedOldest, DateTime.now()))
                _buildStaleBanner(isDark),
              if (_scopeHint case final hint?) _buildScopeHint(hint, isDark),
              Expanded(child: _buildNoticeList(color, isDark)),
              _buildFooter(isDark),
            ],
          ),
        );
      },
    );
  }

  /// 하위 탭(학사안내·교류 프로그램·캠퍼스 생활 또는 제1~4대학·대학원) 선택 줄.
  /// 여기서 고르면 그 아래 게시판 칩 줄이 그 범위로 좁혀진다.
  Widget _buildSubGroupChips(Color color, bool isDark) {
    final subGroups = _currentSubGroups.keys.toList();
    final accentFg = KnueTokens.accentForeground(color, isDark);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.4);
    return SizedBox(
      height: 36 * textScale,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
        itemCount: subGroups.length + 1, // +1 = "전체"
        itemBuilder: (context, index) {
          final label = index == 0 ? "전체" : subGroups[index - 1];
          final selected = index == 0
              ? _selectedSubGroup == null
              : _selectedSubGroup == label;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: () {
                KnueHaptics.selection();
                setState(() {
                  _selectedSubGroup = index == 0 ? null : label;
                  // 하위 탭을 바꿨는데 지금 고른 게시판이 그 범위 밖이면 비운다.
                  if (_selectedCategory != null &&
                      !_currentTabCategories.contains(_selectedCategory)) {
                    _selectedCategory = null;
                  }
                  _recomputeDerived();
                });
                _load(); // 새로 보게 된 범위를 받는다
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? accentFg.withValues(alpha: isDark ? 0.22 : 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    color: selected ? accentFg : KnueTokens.caption(isDark),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 외부 사이트에만 공지를 올리는 게시판 안내. 이 안내가 없으면
  /// "표시할 공지가 없습니다"만 뜨고 어디로 가야 하는지 알 길이 없다.
  Widget _buildExternalBoardNotice(String url, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          Icon(Icons.open_in_new, size: 36, color: color.withValues(alpha: 0.5)),
          const SizedBox(height: 12),
          Text(
            "$_selectedCategory 공지는 외부 사이트에만 올라옵니다",
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              final uri = Uri.tryParse(url);
              if (uri == null) return;
              try {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              } catch (_) {
                // 브라우저가 없으면 조용히 무시 (_openNotice와 동일)
              }
            },
            icon: const Icon(Icons.launch, size: 18),
            label: const Text("바로 가기"),
            style: FilledButton.styleFrom(backgroundColor: color),
          ),
        ],
      ),
    );
  }

  /// 비상 직접 모드에서 [대학/대학원]을 "전체"로 두면 고정한 학과만 받는다는
  /// 안내. 평소(수집 파일)엔 전체 학과가 다 있어서 띄우지 않는다.
  String? get _scopeHint {
    if (!NoticeFeedSettings.direct ||
        _currentMainTab != kNoticeOnDemandTab ||
        _selectedSubGroup != null ||
        _selectedCategory != null) {
      return null;
    }
    return _fetchScope.isEmpty
        ? '대학이나 학과를 고르면 그 공지를 불러와요. 자주 보는 학과는 ★로 고정해 두세요.'
        : '★로 고정한 학과만 새로 받아요. 다른 학과는 위에서 골라 주세요.';
  }

  Widget _buildScopeHint(String text, bool isDark) {
    return Container(
      width: double.infinity,
      color: Colors.blue.withValues(alpha: isDark ? 0.15 : 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: Colors.blue, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(color: Colors.blue, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildFailureBanner(bool isDark) {
    return Container(
      width: double.infinity,
      color: Colors.orange.withValues(alpha: isDark ? 0.15 : 0.1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              "일부 게시판을 불러오지 못했습니다",
              style: TextStyle(color: Colors.orange, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  /// 수집이 늦어지고 있다는 안내. 학교를 직접 받으러 가지 않고(학교 요청)
  /// 받아 둔 목록이 언제 것인지만 알린다.
  Widget _buildStaleBanner(bool isDark) {
    return Container(
      width: double.infinity,
      color: Colors.blueGrey.withValues(alpha: isDark ? 0.2 : 0.1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 18,
            color: isDark ? Colors.white60 : Colors.blueGrey,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "공지 갱신이 늦어지고 있어요. ${_formatTimestamp(_feedOldest!)} 목록이에요.",
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white70 : Colors.blueGrey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoardChips(Color color) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: PreferencesService.favoriteBoards,
      builder: (context, favBoards, child) {
        // 즐겨찾기(고정) 게시판을 먼저 배치. 지금 큰 탭(+하위 탭) 범위로 좁혀서 보여준다.
        final entries = _boardEntriesFor(favBoards);
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.4);

        return SizedBox(
          height: 48 * textScale,
          // ListView.builder — 게시판이 많을 수 있어 전부 미리 만들면 화면에
          // 들어오지도 않는 칩까지 매번 생성된다. 보이는 것만 만들게 바꿨다.
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            itemCount: entries.length + 1, // +1 = "전체"
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildChip(
                  label: "전체",
                  selected: _selectedCategory == null,
                  color: color,
                  onTap: () {
                    KnueHaptics.selection();
                    setState(() {
                      _selectedCategory = null;
                      _recomputeDerived();
                    });
                    _load();
                  },
                );
              }
              final category = entries[index - 1];
              return _buildChip(
                label: category,
                selected: _selectedCategory == category,
                color: color,
                onTap: () {
                  KnueHaptics.selection();
                  setState(() {
                    _selectedCategory = category;
                    _recomputeDerived();
                  });
                  _load(); // 고른 게시판을 받는다
                },
                isFavorite: favBoards.contains(category),
                onStarTap: () {
                  KnueHaptics.light();
                  _toggleFavoriteBoard(category);
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildChip({
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
    bool? isFavorite,
    VoidCallback? onStarTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onBrand = KnueTokens.onAccent(color);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3.5),
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onStarTap,
        child: Container(
          padding: EdgeInsets.only(
            left: onStarTap != null ? 4 : 12,
            right: 12,
          ),
          decoration: BoxDecoration(
            color: selected ? color : KnueTokens.surface(isDark),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? color : KnueTokens.hairline(isDark),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onStarTap != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onStarTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Icon(
                      isFavorite == true ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 16,
                      color: selected
                          ? onBrand
                          : (isFavorite == true
                              ? KnueTokens.warm(isDark)
                              : KnueTokens.caption(isDark)),
                    ),
                  ),
                ),
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? onBrand
                      : (isDark ? Colors.white : const Color(0xFF1C1C1E)),
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoticeList(Color color, bool isDark) {
    // 보고 있는 범위에 받아 둔 글이 없고 지금 받는 중이면 기다리게 한다.
    // (처음 여는 학과는 그 자리에서 받으므로 "표시할 공지가 없습니다"가 먼저
    //  뜨면 안 된다.)
    if (_loading && _filtered.isEmpty && _searchQuery.trim().isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: 5,
        itemBuilder: (_, _) => KnueCard(
          isDark: isDark,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  KnueSkeleton(width: 64, height: 18, radius: 6, isDark: isDark),
                  KnueSkeleton(width: 72, height: 12, radius: 4, isDark: isDark),
                ],
              ),
              const SizedBox(height: 10),
              KnueSkeleton(width: double.infinity, height: 15, radius: 5, isDark: isDark),
              const SizedBox(height: 6),
              KnueSkeleton(width: 180, height: 14, radius: 5, isDark: isDark),
            ],
          ),
        ),
      );
    }
    final list = _filtered;
    if (list.isEmpty) {
      final searching = _searchQuery.trim().isNotEmpty;
      final linkUrl = searching ? null : _linkOnlyUrl(_selectedCategory);
      return RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            Center(
              child: linkUrl == null
                  ? KnueEmptyState(
                      icon: searching
                          ? Icons.search_off_rounded
                          : Icons.campaign_outlined,
                      title: searching ? "검색 결과가 없습니다" : "표시할 공지가 없습니다",
                      subtitle: searching
                          ? "다른 키워드로 다시 검색해 보세요"
                          : "아래로 당겨서 새 공지를 불러올 수 있어요",
                      isDark: isDark,
                    )
                  : _buildExternalBoardNotice(linkUrl, color),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: list.length,
        itemBuilder: (context, index) => _buildNoticeCard(list[index], isDark),
      ),
    );
  }

  Widget _buildNoticeCard(Notice notice, bool isDark) {
    // 딱지는 테마색이 아니라 **게시판마다 고정된 색**을 쓴다. 전부 같은
    // 색이면 목록을 훑을 때 어느 게시판 글인지 제목을 읽어야만 알 수 있다.
    // 주요 게시판은 손으로 지정된 색, 학과 게시판은 이름 해시라 게시판이
    // 늘어나도 손볼 필요가 없다(KnueTokens.categoryColor).
    final color = KnueTokens.categoryColor(notice.category, isDark);
    return KnueCard(
      isDark: isDark,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
          onTap: () => _openNotice(notice),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // 날짜는 고정 폭으로 먼저 자리를 잡고, 배지 묶음이 남는 폭을
                    // 가져간다. 예전에는 배지가 Flexible 없이 Spacer와 함께 있어
                    // "지구과학교육과" 같은 긴 이름에서 Row가 넘치고 글씨가 잘렸다.
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                notice.category,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          if (notice.isNew) ...[
                            const SizedBox(width: 6),
                            KnueStatusChip(
                              label: "NEW",
                              isDark: isDark,
                              warm: true,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      notice.date,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        color: KnueTokens.caption(isDark),
                        fontFeatures: KnueTokens.tabularFigures,
                      ),
                    ),
                    const SizedBox(width: 2),
                    ValueListenableBuilder<List<Notice>>(
                      valueListenable: NoticeBookmarkService.bookmarks,
                      builder: (context, _, _) {
                        final saved = NoticeBookmarkService.isBookmarked(notice);
                        return Semantics(
                          button: true,
                          label: saved ? '북마크 해제' : '공지 북마크 저장',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () async {
                              KnueHaptics.light();
                              final added =
                                  await NoticeBookmarkService.toggle(notice);
                              if (!context.mounted) return;
                              showToast(
                                context,
                                added
                                    ? '공지를 북마크에 저장했어요'
                                    : '북마크에서 제거했어요',
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: KnueSpringScale(
                                scale: saved ? 1.16 : 1.0,
                                motion: KnueMotion.bouncy,
                                child: KnueFadeThroughSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  child: Icon(
                                    saved
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    key: ValueKey(saved),
                                    size: 19,
                                    color: saved
                                        ? KnueTokens.warm(isDark)
                                        : KnueTokens.caption(isDark),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  notice.title,
                  // 공지 제목은 길다. 2줄에서 자르면 핵심이 잘려나가는 경우가 많아
                  // 3줄까지 허용하고 줄간격을 넓혔다.
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(bool isDark) {
    // 수집 파일이면 보고 있는 게시판을 학교에서 마지막으로 확인한 시각.
    final at = NoticeFeedSettings.direct ? _lastUpdated : _feedOldest;
    final text = at == null
        ? "갱신 기록 없음"
        : "마지막 갱신: ${_formatTimestamp(at)}";
    return Container(
      width: double.infinity,
      // 폰 아래쪽 손잡이 줄(제스처 막대) 위에 놓는다.
      padding: EdgeInsets.fromLTRB(0, 8, 0, 8 + MediaQuery.paddingOf(context).bottom),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11,
          color: isDark ? Colors.white38 : Colors.black38,
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 60) return "방금 전";
    if (diff.inMinutes < 60) return "${diff.inMinutes}분 전";
    if (diff.inHours < 24) return "${diff.inHours}시간 전";
    return "${dt.year}.${dt.month.toString().padLeft(2, '0')}."
        "${dt.day.toString().padLeft(2, '0')} "
        "${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
  }

  void _showKeywordSheet(BuildContext context, Color color) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      isScrollControlled: true,
      builder: (sheetContext) => KeywordSheet(color: color),
    );
  }

  void _showBookmarksSheet(BuildContext context) {
    KnueHaptics.selection();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => NoticeBookmarksSheet(onOpen: _openNotice),
    );
  }
}

/// 저장한 공지(북마크) 목록 바텀시트.
class NoticeBookmarksSheet extends StatelessWidget {
  final ValueChanged<Notice> onOpen;
  const NoticeBookmarksSheet({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: ValueListenableBuilder<List<Notice>>(
            valueListenable: NoticeBookmarkService.bookmarks,
            builder: (context, items, _) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '저장한 공지 (${items.length})',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('닫기'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (items.isEmpty)
                    KnueEmptyState(
                      icon: Icons.bookmark_border_rounded,
                      title: '저장한 공지가 없어요',
                      subtitle: '중요한 공지의 북마크 아이콘을 눌러 스크랩해 보세요',
                      isDark: isDark,
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final notice = items[index];
                          final catColor = KnueTokens.categoryColor(
                            notice.category,
                            isDark,
                          );
                          return KnueCard(
                            isDark: isDark,
                            child: ListTile(
                              onTap: () {
                                Navigator.pop(context);
                                onOpen(notice);
                              },
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              title: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: catColor.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          notice.category,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: catColor,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        notice.date,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: KnueTokens.caption(isDark),
                                          fontFeatures:
                                              KnueTokens.tabularFigures,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    notice.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: IconButton(
                                tooltip: '북마크 해제',
                                icon: Icon(
                                  Icons.bookmark_remove_outlined,
                                  color: KnueTokens.caption(isDark),
                                ),
                                onPressed: () {
                                  KnueHaptics.light();
                                  NoticeBookmarkService.remove(notice);
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 키워드 관리 bottom sheet. 현재 키워드를 칩으로 보여주고 추가/삭제 시
/// PreferencesService.saveNoticeKeywords + KeywordAlertService.syncRegistration을 호출한다.
/// notice_alert_settings_screen.dart(설정 탭 → 공지 알림)에서도 그대로 재사용한다.
class KeywordSheet extends StatefulWidget {
  final Color color;
  const KeywordSheet({super.key, required this.color});

  @override
  State<KeywordSheet> createState() => KeywordSheetState();
}

class KeywordSheetState extends State<KeywordSheet> {
  late List<String> _keywords;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _keywords = List.from(PreferencesService.noticeKeywords.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _persist() async {
    await PreferencesService.saveNoticeKeywords(_keywords);
    await KeywordAlertService.syncRegistration();
  }

  void _addKeyword() {
    final text = _controller.text.trim();
    if (text.isEmpty || _keywords.contains(text)) return;
    setState(() {
      _keywords.add(text);
      _controller.clear();
    });
    _persist();
  }

  void _removeKeyword(String keyword) {
    setState(() => _keywords.remove(keyword));
    _persist();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text(
              "키워드 알림 관리",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              // 찾는 범위를 적어 둔다 — 학과 공지는 ★로 고정해야 알림이 온다.
              "등록한 키워드가 포함된 새 공지가 올라오면 알려드려요. "
              "★로 고정한 게시판에서 찾고, 고정한 게 없으면 "
              "${NoticeFeedSettings.direct ? "학교 대표 홈페이지 게시판" : "모든 게시판"}에서 찾아요.",
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            const SizedBox(height: 16),
            if (_keywords.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  "등록된 키워드가 없습니다. 키워드가 없으면 즐겨찾기 게시판의 모든 새 글을 알려드려요.",
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _keywords
                    .map((kw) {
                      final chipFg =
                          KnueTokens.accentForeground(widget.color, isDark);
                      return Chip(
                        label: Text(kw),
                        onDeleted: () => _removeKeyword(kw),
                        backgroundColor: chipFg.withValues(alpha: 0.12),
                        labelStyle: TextStyle(
                          color: chipFg,
                          fontWeight: FontWeight.w600,
                        ),
                        deleteIconColor: chipFg,
                      );
                    })
                    .toList(),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: "키워드 입력 (예: 장학금)",
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onSubmitted: (_) => _addKeyword(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _addKeyword,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.color,
                    foregroundColor: KnueTokens.onAccent(widget.color),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                  ),
                  child: const Text("추가"),
                ),
              ],
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
          ],
        ),
      ),
    );
  }
}
