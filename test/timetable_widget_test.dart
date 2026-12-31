import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/timetable/course_edit_sheet.dart';
import 'package:knue_mate/features/timetable/next_class_card.dart';
import 'package:knue_mate/features/timetable/timetable_model.dart';
import 'package:knue_mate/features/timetable/timetable_screen.dart';
import 'package:knue_mate/features/timetable/timetable_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 2026-03-04 = 수요일
final _wed0930 = DateTime(2026, 3, 4, 9, 30);

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  setUp(TimetableStore.debugReset);

  test('저장한 시간표를 다시 읽는다', () async {
    SharedPreferences.setMockInitialValues({});
    await TimetableStore.load();
    await TimetableStore.upsert(
      const TimetableCourse(
        id: 'a',
        name: '물리학',
        colorIndex: 0,
        slots: [ClassSlot(weekday: 3, startMin: 540, endMin: 615)],
      ),
    );
    expect(TimetableStore.nextColorIndex(), 1);
    TimetableStore.debugReset();
    await TimetableStore.load();
    expect(TimetableStore.courses.value.single.name, '물리학');
    await TimetableStore.remove('a');
    expect(TimetableStore.courses.value, isEmpty);
  });

  testWidgets('시간표가 비었으면 안내, 닫으면 사라진다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app(NextClassCard(accent: Colors.indigo, isDark: false, now: _wed0930)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('next-class-hint')), findsOneWidget);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('next-class-hint')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(kTimetableHintDismissedKey), isTrue);
  });

  testWidgets('방학(신입생이 앱을 까는 2월)에도 시간표가 비었으면 안내는 보인다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app(NextClassCard(accent: Colors.indigo, isDark: false, now: DateTime(2026, 2, 20, 10))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('next-class-hint')), findsOneWidget);
  });

  testWidgets('방학엔 수업 카드는 숨는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      kTimetableKey: encodeTimetable(const [
        TimetableCourse(id: 'a', name: '일반물리학', colorIndex: 0, slots: [
          ClassSlot(weekday: 5, startMin: 660, endMin: 720),
        ]),
      ]),
    });
    await tester.pumpWidget(_app(NextClassCard(accent: Colors.indigo, isDark: false, now: DateTime(2026, 2, 20, 10))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('next-class-card')), findsNothing);
  });

  testWidgets('다음 수업 카드', (tester) async {
    SharedPreferences.setMockInitialValues({
      kTimetableKey: encodeTimetable(const [
        TimetableCourse(
          id: 'a',
          name: '일반물리학',
          colorIndex: 0,
          slots: [
            ClassSlot(weekday: 3, startMin: 540, endMin: 615, buildingName: '자연과학관', floor: 3, room: '302호'),
          ],
        ),
      ]),
    });
    await tester.pumpWidget(_app(NextClassCard(accent: Colors.indigo, isDark: false, now: _wed0930)));
    await tester.pumpAndSettle();
    expect(find.text('수업 중 · 45분 남음'), findsOneWidget);
    expect(find.text('일반물리학'), findsOneWidget);
    expect(find.text('자연과학관 3층 302호'), findsOneWidget);
  });

  testWidgets('수업 추가 시트가 저장한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TimetableStore.load();
    await tester.pumpWidget(
      _app(const CourseEditSheet(courseNames: ['일반물리학', '물리교육론'], buildings: [])),
    );
    await tester.enterText(find.byKey(const ValueKey('course-name')), '물리');
    await tester.pump();
    await tester.tap(find.widgetWithText(ActionChip, '물리교육론'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('course-save')));
    await tester.pumpAndSettle();
    final c = TimetableStore.courses.value.single;
    expect(c.name, '물리교육론');
    expect((c.slots.single.weekday, c.slots.single.startMin, c.slots.single.endMin), (1, 540, 600));
  });

  testWidgets('시간을 모두 빼면 시간 없는 과목으로 저장한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TimetableStore.load();
    await tester.pumpWidget(_app(const CourseEditSheet(courseNames: [], buildings: [])));
    await tester.enterText(find.byKey(const ValueKey('course-name')), '교육실습I');
    await tester.tap(find.byTooltip('이 시간 빼기'));
    await tester.pump();
    expect(find.textContaining('시간 없는 과목'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('course-save')));
    await tester.pumpAndSettle();
    expect(TimetableStore.courses.value.single.slots, isEmpty);
  });

  testWidgets('시간 없는 과목은 격자 아래 줄에 나온다', (tester) async {
    SharedPreferences.setMockInitialValues({
      kTimetableKey: encodeTimetable(const [
        TimetableCourse(id: 'a', name: '역학II', colorIndex: 0, slots: [
          ClassSlot(weekday: 1, startMin: 780, endMin: 840),
        ]),
        TimetableCourse(id: 'b', name: '교육실습I', colorIndex: 1, slots: []),
      ]),
    });
    await tester.pumpWidget(const MaterialApp(home: TimetableScreen()));
    await tester.pumpAndSettle();
    expect(find.text('교육실습I'), findsOneWidget);
    expect(find.text('1'), findsWidgets); // 13시는 '1'
  });

  testWidgets('1시간 칸에 긴 이름·교수·강의실이 들어가도 넘치지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({
      kTimetableKey: encodeTimetable(const [
        TimetableCourse(id: 'a', name: '초등도덕교육방법론★', professor: '김교수', colorIndex: 0, slots: [
          ClassSlot(weekday: 1, startMin: 780, endMin: 840, buildingName: '자연과학관', floor: 4, room: '407'),
        ]),
      ]),
    });
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TimetableScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('호실만 적으면 번호로 층을 채운다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TimetableStore.load();
    await tester.pumpWidget(_app(const CourseEditSheet(courseNames: [], buildings: [])));
    await tester.enterText(find.byKey(const ValueKey('course-name')), '수리물리학II');
    await tester.enterText(find.byKey(const ValueKey('slot-room-0')), '440');
    await tester.tap(find.byKey(const ValueKey('course-save')));
    await tester.pumpAndSettle();
    final s = TimetableStore.courses.value.single.slots.single;
    expect((s.room, s.floor, s.endMin - s.startMin), ('440', 4, 60));
  });

  testWidgets('이름이 비면 저장하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TimetableStore.load();
    await tester.pumpWidget(_app(const CourseEditSheet(courseNames: [], buildings: [])));
    await tester.tap(find.byKey(const ValueKey('course-save')));
    await tester.pump();
    expect(find.text('과목 이름을 넣어 주세요.'), findsOneWidget);
    // 스낵바는 시트 뒤에 깔린다 — 시트 안, 저장 버튼 위에 있어야 한다.
    expect(find.byType(SnackBar), findsNothing);
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('course-problem'))).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const ValueKey('course-save'))).dy,
      ),
    );
    expect(TimetableStore.courses.value, isEmpty);
    // 고치기 시작하면 안내를 지운다.
    await tester.enterText(find.byKey(const ValueKey('course-name')), '역학');
    await tester.pump();
    expect(find.byKey(const ValueKey('course-problem')), findsNothing);
  });

  test('courseProblem', () {
    const ok = ClassSlot(weekday: 1, startMin: 540, endMin: 600);
    const reversed = ClassSlot(weekday: 1, startMin: 600, endMin: 540);
    expect(courseProblem('역학', const [ok]), isNull);
    expect(courseProblem('교육실습', const []), isNull);
    expect(courseProblem('  ', const [ok]), '과목 이름을 넣어 주세요.');
    expect(courseProblem('역학', const [ok, reversed]), '끝나는 시각이 시작보다 늦어야 해요.');
  });
}
