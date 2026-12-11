// 관리자 수정(건물 수정·추가 건물·위치 표시)을 학생 기기가 언제 서버에서
// 다시 받는지(2026-10-08). 지도를 열 때마다 약 270건을 읽어 하루 읽기 한도가
// 찼다 — 판 번호가 그대로면 기기 캐시에서 읽는다.
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/housing_service.dart';

void main() {
  final now = DateTime(2026, 10, 8, 15);

  bool can({int? remote, int? synced, DateTime? at}) => canUseCachedHousingEdits(
        remoteVersion: remote,
        syncedVersion: synced,
        syncedAt: at,
        now: now,
      );

  test('판 번호가 그대로면 캐시 — 서버 읽기 0건', () {
    expect(can(remote: 7, synced: 7, at: now.subtract(const Duration(hours: 3))), isTrue);
  });

  test('관리자가 고쳐 판 번호가 바뀌었으면 서버에서', () {
    expect(can(remote: 8, synced: 7, at: now.subtract(const Duration(minutes: 5))), isFalse);
  });

  test('한 번도 서버에서 받은 적이 없으면 서버에서', () {
    expect(can(remote: 7, synced: null, at: null), isFalse);
  });

  test('판 번호를 못 읽으면(오프라인·읽기 한도) 캐시', () {
    expect(can(remote: null, synced: 7, at: now.subtract(const Duration(hours: 1))), isTrue);
  });

  test('하루가 지나면 판 번호가 같아도 한 번은 서버에서 — 옛 관리자 앱으로 고친 것도 퍼지게', () {
    expect(can(remote: 7, synced: 7, at: now.subtract(const Duration(hours: 25))), isFalse);
  });

  test('기기 시계가 거꾸로 가서 받은 시각이 미래면 서버에서', () {
    expect(can(remote: 7, synced: 7, at: now.add(const Duration(hours: 1))), isFalse);
  });

  group('안전 재수신 7일(2026-12-11)', () {
    bool canWeek(DateTime at, {int remote = 7}) => canUseCachedHousingEdits(
          remoteVersion: remote,
          syncedVersion: 7,
          syncedAt: at,
          now: now,
          maxAge: kHousingEditsSafetyRefetch,
        );

    test('판 번호가 그대로면 사흘 지나도 캐시', () {
      expect(canWeek(now.subtract(const Duration(days: 3))), isTrue);
    });
    test('판 번호가 바뀌면 방금 받았어도 바로 서버에서 — 업데이트 속도는 그대로', () {
      expect(canWeek(now.subtract(const Duration(minutes: 1)), remote: 8), isFalse);
    });
    test('7일이 넘으면 한 번은 서버에서', () {
      expect(canWeek(now.subtract(const Duration(days: 7, minutes: 1))), isFalse);
    });
  });

  group('needsFullReportsSync', () {
    bool full({
      bool force = false,
      int? remote = 3,
      int? synced = 3,
      Duration? sinceFull = const Duration(days: 1),
      int? lastAt = 1,
    }) =>
        needsFullReportsSync(
          force: force,
          remoteVersion: remote,
          syncedVersion: synced,
          lastFullAt: sinceFull == null ? null : now.subtract(sinceFull),
          lastReportedAtMs: lastAt,
          now: now,
        );

    test('평소엔 새 것만', () => expect(full(), isFalse));
    test('판 번호를 못 읽어도 새 것만', () => expect(full(remote: null), isFalse));
    test('관리자가 고치거나 지웠으면(판 번호 변경) 전부', () => expect(full(remote: 4), isTrue));
    test('처음이면 전부', () {
      expect(full(sinceFull: null), isTrue);
      expect(full(lastAt: null), isTrue);
    });
    test('관리자 화면(force)은 전부', () => expect(full(force: true), isTrue));
    test('마지막 전체 수신이 7일 넘으면 전부', () {
      expect(full(sinceFull: const Duration(days: 6, hours: 23)), isFalse);
      expect(full(sinceFull: kHousingReportsFullRefetch), isTrue);
    });
    test('기기 시계가 뒤로 가 미래로 적혀 있으면 전부', () {
      expect(full(sinceFull: const Duration(days: -1)), isTrue);
    });
    test('기준점이 미래(기기가 정한 시각의 제보)면 전부', () {
      final future = now.add(const Duration(days: 365)).millisecondsSinceEpoch;
      expect(full(lastAt: future), isTrue);
    });
  });

  group('reportsWatermark', () {
    final nowMs = now.millisecondsSinceEpoch;
    final poison = now.add(const Duration(days: 365)).millisecondsSinceEpoch;
    int mark({int? previous, bool full = false, List<int> stamps = const []}) =>
        reportsWatermark(previous: previous, full: full, stamps: stamps, now: now);

    test('가장 늦은 시각', () => expect(mark(previous: 5, stamps: [3, 9, 7]), 9));
    test('새 것만 받을 땐 이전 기준점을 지킨다', () => expect(mark(previous: 20, stamps: [3]), 20));
    test('미래 시각 문서는 건너뛴다', () {
      expect(mark(previous: 5, stamps: [poison, nowMs - 1000]), nowMs - 1000);
    });
    test('시계 오차(5분) 안은 받는다', () {
      final soon = now.add(const Duration(minutes: 4)).millisecondsSinceEpoch;
      expect(mark(stamps: [soon]), soon);
    });
    test('전체 수신은 이전 기준점을 버리고 다시 잡는다', () {
      expect(mark(previous: nowMs, full: true, stamps: [10, 20]), 20);
    });
    test('미래로 적힌 이전 기준점은 버린다', () {
      expect(mark(previous: poison, stamps: [10]), 10);
    });
  });
}
