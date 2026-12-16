/// 막차·첫차·다음 차 계산(2026-12-16). 시간표(`bus_timetable_data.dart`)만 읽는다 —
/// 네트워크 요청이 없고, 화면은 `features/bus/bus_day_cards.dart`가 그린다.
library;

import 'bus_timetable_data.dart';

/// '오늘 막차' 카드를 보이기 시작하는 시각. 학교로 들어오는 막차 중 가장 이른
/// 913번이 평동에서 21:25에 떠나서 그 전에는 보여야 한다(사용자 결정).
const int kLastBusCardFromHour = 21;

/// 카드가 보는 방향. 913은 교원대가 종점이 아니라 경유지라 나가는 쪽이 둘이다.
enum BusWay { toSchool, fromSchool }

/// 한 노선·한 방향의 하루 시간표.
class BusLine {
  final String route;

  /// 알람 키의 방향 — 시간표 탭의 directionKey와 같아야 종 모양이 서로 맞는다.
  final String directionKey;
  final String label;
  final BusWay way;
  final List<String> weekday;
  final List<String> holiday;

  /// 중간에 많이 타는 정류장. 시각은 출발 시각에 더한 어림값이라 "쯤"을 붙인다.
  final String? viaName;
  final int viaOffset;

  const BusLine({
    required this.route,
    required this.directionKey,
    required this.label,
    required this.way,
    required this.weekday,
    required this.holiday,
    this.viaName,
    this.viaOffset = 0,
  });

  List<String> timesOn(DateTime day) =>
      day.weekday >= DateTime.saturday ? holiday : weekday;
}

/// 시간표의 어느 한 차. [minutesLeft]는 지금부터 출발까지(음수면 이미 떠났다).
class BusDeparture {
  final BusLine line;
  final String time;
  final int minutesLeft;

  const BusDeparture(this.line, this.time, this.minutesLeft);

  bool get departed => minutesLeft < 0;

  /// "고속버스터미널 22:33쯤". 알려 줄 정류장이 없으면 null.
  String? get viaText {
    final name = line.viaName;
    final m = busMinutesOf(time);
    if (name == null || m == null) return null;
    return '$name ${busClockText(m + line.viaOffset)}쯤';
  }

  /// 중간 정류장까지 지났는지. 출발했어도 그 전이면 아직 탈 수 있다.
  bool get passedVia => minutesLeft + line.viaOffset < 0;
}

int? busMinutesOf(String time) {
  final p = time.split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  return h == null || m == null ? null : h * 60 + m;
}

String busClockText(int minutes) {
  final m = minutes % (24 * 60);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// "지금 출발"·"7분 뒤"·"1시간 뒤"·"1시간 10분 뒤"·"이미 출발".
String busEtaText(int minutes) {
  if (minutes < 0) return '이미 출발';
  if (minutes == 0) return '지금 출발';
  if (minutes < 60) return '$minutes분 뒤';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h시간 뒤' : '$h시간 $m분 뒤';
}

BusLine _line(String route, BusWay way, String label, {String? via}) {
  final key = way == BusWay.toSchool ? 'incoming' : 'outgoing';
  final table = BusTimetableData.schedules[route]?[key];
  return BusLine(
    route: route,
    directionKey: key,
    label: label,
    way: way,
    weekday: table?['weekday'] ?? const [],
    holiday: table?['holiday'] ?? const [],
    viaName: via,
    viaOffset: BusTimetableData.boardingStops[route]?[via] ?? 0,
  );
}

BusLine _knue913(String directionKey, String label, List<Route913Trip> trips) {
  final times = [for (final t in trips) t.knueTime];
  return BusLine(
    route: '913',
    directionKey: directionKey,
    label: label,
    way: BusWay.fromSchool,
    weekday: times,
    holiday: times,
  );
}

BusLine _pyeongdong913() {
  const trips = BusTimetableData.route913PyeongdongToMiho;
  final times = [for (final t in trips) t.originTime];
  return BusLine(
    route: '913',
    directionKey: 'incoming',
    label: '평동 출발',
    way: BusWay.toSchool,
    weekday: times,
    holiday: times,
    viaName: '교원대',
    // 교원대 시각은 차마다 시간표에 있다. 카드에는 막차만 나오므로 막차 간격을 쓴다.
    viaOffset: busMinutesOf(trips.last.knueTime)! -
        busMinutesOf(trips.last.originTime)!,
  );
}

/// 카드에 나오는 노선·방향 전부.
final List<BusLine> kBusLines = [
  _line('513', BusWay.fromSchool, '교원문화관 출발'),
  _line('514', BusWay.fromSchool, '교원문화관 출발'),
  _line('518', BusWay.fromSchool, '교원문화관 출발'),
  _knue913('knue_up', '미호종점 방면',
      BusTimetableData.route913PyeongdongToMiho),
  _knue913('knue_down', '평동 방면', BusTimetableData.route913MihoToPyeongdong),
  _line('513', BusWay.toSchool, '동부종점 출발', via: '고속버스터미널'),
  _line('514', BusWay.toSchool, '동부종점 출발', via: '현대백화점'),
  _line('518', BusWay.toSchool, '보건의료행정타운 출발', via: '오송역'),
  _pyeongdong913(),
];

List<BusDeparture> _pick(
  BusWay way,
  DateTime now,
  String? Function(List<String> times, int nowMinutes) choose,
) {
  final nowMin = now.hour * 60 + now.minute;
  final out = <BusDeparture>[];
  for (final line in kBusLines) {
    if (line.way != way) continue;
    final time = choose(line.timesOn(now), nowMin);
    if (time != null) {
      out.add(BusDeparture(line, time, busMinutesOf(time)! - nowMin));
    }
  }
  // 같은 시각이면 위 목록 순서. List.sort는 안정 정렬이 아니라 직접 비교한다.
  return out
    ..sort((a, b) {
      final c = a.minutesLeft.compareTo(b.minutesLeft);
      return c != 0
          ? c
          : kBusLines.indexOf(a.line).compareTo(kBusLines.indexOf(b.line));
    });
}

/// 오늘의 노선별 막차(이미 떠난 것도 포함), 이른 순.
List<BusDeparture> lastBusesOf(BusWay way, DateTime now) =>
    _pick(way, now, (times, _) => times.isEmpty ? null : times.last);

/// 오늘 노선마다 다음에 떠날 차 한 대씩, 이른 순. 끝난 노선은 빠진다.
/// 지금과 같은 분에 떠나는 차는 아직 안 떠난 것으로 본다(시간표 탭과 같다).
List<BusDeparture> nextBusesOf(BusWay way, DateTime now) =>
    _pick(way, now, (times, nowMin) {
      for (final t in times) {
        if (busMinutesOf(t)! >= nowMin) return t;
      }
      return null;
    });

/// [day]의 노선별 첫차, 이른 순. minutesLeft는 [day] 0시부터 센 값이라 화면에 쓰지 않는다.
List<BusDeparture> firstBusesOn(BusWay way, DateTime day) => _pick(
      way,
      DateTime(day.year, day.month, day.day),
      (times, _) => times.isEmpty ? null : times.first,
    );

/// '오늘 막차' 카드를 보일 때인지: 밤 9시부터, 탈 수 있는 막차가 남은 동안.
bool showLastBusCard(DateTime now) {
  if (now.hour < kLastBusCardFromHour) return false;
  return BusWay.values
      .expand((w) => lastBusesOf(w, now))
      .any((d) => !d.passedVia);
}

/// 카드를 열 때 먼저 보일 방향. 밖에서 막차를 놓치는 게 더 곤란하므로 들어오는
/// 쪽이 먼저고, 그쪽이 다 끝났으면 나가는 쪽을 보인다.
BusWay defaultLastBusWay(DateTime now) =>
    lastBusesOf(BusWay.toSchool, now).any((d) => !d.passedVia)
        ? BusWay.toSchool
        : BusWay.fromSchool;

/// 시간표 탭의 '아직 남은 다른 막차'. 보고 있는 노선·방향은 뺀다.
/// 913의 종점 출발 탭(outgoing)은 교원대를 지나 평동으로 가는 그 차(knue_down)다.
List<BusDeparture> otherLastBuses(
  String route,
  String directionKey,
  DateTime now,
) {
  final key = route == '913' && directionKey == 'outgoing'
      ? 'knue_down'
      : directionKey;
  final way = key == 'incoming' ? BusWay.toSchool : BusWay.fromSchool;
  return [
    for (final d in lastBusesOf(way, now))
      if (!d.departed &&
          !(d.line.route == route && d.line.directionKey == key))
        d,
  ];
}

/// 오는 버스가 없을 때 대신 보여 줄 것.
enum BusIdlePhase {
  /// 자정이 지났지만 첫차 전.
  beforeFirst,

  /// 낮 — 다음 차가 있다.
  between,

  /// 오늘 나가는 차가 끝났다.
  ended,
}

class BusIdlePlan {
  final BusIdlePhase phase;

  /// 학교에서 나가는 차, 이른 순. [BusIdlePhase.between]이면 다음 차, 아니면 첫차.
  final List<BusDeparture> buses;

  /// [buses]가 떠나는 날. 알람을 이 날짜로 맞춘다.
  final DateTime day;

  const BusIdlePlan(this.phase, this.buses, this.day);
}

BusIdlePlan busIdlePlan(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final next = nextBusesOf(BusWay.fromSchool, now);
  if (next.isEmpty) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return BusIdlePlan(
      BusIdlePhase.ended,
      firstBusesOn(BusWay.fromSchool, tomorrow),
      tomorrow,
    );
  }
  final first = firstBusesOn(BusWay.fromSchool, today).first;
  // 한 시간 안이면 "N분 뒤"로 보여 주는 쪽이 낫다.
  if (next.first.time == first.time && next.first.minutesLeft >= 60) {
    return BusIdlePlan(
      BusIdlePhase.beforeFirst,
      firstBusesOn(BusWay.fromSchool, today),
      today,
    );
  }
  return BusIdlePlan(BusIdlePhase.between, next, today);
}
