import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/anniversary.dart';

void main() {
  final start = DateTime(2027, 1, 10);
  final end = DateTime(2027, 1, 31);
  final on = AnniversaryConfig(enabled: true, startAt: start, endAt: end);

  group('parseAnniversary', () {
    test('문서가 없으면 꺼짐', () {
      expect(parseAnniversary(null).enabled, isFalse);
    });

    test('Timestamp·문자열 시각, 아는 숫자만 순서대로', () {
      final c = parseAnniversary({
        'enabled': true,
        'startAt': Timestamp.fromDate(start),
        'endAt': '2027-01-31T00:00:00',
        'surveyUrl': 'https://forms.gle/abc',
        'stats': {
          'topMenu': ' 돈가스 ',
          'dailyUsers': 525,
          'unknown': 1,
          'housingReports': '',
        },
      });
      expect(c.enabled, isTrue);
      expect(c.startAt, start);
      expect(c.endAt, end);
      expect(c.surveyUrl, 'https://forms.gle/abc');
      expect(c.stats, [('하루 평균 이용자', '525명'), ('가장 사랑받은 메뉴', '돈가스')]);
    });

    test('큰 숫자는 쉼표', () {
      final c = parseAnniversary({'stats': {'noticesCollected': 12345}});
      expect(c.stats.single.$2, '12,345건');
    });
  });

  test('설문 주소는 https만', () {
    expect(safeSurveyUrl('https://forms.gle/x'), 'https://forms.gle/x');
    expect(safeSurveyUrl('http://forms.gle/x'), isNull);
    expect(safeSurveyUrl('javascript:alert(1)'), isNull);
    expect(safeSurveyUrl('https://'), isNull);
    expect(safeSurveyUrl(42), isNull);
  });

  group('isAnniversaryCardVisible', () {
    test('기간 안이면 보인다(시작 포함, 끝 미포함)', () {
      expect(isAnniversaryCardVisible(on, start), isTrue);
      expect(isAnniversaryCardVisible(on, end), isFalse);
      expect(isAnniversaryCardVisible(on, start.subtract(const Duration(seconds: 1))), isFalse);
    });
    test('꺼져 있거나 기간이 비면 안 보인다', () {
      expect(isAnniversaryCardVisible(AnniversaryConfig(startAt: start, endAt: end), start), isFalse);
      expect(isAnniversaryCardVisible(AnniversaryConfig(enabled: true, startAt: start), start), isFalse);
    });
    test('이번 기간에 닫았으면 안 보이고, 다른 기간이면 다시 보인다', () {
      expect(isAnniversaryCardVisible(on, start, dismissedStart: start), isFalse);
      expect(
        isAnniversaryCardVisible(on, start, dismissedStart: DateTime(2026, 1, 10)),
        isTrue,
      );
    });
  });

  for (final dark in [false, true]) {
    testWidgets('카드 스모크(${dark ? '다크' : '라이트'})', (tester) async {
      var dismissed = 0;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        home: Scaffold(
          body: AnniversaryCard(
            config: AnniversaryConfig(
              enabled: true,
              startAt: start,
              endAt: end,
              surveyUrl: 'https://forms.gle/x',
              stats: const [('하루 평균 이용자', '525명')],
            ),
            onDismiss: () => dismissed++,
          ),
        ),
      ));
      expect(find.text('🎉 KNUE Mate 1주년'), findsOneWidget);
      expect(find.text('525명'), findsOneWidget);
      expect(find.text('설문 참여하기'), findsOneWidget);
      expect(find.text('카드 공유'), findsOneWidget);
      await tester.tap(find.byTooltip('닫기'));
      expect(dismissed, 1);
    });
  }

  testWidgets('설문 주소가 없으면 설문 버튼이 없다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AnniversaryCard(config: on, onDismiss: () {})),
    ));
    expect(find.text('설문 참여하기'), findsNothing);
    expect(find.text('카드 공유'), findsOneWidget);
  });
}
