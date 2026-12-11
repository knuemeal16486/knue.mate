import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/native_ad_card.dart';

void main() {
  final t0 = DateTime(2026, 12, 11, 12);

  group('shouldRequestNativeAd', () {
    test('맡아 둔 광고가 없으면 요청한다', () {
      expect(shouldRequestNativeAd(cachedAt: null, now: t0), isTrue);
    });
    test('55분 안이면 다시 쓴다', () {
      expect(
        shouldRequestNativeAd(
          cachedAt: t0,
          now: t0.add(const Duration(minutes: 54, seconds: 59)),
        ),
        isFalse,
      );
    });
    test('55분이 되면 새로 받는다', () {
      expect(
        shouldRequestNativeAd(cachedAt: t0, now: t0.add(kNativeAdMaxAge)),
        isTrue,
      );
    });
  });

  group('NativeAdPool', () {
    late List<String> disposed;
    late NativeAdPool<String> pool;
    late int requests;

    setUp(() {
      disposed = [];
      pool = NativeAdPool(disposed.add);
      requests = 0;
    });

    /// 카드 하나가 화면에 올라왔다 내려가는 것(탭 한 번 다녀오기).
    void visit(String key, DateTime now) {
      final cached = pool.take(key, now);
      final (ad, loadedAt) = cached ?? ('ad${++requests}', now);
      pool.giveBack(key, ad, loadedAt);
    }

    test('탭을 10번 오가도 자리마다 한 번만 요청한다', () {
      for (var i = 0; i < 10; i++) {
        visit('home/false', t0.add(Duration(minutes: i)));
        visit('meal/true', t0.add(Duration(minutes: i)));
      }
      expect(requests, 2);
      expect(disposed, isEmpty);
    });

    test('수명이 끝나면 버리고 한 번 더 요청한다', () {
      visit('meal/true', t0);
      visit('meal/true', t0.add(kNativeAdMaxAge));
      expect(requests, 2);
      expect(disposed, ['ad1']);
    });

    test('같은 자리 둘이 동시에 떠도 한 광고를 같이 쓰지 않는다', () {
      pool.giveBack('meal/true', 'a', t0);
      expect(pool.take('meal/true', t0)?.$1, 'a');
      expect(pool.take('meal/true', t0), isNull); // 둘째는 새로 받아야 한다
    });

    test('같은 자리에 둘이 돌아오면 더 최근 것만 남긴다', () {
      pool.giveBack('meal/true', 'old', t0);
      pool.giveBack('meal/true', 'new', t0.add(const Duration(minutes: 1)));
      pool.giveBack('meal/true', 'older', t0.subtract(const Duration(minutes: 1)));
      expect(disposed, ['old', 'older']);
      expect(pool.take('meal/true', t0)?.$1, 'new');
    });

    test('크기가 다르면 다른 자리다', () {
      pool.giveBack('home/false', 'big', t0);
      expect(pool.take('home/true', t0), isNull);
      expect(pool.take('home/false', t0)?.$1, 'big');
    });
  });
}
