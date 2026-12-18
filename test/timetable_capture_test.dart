import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:knue_mate/building_data.dart';
import 'package:knue_mate/features/timetable/capture_import_screen.dart';
import 'package:knue_mate/features/timetable/capture_reader.dart';
import 'package:knue_mate/features/timetable/capture_text.dart';
import 'package:knue_mate/features/timetable/timetable_model.dart';
import 'package:knue_mate/features/timetable/timetable_store.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 에브리타임식 시간표 그림을 만든다(실제 캡처는 개인 자료라 저장소에 넣지 않는다).
/// 시각 칸 0..40, 요일 칸 폭 110, 머리 줄 30, 한 시간 60픽셀.
class Pic {
  final int w, h;
  final Uint8List px;
  Pic(this.w, this.h) : px = Uint8List(w * h * 4)..fillRange(0, w * h * 4, 255);

  void rect(int x0, int y0, int x1, int y1, (int, int, int) c) {
    for (var y = math.max(0, y0); y < math.min(h, y1); y++) {
      for (var x = math.max(0, x0); x < math.min(w, x1); x++) {
        final i = (y * w + x) * 4;
        px[i] = c.$1;
        px[i + 1] = c.$2;
        px[i + 2] = c.$3;
      }
    }
  }
}

const _line = (228, 228, 228);
const _text = (80, 80, 84);
const _pink = (242, 232, 231);
const _blue = (222, 232, 246);
const _mint = (219, 241, 233);

const _top = 30, _hour = 60, _label = 40, _col = 110;

Pic grid({int days = 5, int hours = 10, int padTop = 0, int padBottom = 0}) {
  final c = Pic(_label + _col * days + 2, padTop + _top + _hour * hours + 2 + padBottom);
  final gTop = padTop, gBottom = padTop + _top + _hour * hours + 2;
  // 세로 선(시각 칸 오른쪽·요일 칸 사이·오른쪽 끝)
  for (var d = 0; d <= days; d++) {
    final x = _label + _col * d;
    c.rect(x, gTop, x + 2, gBottom, _line);
  }
  c.rect(0, gTop, 2, gBottom, _line);
  // 가로 선(머리 줄 아래, 시간마다)
  for (var k = 0; k <= hours; k++) {
    final y = padTop + _top + _hour * k;
    c.rect(0, y, c.w, y + 2, _line);
  }
  if (padTop > 0) c.rect(20, 20, 300, 60, _text); // 앱 제목 글씨
  if (padBottom > 0) c.rect(0, gBottom, c.w, c.h, (245, 245, 247)); // 아래 메뉴 줄
  return c;
}

/// [day] 0=월, 시각은 첫 줄부터 센 분. 상자는 왼쪽 선 다음 픽셀부터 오른쪽 선까지 덮는다(에브리타임과 같이).
void block(Pic c, int day, int fromMin, int toMin, (int, int, int) color, {int padTop = 0, bool title = true}) {
  final x0 = _label + _col * day + 2, x1 = _label + _col * (day + 1) + 2;
  final y0 = padTop + _top + 2 + fromMin * _hour ~/ 60, y1 = padTop + _top + toMin * _hour ~/ 60 + 2;
  c.rect(x0, y0, x1, y1, color);
  if (title) {
    // 칸을 거의 다 채우는 굵은 과목 이름 두 줄 + 작은 글씨
    c.rect(x0 + 4, y0 + 6, x1 - 4, y0 + 18, _text);
    c.rect(x0 + 4, y0 + 22, x1 - 30, y0 + 34, _text);
    c.rect(x0 + 4, y0 + 38, x0 + 50, y0 + 44, _text);
  }
}

/// 진한 색 상자 + 굵은 흰 글자(에브리타임 다른 테마). 글자 둘레엔 흰색과 상자 색이 섞인 테두리가 생긴다.
void vividBlock(Pic c, int day, int fromMin, int toMin, (int, int, int) color) {
  final x0 = _label + _col * day + 2, x1 = _label + _col * (day + 1) + 2;
  final y0 = _top + 2 + fromMin * _hour ~/ 60, y1 = _top + toMin * _hour ~/ 60 + 2;
  c.rect(x0, y0, x1, y1, color);
  (int, int, int) mix((int, int, int) a) => ((a.$1 + 255) ~/ 2, (a.$2 + 255) ~/ 2, (a.$3 + 255) ~/ 2);
  void text(int ya, int yb, int xb) {
    c.rect(x0 + 3, ya - 1, xb + 1, yb + 1, mix(color));
    // 글자 획처럼 세로 줄무늬로 — 글자 사이로 상자 색이 비친다.
    for (var x = x0 + 4; x < xb; x += 5) {
      c.rect(x, ya, x + 3, yb, (255, 255, 255));
    }
  }

  text(y0 + 4, y0 + 18, x1 - 4); // 과목 이름 두 줄(굵게, 칸을 꽉 채운다)
  text(y0 + 20, y0 + 34, x1 - 20);
  text(y0 + 37, y0 + 48, x1 - 40); // 건물 이름
  if (y1 - y0 > 62) text(y0 + 50, y0 + 61, x1 - 30); // 관-416-0
}

const _salmon = (240, 136, 120);
const _yellow = (232, 192, 96);
const _green = (168, 200, 112);
const _violet = (216, 152, 232);

String show(CaptureBlock b) => '${b.weekday} ${b.startOffsetMin}-${b.endOffsetMin}';

BuildingData building(String name, String short, List<FloorData> floors) => BuildingData(
  name: name,
  shortName: short,
  description: '',
  position: const LatLng(36.6, 127.4),
  color: Colors.teal,
  floors: floors,
);

void main() {
  group('readTimetableCapture', () {
    test('요일 칸·시간 줄·상자를 읽는다(글자가 칸을 덮어도)', () {
      final c = grid();
      block(c, 0, 60, 240, _pink); // 월 +1:00~+4:00
      block(c, 1, 90, 180, _blue); // 화 +1:30~+3:00
      block(c, 4, 0, 60, _mint); // 금 +0:00~+1:00
      final r = readTimetableCapture(c.w, c.h, c.px)!;
      expect(r.dayCount, 5);
      expect(r.rows, 10);
      expect(r.blocks.map(show), ['1 60-240', '2 90-180', '5 0-60']);
    });

    test('바로 붙은 다른 색 두 상자는 따로 읽는다', () {
      final c = grid();
      block(c, 2, 120, 240, _mint);
      block(c, 2, 240, 360, _blue);
      final r = readTimetableCapture(c.w, c.h, c.px)!;
      expect(r.blocks.map(show), ['3 120-240', '3 240-360']);
    });

    test('토요일 칸이 있으면 6일', () {
      final c = grid(days: 6);
      block(c, 5, 0, 180, _pink);
      final r = readTimetableCapture(c.w, c.h, c.px)!;
      expect(r.dayCount, 6);
      expect(r.blocks.map(show), ['6 0-180']);
    });

    test('전체 화면 캡처(위에 제목, 아래에 메뉴 줄)도 읽는다', () {
      final c = grid(padTop: 300, padBottom: 200);
      block(c, 0, 60, 240, _pink, padTop: 300);
      block(c, 3, 300, 420, _blue, padTop: 300);
      final r = readTimetableCapture(c.w, c.h, c.px)!;
      expect(r.blocks.map(show), ['1 60-240', '4 300-420']);
    });

    test('진한 색 상자와 흰 글자도 상자째로 읽는다', () {
      // 2026-12-19 사용자 캡처: 연어색·노랑·초록 상자가 흰 글자 줄마다 띠로 잘려 9:00~9:15 같은 조각이 됐다.
      final c = grid();
      vividBlock(c, 0, 0, 90, _salmon); // 월 +0:00~+1:30
      vividBlock(c, 0, 190, 250, _yellow); // 월 +3:10~+4:10
      vividBlock(c, 2, 40, 110, _green); // 수 +0:40~+1:50
      vividBlock(c, 3, 555, 600, _violet); // 목 +9:15~+10:00
      vividBlock(c, 4, 60, 180, _salmon); // 금 +1:00~+3:00
      final r = readTimetableCapture(c.w, c.h, c.px)!;
      expect(r.blocks.map(show), ['1 0-90', '1 190-250', '3 40-110', '4 555-600', '5 60-180']);
    });

    test('첫 줄 시각 칸 위치를 돌려준다(화면이 잘라 보여 준다)', () {
      final r = readTimetableCapture(grid().w, grid().h, grid().px)!;
      expect(r.firstLabel.left, lessThan(10));
      expect(r.firstLabel.right, inInclusiveRange(_label - 2, _label + 2));
      expect(r.firstLabel.height, inInclusiveRange(_hour - 2, _hour + 2));
    });

    test('촘촘한 줄무늬(요일 칸이 너무 좁은 그림)는 죽지 않고 null', () {
      // 리뷰에서 재현: 칸 폭 8px이면 표본이 0개라 빈 색 목록에서 reduce가 터졌다.
      final c = Pic(200, 400);
      for (var x = 10; x <= 50; x += 8) {
        c.rect(x, 0, x + 1, 400, _line);
      }
      // 가로 줄은 홀수 y에 — 세로 선 찾기(2줄마다 본다)에 안 잡혀 시각 칸이 살아 있게
      for (var y = 1; y < 400; y += 20) {
        c.rect(0, y, 10, y + 1, _line);
      }
      expect(readTimetableCapture(c.w, c.h, c.px), isNull);
    });

    test('시간표가 아닌 그림은 null', () {
      final blank = Pic(600, 900);
      expect(readTimetableCapture(blank.w, blank.h, blank.px), isNull);
      final noisy = Pic(600, 900);
      final rnd = math.Random(1);
      for (var i = 0; i < noisy.px.length; i++) {
        noisy.px[i] = rnd.nextInt(256);
      }
      expect(readTimetableCapture(noisy.w, noisy.h, noisy.px), isNull);
      expect(readTimetableCapture(10, 10, Uint8List(400)), isNull);
    });
  });

  group('coursesFromCapture', () {
    CaptureBlock b(int day, int from, int to) =>
        CaptureBlock(weekday: day, startOffsetMin: from, endOffsetMin: to, rect: const CaptureRect(0, 0, 1, 1), color: 0);
    final science = building('자연과학관', '자관', const [
      FloorData(floor: '4F', rooms: ['441 강의실']),
    ]);

    test('이름이 같은 상자는 한 과목, 빈 이름과 일요일은 뺀다', () {
      final out = coursesFromCapture(
        [
          CaptureEntry(b(2, 60, 180), '수리물리학I', '자연과학관-441-0'),
          CaptureEntry(b(3, 60, 120), ' 수리물리학I ', ''),
          CaptureEntry(b(1, 0, 60), '', '아무거나'),
          CaptureEntry(b(7, 0, 60), '일요일 수업', ''),
          CaptureEntry(b(5, 120, 240), '체육실기III', '체육관-100-0'),
        ],
        firstHour: 9,
        buildings: [science],
        usedColors: {0, 2},
        newId: (i) => 'id$i',
      );
      expect(out.map((c) => c.name), ['수리물리학I', '체육실기III']);
      final phys = out.first;
      expect(phys.id, 'id0');
      expect(phys.colorIndex, 1); // 0·2는 이미 쓰는 색
      expect(out[1].colorIndex, 3);
      expect([for (final s in phys.slots) (s.weekday, s.startMin, s.endMin)], [(2, 600, 720), (3, 600, 660)]);
      // 포털 표기 강의실 → 건물·층
      expect(phys.slots.first.buildingName, '자연과학관');
      expect(phys.slots.first.floor, '4F');
      expect(phys.slots.first.room, '441 강의실');
      expect(phys.slots[1].room, isNull);
      // 자료에 없는 건물은 글자만 둔다
      final gym = out[1].slots.single;
      expect(gym.buildingName, isNull);
      expect(gym.room, '체육관-100-0');
    });
  });

  group('CaptureImportScreen', () {
    setUp(() {
      GoogleFonts.config.allowRuntimeFetching = false;
      SharedPreferences.setMockInitialValues({});
      TimetableStore.debugReset();
    });

    Future<(ui.Image, CaptureReading)> sample(WidgetTester tester) async {
      final c = grid();
      block(c, 0, 60, 180, _pink); // 월
      block(c, 2, 60, 180, _pink); // 수 — 같은 과목
      block(c, 4, 0, 60, _mint); // 금
      final reading = readTimetableCapture(c.w, c.h, c.px)!;
      final image = (await tester.runAsync(() {
        final done = Completer<ui.Image>();
        ui.decodeImageFromPixels(c.px, c.w, c.h, ui.PixelFormat.rgba8888, done.complete);
        return done.future;
      }))!;
      return (image, reading);
    }

    Future<void> open(WidgetTester tester, ui.Image image, CaptureReading reading) async {
      // 상자 카드가 다 보이게 화면을 길게
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<bool>(
                  builder: (_) => CaptureImportScreen(
                    image: image,
                    reading: reading,
                    courseNames: const ['수리물리학I', '체육실기I'],
                    buildings: const [],
                  ),
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('이름을 적으면 같은 이름끼리 묶어 넣고, 첫 줄 시각을 따른다', (tester) async {
      final (image, reading) = await sample(tester);
      await open(tester, image, reading);
      expect(find.text('과목 이름을 적어 주세요'), findsOneWidget);
      // 첫 줄 8시로
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(find.text('8시'), findsOneWidget);
      expect(find.text('월 9:00~11:00'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('capture-name-0')), '수리물리학I');
      await tester.pump();
      // 두 번째 상자는 앞에서 적은 이름을 칩으로 고른다
      await tester.tap(find.byKey(const ValueKey('capture-name-1')));
      await tester.pump();
      await tester.tap(find.widgetWithText(ActionChip, '수리물리학I'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('capture-name-2')), '체육실기I');
      await tester.pump();
      expect(find.text('2과목 넣기'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('capture-save')));
      await tester.pumpAndSettle();
      final saved = TimetableStore.courses.value;
      expect(saved.map((c) => c.name), ['수리물리학I', '체육실기I']);
      expect([for (final s in saved.first.slots) (s.weekday, s.startMin, s.endMin)], [(1, 540, 660), (3, 540, 660)]);
      expect(find.byType(CaptureImportScreen), findsNothing);
      image.dispose();
    });

    testWidgets('글자 인식 결과가 있으면 이름·교수·강의실·첫 줄 시각을 미리 채운다', (tester) async {
      final (image, reading) = await sample(tester);
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: CaptureImportScreen(
            image: image,
            reading: reading,
            courseNames: const [],
            buildings: const [],
            firstHourGuess: 8,
            prefill: const [
              BlockText('수리물리학I', '김가나', '자연과학관-440-0'),
              BlockText('수리물리학I', '김가나', ''),
              BlockText('', '', ''), // 못 읽은 상자는 비워 둔다
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('자동으로 읽었어요'), findsOneWidget);
      expect(find.text('8시'), findsOneWidget);
      expect(find.text('김가나'), findsNWidgets(2));
      expect(find.text('자연과학관-440-0'), findsOneWidget);
      expect(find.text('1과목 넣기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('capture-save')));
      await tester.pumpAndSettle();
      final saved = TimetableStore.courses.value.single;
      expect((saved.name, saved.professor), ('수리물리학I', '김가나'));
      expect(saved.slots.first.startMin, 540); // 8시 첫 줄 + 60분
      image.dispose();
    });

    testWidgets('사진을 맡은 화면은 완전히 닫힌 뒤에 사진을 해제한다', (tester) async {
      final (image, reading) = await sample(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<bool>(
                  builder: (_) => CaptureImportScreen(
                    image: image,
                    reading: reading,
                    courseNames: const [],
                    buildings: const [],
                    ownsImage: true,
                  ),
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump(const Duration(milliseconds: 50)); // 닫히는 중
      expect(image.debugDisposed, isFalse);
      await tester.pumpAndSettle();
      expect(image.debugDisposed, isTrue);
    });

    testWidgets('지금 시간표가 있으면 더할지 바꿀지 묻는다', (tester) async {
      await TimetableStore.save([
        const TimetableCourse(id: 'old', name: '예전 과목', colorIndex: 0, slots: []),
      ]);
      final (image, reading) = await sample(tester);
      await open(tester, image, reading);
      await tester.enterText(find.byKey(const ValueKey('capture-name-2')), '체육실기I');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('capture-save')));
      await tester.pumpAndSettle();
      expect(find.text('지금 시간표가 있어요'), findsOneWidget);
      await tester.tap(find.text('더하기'));
      await tester.pumpAndSettle();
      final saved = TimetableStore.courses.value;
      expect(saved.map((c) => c.name), ['예전 과목', '체육실기I']);
      expect(saved[1].colorIndex, 1); // 예전 과목의 색은 피한다
      image.dispose();
    });
  });
}
