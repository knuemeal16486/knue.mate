import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/main.dart';

void main() {
  /// [child]가 깨질 때 `brokenPart`를 몇 번 그리는지. 끝없이 되풀이하면 50번에서 끊는다.
  Future<int> broken(WidgetTester tester, Widget child) async {
    var shown = 0;
    final builder = ErrorWidget.builder;
    final onError = FlutterError.onError;
    FlutterError.onError = (_) {};
    ErrorWidget.builder = (details) {
      if (++shown > 50) throw StateError('끝없이 되풀이한다');
      return brokenPart(details);
    };
    await tester.pumpWidget(MaterialApp(home: child));
    ErrorWidget.builder = builder;
    FlutterError.onError = onError;
    return shown;
  }

  Widget bad() => Builder(builder: (_) => throw 'x');

  testWidgets('카드가 깨지면 그 자리에 작게 보인다', (tester) async {
    expect(
      await broken(tester, Column(children: [bad(), const Text('나머지')])),
      1,
    );
    expect(find.text('나머지'), findsOneWidget);
    expect(tester.getSize(find.text('x')).height, lessThan(120));
  });

  // 목록 바로 밑 칸은 상자를 받지 못한다. 예전엔 깨진 자리 표시도 깨지며 앱이 멎었다.
  testWidgets('목록 바로 밑 칸이 깨져도 멎지 않는다', (tester) async {
    final shown = await broken(tester, CustomScrollView(slivers: [bad()]));
    expect(shown, lessThan(20));
  });
}
