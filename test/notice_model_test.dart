import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/notice_model.dart';

void main() {
  test('Notice JSON 왕복 직렬화', () {
    final n = Notice(
      id: 12345,
      category: '학사공지',
      group: 'MAIN',
      title: '2026학년도 2학기 수강신청 안내',
      date: '2026-07-15',
      author: '교무처',
      link: 'https://www.knue.ac.kr/www/selectBbsNttView.do?nttNo=12345',
    );
    final restored = Notice.fromJson(n.toJson());
    expect(restored.id, 12345);
    expect(restored.category, '학사공지');
    expect(restored.group, 'MAIN');
    expect(restored.title, '2026학년도 2학기 수강신청 안내');
    // NEW는 저장하지 않고 볼 때 센다 — 한국 날짜 기준(UTC 7/14 15시 = 한국 7/15 0시).
    expect(restored.isNewOn(DateTime.utc(2026, 7, 14, 14, 59)), isFalse);
    expect(restored.isNewOn(DateTime.utc(2026, 7, 14, 15)), isTrue);
    expect(restored.isNewOn(DateTime.utc(2026, 7, 15, 15)), isFalse);
    expect(restored.isRead, false);
  });

  test('CalendarEvent.fromJson은 missing start/end를 throw하지 않음', () {
    final event = CalendarEvent.fromJson({'title': 'Test Event'});
    expect(event.title, 'Test Event');
    expect(event.startDate, isA<DateTime>());
    expect(event.endDate, isA<DateTime>());
  });
}
