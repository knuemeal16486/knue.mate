import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/offline_cache.dart';

void main() {
  test('열쇠가 같으면 다시 그려도 같은 스트림(구독을 새로 만들지 않는다)', () {
    final s = KeyedStream<String, int>();
    var created = 0;
    Stream<int> make() {
      created++;
      return const Stream.empty();
    }

    final a = s.get('2026-12-11|a|lunch', make);
    for (var i = 0; i < 10; i++) {
      expect(identical(s.get('2026-12-11|a|lunch', make), a), isTrue);
    }
    expect(created, 1);
  });

  test('열쇠(날짜·식당·끼니)가 바뀌면 새로 만든다', () {
    final s = KeyedStream<String, int>();
    var created = 0;
    Stream<int> make() {
      created++;
      return const Stream.empty();
    }

    s.get('2026-12-11|a|lunch', make);
    s.get('2026-12-11|a|dinner', make);
    s.get('2026-12-11|a|dinner', make);
    expect(created, 2);
  });
}
