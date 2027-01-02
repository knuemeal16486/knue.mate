import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knue_mate/academic_data.dart';
import 'package:knue_mate/academic_progress.dart';
import 'package:knue_mate/academic_store.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/notice_feed.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'https://x.github.io/knue.mate/feed';
const _academic = 'https://x.github.io/knue.mate/academic';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Requirements req;
  late String topicsRaw;

  setUpAll(() async {
    req =
        parseAcademicFile(
              'requirements.json',
              await rootBundle.loadString('assets/academic/requirements.json'),
            )
            as Requirements;
    topicsRaw = await rootBundle.loadString('assets/academic/topics.json');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    NoticeFeedSettings.debugSet(base: _base);
    AcademicRepository.debugReset();
    await AcademicRepository.load(rootBundle);
  });

  String topicsWith({Object schema = 1, String asOf = '2027-01-01'}) {
    final j = jsonDecode(topicsRaw) as Map<String, dynamic>;
    j['schema'] = schema;
    j['asOf'] = asOf;
    return jsonEncode(j);
  }

  MockClient server(String topicsBody, {List<String>? log}) =>
      MockClient((r) async {
        log?.add(r.url.toString());
        if (r.url.toString() == '$_academic/index.json') {
          return http.Response(
            jsonEncode({
              'schema': 1,
              'files': {'topics.json': 'h1'},
            }),
            200,
          );
        }
        if (r.url.toString() == '$_academic/topics.json') {
          return http.Response.bytes(utf8.encode(topicsBody), 200);
        }
        return http.Response('', 404);
      });

  test('profile round trip', () async {
    const p = AcademicProfile(
      admissionYear: 2024,
      deptId: 'korean',
      transfer: true,
      doubleDeptId: 'english',
    );
    await AcademicRepository.saveProfile(p);
    final q = (await AcademicRepository.readProfile())!;
    expect(q.admissionYear, 2024);
    expect(q.deptId, 'korean');
    expect(q.transfer, isTrue);
    expect(q.doubleDeptId, 'english');
  });

  test('input round trip', () async {
    const i = ProgressInput(
      earned: {'교양>청람인성': 3},
      checkValues: {'firstAid': 1, 'gpaTotal': 3.4},
      checkedRules: {'사도교육'},
      semestersLeft: 4,
      lastGpa: 3.2,
    );
    await AcademicRepository.saveInput(i);
    final o = await AcademicRepository.readInput();
    expect(o.earned, {'교양>청람인성': 3});
    expect(o.checkValues['gpaTotal'], 3.4);
    expect(o.checkedRules, {'사도교육'});
    expect(o.semestersLeft, 4);
    expect(o.lastGpa, 3.2);
  });

  test('남은 학기 수는 학기가 지나면 줄어든다', () async {
    const i = ProgressInput(semestersLeft: 4, lastGpa: 3.2);
    await AcademicRepository.saveInput(i, now: DateTime(2026, 12, 12));
    Future<int?> at(DateTime d) async =>
        (await AcademicRepository.readInput(now: d)).semestersLeft;
    expect(await at(DateTime(2027, 2, 28)), 4);
    expect(await at(DateTime(2027, 3, 2)), 3);
    expect(await at(DateTime(2027, 9, 1)), 2);
    expect(await at(DateTime(2030, 9, 1)), 1);

    // 줄어든 값을 다시 저장해도 두 번 빼지 않는다.
    final spring = DateTime(2027, 4, 1);
    await AcademicRepository.saveInput(
      await AcademicRepository.readInput(now: spring),
      now: spring,
    );
    expect(await at(spring), 3);
    expect(await at(DateTime(2027, 10, 1)), 2);
  });

  test('적은 때가 없는 옛 저장값은 그대로 읽고 그때부터 센다', () async {
    SharedPreferences.setMockInitialValues({
      kAcademicInputKey: jsonEncode({
        'earned': {'교양>청람인성': 3},
        'semestersLeft': 4,
      }),
    });
    final first = await AcademicRepository.readInput(
      now: DateTime(2027, 1, 5),
    );
    expect(first.semestersLeft, 4);
    expect(first.earned, {'교양>청람인성': 3});
    final later = await AcademicRepository.readInput(
      now: DateTime(2027, 3, 5),
    );
    expect(later.semestersLeft, 3);
    expect(later.earned, {'교양>청람인성': 3});
  });

  test('broken stored input reads as empty', () async {
    SharedPreferences.setMockInitialValues({kAcademicInputKey: '{"earned":7'});
    final o = await AcademicRepository.readInput();
    expect(o.earned, isEmpty);
  });

  test('profile dept missing from year resets dept', () {
    const p = AcademicProfile(
      admissionYear: 2022,
      deptId: 'semiconductor',
      transfer: false,
      doubleDeptId: 'semiconductor',
    );
    final v = validProfile(p, req)!;
    expect(v.admissionYear, 2022);
    expect(v.deptId, '');
    expect(v.doubleDeptId, isNull);
    const q = AcademicProfile(
      admissionYear: 2026,
      deptId: 'semiconductor',
      transfer: false,
    );
    expect(validProfile(q, req)!.deptId, '');
    const r = AcademicProfile(
      admissionYear: 2019,
      deptId: 'korean',
      transfer: false,
    );
    expect(validProfile(r, req), isNull);
    expect(validProfile(null, req), isNull);
  });

  // 3학년으로 편입하므로 그해 3학년, 곧 2년 먼저 입학한 학번의 교육과정을 따른다.
  test('편입생은 입학 2년 전 교육과정을 쓴다', () {
    AcademicProfile p(
      int year, {
      bool transfer = true,
      String dept = 'korean',
    }) =>
        AcademicProfile(admissionYear: year, deptId: dept, transfer: transfer);
    expect(p(2026).curriculumYear, 2024);
    expect(p(2026, transfer: false).curriculumYear, 2026);
    final v = validProfile(p(2027), req)!; // 2027 자료는 없어도 2025 자료로 된다
    expect(v.admissionYear, 2027);
    expect(v.deptId, 'korean');
    expect(validProfile(p(2023), req), isNull); // 2021 자료가 없다
  });

  test('academicBaseFrom', () {
    expect(academicBaseFrom(_base), _academic);
    expect(academicBaseFrom('https://y/z/'), 'https://y/z/academic');
    expect(
      academicBaseFrom(kNoticeFeedBase),
      'https://knuemeal16486.github.io/knue.mate/academic',
    );
  });

  test('shouldCheckRemote', () {
    final now = DateTime(2026, 12, 12, 12);
    expect(shouldCheckRemote(null, now), isTrue);
    expect(
      shouldCheckRemote(now.subtract(const Duration(hours: 23)), now),
      isFalse,
    );
    expect(
      shouldCheckRemote(now.subtract(const Duration(hours: 25)), now),
      isTrue,
    );
  });

  test('useOverride', () {
    expect(
      useOverride(assetAsOf: '2026-12-12', remoteAsOf: '2026-12-12'),
      isTrue,
    );
    expect(
      useOverride(assetAsOf: '2026-12-12', remoteAsOf: '2027-01-01'),
      isTrue,
    );
    expect(
      useOverride(assetAsOf: '2026-12-12', remoteAsOf: '2026-11-30'),
      isFalse,
    );
  });

  group('rejects', () {
    for (final c in {
      'broken JSON': '{"schema":1,',
      'schema mismatch': 'schema2',
      'older asOf': 'old',
    }.entries) {
      test(c.key, () async {
        final body = switch (c.value) {
          'schema2' => topicsWith(schema: 2),
          'old' => topicsWith(asOf: '2020-01-01'),
          _ => c.value,
        };
        final before = AcademicRepository.bundle.value!.topics;
        await AcademicRepository.syncRemote(client: server(body));
        expect(AcademicRepository.bundle.value!.topics, same(before));
        // 다시 켜도 에셋 그대로.
        AcademicRepository.debugReset();
        await AcademicRepository.load(rootBundle);
        expect(AcademicRepository.bundle.value!.topics.asOf, before.asOf);
      });
    }
  });

  test('valid override replaces and survives restart', () async {
    await AcademicRepository.syncRemote(client: server(topicsWith()));
    expect(AcademicRepository.bundle.value!.topics.asOf, '2027-01-01');
    AcademicRepository.debugReset();
    await AcademicRepository.load(rootBundle);
    expect(AcademicRepository.bundle.value!.topics.asOf, '2027-01-01');
  });

  test('does not refetch within a day', () async {
    final log = <String>[];
    final now = DateTime(2026, 12, 12, 9);
    await AcademicRepository.syncRemote(
      client: server(topicsWith(), log: log),
      now: now,
    );
    expect(log, isNotEmpty);
    log.clear();
    await AcademicRepository.syncRemote(
      client: server(topicsWith(), log: log),
      now: now.add(const Duration(hours: 5)),
    );
    expect(log, isEmpty);
  });

  test('unchanged hash is not downloaded again', () async {
    final log = <String>[];
    final now = DateTime(2026, 12, 12, 9);
    await AcademicRepository.syncRemote(client: server(topicsWith()), now: now);
    await AcademicRepository.syncRemote(
      client: server(topicsWith(), log: log),
      now: now.add(const Duration(hours: 25)),
    );
    expect(log, ['$_academic/index.json']);
  });

  test('network failure keeps bundle and retries next open', () async {
    final before = AcademicRepository.bundle.value!.topics;
    final now = DateTime(2026, 12, 12, 9);
    await AcademicRepository.syncRemote(
      client: MockClient((_) async => throw http.ClientException('offline')),
      now: now,
    );
    expect(AcademicRepository.bundle.value!.topics, same(before));
    final log = <String>[];
    await AcademicRepository.syncRemote(
      client: server(topicsWith(), log: log),
      now: now.add(const Duration(minutes: 1)),
    );
    expect(log, isNotEmpty);
  });

  test('academic keys are not settings', () {
    expect(
      PreferencesService.kSettingKeys.where((k) => k.startsWith('academic_')),
      isEmpty,
    );
  });
}
