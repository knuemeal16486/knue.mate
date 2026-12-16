// 막차·첫차·다음 차 계산(2026-12-16). 시각은 앱에 든 실제 시간표 값이다 —
// 시간표가 개정되면 여기도 같이 고친다.
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/bus_last_bus.dart';

DateTime at(int h, int m, {int day = 16}) => DateTime(2026, 12, day, h, m);

List<String> show(List<BusDeparture> l) =>
    [for (final b in l) '${b.line.route} ${b.line.label} ${b.time}'];

void main() {
  test('학교로 들어오는 막차 — 이른 순, 중간 정류장 어림 시각', () {
    final l = lastBusesOf(BusWay.toSchool, at(21, 40));
    expect(show(l), [
      '913 평동 출발 21:25',
      '513 동부종점 출발 22:10',
      '514 동부종점 출발 22:30',
      '518 보건의료행정타운 출발 22:40',
    ]);
    expect(l.map((b) => b.viaText), [
      '교원대 22:15쯤',
      '고속버스터미널 22:33쯤',
      '현대백화점 22:54쯤',
      '오송역 22:50쯤',
    ]);
    expect(l.map((b) => b.departed), [true, false, false, false]);
    expect(l.map((b) => busEtaText(b.minutesLeft)),
        ['이미 출발', '30분 뒤', '50분 뒤', '1시간 뒤']);
  });

  test('학교에서 나가는 막차 — 913은 방면마다', () {
    final l = lastBusesOf(BusWay.fromSchool, at(21, 40));
    expect(show(l), [
      '913 미호종점 방면 22:15',
      '514 교원문화관 출발 22:27',
      '513 교원문화관 출발 22:40',
      '913 평동 방면 22:42',
      '518 교원문화관 출발 22:50',
    ]);
    expect(l.first.viaText, isNull);
  });

  test('막차 카드는 밤 9시부터 마지막 차를 탈 수 있을 때까지', () {
    expect(showLastBusCard(at(20, 59)), isFalse);
    expect(showLastBusCard(at(21, 0)), isTrue);
    // 518(22:50)이 떠난 뒤에도 514는 현대백화점에 22:54쯤 온다.
    expect(showLastBusCard(at(22, 54)), isTrue);
    expect(showLastBusCard(at(22, 55)), isFalse);
    expect(showLastBusCard(at(0, 10)), isFalse);
  });

  test('들어오는 막차가 다 지나면 나가는 쪽을 먼저', () {
    expect(defaultLastBusWay(at(21, 0)), BusWay.toSchool);
    expect(defaultLastBusWay(at(22, 45)), BusWay.toSchool);
    expect(defaultLastBusWay(at(22, 55)), BusWay.fromSchool);
  });

  test('낮에 오는 버스가 없으면 노선마다 다음 차', () {
    final p = busIdlePlan(at(14, 40));
    expect(p.phase, BusIdlePhase.between);
    expect([for (final b in p.buses) '${b.line.route} ${b.time} ${b.minutesLeft}'], [
      '913 14:50 10',
      '514 15:02 22',
      '518 15:15 35',
      '913 15:18 38',
      '513 15:35 55',
    ]);
  });

  test('같은 분에 떠나는 차는 아직 안 떠난 것', () {
    expect(busIdlePlan(at(22, 50)).buses.single.time, '22:50');
    expect(busEtaText(0), '지금 출발');
  });

  test('다 끝나면 내일 첫차, 날짜도 내일', () {
    final p = busIdlePlan(at(22, 51));
    expect(p.phase, BusIdlePhase.ended);
    expect(p.day, DateTime(2026, 12, 17));
    expect([for (final b in p.buses) '${b.line.route} ${b.time}'],
        ['514 05:30', '518 05:40', '913 05:43', '513 06:20', '913 06:30']);
    // 달을 넘겨도 맞다.
    expect(busIdlePlan(at(23, 0, day: 31)).day, DateTime(2027, 1, 1));
  });

  test('자정이 지나면 오늘 첫차, 한 시간 안이면 남은 시간으로', () {
    final p = busIdlePlan(at(0, 5, day: 17));
    expect(p.phase, BusIdlePhase.beforeFirst);
    expect(p.day, DateTime(2026, 12, 17));
    expect(p.buses.first.time, '05:30');
    expect(busIdlePlan(at(4, 30)).phase, BusIdlePhase.beforeFirst);
    expect(busIdlePlan(at(4, 31)).phase, BusIdlePhase.between);
  });

  test('시간표 탭의 다른 막차 — 보고 있는 노선·방향과 떠난 차는 뺀다', () {
    expect(show(otherLastBuses('513', 'outgoing', at(22, 20))), [
      '514 교원문화관 출발 22:27',
      '913 평동 방면 22:42',
      '518 교원문화관 출발 22:50',
    ]);
    expect(show(otherLastBuses('913', 'outgoing', at(22, 30))),
        ['513 교원문화관 출발 22:40', '518 교원문화관 출발 22:50']);
    expect(show(otherLastBuses('513', 'incoming', at(22, 0))),
        ['514 동부종점 출발 22:30', '518 보건의료행정타운 출발 22:40']);
    expect(otherLastBuses('518', 'outgoing', at(22, 50)), isEmpty);
  });

  test('남은 시간 글자', () {
    expect(busEtaText(59), '59분 뒤');
    expect(busEtaText(70), '1시간 10분 뒤');
  });
}
