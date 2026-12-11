import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';

void main() {
  test('지도 탭만 화면 쓸어 넘기기를 막는다(지도 끌기와 겹친다)', () {
    for (final tab in AppTab.values) {
      expect(tabAllowsPageSwipe(tab), tab != AppTab.map, reason: tab.name);
    }
  });

  // root_screen의 PageView(탭)와 식단 카드의 가로 끌기(날짜 넘기기)가 겹치는 모양.
  testWidgets('안쪽 가로 끌기가 먼저 받고, 바깥에서 쓸면 탭이 넘어간다', (tester) async {
    final controller = PageController();
    var innerSwipes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PageView(
          controller: controller,
          physics: const PageScrollPhysics(),
          children: [
            Column(
              children: [
                const ColoredBox(
                  key: Key('outside'),
                  color: Colors.white,
                  child: SizedBox(height: 200, width: 400),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: (_) => innerSwipes++,
                  child: const ColoredBox(
                    key: Key('card'),
                    color: Colors.white,
                    child: SizedBox(height: 200, width: 400),
                  ),
                ),
              ],
            ),
            const SizedBox.expand(),
          ],
        ),
      ),
    );

    await tester.fling(
      find.byKey(const Key('card')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(innerSwipes, 1);
    expect(controller.page, 0);

    await tester.fling(
      find.byKey(const Key('outside')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(controller.page, 1);
  });
}
