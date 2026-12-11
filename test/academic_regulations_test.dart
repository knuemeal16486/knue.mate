import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';

Future<T> _load<T>(String name) async => parseAcademicFile(
  name,
  await rootBundle.loadString('assets/academic/$name'),
) as T;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Regulations regs;
  late Topics topics;

  setUpAll(() async {
    regs = await _load<Regulations>('regulations.json');
    topics = await _load<Topics>('topics.json');
  });

  test('all nine docs present', () {
    expect(regs.docs.map((d) => d.id).toSet(), {
      'charter',
      'academic',
      'transfer_credit',
      'double_major',
      'transfer_student',
      'practicum',
      'seasonal',
      'deferral',
      'micro_major',
    });
  });

  test('charter 55 is 수강 신청 학점', () {
    expect(findArticle(regs, 'charter', '55')!.title, '수강 신청 학점');
  });

  test('every topic cite points to an existing article', () {
    final missing = <String>[];
    for (final t in topics.topics) {
      for (final r in t.rules) {
        final a = r.cite.article;
        if (a != null && findArticle(regs, r.cite.doc, a) == null) {
          missing.add('${t.id}: ${r.cite.doc} $a');
        }
      }
    }
    expect(missing, isEmpty);
  });

  test('every topic quote is in its cited article', () {
    String n(String s) => s.replaceAll(RegExp(r'\s+'), '');
    final bad = <String>[];
    for (final t in topics.topics) {
      for (final r in t.rules) {
        final a = r.cite.article;
        final q = r.quote;
        if (a == null || q == null) continue;
        final art = findArticle(regs, r.cite.doc, a);
        if (art == null || !n(art.paras.join(' ')).contains(n(q))) {
          bad.add('${t.id}: ${r.cite.doc} $a "$q"');
        }
      }
    }
    expect(bad, isEmpty);
  });

  test('nine topics with fixed ids', () {
    expect(topics.topics.map((t) => t.id).toSet(), {
      'double_major',
      'seasonal',
      'teacher_cert',
      'thesis_deferral',
      'leave_return',
      'grades',
      'registration_cap',
      'tuition_refund',
      'practicum',
    });
  });

  test('search ignores spaces and matches article number', () {
    final a = searchArticles(regs, '수강 신청');
    final b = searchArticles(regs, '수강신청');
    expect(a, isNotEmpty);
    expect(a.first.article.id, b.first.article.id);
    expect(a.first.doc.id, b.first.doc.id);
    final c = searchArticles(regs, '제55조');
    expect(
      c.any((h) => h.doc.id == 'charter' && h.article.id == '55'),
      isTrue,
    );
    expect(searchArticles(regs, '   '), isEmpty);
  });

  test('no page-header noise', () {
    final bad = <String>[];
    final oneChar = RegExp(r'^\S$', multiLine: true);
    final pageNo = RegExp(r'- \d+ -');
    for (final d in regs.docs) {
      for (final a in d.articles) {
        for (final p in a.paras) {
          if (oneChar.hasMatch(p) || pageNo.hasMatch(p)) {
            bad.add('${d.id} ${a.no}: $p');
          }
        }
      }
    }
    expect(bad, isEmpty);
  });
}
