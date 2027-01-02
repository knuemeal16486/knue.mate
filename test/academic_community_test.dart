import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_community.dart';
import 'package:knue_mate/academic_community_screen.dart';
import 'package:knue_mate/academic_widgets.dart' show kAcademicMailTo;
import 'package:knue_mate/constants.dart' show kColorPalette;
import 'package:knue_mate/ui_utils.dart' show KnueTokens;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  SeniorTipDraft tip({
    String title = '복수전공 후기',
    String body = '면접 준비',
    String dept = '물리교육과',
    int? admissionYear = 2023,
    int? college = 2,
    String? doubleMajor,
    String? doubleCourses,
    String? gpa,
    String? outcome,
  }) =>
      SeniorTipDraft(
        title: title,
        body: body,
        dept: dept,
        admissionYear: admissionYear,
        college: college,
        doubleMajor: doubleMajor,
        doubleCourses: doubleCourses,
        gpa: gpa,
        outcome: outcome,
      );

  ExtraProgramDraft program({
    String category = '해외교육연수',
    String title = '연수',
    String body = '내용',
    String? link,
    String? eligibility,
  }) =>
      ExtraProgramDraft(
        category: category,
        title: title,
        body: body,
        link: link,
        eligibility: eligibility,
      );

  group('신고·숨기기·외부 링크', () {
    test('신고 메일은 앱의 문의 주소로 가고 글 번호만 담는다', () {
      final u = communityReportMailUri('senior_tips/aB3&x');
      expect(u.scheme, 'mailto');
      expect(u.path, kAcademicMailTo);
      expect(u.query, isNot(contains('+')), reason: '메일 앱이 +를 그대로 보인다');
      expect(u.queryParameters['subject'], '[학사 길잡이] 글 신고 senior_tips/aB3&x');
      expect(u.queryParameters['body'], contains('신고할 글: senior_tips/aB3&x'));
      expect(u.queryParameters.keys, ['subject', 'body']);
    });

    test('숨긴 글은 빠지고, 다시 보기를 켜면 제자리에 나온다', () {
      String keyOf(String id) => communityPostKey('senior_tips', id);
      const items = ['a', 'b', 'c'];
      // 다른 목록의 같은 id는 숨긴 것으로 치지 않는다.
      const hidden = {'senior_tips/b', 'extra_programs/a'};
      final off = splitHiddenPosts(items, hidden, keyOf);
      expect(off.shown, ['a', 'c']);
      expect(off.hiddenCount, 1);
      final on = splitHiddenPosts(items, hidden, keyOf, showHidden: true);
      expect(on.shown, items);
      expect(on.hiddenCount, 1);
    });

    test('숨긴 글은 기기에 저장된다', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await HiddenCommunityPosts.load(), isEmpty);
      await HiddenCommunityPosts.save({'senior_tips/b', 'extra_programs/a'});
      expect(await HiddenCommunityPosts.load(), {
        'senior_tips/b',
        'extra_programs/a',
      });
      await HiddenCommunityPosts.save({});
      expect(await HiddenCommunityPosts.load(), isEmpty);
    });

    test('링크의 도메인은 실제로 가는 곳이다', () {
      expect(externalLinkDomain('https://www.knue.ac.kr/x?y=1'), 'www.knue.ac.kr');
      expect(externalLinkDomain(' https://forms.gle/abc '), 'forms.gle');
      expect(externalLinkDomain('https://knue.ac.kr@evil.example/'), 'evil.example');
      expect(externalLinkDomain('http://x.example'), isNull);
      expect(externalLinkDomain('javascript:alert(1)'), isNull);
      expect(externalLinkDomain('https://'), isNull);
      expect(externalLinkDomain('그냥 글자'), isNull);
    });
  });

  testWidgets('글쓰기 단추 글자는 어느 앱 색에서도 단추 색에 묻히지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final color in kColorPalette) {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: ThemeData(brightness: brightness),
            home: AcademicCommunityScreen(depts: const [], color: color),
          ),
        );
        final write = find.byType(FloatingActionButton);
        final fab = tester.widget<FloatingActionButton>(write);
        expect(fab.backgroundColor, color);
        expect(
          fab.foregroundColor,
          KnueTokens.onAccent(color),
          reason: '팁 남기기 $color $brightness',
        );

        await tester.tap(write);
        await tester.pumpAndSettle();
        final style = tester.widget<FilledButton>(find.byType(FilledButton)).style!;
        expect(style.backgroundColor!.resolve({}), color);
        expect(
          style.foregroundColor!.resolve({}),
          KnueTokens.onAccent(color),
          reason: '남기기 $color $brightness',
        );
      }
    }
  });

  group('선배 팁 검증', () {
    test('정상 입력은 통과하고 빈 칸은 저장값에서 빠진다', () {
      final d = tip(gpa: ' 3.8 ', doubleMajor: '  ');
      expect(d.validate(), isNull);
      final m = d.toFirestore();
      expect(m['gpa'], '3.8');
      expect(m.containsKey('doubleMajor'), isFalse);
      expect(m.containsKey('outcome'), isFalse);
      expect(m['createdAt'], isNotNull);
    });

    test('필수 칸과 범위를 잡는다', () {
      expect(tip(title: '  ').validate(), isNotNull);
      expect(tip(body: '').validate(), isNotNull);
      expect(tip(dept: '').validate(), isNotNull);
      expect(tip(title: 'a' * (kTipTitleMax + 1)).validate(), isNotNull);
      expect(tip(admissionYear: 2014).validate(), isNotNull);
      expect(tip(admissionYear: 2031).validate(), isNotNull);
      expect(tip(college: 0).validate(), isNotNull);
      expect(tip(college: 5).validate(), isNotNull);
      expect(tip(admissionYear: null, college: null).validate(), isNull);
      expect(tip(doubleCourses: 'a' * (kTipCoursesMax + 1)).validate(), isNotNull);
    });
  });

  group('비교과 검증', () {
    test('허용 분류만 받는다', () {
      expect(program().validate(), isNull);
      expect(program(category: '기타2').validate(), isNotNull);
      expect(program(category: '').validate(), isNotNull);
    });

    test('링크는 https만 받는다', () {
      expect(program(link: 'https://www.knue.ac.kr/x').validate(), isNull);
      expect(program(link: 'http://x.example').validate(), isNotNull);
      expect(program(link: 'javascript:alert(1)').validate(), isNotNull);
      expect(program(link: 'https://${'a' * kExtraLinkMax}').validate(), isNotNull);
      expect(program(link: '  ').validate(), isNull);
    });

    test('지원 조건 길이를 잡는다', () {
      expect(program(eligibility: 'a' * (kExtraEligibilityMax + 1)).validate(), isNotNull);
    });
  });

  group('읽기 모델', () {
    test('깨진 문서는 버리고 정상 문서만 살린다', () {
      expect(SeniorTip.fromDoc('x', null), isNull);
      expect(SeniorTip.fromDoc('x', {'title': 1, 'body': 'b', 'dept': 'd'}), isNull);
      expect(ExtraProgram.fromDoc('x', {'category': '기타', 'title': 't'}), isNull);
      final t = SeniorTip.fromDoc('a', {'title': 't', 'body': 'b', 'dept': 'd', 'admissionYear': 2024.0, 'college': 3});
      expect(t, isNotNull);
      expect(t!.admissionYear, 2024);
      expect(t.college, 3);
      expect(t.createdAt, isNull);
    });

    test('문자열 칸은 공백만 있으면 null', () {
      final p = ExtraProgram.fromDoc('p', {
        'category': '기타',
        'title': 't',
        'body': 'b',
        'period': '   ',
        'cost': '무료',
      });
      expect(p!.period, isNull);
      expect(p.cost, '무료');
    });
  });

  group('거르기·정렬', () {
    final tips = [
      SeniorTip.fromDoc('1', {'title': 'a', 'body': 'b', 'dept': '물리교육과'}),
      SeniorTip.fromDoc('2', {'title': 'a', 'body': 'b', 'dept': '화학교육과'}),
    ].whereType<SeniorTip>().toList();

    test('학과 거르기: 비면 전체, 있으면 그 학과만', () {
      expect(filterTipsByDept(tips, null), hasLength(2));
      expect(filterTipsByDept(tips, ''), hasLength(2));
      expect(filterTipsByDept(tips, '화학교육과').map((t) => t.id), ['2']);
    });

    test('분류 거르기', () {
      final items = [
        ExtraProgram.fromDoc('p1', {'category': '해외교육실습', 'title': 't', 'body': 'b'}),
        ExtraProgram.fromDoc('p2', {'category': '봉사·실습', 'title': 't', 'body': 'b'}),
      ].whereType<ExtraProgram>().toList();
      expect(filterProgramsByCategory(items, '봉사·실습').map((p) => p.id), ['p2']);
      expect(filterProgramsByCategory(items, null), hasLength(2));
    });

    test('최신순: 시각이 없는 방금 쓴 글이 맨 위', () {
      final old = DateTime(2025, 1, 1);
      final newer = DateTime(2026, 1, 1);
      final sorted = sortNewestFirst<({String id, DateTime? at})>(
        [(id: 'old', at: old), (id: 'pending', at: null), (id: 'new', at: newer)],
        (x) => x.at,
      );
      expect(sorted.map((x) => x.id), ['pending', 'new', 'old']);
    });
  });
}
