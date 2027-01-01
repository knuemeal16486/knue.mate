import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/map/walk_route.dart';

List<Offset> _l(List<num> v) => [
  for (var i = 0; i < v.length; i += 2) Offset(v[i].toDouble(), v[i + 1].toDouble()),
];

/// 앱이 쓰는 길 자료 그대로.
WalkNet _campus({bool links = true}) {
  List<Offset> pts(Object? p) => [
    for (final q in p! as List) Offset((q[0] as num).toDouble(), (q[1] as num).toDouble()),
  ];
  final roads = jsonDecode(File('assets/housing/campus_roads.json').readAsStringSync()) as Map;
  final traced = jsonDecode(File('assets/housing/campus_traced.json').readAsStringSync()) as Map;
  return WalkNet([
    for (final r in roads['roads'] as List) pts(r['pts']),
    for (final p in traced['paths'] as List) pts(p),
    if (links) ...kWalkLinks,
  ]);
}

void main() {
  test('가로지르는 길을 이어 가장 짧은 쪽으로 간다', () {
    final net = WalkNet([
      _l([0, 0, 100, 0]),
      _l([50, -50, 50, 100]), // 가로지른다
      _l([0, 0, 0, 200, 50, 200, 50, 100]), // 돌아가는 길
    ]);
    final r = net.route([const Offset(0, 0)], [const Offset(50, 100)])!;
    expect(r.meters, closeTo(150, 0.5));
    expect(r.points.first, const Offset(0, 0));
    expect(r.points.last, const Offset(50, 100));
  });

  test('조금 끊긴 길 끝은 잇고, 많이 끊긴 길은 잇지 않는다', () {
    final a = _l([0, 0, 100, 0]);
    final near = WalkNet([a, _l([50, 6, 50, 100])]);
    expect(near.route([const Offset(0, 0)], [const Offset(50, 100)])!.meters, closeTo(150, 1));
    final far = WalkNet([a, _l([50, 20, 50, 60])]);
    expect(far.connected, lessThan(1));
  });

  test('같은 길 위에서는 길 끝까지 갔다 오지 않는다', () {
    final net = WalkNet([_l([0, 0, 100, 0])]);
    final r = net.route([const Offset(20, 5)], [const Offset(80, 0)])!;
    expect(r.meters, closeTo(65, 0.1));
    expect(r.points, hasLength(3));
  });

  test('건물은 가까운 쪽 벽으로 드나들고, 바로 옆은 곧장 간다', () {
    final net = WalkNet([_l([0, 0, 300, 0])]);
    final wall = _l([200, 10, 220, 10, 220, 30, 200, 30]);
    final r = net.route([const Offset(0, 0)], wall)!;
    expect(r.points.last, const Offset(200, 10));
    expect(r.meters, closeTo(210, 0.1));
    expect(net.route([const Offset(195, 20)], wall)!.points, hasLength(2));
  });

  test('길에서 너무 멀거나 길 자료가 없으면 null', () {
    final net = WalkNet([_l([0, 0, 100, 0])]);
    expect(net.route([const Offset(0, 900)], [const Offset(50, 0)]), isNull);
    expect(WalkNet([]).route([Offset.zero], [const Offset(50, 0)]), isNull);
  });

  test('원룸촌은 돌아가지 않고 샛길로 간다', () {
    final net = _campus(), cut = _campus(links: false);
    const lab = Offset(645, 72); // 자연과학관
    // 월탄3길 두 골목의 안쪽 집, 교원빌라
    for (final home in const [Offset(120, -50), Offset(95, 128), Offset(-20, 65)]) {
      final r = net.route([lab], [home])!.meters, before = cut.route([lab], [home])!.meters;
      printOnFailure('$home ${before.round()}m, 이은 뒤 ${r.round()}m, 직선 ${(home - lab).distance.round()}m');
      expect(r, lessThan(before - 50));
      expect(r, lessThan((home - lab).distance * 1.6));
    }
  });

  test('손으로 넣은 길: 다감관 뒤 길과 후문·쪽문 길이 만나는 곳', () {
    // fetch_osm_roads.js를 다시 돌리면 사라진다. 그때 여기서 걸린다.
    final net = _campus();
    // 퇴계관 앞에서 큰길로 : 다감관을 뚫지 않고 뒤로 돈다
    final back = net.route([const Offset(440, -524)], [const Offset(536, -598)])!;
    expect(back.points.any((p) => (p - const Offset(466.7, -569.3)).distance < 1), isTrue);
    expect(back.meters, inInclusiveRange(120, 170));
    // 다정관 앞 차도에서 퇴계관 옆을 돌아 그 길로 이어진다
    final front = net.route([const Offset(515.9, -434)], [const Offset(466.7, -569.3)])!;
    expect(front.points.any((p) => (p - const Offset(464.0, -517.2)).distance < 2), isTrue);
    expect(front.meters, lessThan(210));
    // 쪽문 길과 후문 길 끝에서 삼거리까지
    const meet = Offset(342.9, -1176.4);
    expect(net.route([const Offset(531.1, -682.7)], [meet])!.meters, lessThan(700));
    expect(net.route([const Offset(193.7, -678.6)], [meet])!.meters, lessThan(700));
  });

  test('실제 캠퍼스: 주요 장소끼리 모두 이어지고 터무니없이 돌아가지 않는다', () {
    final net = _campus();
    expect(net.connected, greaterThan(0.9));
    // 앱 지도 좌표. 대운동장은 kMainStadiumCenter, 나머지는 지도 이름표 자리.
    final places = {
      '대운동장': const Offset(625.8, -259.5),
      '인문과학관': const Offset(490, -125),
      '자연과학관': const Offset(645, 72),
      '미래도서관': const Offset(377, 32),
      '대학본부': const Offset(257, 19),
      '음악관': const Offset(631, 214),
      '다감관': const Offset(485, -536),
      '함덕당': const Offset(258, -277),
      '정문': const Offset(-27, 274),
      '후문': const Offset(193, -678),
    };
    var n = 0;
    final worst = <(double, String)>[];
    for (final a in places.entries) {
      for (final b in places.entries) {
        if (a.key.compareTo(b.key) >= 0) continue;
        n++;
        final r = net.route([a.value], [b.value]);
        final straight = (a.value - b.value).distance;
        expect(r, isNotNull, reason: '${a.key} → ${b.key}');
        expect(r!.meters, greaterThanOrEqualTo(straight - 0.1));
        worst.add((r.meters / straight, '${a.key} → ${b.key} ${r.meters.round()}m (직선 ${straight.round()}m)'));
      }
    }
    worst.sort((a, b) => b.$1.compareTo(a.$1));
    expect(n, 45);
    // 다감관과 후문 사이는 숲이라 길로는 두 배 넘게 돈다(2.25배).
    expect(worst.first.$1, lessThan(2.5), reason: worst.first.$2);
  });
}
