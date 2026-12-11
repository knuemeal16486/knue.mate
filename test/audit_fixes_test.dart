// 2026-11-29 점검에서 고친 것들.
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_model.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/keyword_alert_service.dart';
import 'package:knue_mate/meal_rating_service.dart';
import 'package:knue_mate/notice_model.dart';

Notice _n(int id, String board) => Notice(
    id: id, category: board, group: 'MAIN', title: '글 $id',
    date: '2026-11-29', author: '', link: '');

void main() {
  final now = DateTime(2026, 11, 29, 12);

  test('공용 버스 문서: 기기 시계가 느리면 최신으로 치지 않는다', () {
    DateTime ago(int s) => now.subtract(Duration(seconds: s));
    expect(isSharedBusFresh(ago(10), now, 45), isTrue);
    expect(isSharedBusFresh(ago(45), now, 45), isFalse);
    expect(isSharedBusFresh(ago(-5), now, 45), isTrue);
    expect(isSharedBusFresh(ago(-600), now, 45), isFalse);
    expect(isSharedBusFresh(null, now, 45), isFalse);
  });

  test('실패한 노선은 3분까지만 이전 값을 이어 쓴다', () {
    expect(canKeepFailedRoute(now.subtract(const Duration(minutes: 3)), now), isTrue);
    expect(canKeepFailedRoute(now.subtract(const Duration(minutes: 4)), now), isFalse);
    expect(canKeepFailedRoute(null, now), isFalse);
    expect(const RouteRemaining.failed(513).failed, isTrue);
    expect(const RouteRemaining(routeNumber: 513, arrivals: []).failed, isFalse);
  });

  test('노선을 받은 시각이 공용 문서를 거쳐도 남는다', () {
    final s = BusSummary(
      id: 1, number: '513', type: 'blue', direction: '', arrivals: const [],
      congestion: 'normal', isDirect: true, fetchedAt: now,
    );
    expect(BusSummary.fromJson(s.toJson()).fetchedAt, now);
    expect(BusSummary.fromJson(s.toJson()..remove('fetchedAt')).fetchedAt, isNull);
  });

  test('버스 알람: 울린 것은 빼고, 매일 반복이던 옛 알람은 취소 대상', () {
    final ms = now.millisecondsSinceEpoch;
    final r = pruneBusAlarms({'a': [1001, ms + 1], 'b': [1002, ms - 1], 'c': 77, 'd': 'x'}, now);
    expect(r.live, {'a': [1001, ms + 1]});
    expect(r.legacyIds, [77]);
  });

  group('알림 대상 게시판이 바뀔 때', () {
    List<int> ids(List<Notice> all, Set<String> scope, Set<String>? prev) => [
          for (final n in alertCandidates(
            all: all,
            current: [for (final n in all) if (scope.contains(n.category)) n],
            previousScope: prev,
          ))
            n.id,
        ];

    test('방금 추가한 게시판의 옛 글은 새 글이 아니다', () {
      final all = [_n(1, 'A'), _n(2, 'B')];
      expect(ids(all, {'A', 'B'}, {'A'}), [1]);
      expect(ids(all, {'A', 'B'}, {'A', 'B'}), [1, 2]);
      expect(ids(all, {'A', 'B'}, null), [1, 2]);
      expect(ids(all, {'B'}, {'*'}), [2]);
    });

    test('게시판을 빼서 밀려 올라온 글도 새 글이 아니다', () {
      final all = [for (var i = 0; i < 50; i++) _n(i, 'B'), _n(99, 'A')];
      expect(ids(all, {'A'}, {'A', 'B'}), isEmpty);
    });
  });

  test('별점 문서 번호는 firestore.rules의 검사식과 같다', () {
    expect(
      MealRatingService.ratingDocId(
        date: DateTime(2026, 1, 5), source: MealSource.a, type: MealType.lunch, uid: 'u'),
      '2026-01-05_a_lunch_u',
    );
  });
}
