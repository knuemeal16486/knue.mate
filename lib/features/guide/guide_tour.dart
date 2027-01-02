import 'package:flutter/widgets.dart';

/// 톺아보기의 '해보기' 한 편. 그 화면으로 데려가 물방울이 시범을 보이고, 학생이
/// 그대로 하면 다음 걸음으로 간다. 내용은 feature_tours.dart, 띄우는 곳은
/// guide_tour_host.dart.
class GuideTour {
  const GuideTour(this.from, this.steps, {this.done});

  final TourFrom from;
  final List<TourStep> steps;

  /// 다 해본 뒤 한마디. 비우면 기본 문구.
  final String? done;
}

/// 시작하는 곳. 그 안쪽 화면은 걸음마다 눌러서 들어간다 — 가는 길도 같이 익힌다.
enum TourFrom {
  home,
  meal,
  busLive,
  busTime,
  map,
  settings,
  splash,
  specialSplash,
  snow,
}

/// 물방울이 보여 줄 동작. [look]은 보기만 하고, [wait]는 화면을 막지 않은 채 그것이
/// 나타나면 저절로 넘어간다(학과를 고르고 저장하는 것처럼 손 둘 곳이 여럿일 때).
enum TourMove { tap, hold, left, right, up, down, pinch, look, wait }

class TourStep {
  const TourStep(this.spot, this.text, {this.move = TourMove.tap, this.absent});

  final Spot spot;

  /// 한두 문장. 화면에 보이는 이름은 '…', 학생이 치는 말은 “…”.
  final String text;
  final TourMove move;

  /// 때나 상태에 따라 [spot]이 없을 수 있으면 그 까닭. 비우면 나타날 때까지 [text]만 보여 준다.
  final String? absent;
}

enum SpotKind { text, tip, icon, key, web }

/// 물방울이 떨어질 곳. 화면마다 표시를 심지 않고 이미 보이는 글자나 이름으로 찾는다.
class Spot {
  /// 이 글자(전체가 같아야 한다)가 든 단추. 단추가 아니면 글자 자리.
  const Spot.text(String this.value) : kind = SpotKind.text, icon = null;

  /// 툴팁이나 화면 읽기 이름이 이것인 단추.
  const Spot.tip(String this.value) : kind = SpotKind.tip, icon = null;

  /// 이 그림이 든 단추. 글자도 이름도 없을 때만.
  const Spot.icon(IconData this.icon) : kind = SpotKind.icon, value = null;

  /// `ValueKey('…')`를 단 위젯.
  const Spot.key(String this.value) : kind = SpotKind.key, icon = null;

  /// 3D 지도(웹 화면) 안. `#`·`.`·`[`로 시작하면 CSS 선택자, 아니면 그 글자가 든 단추.
  const Spot.web(String this.value) : kind = SpotKind.web, icon = null;

  final SpotKind kind;
  final String? value;
  final IconData? icon;
}
