import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/home/home_hero_tile.dart';
import 'package:knue_mate/features/motion/knue_motion.dart';

void main() {
  group('KNUE Mate 공용 모션 컴포넌트', () {
    testWidgets('KnueSpringScale이 스프링 스케일 전환과 disableAnimations를 모두 지원한다', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: KnueSpringScale(scale: 0.94, child: Text('스프링')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('스프링'), findsOneWidget);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: KnueSpringScale(scale: 0.94, child: Text('정적')),
            ),
          ),
        ),
      );
      expect(find.text('정적'), findsOneWidget);
    });

    testWidgets('KnueEntrance가 스태거 등장 애니메이션을 안전하게 렌더링한다', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                KnueEntrance(staggerIndex: 0, child: Text('첫 번째')),
                KnueEntrance(staggerIndex: 2, child: Text('두 번째')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('첫 번째'), findsOneWidget);
      expect(find.text('두 번째'), findsOneWidget);
    });

    testWidgets('KnueFlipNumber가 숫자 변경을 부드럽게 표시한다', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: KnueFlipNumber(value: 7, prefix: '약 ', suffix: '분 후 도착'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(KnueFlipNumber), findsOneWidget);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: KnueFlipNumber(value: 5, suffix: '분'),
            ),
          ),
        ),
      );
      expect(find.text('5분'), findsOneWidget);
    });

    testWidgets('KnueFadeThroughSwitcher가 자식 전환을 수행한다', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: KnueFadeThroughSwitcher(
              child: Text('상태 A', key: ValueKey('a')),
            ),
          ),
        ),
      );
      expect(find.text('상태 A'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: KnueFadeThroughSwitcher(
              child: Text('상태 B', key: ValueKey('b')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('상태 B'), findsOneWidget);
    });

    testWidgets('showKnueSmoothSheet가 스무스 모달 시트를 열고 닫는다', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showKnueSmoothSheet<void>(
                  context: context,
                  builder: (_) => Container(
                    color: Colors.white,
                    height: 240,
                    child: const Center(child: Text('스무스 시트 내용')),
                  ),
                ),
                child: const Text('시트 열기'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('시트 열기'));
      await tester.pumpAndSettle();
      expect(find.text('스무스 시트 내용'), findsOneWidget);

      Navigator.of(tester.element(find.text('스무스 시트 내용'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('스무스 시트 내용'), findsNothing);
    });

    testWidgets('HomeHeroTile 실시간 버스 3줄 본문이 1.0x·1.45x 텍스트 스케일에서 오버플로 없이 렌더링된다', (
      tester,
    ) async {
      for (final scale in [1.0, 1.45]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 176,
                    height: 166.0 * scale,
                    child: KnueEntrance(
                      staggerIndex: 1,
                      child: HomeHeroTile(
                        icon: Icons.directions_bus_rounded,
                        title: '다음 버스',
                        chip: '교원대 기준',
                        footer: '실시간 위치',
                        onTap: () {},
                        body: const Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '514번',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 3),
                            Row(
                              children: [
                                Text(
                                  '시내',
                                  style: TextStyle(fontSize: 10.5, height: 1.25),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  '4분',
                                  style: TextStyle(fontSize: 12, height: 1.25),
                                ),
                                SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '탑연삼거리',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5, height: 1.25),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 2),
                            Row(
                              children: [
                                Text(
                                  '오송',
                                  style: TextStyle(fontSize: 10.5, height: 1.25),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  '11분',
                                  style: TextStyle(fontSize: 12, height: 1.25),
                                ),
                                SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '한국교원대학교',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5, height: 1.25),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('514번'), findsOneWidget);
      }
    });
  });
}
