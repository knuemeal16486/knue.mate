import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/academic_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Requirements req;

  setUpAll(() async {
    req =
        parseAcademicFile(
              'requirements.json',
              await rootBundle.loadString('assets/academic/requirements.json'),
            )
            as Requirements;
  });

  int sumUnder(ReqTemplate t, String top) => t.rows
      .where((r) => r.input && r.credits != null && r.path.first == top)
      .fold(0, (s, r) => s + r.credits!);

  test('five years present', () {
    expect(req.years.keys.toSet(), {2022, 2023, 2024, 2025, 2026});
  });

  test('graduation credits', () {
    for (final y in [2022, 2023, 2024]) {
      expect(req.years[y]!.graduationCredits, 140, reason: '$y');
    }
    for (final y in [2025, 2026]) {
      expect(req.years[y]!.graduationCredits, 135, reason: '$y');
    }
  });

  test('template main rows sum to graduation credits', () {
    final bad = <String>[];
    for (final y in req.years.values) {
      for (final t in y.templates.values) {
        final sum = t.rows
            .where((r) => r.input && r.credits != null)
            .fold(0, (s, r) => s + r.credits!);
        if (sum != y.graduationCredits) bad.add('${y.year} ${t.id}: $sum');
      }
    }
    expect(bad, isEmpty);
  });

  test('every selectable dept maps to an existing template', () {
    final bad = <String>[];
    for (final y in req.years.values) {
      for (final d in y.departments.where((d) => d.selectable)) {
        if (!y.templates.containsKey(d.template)) {
          bad.add('${y.year} ${d.id} → ${d.template}');
        }
      }
    }
    expect(bad, isEmpty);
  });

  test('2026 secondary rows', () {
    final t = req.years[2026]!.templates['secondary']!;
    expect(sumUnder(t, '교양'), 23);
    expect(sumUnder(t, '교직'), 26);
    expect(sumUnder(t, '전공'), 57);
    expect(sumUnder(t, '자유선택'), 29);
  });

  test('special education is three tracks', () {
    final names = {
      for (final d in req.years[2026]!.departments) d.id: d.template,
    };
    expect(names['special_kinder'], 'specialKinder');
    expect(names['special_elem'], 'specialElem');
    expect(names['special_secondary'], 'specialSecondary');
  });

  test('2024 and earlier carry the uncertain 135 rule', () {
    for (final y in [2022, 2023, 2024]) {
      expect(
        req.years[y]!.rules.any((r) => r.uncertain && r.text.contains('135')),
        isTrue,
        reason: '$y',
      );
    }
  });
}
