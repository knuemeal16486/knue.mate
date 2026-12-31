/// D-day 항목. id는 생성 시각 밀리초 문자열 (uuid 미도입 방침).
class DdayItem {
  final String id;
  final String title;
  final DateTime date;

  DdayItem({required this.id, required this.title, required this.date});

  /// 남은 일수. 오늘이면 0, 지났으면 음수.
  int daysLeft(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    return target.difference(today).inDays;
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'date': date.toIso8601String()};

  factory DdayItem.fromJson(Map<String, dynamic> json) => DdayItem(
        id: json['id'] as String,
        title: json['title'] as String,
        date: DateTime.parse(json['date'] as String),
      );
}

/// 홈 카드에 올릴 D-Day. 남은 것을 가까운 순으로 먼저, 자리가 남으면 최근에 지난 것.
/// 지난 것이 앞자리를 차지해 다가오는 D-Day가 안 보이던 것을 막는다. 순수 함수 — 테스트 대상.
List<DdayItem> homeDdays(List<DdayItem> items, DateTime now, {int max = 3}) {
  final left = [for (final d in items) (d, d.daysLeft(now))]
    ..sort((a, b) {
      final pastA = a.$2 < 0, pastB = b.$2 < 0;
      if (pastA != pastB) return pastA ? 1 : -1;
      return pastA ? b.$2.compareTo(a.$2) : a.$2.compareTo(b.$2);
    });
  return [for (final (d, _) in left.take(max)) d];
}

/// 개인 일정 (캘린더 표시용)
class PersonalEvent {
  final String id;
  final String title;
  final DateTime date;

  PersonalEvent({required this.id, required this.title, required this.date});

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'date': date.toIso8601String()};

  factory PersonalEvent.fromJson(Map<String, dynamic> json) => PersonalEvent(
        id: json['id'] as String,
        title: json['title'] as String,
        date: DateTime.parse(json['date'] as String),
      );
}
