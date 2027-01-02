import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_guide_screen.dart';
import 'package:knue_mate/academic_store.dart';
import 'package:knue_mate/academic_widgets.dart';
import 'package:knue_mate/notice_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AcademicBundle bundle;

  setUpAll(() async {
    bundle = await loadAcademicAssets(rootBundle);
  });

  // 안내 줄이 위에 들어가 아래 칩은 화면 밖이라 안 그려질 수 있다 — 스크롤해서 그린다.
  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    bool profile = true,
    bool transfer = false,
    DateTime? now,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (profile)
        kAcademicProfileKey: jsonEncode(
          AcademicProfile(
            admissionYear: 2026,
            deptId: 'korean',
            transfer: transfer,
          ).toJson(),
        ),
    });
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: AcademicGuideScreen(
          previewBundle: bundle,
          previewNow: now ?? DateTime(2026, 12, 12),
          previewEvents: [
            CalendarEvent(
              startDate: DateTime(2026, 12, 14),
              endDate: DateTime(2026, 12, 19),
              title: '2학기 기말고사',
            ),
          ],
          chatTypingDelay: const Duration(milliseconds: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSection(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('shows disclaimer', (tester) async {
    await pumpScreen(tester);
    expect(find.textContaining('학교 공식 안내가 아닙니다'), findsOneWidget);
    expect(find.textContaining('최종 확인은 학과 사무실·학사관리과에서 하세요'), findsOneWidget);
    // 한 줄로 줄여 두고 누르면 전문을 보인다.
    await tester.tap(find.byKey(const ValueKey('academic-disclaimer')));
    await tester.pumpAndSettle();
    expect(find.text('이 화면에 대해'), findsOneWidget);
  });

  testWidgets('has three sections', (tester) async {
    await pumpScreen(tester);
    for (final s in ['내 학사', '졸업요건', '찾아보기']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.text('학점 계산'), findsNothing);
    expect(find.byKey(const ValueKey('open-timetable')), findsNothing);
    expect(find.byKey(const ValueKey('open-plan-home')), findsNothing);
  });

  testWidgets('asks profile first', (tester) async {
    await pumpScreen(tester, profile: false);
    expect(find.text('입학년도'), findsOneWidget);
  });

  testWidgets('older admission year shows no data yet', (tester) async {
    await pumpScreen(tester, profile: false);
    await tester.tap(find.text('2021 이전'));
    await tester.pumpAndSettle();
    expect(find.textContaining('아직 자료가 없어요'), findsOneWidget);
  });

  test('admission year default: no silent 2026 once 2027 students arrive', () {
    const years = [2022, 2023, 2024, 2025, 2026];
    expect(defaultAdmissionYear(years, DateTime(2026, 12, 31)), 2026);
    expect(defaultAdmissionYear(years, DateTime(2027, 1, 31)), 2026);
    expect(defaultAdmissionYear(years, DateTime(2027, 2, 1)), isNull);
    expect(pendingAdmissionYears(years, DateTime(2027, 1, 31)), isEmpty);
    expect(pendingAdmissionYears(years, DateTime(2027, 2, 1)), [2027]);
    expect(pendingAdmissionYears(years, DateTime(2028, 3, 1)), [2027, 2028]);
    // 2027 자료가 들어오면 저절로 2027을 고른다.
    const with2027 = [...years, 2027];
    expect(defaultAdmissionYear(with2027, DateTime(2027, 2, 1)), 2027);
    expect(pendingAdmissionYears(with2027, DateTime(2027, 2, 1)), isEmpty);
    expect(defaultAdmissionYear(const [], DateTime(2027, 2, 1)), isNull);
  });

  test('편입생은 2년 전 자료가 있는 해까지 고른다', () {
    const years = [2022, 2023, 2024, 2025, 2026];
    expect(transferAdmissionYears(years, DateTime(2027, 1, 31)), [
      2024,
      2025,
      2026,
    ]);
    expect(transferAdmissionYears(years, DateTime(2027, 2, 1)).last, 2027);
  });

  testWidgets('편입생이라고 켜면 입학년도가 2년 전 교육과정으로 바뀐다', (tester) async {
    await pumpScreen(tester, profile: false, now: DateTime(2027, 2, 1));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('2022'), findsNothing);
    expect(find.text('2027 (자료 준비 중)'), findsNothing);
    await tester.tap(find.text('2027'));
    await tester.pumpAndSettle();
    expect(find.text('학과를 골라 주세요'), findsOneWidget);
    expect(find.textContaining('2025학년도 교육과정'), findsOneWidget);
  });

  testWidgets('from 2027-02 the year after the data is offered, not guessed', (
    tester,
  ) async {
    final last = (bundle.requirements.years.keys.toList()..sort()).last;
    final next = last + 1;
    await pumpScreen(tester, profile: false, now: DateTime(next, 2, 1));
    expect(find.textContaining('입학년도를 골라 주세요'), findsOneWidget);
    expect(find.text('학과를 골라 주세요'), findsNothing);
    await tester.tap(find.text('$next (자료 준비 중)'));
    await tester.pumpAndSettle();
    expect(find.text('$next학년도 자료는 준비 중이에요'), findsOneWidget);
    expect(find.text('학과를 골라 주세요'), findsNothing);
    await tester.ensureVisible(find.text('$last학년도 기준 참고로 보기'));
    await tester.tap(find.text('$last학년도 기준 참고로 보기'));
    await tester.pumpAndSettle();
    expect(find.text('학과를 골라 주세요'), findsOneWidget);
  });

  testWidgets('calculator updates remaining', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '졸업요건');
    expect(find.text('135학점'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('earned:교양>청람탐구')),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(find.byKey(const ValueKey('earned:교양>청람탐구')), '14');
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('121학점'),
      -300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('121학점'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    final saved = await AcademicRepository.readInput();
    expect(saved.earned['교양>청람탐구'], 14);
  });

  testWidgets('topic cite opens article', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '찾아보기');
    final first = bundle.topics.topics.first.title;
    await scrollTo(tester, find.text(first));
    await tester.tap(find.text(first));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.textContaining('학칙 제55조').first);
    await tester.tap(find.textContaining('학칙 제55조').first);
    await tester.pumpAndSettle();
    expect(find.text('제55조 수강 신청 학점'), findsOneWidget);
  });

  testWidgets('search finds article', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '찾아보기');
    await tester.enterText(find.byType(TextField).first, '수강신청');
    await tester.pumpAndSettle();
    expect(find.textContaining('제55조'), findsWidgets);
  });

  testWidgets('no 졸업 가능 wording', (tester) async {
    await pumpScreen(tester);
    for (final s in ['내 학사', '졸업요건', '찾아보기']) {
      await openSection(tester, s);
      expect(find.textContaining('졸업 가능'), findsNothing);
      expect(find.textContaining('졸업가능'), findsNothing);
    }
  });

  testWidgets('opens on 내 학사 with my card and to-dos', (tester) async {
    await pumpScreen(tester);
    expect(find.text('26학번 국어교육과'), findsNWidgets(2)); // 앱바·내 카드
    expect(find.text('2학기 기말고사'), findsOneWidget);
    expect(find.text('D-2'), findsOneWidget);
    // 물어보기는 찾아보기 칸으로 옮겼다.
    expect(find.text('남은 학점은?'), findsNothing);
  });

  testWidgets('question opens chat, answers, and links back', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '찾아보기');
    await scrollTo(tester, find.text('남은 학점은?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('남은 학점은?'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    expect(find.textContaining('졸업까지 135학점'), findsOneWidget);
    await tester.tap(find.text('졸업요건에서 학점 넣기'));
    await tester.pumpAndSettle();
    expect(find.text('135학점'), findsOneWidget);
  });

  testWidgets('free question searches regulations', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '찾아보기');
    await scrollTo(tester, find.byKey(const ValueKey('ask-free')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ask-free')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('chat-input')), '제55조');
    await tester.tap(find.byKey(const ValueKey('chat-send')));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    expect(find.textContaining('제55조 수강 신청 학점'), findsWidgets);
  });

  testWidgets('semester screen shows courses for each of 8 semesters', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(find.text('1학년 2학기 과목'), findsOneWidget); // 2026-12 → 1-2
    await tester.ensureVisible(find.byKey(const ValueKey('open-semesters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-semesters')));
    await tester.pumpAndSettle();
    expect(find.text('학기별 과목'), findsOneWidget);
    expect(find.text('지금(추정)'), findsOneWidget);
    expect(find.text('국어교육론'), findsOneWidget);
    expect(find.textContaining('1~2학년 중'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('교육학개론'), // 제1·2대학 교직 1-2
      300,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('semester-1-2')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('교육학개론'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sem-3-2')));
    await tester.pumpAndSettle();
    expect(find.text('3학년 2학기'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('교육실습Ⅰ'),
      300,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('semester-3-2')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('교육실습Ⅰ'), findsOneWidget);
    expect(find.textContaining('졸업 가능'), findsNothing);
  });

  testWidgets('ticking a course adds its credits to the calculator', (
    tester,
  ) async {
    await pumpScreen(tester);
    await openSection(tester, '졸업요건');
    expect(find.text('135학점'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('open-courses')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-courses')));
    await tester.pumpAndSettle();
    expect(find.textContaining('들은 과목 0/'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('take:211-101')));
    await tester.pumpAndSettle();
    expect(find.textContaining('들은 과목 1/'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('1과목 체크함'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('132학점'),
      -300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('132학점'), findsOneWidget);
    expect(find.textContaining('1과목 체크함'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    final saved = await AcademicRepository.readInput();
    expect(saved.taken, {'211-101'});
  });

  // 적은 학점과 체크한 학점은 더해진다 — 둘 다 부르는 화면이 그 말을 안 해서 같은 과목이 두 번 세어졌다.
  testWidgets('체크나 학점을 넣으라는 곳마다 같은 과목은 한쪽에만 넣으라고 적는다', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '졸업요건');
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    final row = find.byKey(const ValueKey('open-courses'));
    final warning = find.descendant(
      of: row,
      matching: find.textContaining('학점으로 넣은 과목은 체크하지 마세요'),
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(find.text('이수한 학점 (포털 성적표의 영역별 합계)'), findsOneWidget);

    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('take:211-101')));
    await tester.scrollUntilVisible(
      find.textContaining('학점으로 이미 넣은 과목은 체크하지 마세요'),
      300,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('semester-1-2')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(find.text('이수한 학점 (포털 성적표의 영역별 합계)'), findsNothing);
    expect(find.text('직접 넣는 학점 (체크한 과목은 빼고)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('open-plan')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('학점으로 이미 넣은 과목은 체크하지 마세요'),
      400,
      scrollable: list.first,
    );
  });

  testWidgets('편입생에게 2년 전 교육과정으로 계산했다고 알린다', (tester) async {
    final note = find.textContaining('2년 먼저 입학한 학번의 교육과정');
    await pumpScreen(tester);
    await openSection(tester, '졸업요건');
    expect(note, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, transfer: true);
    await openSection(tester, '졸업요건');
    expect(note, findsOneWidget);
    await openSection(tester, '찾아보기');
    await scrollTo(tester, find.text('편입생이라면'));
    expect(note, findsOneWidget);
    expect(find.textContaining('계산은 같아요'), findsNothing);
  });

  testWidgets('plan screen lays out remaining semesters', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '졸업요건');
    await tester.ensureVisible(find.byKey(const ValueKey('open-plan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-plan')));
    await tester.pumpAndSettle();
    expect(find.text('남은 학기 설계'), findsOneWidget);
    expect(find.text('2학년 1학기'), findsOneWidget);
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('교육실습Ⅰ'),
      400,
      scrollable: list.first,
    );
    expect(find.text('교육실습Ⅰ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('예시 계획'),
      400,
      scrollable: list.first,
    );
    expect(find.textContaining('졸업 가능'), findsNothing);
  });

  testWidgets('requirements table opens from 졸업요건', (tester) async {
    await pumpScreen(tester);
    await openSection(tester, '졸업요건');
    await tester.ensureVisible(find.byKey(const ValueKey('open-requirements')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-requirements')));
    await tester.pumpAndSettle();
    expect(find.text('졸업요건 기준표'), findsOneWidget);
    expect(find.text('영역별 기준 학점'), findsOneWidget);
  });

  test('searchTopics ignores spaces and matches rule text', () {
    final topics = bundle.topics.topics;
    expect(searchTopics(topics, ''), topics);
    final t = topics.first;
    expect(searchTopics(topics, t.title.replaceAll(' ', '')), contains(t));
    expect(searchTopics(topics, '없는낱말없는낱말'), isEmpty);
  });

  testWidgets('elementary asks for 심화과정 only without a double major', (
    tester,
  ) async {
    await pumpScreen(tester, profile: false);
    await tester.tap(find.text('학과를 골라 주세요'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('초등교육과').last);
    await tester.pumpAndSettle();
    expect(find.text('심화과정'), findsOneWidget);
    await tester.tap(find.text('없음'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('국어교육과').last);
    await tester.pumpAndSettle();
    expect(find.text('심화과정'), findsNothing);
  });

  test('mail subject format', () {
    final u = academicMailUri('졸업요건', year: 2026, dept: '국어교육과');
    expect(u.scheme, 'mailto');
    expect(
      Uri.decodeComponent(u.query.replaceFirst('subject=', '')),
      '[학사 길잡이] 졸업요건 2026 국어교육과',
    );
  });
}
