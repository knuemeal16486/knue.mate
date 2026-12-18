import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/quick_action_grid.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('순서 계산', () {
    const ids = ['시간표', '강의실', '학사', '연락처'];

    test('저장된 순서를 지금 칸에 맞춘다', () {
      expect(resolveQuickOrder(null, ids), ids);
      expect(resolveQuickOrder(['학사', '시간표'], ids), ['학사', '시간표', '강의실', '연락처']); // 새 칸은 뒤에
      expect(resolveQuickOrder(['없어진칸', '연락처', '연락처'], ids), ['연락처', '시간표', '강의실', '학사']);
    });

    test('옮기기', () {
      expect(moveQuickItem(ids, '시간표', 2), ['강의실', '학사', '시간표', '연락처']);
      expect(moveQuickItem(ids, '연락처', 0), ['연락처', '시간표', '강의실', '학사']);
      expect(moveQuickItem(ids, '학사', 99), ['시간표', '강의실', '연락처', '학사']);
    });

    test('손가락 자리 → 칸 번호', () {
      int at(double x, double y) =>
          quickSlotAt(Offset(x, y), cellW: 100, cellH: 80, gap: 14, columns: 4, count: 8);
      expect(at(10, 10), 0);
      expect(at(350, 10), 3);
      expect(at(150, 100), 5);
      expect(at(-50, 500), 4); // 밖은 가장 가까운 칸
      expect(quickSlotAt(const Offset(390, 100), cellW: 100, cellH: 80, gap: 14, columns: 4, count: 6), 5);
    });
  });

  group('꾹 눌러 끌기', () {
    late List<String> tapped;
    late ValueNotifier<bool> editing;

    Future<void> pump(WidgetTester tester) async {
      tapped = [];
      editing = ValueNotifier(false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: QuickActionGrid(
                  editing: editing,
                  cellHeight: 80,
                  actions: [
                    for (final n in ['가', '나', '다', '라', '마', '바', '사', '아'])
                      QuickAction(n, GestureDetector(onTap: () => tapped.add(n), child: SizedBox(width: 60, height: 60, child: Text(n)))),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('짧게 누르면 열리고, 꾹 누르면 떨리며 끌어서 옮긴다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pump(tester);
      await tester.tap(find.text('가'));
      expect(tapped, ['가']);
      expect(editing.value, isFalse);

      // 꾹 누른 채로 세 칸 오른쪽(다 자리를 지나 라 자리)으로.
      final from = tester.getCenter(find.text('가'));
      final g = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 600));
      expect(editing.value, isTrue);
      expect(find.byType(Transform), findsWidgets);
      for (var i = 1; i <= 6; i++) {
        await g.moveBy(const Offset(50, 0));
        await tester.pump();
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 300)); // 떨림은 계속 돌아 settle하지 않는다
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(PreferencesService.keyQuickOrder), ['나', '다', '라', '가', '마', '바', '사', '아']);
      expect(tester.getCenter(find.text('가')).dx, greaterThan(tester.getCenter(find.text('라')).dx));

      // 떨리는 동안엔 눌러도 열리지 않는다. "완료"(editing=false)로 끝낸다.
      await tester.tap(find.text('나'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tapped, ['가']);
      editing.value = false;
      await tester.pumpAndSettle();
      await tester.tap(find.text('나'));
      expect(tapped, ['가', '나']);
    });

    testWidgets('저장된 순서로 그린다', (tester) async {
      SharedPreferences.setMockInitialValues({PreferencesService.keyQuickOrder: ['아', '가']});
      await pump(tester);
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('아')).dx, lessThan(tester.getCenter(find.text('가')).dx));
      expect(tester.getCenter(find.text('나')).dy, tester.getCenter(find.text('가')).dy);
    });
  });
}
