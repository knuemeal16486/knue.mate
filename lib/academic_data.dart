/// 학사 길잡이 자료 — 졸업요건(requirements)·주제 카드(topics)·규정 조문(regulations).
///
/// 앱 에셋(assets/academic/)으로 싣고, 공지 수집 사이트의 같은 이름 파일로
/// 덮어쓸 수 있다(lib/academic_store.dart). 덮어쓰기는 밖에서 오므로 여기서
/// 형식을 엄격히 본다: 틀리면 [FormatException]을 던지고, 호출부는 에셋을 쓴다.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import 'academic_courses.dart';

/// 자료 형식 번호. 형식이 바뀌면 올린다 — 옛 앱은 새 형식 덮어쓰기를 거부한다.
const int kAcademicSchema = 1;

const List<String> kAcademicFiles = [
  'requirements.json',
  'topics.json',
  'regulations.json',
  'courses.json',
];

/// 근거. [label]은 화면에 그대로 나온다(예: "학칙 제55조", "2026 교육과정 33쪽").
class Cite {
  final String doc;
  final String? article;
  final int? page;
  final String label;
  const Cite({required this.doc, this.article, this.page, required this.label});
}

class Rule {
  final String text;
  final Cite cite;
  final String? quote;
  final bool uncertain;
  final String? uncertainWhy;
  const Rule({
    required this.text,
    required this.cite,
    this.quote,
    this.uncertain = false,
    this.uncertainWhy,
  });
}

/// 요건표 한 줄. [credits]가 null이면 P/F 같은 숫자 아닌 요건(체크 항목).
/// [input]은 학점 계산에서 입력 칸이 되는 맨 아래 영역.
class ReqRow {
  final List<String> path;
  final int? credits;
  final String printed;
  final String? note;
  final bool input;
  const ReqRow({
    required this.path,
    required this.credits,
    required this.printed,
    this.note,
    required this.input,
  });

  String get key => path.join('>');
}

/// 복수전공 열. [credits]·[printed]의 키는 `path.join('>')`.
class DoubleColumn {
  final String id;
  final String label;
  final Map<String, int> credits;
  final Map<String, String> printed;
  final bool uncertain;
  const DoubleColumn({
    required this.id,
    required this.label,
    required this.credits,
    required this.printed,
    required this.uncertain,
  });
}

class ReqTemplate {
  final String id;
  final String title;
  final int page;
  final List<ReqRow> rows;
  final List<DoubleColumn> doubleColumns;
  final List<String> footnotes;
  const ReqTemplate({
    required this.id,
    required this.title,
    required this.page,
    required this.rows,
    required this.doubleColumns,
    required this.footnotes,
  });
}

class Dept {
  final String id;
  final String name;
  final String template;
  final int? college;
  final List<Rule> rules;
  final bool selectable;
  const Dept({
    required this.id,
    required this.name,
    required this.template,
    this.college,
    required this.rules,
    required this.selectable,
  });
}

/// 졸업·교원자격 점검 기준(학사관리 규정 제69조의5, 학칙 제63조②).
class YearChecks {
  final int firstAid;
  final int aptitude;
  final int genderEquality;
  final int serviceHours;
  final double gpaTotal;
  final double gpaTeaching;
  final double gpaMajor;
  final int majorScore;
  final int teachingScore;
  const YearChecks({
    required this.firstAid,
    required this.aptitude,
    required this.genderEquality,
    required this.serviceHours,
    required this.gpaTotal,
    required this.gpaTeaching,
    required this.gpaMajor,
    required this.majorScore,
    required this.teachingScore,
  });
}

class YearData {
  final int year;
  final int graduationCredits;
  final String source;
  final List<Rule> rules;
  final Map<String, ReqTemplate> templates;
  final List<Dept> departments;
  final YearChecks checks;
  const YearData({
    required this.year,
    required this.graduationCredits,
    required this.source,
    required this.rules,
    required this.templates,
    required this.departments,
    required this.checks,
  });

  Dept? dept(String id) {
    for (final d in departments) {
      if (d.id == id) return d;
    }
    return null;
  }
}

class Requirements {
  final String asOf;
  final Map<int, YearData> years;
  const Requirements({required this.asOf, required this.years});
}

class Topic {
  final String id;
  final String title;
  final String intro;
  final List<Rule> rules;
  const Topic({
    required this.id,
    required this.title,
    required this.intro,
    required this.rules,
  });
}

class Topics {
  final String asOf;
  final List<Topic> topics;
  const Topics({required this.asOf, required this.topics});
}

class RegArticle {
  final String id;
  final String no;
  final String title;
  final List<String> paras;
  final List<String> notes;
  const RegArticle({
    required this.id,
    required this.no,
    required this.title,
    required this.paras,
    required this.notes,
  });
}

class RegTable {
  final String id;
  final String title;
  final String? afterArticle;
  final List<String> columns;
  final List<List<String>> rows;
  const RegTable({
    required this.id,
    required this.title,
    this.afterArticle,
    required this.columns,
    required this.rows,
  });
}

class RegDoc {
  final String id;
  final String title;
  final String amended;
  final String source;
  final List<RegArticle> articles;
  final List<RegTable> tables;
  const RegDoc({
    required this.id,
    required this.title,
    required this.amended,
    required this.source,
    required this.articles,
    required this.tables,
  });
}

class Regulations {
  final String asOf;
  final List<RegDoc> docs;
  const Regulations({required this.asOf, required this.docs});
}

class AcademicBundle {
  final Requirements requirements;
  final Topics topics;
  final Regulations regulations;
  final Courses courses;
  const AcademicBundle({
    required this.requirements,
    required this.topics,
    required this.regulations,
    required this.courses,
  });
}

// ── 파싱 ────────────────────────────────────────────────────────────────

/// 밖에서 온 JSON의 형 오류(TypeError 등)를 [FormatException] 하나로 모은다.
T _guard<T>(String what, T Function() body) {
  try {
    return body();
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('$what: $e');
  }
}

void _checkSchema(Map<String, dynamic> j) {
  if (j['schema'] != kAcademicSchema) {
    throw FormatException('schema ${j['schema']} != $kAcademicSchema');
  }
  if (j['asOf'] is! String) throw const FormatException('asOf 없음');
}

Map<String, dynamic> _map(Object? v, String what) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw FormatException('$what: 객체가 아님');
}

List<dynamic> _list(Object? v, String what) {
  if (v is List) return v;
  throw FormatException('$what: 목록이 아님');
}

Cite _cite(Object? v) {
  final j = _map(v, 'cite');
  return Cite(
    doc: j['doc'] as String,
    article: j['article'] as String?,
    page: j['page'] as int?,
    label: j['label'] as String,
  );
}

Rule _rule(Object? v) {
  final j = _map(v, 'rule');
  return Rule(
    text: j['text'] as String,
    cite: _cite(j['cite']),
    quote: j['quote'] as String?,
    uncertain: (j['uncertain'] as bool?) ?? false,
    uncertainWhy: j['uncertainWhy'] as String?,
  );
}

List<Rule> _rules(Object? v) =>
    v == null ? const [] : _list(v, 'rules').map(_rule).toList();

ReqTemplate _template(String id, Object? v) {
  final j = _map(v, 'template $id');
  return ReqTemplate(
    id: id,
    title: j['title'] as String,
    page: j['page'] as int,
    rows: _list(j['rows'], 'rows').map((r) {
      final m = _map(r, 'row');
      return ReqRow(
        path: _list(m['path'], 'path').cast<String>().toList(),
        credits: m['credits'] as int?,
        printed: m['printed'] as String,
        note: m['note'] as String?,
        input: m['input'] as bool,
      );
    }).toList(),
    doubleColumns: _list(j['doubleColumns'] ?? const [], 'doubleColumns').map((
      c,
    ) {
      final m = _map(c, 'doubleColumn');
      return DoubleColumn(
        id: m['id'] as String,
        label: m['label'] as String,
        credits: _map(
          m['credits'],
          'credits',
        ).map((k, v) => MapEntry(k, v as int)),
        printed: _map(
          m['printed'] ?? const {},
          'printed',
        ).map((k, v) => MapEntry(k, v as String)),
        uncertain: (m['uncertain'] as bool?) ?? false,
      );
    }).toList(),
    footnotes: _list(
      j['footnotes'] ?? const [],
      'footnotes',
    ).cast<String>().toList(),
  );
}

YearChecks _checks(Object? v) {
  final j = _map(v, 'checks');
  return YearChecks(
    firstAid: j['firstAid'] as int,
    aptitude: j['aptitude'] as int,
    genderEquality: j['genderEquality'] as int,
    serviceHours: j['serviceHours'] as int,
    gpaTotal: (j['gpaTotal'] as num).toDouble(),
    gpaTeaching: (j['gpaTeaching'] as num).toDouble(),
    gpaMajor: (j['gpaMajor'] as num).toDouble(),
    majorScore: j['majorScore'] as int,
    teachingScore: j['teachingScore'] as int,
  );
}

/// 형은 맞아도 서로 어긋난 자료(휴대폰으로 고친 덮어쓰기 등)를 거른다 — 화면이
/// `templates[dept.template]!`·`path.last`·학과 드롭다운에서 죽지 않게.
void _checkYear(YearData y) {
  final ids = <String>{};
  for (final d in y.departments) {
    if (!ids.add(d.id)) throw FormatException('${y.year} 학과 id 중복: ${d.id}');
    if (!y.templates.containsKey(d.template)) {
      throw FormatException('${y.year} ${d.id}: 없는 틀 ${d.template}');
    }
  }
  y.templates.forEach((id, t) {
    final keys = <String>{};
    for (final r in t.rows) {
      if (r.path.isEmpty) throw FormatException('${y.year} $id: 빈 path');
      if (!keys.add(r.key)) {
        throw FormatException('${y.year} $id: 행 중복 ${r.key}');
      }
    }
  });
}

Requirements parseRequirements(Map<String, dynamic> j) =>
    _guard('requirements', () {
      _checkSchema(j);
      final years = <int, YearData>{};
      _map(j['years'], 'years').forEach((k, v) {
        final y = _map(v, 'year $k');
        final year = int.parse(k);
        years[year] = YearData(
          year: year,
          graduationCredits: y['graduationCredits'] as int,
          source: y['source'] as String,
          rules: _rules(y['rules']),
          templates: _map(
            y['templates'],
            'templates',
          ).map((id, t) => MapEntry(id, _template(id, t))),
          departments: _list(y['departments'], 'departments').map((d) {
            final m = _map(d, 'dept');
            return Dept(
              id: m['id'] as String,
              name: m['name'] as String,
              template: m['template'] as String,
              college: m['college'] as int?,
              rules: _rules(m['rules']),
              selectable: (m['selectable'] as bool?) ?? true,
            );
          }).toList(),
          checks: _checks(y['checks']),
        );
        _checkYear(years[year]!);
      });
      if (years.isEmpty) throw const FormatException('years 비어 있음');
      return Requirements(asOf: j['asOf'] as String, years: years);
    });

Topics parseTopics(Map<String, dynamic> j) => _guard('topics', () {
  _checkSchema(j);
  return Topics(
    asOf: j['asOf'] as String,
    topics: _list(j['topics'], 'topics').map((t) {
      final m = _map(t, 'topic');
      return Topic(
        id: m['id'] as String,
        title: m['title'] as String,
        intro: m['intro'] as String,
        rules: _rules(m['rules']),
      );
    }).toList(),
  );
});

Regulations parseRegulations(Map<String, dynamic> j) =>
    _guard('regulations', () {
      _checkSchema(j);
      return Regulations(
        asOf: j['asOf'] as String,
        docs: _list(j['docs'], 'docs').map((d) {
          final m = _map(d, 'doc');
          return RegDoc(
            id: m['id'] as String,
            title: m['title'] as String,
            amended: m['amended'] as String,
            source: m['source'] as String,
            articles: _list(m['articles'], 'articles').map((a) {
              final x = _map(a, 'article');
              return RegArticle(
                id: x['id'] as String,
                no: x['no'] as String,
                title: x['title'] as String,
                paras: _list(x['paras'], 'paras').cast<String>().toList(),
                notes: _list(
                  x['notes'] ?? const [],
                  'notes',
                ).cast<String>().toList(),
              );
            }).toList(),
            tables: _list(m['tables'] ?? const [], 'tables').map((t) {
              final x = _map(t, 'table');
              return RegTable(
                id: x['id'] as String,
                title: x['title'] as String,
                afterArticle: x['afterArticle'] as String?,
                columns: _list(x['columns'], 'columns').cast<String>().toList(),
                rows: _list(
                  x['rows'],
                  'rows',
                ).map((r) => _list(r, 'row').cast<String>().toList()).toList(),
              );
            }).toList(),
          );
        }).toList(),
      );
    });

/// 파일 이름으로 골라 디코드·검증한다. 모르는 이름·깨진 JSON도 [FormatException].
Object parseAcademicFile(String name, String raw) {
  final Map<String, dynamic> j = _guard('$name 디코드', () {
    return _map(jsonDecode(raw), name);
  });
  switch (name) {
    case 'requirements.json':
      return parseRequirements(j);
    case 'topics.json':
      return parseTopics(j);
    case 'regulations.json':
      return parseRegulations(j);
    case 'courses.json':
      return parseCourses(j);
  }
  throw FormatException('모르는 파일: $name');
}

Future<AcademicBundle> loadAcademicAssets(AssetBundle bundle) async {
  Future<Object> read(String name) async =>
      parseAcademicFile(name, await bundle.loadString('assets/academic/$name'));
  return AcademicBundle(
    requirements: await read('requirements.json') as Requirements,
    topics: await read('topics.json') as Topics,
    regulations: await read('regulations.json') as Regulations,
    courses: await read('courses.json') as Courses,
  );
}

RegArticle? findArticle(Regulations regs, String docId, String articleId) {
  for (final d in regs.docs) {
    if (d.id != docId) continue;
    for (final a in d.articles) {
      if (a.id == articleId) return a;
    }
  }
  return null;
}

class ArticleHit {
  final RegDoc doc;
  final RegArticle article;
  final String snippet;
  const ArticleHit({
    required this.doc,
    required this.article,
    required this.snippet,
  });
}

String _norm(String s) => s.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// 띄어쓰기·대소문자를 무시하고 조문 번호(`제55조`)·제목·본문에서 찾는다.
/// 번호 일치 → 제목 일치 → 본문 일치 순, 최대 50건.
List<ArticleHit> searchArticles(Regulations regs, String query) {
  final q = _norm(query);
  if (q.isEmpty) return const [];
  final ranked = <(int, ArticleHit)>[];
  for (final d in regs.docs) {
    for (final a in d.articles) {
      final no = _norm(a.no);
      final int rank;
      if (no == q || no == '제$q') {
        rank = 0;
      } else if (_norm(a.title).contains(q)) {
        rank = 1;
      } else if (a.paras.any((p) => _norm(p).contains(q))) {
        rank = 2;
      } else {
        continue;
      }
      final para = a.paras.firstWhere(
        (p) => _norm(p).contains(q),
        orElse: () => a.paras.isEmpty ? '' : a.paras.first,
      );
      final snippet = para.length > 120 ? '${para.substring(0, 120)}…' : para;
      ranked.add((rank, ArticleHit(doc: d, article: a, snippet: snippet)));
    }
  }
  // List.sort는 안정 정렬이 아니라서 문서 순서를 번호로 지킨다.
  final indexed = ranked.indexed.toList()
    ..sort((x, y) {
      final c = x.$2.$1.compareTo(y.$2.$1);
      return c != 0 ? c : x.$1.compareTo(y.$1);
    });
  return indexed.take(50).map((e) => e.$2.$2).toList();
}
