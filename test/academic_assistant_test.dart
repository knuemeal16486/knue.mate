import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_assistant.dart';
import 'package:knue_mate/academic_courses.dart' show estimateSemester;
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_progress.dart';
import 'package:knue_mate/notice_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AcademicBundle bundle;

  setUpAll(() async {
    bundle = await loadAcademicAssets(rootBundle);
  });

  AssistantContext ctx({ProgressInput input = const ProgressInput()}) {
    final year = bundle.requirements.years[2026]!;
    final dept = year.dept('korean')!;
    return AssistantContext(
      year: year,
      admissionYear: 2026,
      dept: dept,
      doubleDept: null,
      topics: bundle.topics.topics,
      regs: bundle.regulations,
      input: input,
      progress: computeGraduationProgress(
        template: year.templates[dept.template]!,
        graduationCredits: year.graduationCredits,
        checks: year.checks,
        input: input,
        doubleColumn: null,
        deptRules: dept.rules,
      ),
    );
  }

  String all(AssistantReply r) => [
    ...r.lines,
    ...r.rules.map((x) => x.text),
    ...r.hits.map((h) => h.article.title),
  ].join('\n');

  group('estimateGrade', () {
    test('counts academic years from March', () {
      expect(
        estimateGrade(
          admissionYear: 2024,
          transfer: false,
          now: DateTime(2026, 12, 12),
        ),
        3,
      );
      // 1월은 아직 지난 학년도, 2월은 곧 시작할 학년도(estimateSemester와 같다).
      expect(
        estimateGrade(
          admissionYear: 2024,
          transfer: false,
          now: DateTime(2027, 1, 10),
        ),
        3,
      );
      expect(
        estimateGrade(
          admissionYear: 2024,
          transfer: false,
          now: DateTime(2027, 2, 10),
        ),
        4,
      );
    });

    // 예전엔 2월에 카드는 "3학년", 아래 줄은 "4학년 1학기 과목"이었다.
    test('grade label always matches the semester estimate', () {
      for (final transfer in [false, true]) {
        for (var adm = 2020; adm <= 2028; adm++) {
          for (var m = 0; m < 24; m++) {
            final now = DateTime(2026, 1 + m, 15);
            final semester = estimateSemester(
              admissionYear: adm,
              transfer: transfer,
              now: now,
            );
            expect(
              '${estimateGrade(admissionYear: adm, transfer: transfer, now: now)}',
              semester.split('-').first,
              reason: '$adm $transfer $now',
            );
          }
        }
      }
    });

    test('transfer starts in third year and stays within 1..4', () {
      expect(
        estimateGrade(
          admissionYear: 2026,
          transfer: true,
          now: DateTime(2026, 4, 1),
        ),
        3,
      );
      expect(
        estimateGrade(
          admissionYear: 2019,
          transfer: false,
          now: DateTime(2026, 4, 1),
        ),
        4,
      );
      expect(
        estimateGrade(
          admissionYear: 2027,
          transfer: false,
          now: DateTime(2026, 4, 1),
        ),
        1,
      );
    });
  });

  group('upcomingEvents', () {
    CalendarEvent e(String t, DateTime s, [DateTime? end]) =>
        CalendarEvent(startDate: s, endDate: end ?? s, title: t);
    final now = DateTime(2026, 12, 12, 15);

    test('keeps ongoing and near events in start order, at most 3', () {
      final got = upcomingEvents([
        e('지난 일정', DateTime(2026, 12, 1)),
        e('먼 일정', DateTime(2027, 3, 2)),
        e('기말고사', DateTime(2026, 12, 14), DateTime(2026, 12, 19)),
        e('진행 중', DateTime(2026, 12, 10), DateTime(2026, 12, 12)),
        e('겨울 계절학기', DateTime(2026, 12, 22)),
        e('성적 공시', DateTime(2026, 12, 28)),
      ], now);
      expect(got.map((x) => x.title), ['진행 중', '기말고사', '겨울 계절학기']);
    });

    test('daysUntil counts calendar days', () {
      expect(daysUntil(DateTime(2026, 12, 14), now), 2);
      expect(daysUntil(DateTime(2026, 12, 12), now), 0);
      expect(daysUntil(DateTime(2026, 12, 10), now), -2);
    });
  });

  group('matchAssistant', () {
    test('personal intents win over topics', () {
      final c = ctx();
      expect(matchAssistant('남은 학점 얼마야', c), 'remaining');
      expect(matchAssistant('이번 학기 최대 몇 학점까지 신청돼?', c), 'cap');
      expect(matchAssistant('졸업요건 알려줘', c), 'requirements');
      expect(matchAssistant('응급처치 교육 몇 번 들어야 해', c), 'checks');
    });

    test('topic words pick the topic', () {
      final c = ctx();
      expect(matchAssistant('휴학 하려면 어떻게 해', c), 'topic:leave_return');
      expect(matchAssistant('계절수업 신청', c), 'topic:seasonal');
    });

    test('unknown text has no intent', () {
      expect(matchAssistant('오늘 점심 뭐야', ctx()), isNull);
    });
  });

  group('answerAssistant', () {
    test('remaining without input asks for credits and links calculator', () {
      final r = answerAssistant('남은 학점', ctx());
      expect(all(r), contains('졸업요건 칸'));
      expect(all(r), contains('같은 과목은 한쪽에만'));
      expect(r.link, AssistantLink.calculator);
    });

    test('remaining is personalized', () {
      final r = answerAssistant(
        '남은 학점',
        ctx(
          input: const ProgressInput(
            earned: {'교양>청람탐구': 14},
            semestersLeft: 4,
          ),
        ),
      );
      final text = all(r);
      expect(text, contains('26학번 국어교육과'));
      expect(text, contains('121학점'));
      expect(text, contains('포털 졸업 자가진단'));
    });

    test('cap uses last GPA and cites the regulation', () {
      final r = answerAssistant(
        '신청 상한',
        ctx(input: const ProgressInput(lastGpa: 3.4)),
      );
      expect(all(r), contains('24학점'));
      expect(r.rules, isNotEmpty);
    });

    test('topic answer carries its rules', () {
      final r = answerAssistant('휴학', ctx());
      final topic = bundle.topics.topics.firstWhere(
        (t) => t.id == 'leave_return',
      );
      expect(r.rules.length, topic.rules.length);
    });

    test('falls back to regulation search', () {
      final r = answerAssistant('제55조', ctx());
      expect(r.hits, isNotEmpty);
    });

    test('nothing found says so', () {
      final r = answerAssistant('ㅁㄴㅇㄹ', ctx());
      expect(r.hits, isEmpty);
      expect(all(r), contains('찾는 내용이 없어요'));
    });

    test('never judges graduation', () {
      final c = ctx(
        input: const ProgressInput(earned: {'교양>청람탐구': 140}),
      );
      for (final q in suggestedQuestions(c)) {
        final text = all(answerAssistant(q.label, c, id: q.id));
        expect(text, isNot(contains('졸업 가능')));
        expect(text, isNot(contains('졸업가능')));
      }
    });
  });

  test('suggested questions start with personal ones', () {
    final ids = suggestedQuestions(ctx()).map((q) => q.id).toList();
    expect(ids.take(4), ['remaining', 'cap', 'requirements', 'checks']);
    expect(ids, contains('topic:leave_return'));
  });
}
