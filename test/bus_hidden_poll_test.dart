import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 버스 탭 타이머와 같은 모양: 다른 화면이 덮으면(TickerMode 꺼짐) 틱을 건너뛴다.
class _Poller extends StatefulWidget {
  final void Function() onFetch;
  const _Poller(this.onFetch);
  @override
  State<_Poller> createState() => _PollerState();
}

class _PollerState extends State<_Poller> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || !TickerMode.valuesOf(context).enabled) return;
      widget.onFetch();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('다른 화면이 덮는 동안 주기 갱신을 건너뛰고, 돌아오면 다시 한다', (tester) async {
    var n = 0;
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: _Poller(() => n++)));
    await tester.pump(const Duration(seconds: 30));
    expect(n, 1);

    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('위'))));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 90));
    expect(n, 1);

    nav.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(n, 2);
  });
}
