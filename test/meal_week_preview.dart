// 월간 식단 탭 맨 위 "이번 주 한눈에" 표를 라이트·다크로 그려 본다(예시 데이터 — 실제 메뉴 아님).
//
//   flutter test test/meal_week_preview.dart   # → build/meal_week_preview.png
//
// 이름이 _test로 끝나지 않아 `flutter test` 전체 실행에는 끼지 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/meal_week_grid.dart';

Future<void> _loadFonts() async {
  final dir = Platform.environment['KNUE_FONT_DIR'];
  final files = <File>[
    if (dir != null) File('$dir/NotoSansKR_400Regular.ttf'),
    File('/System/Library/Fonts/Supplemental/AppleGothic.ttf'),
  ].where((f) => f.existsSync()).toList();
  if (files.isEmpty) return;
  final loader = FontLoader('KR');
  for (final f in files) {
    loader.addFont(
      Future.value(
        ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer),
      ),
    );
  }
  await loader.load();
}

// 예시 식단. 실제 학교 메뉴가 아니다.
List<MealWeekRow> _sample(MealSource source) {
  final mon = DateTime(2026, 12, 14);
  final lunch = [
    ['비빔밥', '미역국', '김치'],
    ['돈까스', '우동', '단무지'],
    ['제육볶음', '된장찌개', '배추김치'],
    ['카레라이스', '샐러드', '요구르트'],
    ['잔치국수', '유부초밥', '깍두기'],
    ['치즈볶음밥', '계란국', '피클'],
    ['떡볶이', '어묵국', '김밥'],
  ];
  final dinner = [
    ['된장찌개', '계란말이'],
    ['짜장면', '탕수육'],
    ['닭갈비', '콩나물국'],
    ['김치찌개', '두부조림'],
    ['칼국수', '수육'],
    ['햄버그스테이크'],
    ['쌀국수', '월남쌈'],
  ];
  return [
    for (var i = 0; i < 7; i++)
      MealWeekRow(
        date: mon.add(Duration(days: i)),
        meals: {
          if (source == MealSource.a) MealType.breakfast: ['토스트', '우유', '삶은계란'],
          MealType.lunch: lunch[i],
          MealType.dinner: dinner[i],
        },
      ),
  ];
}

void main() {
  testWidgets('이번 주 한눈에 PNG', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();

    Widget pane(Brightness b, MealSource s) => SizedBox(
      width: 390,
      height: 1000,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: b, fontFamily: 'KR'),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                decoration: BoxDecoration(
                  color: b == Brightness.dark
                      ? const Color(0xFF1E1E22)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 6, bottom: 8),
                      child: Text(
                        '이번 주 한눈에 · ${s.shortLabel}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    MealWeekGrid(
                      rows: _sample(s),
                      source: s,
                      favorites: const {'비빔밥', '치즈볶음밥'},
                      today: DateTime(2026, 12, 16),
                      selectedDate: DateTime(2026, 12, 16),
                      color: const Color(0xFFFF9800),
                      onTapDate: (_) {},
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Row(
            children: [
              pane(Brightness.light, MealSource.a),
              pane(Brightness.dark, MealSource.a),
              pane(Brightness.light, MealSource.b),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = (await tester.runAsync(
      () => boundary.toImage(pixelRatio: 1),
    ))!;
    final bytes = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.png),
    ))!;
    Directory('build').createSync(recursive: true);
    File(
      'build/meal_week_preview.png',
    ).writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
