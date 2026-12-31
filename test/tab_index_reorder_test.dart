// 탭 순서를 바꿔도 보고 있던 탭에 머문다(root_screen).
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/root_screen.dart';

void main() {
  const before = [
    AppTab.home,
    AppTab.meal,
    AppTab.bus,
    AppTab.map,
    AppTab.settings,
  ];

  test('어떤 탭을 보고 있든 새 순서에서 같은 탭을 가리킨다', () {
    const after = [
      AppTab.settings,
      AppTab.bus,
      AppTab.home,
      AppTab.meal,
      AppTab.map,
    ];
    for (var i = 0; i < before.length; i++) {
      expect(after[tabIndexAfterReorder(before, after, i)], before[i]);
      expect(tabIndexAfterReorder(before, before, i), i);
    }
  });

  test('보던 탭이 사라졌으면 홈, 홈도 없으면 맨 앞', () {
    const noBus = [AppTab.meal, AppTab.home, AppTab.settings];
    expect(tabIndexAfterReorder(before, noBus, 2), 1);
    expect(tabIndexAfterReorder(before, const [AppTab.meal], 2), 0);
    expect(tabIndexAfterReorder(before, noBus, 99), 1);
  });
}
