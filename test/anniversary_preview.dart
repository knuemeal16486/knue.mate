// 1주년 카드를 라이트·다크로 그려 본다(2026-12-11).
//
//   flutter test test/anniversary_preview.dart   # → build/anniversary_preview.png
//
// 한글 글꼴은 KNUE_FONT_DIR(NotoSansKR_*.ttf)이나 macOS AppleGothic에서 읽는다.
// 이름이 _test로 끝나지 않아 `flutter test` 전체 실행에는 끼지 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/anniversary.dart';

Future<void> _loadFonts() async {
  final dir = Platform.environment['KNUE_FONT_DIR'];
  final files = <File>[
    if (dir != null) File('$dir/NotoSansKR_400Regular.ttf'),
    File('/System/Library/Fonts/Supplemental/AppleGothic.ttf'),
  ].where((f) => f.existsSync()).toList();
  if (files.isEmpty) return;
  final loader = FontLoader('KR');
  for (final f in files) {
    loader.addFont(Future.value(ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer)));
  }
  await loader.load();
}

void main() {
  testWidgets('1주년 카드 PNG', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(800, 420);
    tester.view.devicePixelRatio = 1;
    final key = GlobalKey();
    final config = AnniversaryConfig(
      enabled: true,
      startAt: DateTime(2027, 1, 10),
      endAt: DateTime(2027, 1, 31),
      surveyUrl: 'https://forms.gle/x',
      stats: const [
        ('하루 평균 이용자', '525명'),
        ('모아 온 공지', '12,345건'),
        ('자취방 시세 제보', '210건'),
        ('가장 사랑받은 메뉴', '돈가스'),
      ],
    );
    Widget pane(Brightness b) => Theme(
          data: ThemeData(brightness: b, fontFamily: 'KR', primaryColor: const Color(0xFF3F51B5)),
          child: Builder(
            builder: (context) => Container(
              width: 400,
              padding: const EdgeInsets.all(16),
              color: b == Brightness.dark ? const Color(0xFF0D0D0F) : const Color(0xFFF2F2F7),
              child: AnniversaryCard(config: config, onDismiss: () {}),
            ),
          ),
        );
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'KR'),
      home: Scaffold(
        body: RepaintBoundary(
          key: key,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            pane(Brightness.light),
            pane(Brightness.dark),
          ]),
        ),
      ),
    ));
    await tester.pump();
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: 2)))!;
    final bytes = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
    Directory('build').createSync(recursive: true);
    File('build/anniversary_preview.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
