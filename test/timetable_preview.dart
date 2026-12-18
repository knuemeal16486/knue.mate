// 내 시간표(주간 표)·수업 추가 시트·홈 '다음 수업' 카드를 그려 본다.
//
//   flutter test test/timetable_preview.dart   # → build/timetable_preview_{grid,edit,home}.png
//
// 왼쪽 360px 라이트, 오른쪽 390px 다크. 한글 글꼴은 KNUE_FONT_DIR(NotoSansKR_*.ttf)이나
// macOS AppleGothic에서 읽는다. 이름이 _test로 끝나지 않아 `flutter test` 전체 실행에는 끼지 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/features/timetable/course_edit_sheet.dart';
import 'package:knue_mate/features/timetable/next_class_card.dart';
import 'package:knue_mate/features/timetable/timetable_model.dart';
import 'package:knue_mate/features/timetable/timetable_screen.dart';
import 'package:knue_mate/features/timetable/timetable_store.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      Future.value(ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer)),
    );
  }
  await loader.load();
}

ClassSlot _s(int d, int sh, int sm, int eh, int em, [String? b, Object? f, String? r]) =>
    ClassSlot(weekday: d, startMin: sh * 60 + sm, endMin: eh * 60 + em, buildingName: b, floor: f, room: r);

// 실제 에브리타임 시간표 모양을 본떴다(3시간 연강, 밤 10시까지, 시간 없는 과목). 교수 이름은 지어낸 것.
final _courses = [
  TimetableCourse(id: '1', name: '일반물리학', professor: '김교수', colorIndex: 0, slots: [
    _s(1, 9, 0, 10, 0, '자연과학관', 3, '302호'),
    _s(3, 9, 0, 10, 0, '자연과학관', 3, '302호'),
  ]),
  TimetableCourse(id: '2', name: '초등과학교육방법론★', professor: '이교수', colorIndex: 1, slots: [
    _s(3, 10, 0, 13, 0, '교양학관', 2, '210'),
  ]),
  TimetableCourse(id: '3', name: '수리물리학II', professor: '박교수', colorIndex: 2, slots: [
    _s(2, 10, 0, 12, 0, '자연과학관', 4, '440'),
    _s(1, 18, 0, 19, 0, '자연과학관', 4, '440'),
  ]),
  TimetableCourse(id: '4', name: '전산물리학', colorIndex: 3, slots: [_s(3, 14, 0, 18, 0, '자연과학관', 4, '402')]),
  TimetableCourse(id: '5', name: '음악실기II', professor: '정교수', colorIndex: 4, slots: [_s(2, 18, 0, 20, 0, '음악관', null, '103')]),
  TimetableCourse(id: '6', name: '초등미술교육방법론★', colorIndex: 5, slots: [_s(4, 18, 0, 22, 0, '교양학관', 4, '410')]),
  TimetableCourse(id: '7', name: '교육실습I', colorIndex: 6, slots: []),
];

const _science = BuildingData(
  name: '자연과학관',
  shortName: '자연',
  description: '',
  position: LatLng(36.61, 127.36),
  color: Colors.teal,
  floors: [
    FloorData(floor: 1, rooms: ['실험실']),
    FloorData(floor: 3, rooms: ['301호', '302호']),
  ],
);

void main() {
  testWidgets('내 시간표 PNG', (tester) async {
    await tester.runAsync(_loadFonts);
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({kTimetableKey: encodeTimetable(_courses)});
    TimetableStore.debugReset();
    tester.view.physicalSize = const Size(750, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    Future<void> show(Widget Function(bool dark) home) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Row(
            children: [
              for (final (dark, w) in [(false, 360.0), (true, 390.0)])
                SizedBox(
                  width: w,
                  height: 844,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, fontFamily: 'KR'),
                    home: home(dark),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shoot(String name) async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: 1)))!;
      final bytes = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
      Directory('build').createSync(recursive: true);
      File('build/timetable_preview_$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
    }

    await show((_) => const TimetableScreen());
    await settle();
    await shoot('grid');

    await show(
      (_) => Scaffold(
        body: SafeArea(
          child: CourseEditSheet(
            initial: _courses.first,
            courseNames: const ['일반물리학', '물리교육론'],
            buildings: const [_science],
          ),
        ),
      ),
    );
    await settle();
    await shoot('edit');

    // 2026-03-04(수) 08:35 — 일반물리학 25분 전.
    await show(
      (dark) => Scaffold(
        body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 24),
          children: [
            NextClassCard(accent: Colors.indigo, isDark: dark, now: DateTime(2026, 3, 4, 8, 35)),
          ],
        ),
      ),
    );
    await settle();
    await shoot('home');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
