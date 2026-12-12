import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';

const _cite = {'doc': 'charter', 'article': '59', 'label': '학칙 제59조'};

Map<String, dynamic> minimalRequirements({int schema = 1}) => {
  'schema': schema,
  'asOf': '2026-12-12',
  'years': {
    '2026': {
      'graduationCredits': 135,
      'source': '2026학년도 교육과정 안내',
      'rules': [
        {'text': '졸업하려면 135학점 이상', 'cite': _cite},
      ],
      'templates': {
        'secondary': {
          'title': '중등학과',
          'page': 35,
          'rows': [
            {
              'path': ['교양', '청람인성'],
              'credits': 3,
              'printed': '3',
              'input': true,
            },
            {
              'path': ['사도교육'],
              'credits': null,
              'printed': 'P/F',
              'input': false,
            },
          ],
          'doubleColumns': [
            {
              'id': 'general',
              'label': '유·초·중·특',
              'credits': {'전공': 50},
              'printed': {'전공': '50'},
              'uncertain': false,
            },
          ],
          'footnotes': ['각주'],
        },
      },
      'departments': [
        {
          'id': 'korean',
          'name': '국어교육과',
          'template': 'secondary',
          'college': 2,
          'rules': [],
          'selectable': true,
        },
      ],
      'checks': {
        'firstAid': 2,
        'aptitude': 2,
        'genderEquality': 4,
        'serviceHours': 60,
        'gpaTotal': 2.1,
        'gpaTeaching': 2.5,
        'gpaMajor': 2.1,
        'majorScore': 75,
        'teachingScore': 80,
      },
    },
  },
};

void main() {
  test('parses minimal requirements', () {
    final r = parseRequirements(minimalRequirements());
    final y = r.years[2026]!;
    expect(y.graduationCredits, 135);
    expect(y.templates['secondary']!.rows.first.path, ['교양', '청람인성']);
    expect(y.templates['secondary']!.rows.last.credits, isNull);
    expect(y.templates['secondary']!.doubleColumns.single.credits['전공'], 50);
    expect(y.departments.single.template, 'secondary');
    expect(y.checks.gpaTeaching, 2.5);
    expect(y.rules.single.cite.label, '학칙 제59조');
  });

  test('rejects schema mismatch', () {
    expect(
      () => parseRequirements(minimalRequirements(schema: 2)),
      throwsFormatException,
    );
  });

  test('rejects missing key', () {
    final j = minimalRequirements()..remove('years');
    expect(() => parseRequirements(j), throwsFormatException);
  });

  test('rejects wrong type as FormatException', () {
    final j = minimalRequirements();
    (j['years'] as Map)['2026']['graduationCredits'] = '135';
    expect(() => parseRequirements(j), throwsFormatException);
  });

  group('rejects inconsistent requirements', () {
    Map<String, dynamic> year(Map<String, dynamic> j) =>
        (j['years'] as Map)['2026'] as Map<String, dynamic>;
    List rows(Map<String, dynamic> j) =>
        (year(j)['templates'] as Map)['secondary']['rows'] as List;

    test('dept points to missing template', () {
      final j = minimalRequirements();
      (year(j)['departments'] as List).first['template'] = 'gone';
      expect(() => parseRequirements(j), throwsFormatException);
    });

    test('empty path', () {
      final j = minimalRequirements();
      rows(j).first['path'] = [];
      expect(() => parseRequirements(j), throwsFormatException);
    });

    test('duplicate dept id', () {
      final j =
          jsonDecode(jsonEncode(minimalRequirements())) as Map<String, dynamic>;
      final depts = year(j)['departments'] as List;
      depts.add(depts.first);
      expect(() => parseRequirements(j), throwsFormatException);
    });

    test('duplicate row key', () {
      final j =
          jsonDecode(jsonEncode(minimalRequirements())) as Map<String, dynamic>;
      rows(j).add(rows(j).first);
      expect(() => parseRequirements(j), throwsFormatException);
    });
  });

  test('parseAcademicFile routes by name', () {
    final topics = jsonEncode({
      'schema': 1,
      'asOf': '2026-12-12',
      'topics': [
        {
          'id': 'seasonal',
          'title': '계절학기',
          'intro': '방학 중 수업',
          'rules': [
            {
              'text': '학기마다 6학점까지',
              'cite': _cite,
              'uncertain': true,
              'uncertainWhy': '문서마다 다름',
            },
          ],
        },
      ],
    });
    final t = parseAcademicFile('topics.json', topics);
    expect(t, isA<Topics>());
    expect((t as Topics).topics.single.rules.single.uncertain, isTrue);
    expect(
      parseAcademicFile('regulations.json', jsonEncode(_regs)),
      isA<Regulations>(),
    );
    expect(() => parseAcademicFile('x.json', topics), throwsFormatException);
    expect(
      () => parseAcademicFile('topics.json', '{not json'),
      throwsFormatException,
    );
  });
}

const _regs = {
  'schema': 1,
  'asOf': '2026-12-12',
  'docs': [
    {
      'id': 'charter',
      'title': '학칙',
      'amended': '2026-02-27',
      'source': '학칙 전문 제882호',
      'articles': [
        {
          'id': '55',
          'no': '제55조',
          'title': '수강 신청 학점',
          'paras': ['① 학생은 매 학기 …'],
          'notes': ['<개정 2019. 6. 10.>'],
        },
      ],
      'tables': [
        {
          'id': 'grade',
          'title': '성적 등급',
          'afterArticle': '63',
          'columns': ['등급', '평점'],
          'rows': [
            ['A+', '4.5'],
          ],
        },
      ],
    },
  ],
};
