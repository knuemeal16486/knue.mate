import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'constants.dart';
import 'home_widgets.dart';
import 'notice_feed.dart';
import 'notice_model.dart';
import 'notice_service.dart';
import 'offline_cache.dart';

const String kNoticeCheckTask = 'knue_notice_check_task';

/// 백그라운드 새 공지 확인 간격. iOS는 AppDelegate.swift에도 같은 값이 있다.
///
/// 학교가 아니라 중앙 수집 파일(GitHub Pages)을 보므로 학교 부담과 상관없다
/// (목록 7KB + 바뀐 게시판만). 예전엔 학교를 직접 받느라 2시간 → 4시간으로
/// 늘렸었다(2026-09-28 정보전산원 메일). 수집이 30분마다라 이보다 짧아도
/// 알림이 빨라지지 않는다.
const Duration kNoticeCheckInterval = Duration(hours: 1);

/// 비상 직접 모드(NoticeFeedSettings.direct)일 때 학교를 직접 받는 최소 간격.
/// 작업은 [kNoticeCheckInterval]마다 깨지만 학교에는 이 간격으로만 간다.
const Duration kNoticeDirectCheckGap = Duration(hours: 4);

/// scheduled 모드에서 다음 지정 시각까지 쌓아두는 공지 제목들.
const String _kPendingTitlesKey = 'notice_pending_digest_titles';

/// scheduled 모드에서 마지막으로 모아 보낸 시각(ISO8601). 하루 중 어느
/// 지정 시각까지 이미 보냈는지 판단하는 기준.
const String _kLastDigestSentAtKey = 'notice_last_digest_sent_at';

/// 최초 1회 시딩을 마쳤는지. [KeywordAlertService.checkAndNotify] 참고.
const String _kSeededKey = 'notice_alert_seeded';

/// 수집 파일로 바꾼 뒤 한 번 더 시딩했는지. 글 번호 계산이 바뀌어서
/// (stableNoticeId) 예전에 적어 둔 notified_ids와 하나도 안 맞는다 — 그대로
/// 두면 업데이트 직후 이미 본 글이 전부 새 글 알림으로 온다.
const String _kFeedSeededKey = 'notice_alert_seeded_feed';

/// 지난번에 알림 대상으로 본 게시판. '*' 하나면 전체 게시판.
const String _kScopeKey = 'notice_alert_scope';

/// 알림 대상 게시판이 바뀌었을 때, 새 글을 찾을 목록. 순수 함수 — 테스트 대상.
///
/// 지난번에도 대상이던 글([previousScope])만 남긴다. 방금 추가한 게시판의 글은
/// 적어 둔 적이 없어서 옛 글까지 전부 새 글로 잡힌다. 지난번과 **같은 목록의
/// 상위 50건**으로 잘라야, 게시판을 빼서 밀려 올라온 옛 글도 잡히지 않는다.
/// [previousScope]가 null이면 기록이 없는 것(업데이트 직후)이라 [current] 그대로다.
List<Notice> alertCandidates({
  required List<Notice> all,
  required List<Notice> current,
  required Set<String>? previousScope,
}) {
  if (previousScope == null) return current;
  final everything = previousScope.contains('*');
  final ids = {for (final n in current) n.id};
  return [
    for (final n in all
        .where((n) => everything || previousScope.contains(n.category))
        .take(50))
      if (ids.contains(n.id)) n,
  ];
}

/// 온디바이스 키워드 알림 (MoA notification_service.dart 로직 이식, Hive 제거)
class KeywordAlertService {
  /// 알림에 실을 공지 링크 — 누르면 그 글을 연다. 알림이 공지 하나만 담을 때만
  /// (여러 건을 묶은 알림은 앱만 연다). https·knue.ac.kr 계열만.
  static String? noticeAlertLink(
      {required List<Notice> fresh, required int stranded}) {
    if (stranded != 0 || fresh.length != 1) return null;
    final link = fresh.single.link;
    return widgetLinkAllowed(link) ? link : null;
  }

  /// 새로 알릴 공지 선별. 순수 함수 — 테스트 대상.
  /// 키워드가 비어 있으면 관심 게시판의 새 글 전부가 대상.
  static List<Notice> filterNewMatches({
    required List<Notice> notices,
    required List<String> keywords,
    required List<String> favBoards,
    required Set<String> notifiedIds,
  }) {
    final result = <Notice>[];
    for (final notice in notices.take(50)) {
      if (notifiedIds.contains(notice.id.toString())) continue;
      final inFav = favBoards.isEmpty || favBoards.contains(notice.category);
      if (!inFav) continue;
      final matches = keywords.isEmpty ||
          keywords.any(
              (kw) => notice.title.toLowerCase().contains(kw.toLowerCase()));
      if (matches) result.add(notice);
    }
    return result;
  }

  /// scheduled 모드에서 지금 모아둔 알림을 내보낼 때가 됐는지. 순수 함수 —
  /// 테스트 대상.
  ///
  /// 정확히 지정 시각(예: 9:00:00)에 맞춰 울리는 게 아니라 — 백그라운드
  /// 점검이 애초에 정확한 시각에 도는 걸 보장 못 한다(특히 iOS는 앱이
  /// 요청한 주기를 그대로 지키지 않고 시스템이 알아서 판단한다) — "오늘
  /// 지정 시각 중 이미 지난 것 중 가장 최근 것"을 계산해서, 마지막으로
  /// 보낸 시각이 그보다 이전이면 지금 보낸다. 점검이 몇 분~몇 시간 늦게
  /// 돌아도 그 다음 점검에서 놓치지 않고 한 번은 보낸다.
  static bool isDigestDue({
    required DateTime now,
    required List<int> targetHours,
    required DateTime? lastDigestSentAt,
  }) {
    DateTime? mostRecentCrossing;
    for (final h in targetHours) {
      if (h < 0 || h > 23) continue;
      final t = DateTime(now.year, now.month, now.day, h);
      if (!t.isAfter(now)) {
        if (mostRecentCrossing == null || t.isAfter(mostRecentCrossing)) {
          mostRecentCrossing = t;
        }
      }
    }
    if (mostRecentCrossing == null) return false; // 오늘 지정 시각이 아직 안 지남
    if (lastDigestSentAt == null) return true;
    return lastDigestSentAt.isBefore(mostRecentCrossing);
  }

  /// 백그라운드 task 본체. 디버그 버튼에서도 직접 호출 가능.
  ///
  /// 최초 실행(시딩): 앱을 막 깔았거나 이 기능이 배포된 직후엔
  /// `notified_ids`가 비어 있다. 그대로 diff를 돌리면 **이미 올라와 있던
  /// 공지 수십 건이 전부 "새 글"로 잡혀**, 설치하자마자 "새 공지사항 30건"
  /// 알림이 온다. 하나도 새롭지 않은데.
  /// 그래서 최초 1회는 지금 보이는 목록을 조용히 기록만 하고 알림은 보내지
  /// 않는다. (ClubEventAlertService가 같은 이유로 이미 이렇게 하고 있다.)
  static Future<void> checkAndNotify() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(PreferencesService.keyNoticeAlarm) ?? true)) return;

    final keywords =
        prefs.getStringList(PreferencesService.keyNoticeKeywords) ?? [];
    final favBoards =
        prefs.getStringList(PreferencesService.keyFavBoards) ?? [];

    await NoticeFeedSettings.loadCached();
    final List<Notice> notices;
    final List<Notice> all;
    final Set<String>? scope;
    if (NoticeFeedSettings.direct) {
      // 비상 직접 모드: 알릴 게시판만 학교에서 받는다(backgroundNoticeBoards).
      if (!await PersistentThrottle.tryAcquire(
        'notice_bg_direct',
        'all',
        kNoticeDirectCheckGap,
      )) {
        return;
      }
      notices = await KnueScraper().fetchAllNotices(
        forceRefresh: true,
        onlyCategories: backgroundNoticeBoards(favBoards, keywords),
      );
      all = notices;
      scope = backgroundNoticeBoards(favBoards, keywords).toSet();
    } else {
      await NoticeFeed.sync(force: true);
      scope = feedAlertBoards(favBoards, keywords);
      final cached = await NoticeCache.load() ?? const <Notice>[];
      // 캐시엔 직접 받던 때의 글(옛 번호)이 섞여 있을 수 있다(그 게시판 파일을
      // 아직 못 받았으면). 번호는 링크로 정해지므로 여기서 다시 계산해 맞춘다.
      all = [for (final n in cached) withStableId(n)];
      notices = [
        for (final n in all)
          if (scope == null || scope.contains(n.category)) n,
      ];
      // 수집 파일 번호로는 처음이면 조용히 적어만 둔다.
      if (!(prefs.getBool(_kFeedSeededKey) ?? false)) {
        if (notices.isEmpty) return;
        await prefs.setBool(_kFeedSeededKey, true);
        await prefs.setBool(_kSeededKey, true);
        await prefs.setStringList(_kScopeKey, scope?.toList() ?? const ['*']);
        await _rememberScanned(
          prefs,
          prefs.getStringList('notified_ids') ?? [],
          notices,
        );
        return;
      }
    }
    if (notices.isEmpty) return;
    final notified = prefs.getStringList('notified_ids') ?? [];

    if (!(prefs.getBool(_kSeededKey) ?? false)) {
      await prefs.setBool(_kSeededKey, true);
      // 이미 쓰던 사람은 notified_ids가 차 있다 — 그건 시딩이 끝난 것과
      // 같으므로 조용히 넘기지 않고 평소대로 진행한다. 안 그러면 업데이트
      // 직후 한 차례 알림을 통째로 건너뛴다.
      if (notified.isEmpty) {
        await prefs.setStringList(_kScopeKey, scope?.toList() ?? const ['*']);
        await _rememberScanned(prefs, notified, notices);
        return;
      }
    }

    final previousScope = prefs.getStringList(_kScopeKey)?.toSet();
    await prefs.setStringList(_kScopeKey, scope?.toList() ?? const ['*']);

    final newItems = filterNewMatches(
      notices: alertCandidates(
        all: all,
        current: notices,
        previousScope: previousScope,
      ),
      keywords: keywords,
      favBoards: favBoards,
      notifiedIds: notified.toSet(),
    );

    await _rememberScanned(prefs, notified, notices);

    // 백그라운드 isolate라 PreferencesService의 ValueNotifier는 못 믿는다
    // (메인 isolate에서 로드된 값이라 여기선 비어 있을 수 있다) — 항상
    // SharedPreferences에서 직접 읽는다. 나머지 코드도 이미 이 방식.
    final modeRaw = prefs.getString(PreferencesService.keyNoticeAlertMode);
    final scheduled = modeRaw == NoticeAlertMode.scheduled.name;

    if (!scheduled) {
      // scheduled 모드였다가 방금 instant로 바꿨을 수 있다 — 그때 쌓여 있던
      // 항목을 여기서 안 비우면, instant 모드는 이 목록을 아예 안 쳐다보니
      // 영영 안 보내지고 다음에 scheduled로 되돌릴 때까지 방치된다.
      final strandedPending = prefs.getStringList(_kPendingTitlesKey) ?? [];
      final toSend = [
        ...strandedPending,
        ...newItems.map((n) => '[${n.category}] ${n.title}'),
      ];
      if (strandedPending.isNotEmpty) {
        await prefs.setStringList(_kPendingTitlesKey, []);
      }
      if (toSend.isEmpty) return;
      await _sendDigest(toSend,
          link: noticeAlertLink(
              fresh: newItems, stranded: strandedPending.length));
      return;
    }

    // scheduled 모드 — 지정 시각이 아니면 쌓아만 두고 알림은 안 보낸다.
    final pending = prefs.getStringList(_kPendingTitlesKey) ?? [];
    if (newItems.isNotEmpty) {
      pending.addAll(newItems.map((n) => '[${n.category}] ${n.title}'));
      await prefs.setStringList(_kPendingTitlesKey, pending);
    }
    if (pending.isEmpty) return;

    final hours = (prefs.getStringList(PreferencesService.keyNoticeAlertHours) ??
            ['9', '18'])
        .map((s) => int.tryParse(s))
        .whereType<int>()
        .where((h) => h >= 0 && h <= 23)
        .toList();
    // 저장값이 비었거나 전부 손상됐으면 기본값으로. 0개로 두면 isDigestDue가
    // 늘 false라 쌓아만 두고 알림이 영영 안 간다 — loadSettings도 같은
    // 이유로 같은 대비를 한다.
    if (hours.isEmpty) hours.addAll([9, 18]);
    final lastSentRaw = prefs.getString(_kLastDigestSentAtKey);
    final lastSent = lastSentRaw != null ? DateTime.tryParse(lastSentRaw) : null;

    if (!isDigestDue(
        now: DateTime.now(), targetHours: hours, lastDigestSentAt: lastSent)) {
      return;
    }

    await _sendDigest(pending);
    await prefs.setStringList(_kPendingTitlesKey, []);
    await prefs.setString(
        _kLastDigestSentAtKey, DateTime.now().toIso8601String());
  }

  /// 이번에 훑어본 상위 50건을 "알림 완료"로 기록해 같은 글이 다시 잡히지
  /// 않게 한다. 목록이 무한히 커지지 않도록 최근 200건만 남긴다.
  static Future<void> _rememberScanned(
    SharedPreferences prefs,
    List<String> notified,
    List<Notice> notices,
  ) async {
    final allScanned = {for (final n in notices.take(50)) n.id.toString()};
    // 아직 목록에 있는 글은 맨 뒤로 옮긴다. 안 그러면 200건에서 먼저 잘린다.
    final merged = {
      ...notified.where((id) => !allScanned.contains(id)),
      ...allScanned,
    }.toList();
    final trimmed = merged.length > 200
        ? merged.sublist(merged.length - 200)
        : merged;
    await prefs.setStringList('notified_ids', trimmed);
  }

  /// "[게시판] 제목" 형태로 미리 포맷된 목록을 알림 1건으로 내보낸다.
  /// instant 모드의 방금 찾은 새 글, scheduled 모드의 그동안 쌓인 목록 둘 다 이걸 쓴다.
  static Future<void> _sendDigest(List<String> formattedTitles,
      {String? link}) async {
    if (formattedTitles.isEmpty) return;
    final ns = NotificationService();
    await ns.init();
    final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (formattedTitles.length == 1) {
      await ns.showNotification(id, '새 공지사항', formattedTitles.first,
          payload: link);
    } else {
      await ns.showNotification(
        id,
        '새 공지사항 ${formattedTitles.length}건',
        '${formattedTitles.first} 외 ${formattedTitles.length - 1}건',
      );
    }
  }

  /// 설정 상태에 맞춰 periodic task 등록/해제
  static Future<void> syncRegistration() async {
    if (kIsWeb) return;
    try {
      // 키워드가 비어 있어도 filterNewMatches는 "즐겨찾기 게시판 전체 알림"으로
      // 동작하도록 설계돼 있다(문서화된 의도, notice_screen.dart의 안내 문구도
      // 같은 내용). 예전엔 여기서 keywords.isNotEmpty까지 같이 요구해서, 키워드를
      // 전부 지우면 그 의도와 반대로 백그라운드 작업 자체가 등록조차 안 돼
      // 알림이 완전히 끊겼다 — 스위치는 켜져 있는데 아무 일도 안 일어나는 상태.
      final on = PreferencesService.noticeAlarmOn.value;
      if (on) {
        await Workmanager().registerPeriodicTask(
          kNoticeCheckTask,
          kNoticeCheckTask,
          frequency: kNoticeCheckInterval,
          constraints: Constraints(networkType: NetworkType.connected),
          // keep이면 이미 등록된 기기는 옛 간격(2·4시간)을 그대로 쓴다.
          // update는 간격만 바꾸고 예정된 실행 시각은 유지한다.
          existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        );
      } else {
        await Workmanager().cancelByUniqueName(kNoticeCheckTask);
      }
    } catch (e) {
      debugPrint('keyword alert registration error: $e');
    }
  }
}
