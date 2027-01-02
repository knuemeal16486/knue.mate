// 학사 길잡이 — 기기에 저장하는 프로필·입력, 수집 사이트의 자료 덮어쓰기.
//
// 자료는 에셋(assets/academic/)으로 바로 그리고, 학사 화면을 열 때 하루 한 번
// GitHub Pages(공지 수집 사이트)의 `academic/index.json`을 본다. 해시가 바뀐
// 파일만 받아 검증한 뒤 기기에 두므로, 운영자가 휴대폰으로 GitHub에서 고쳐도
// 앱을 다시 배포하지 않아도 된다. 학교 서버·Firestore에는 요청하지 않는다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'academic_courses.dart';
import 'academic_data.dart';
import 'academic_plan.dart' show registrationTermIndex, semestersLeftAt;
import 'academic_progress.dart';
import 'notice_feed.dart' show NoticeFeedSettings;

const String kAcademicProfileKey = 'academic_profile';
const String kAcademicInputKey = 'academic_input';
const String kAcademicRemoteCheckedKey = 'academic_remote_checked';
const String kAcademicRemoteHashesKey = 'academic_remote_hashes';
const String kAcademicRemoteFilePrefix = 'academic_remote_';

/// 3학년으로 편입하므로 2년 먼저 입학한 학번의 교육과정을 따른다(사용자 확인, 2027-01-02).
const int kTransferYears = 2;

class AcademicProfile {
  final int admissionYear;

  /// '' = 학과를 아직 고르지 않음(또는 그해에 없는 학과라 다시 골라야 함).
  final String deptId;
  final bool transfer;
  final String? doubleDeptId;

  /// 초등교육과 심화과정(courses.json의 트랙 id). 복수전공이면 쓰지 않는다.
  final String? trackId;
  const AcademicProfile({
    required this.admissionYear,
    required this.deptId,
    required this.transfer,
    this.doubleDeptId,
    this.trackId,
  });

  /// 졸업요건·과목표를 찾을 학년도. 편입생은 편입한 해의 3학년과 같은 교육과정을 따른다.
  int get curriculumYear => admissionYear - (transfer ? kTransferYears : 0);

  Map<String, dynamic> toJson() => {
    'admissionYear': admissionYear,
    'deptId': deptId,
    'transfer': transfer,
    if (doubleDeptId != null) 'doubleDeptId': doubleDeptId,
    if (trackId != null) 'trackId': trackId,
  };

  factory AcademicProfile.fromJson(Map<String, dynamic> j) => AcademicProfile(
    admissionYear: (j['admissionYear'] as num).toInt(),
    deptId: j['deptId'] as String? ?? '',
    transfer: j['transfer'] == true,
    doubleDeptId: j['doubleDeptId'] as String?,
    trackId: j['trackId'] as String?,
  );
}

/// 자료가 바뀐 뒤에도 쓸 수 있는 프로필로 맞춘다. 그해 자료가 없으면 null.
AcademicProfile? validProfile(AcademicProfile? p, Requirements r) {
  if (p == null) return null;
  final year = r.years[p.curriculumYear];
  if (year == null) return null;
  final dept = year.dept(p.deptId);
  final double = p.doubleDeptId == null ? null : year.dept(p.doubleDeptId!);
  return AcademicProfile(
    admissionYear: p.admissionYear,
    deptId: dept != null && dept.selectable ? p.deptId : '',
    transfer: p.transfer,
    // 연계전공은 주전공으로는 못 고르지만 복수전공으로는 고른다.
    doubleDeptId: double?.id,
    trackId: p.deptId == 'elementary' && double == null ? p.trackId : null,
  );
}

/// 남은 학기 수를 적은 때([registrationTermIndex])를 담는 키.
const String _semestersLeftTermKey = 'semestersLeftTerm';

/// [term]: 지금 수강 신청 학기 번호. 남은 학기 수 옆에 적어 두고, 읽을 때 그 사이
/// 지난 학기만큼 뺀다([progressInputFromJson]).
Map<String, dynamic> progressInputToJson(ProgressInput i, {int? term}) => {
  'earned': i.earned,
  'checkValues': i.checkValues,
  'checkedRules': i.checkedRules.toList(),
  if (i.semestersLeft != null) 'semestersLeft': i.semestersLeft,
  if (i.semestersLeft != null && term != null) _semestersLeftTermKey: term,
  if (i.lastGpa != null) 'lastGpa': i.lastGpa,
  if (i.taken.isNotEmpty) 'taken': (i.taken.toList()..sort()),
};

/// 기기에 적어 둔 값이 깨져 있으면 빈 입력. [term]을 주면 남은 학기 수에서 적은 뒤로
/// 지난 학기를 뺀다. 적은 때가 없는 옛 저장값은 그대로 둔다.
ProgressInput progressInputFromJson(Object? raw, {int? term}) {
  try {
    final j = raw as Map<String, dynamic>;
    final left = (j['semestersLeft'] as num?)?.toInt();
    final enteredTerm = (j[_semestersLeftTermKey] as num?)?.toInt();
    return ProgressInput(
      earned: {
        for (final e in (j['earned'] as Map? ?? const {}).entries)
          e.key as String: (e.value as num).toInt(),
      },
      checkValues: {
        for (final e in (j['checkValues'] as Map? ?? const {}).entries)
          e.key as String: e.value as num,
      },
      checkedRules: {
        for (final s in (j['checkedRules'] as List? ?? const [])) s as String,
      },
      semestersLeft: left == null || enteredTerm == null || term == null
          ? left
          : semestersLeftAt(left, enteredTerm: enteredTerm, nowTerm: term),
      lastGpa: (j['lastGpa'] as num?)?.toDouble(),
      taken: {for (final s in (j['taken'] as List? ?? const [])) s as String},
    );
  } catch (_) {
    return const ProgressInput();
  }
}

/// 공지 수집 주소(`…/feed`)와 같은 사이트의 `…/academic`.
String academicBaseFrom(String feedBase) {
  final b = feedBase.replaceAll(RegExp(r'/+$'), '');
  return b.endsWith('/feed')
      ? '${b.substring(0, b.length - '/feed'.length)}/academic'
      : '$b/academic';
}

bool shouldCheckRemote(DateTime? lastChecked, DateTime now) =>
    lastChecked == null ||
    now.difference(lastChecked) >= const Duration(hours: 24);

/// 에셋보다 오래된 덮어쓰기는 쓰지 않는다(앱 업데이트 뒤 낡은 파일이 새 에셋을
/// 덮지 않게). asOf는 ISO 날짜라 문자열 비교로 된다.
bool useOverride({required String assetAsOf, required String remoteAsOf}) =>
    remoteAsOf.compareTo(assetAsOf) >= 0;

String _asOf(Object parsed) => switch (parsed) {
  Requirements r => r.asOf,
  Topics t => t.asOf,
  Regulations g => g.asOf,
  Courses c => c.asOf,
  _ => '',
};

AcademicBundle _replace(AcademicBundle b, Object parsed) => AcademicBundle(
  requirements: parsed is Requirements ? parsed : b.requirements,
  topics: parsed is Topics ? parsed : b.topics,
  regulations: parsed is Regulations ? parsed : b.regulations,
  courses: parsed is Courses ? parsed : b.courses,
);

Object _part(AcademicBundle b, String name) => switch (name) {
  'requirements.json' => b.requirements,
  'topics.json' => b.topics,
  'courses.json' => b.courses,
  _ => b.regulations,
};

class AcademicRepository {
  static final ValueNotifier<AcademicBundle?> bundle = ValueNotifier(null);
  static AcademicBundle? _asset;

  @visibleForTesting
  static void debugReset() {
    bundle.value = null;
    _asset = null;
  }

  /// 에셋을 읽고, 기기에 받아 둔 덮어쓰기 중 검증을 통과한 것을 얹는다.
  static Future<void> load(AssetBundle assets) async {
    final asset = _asset ??= await loadAcademicAssets(assets);
    final prefs = await SharedPreferences.getInstance();
    var b = asset;
    for (final name in kAcademicFiles) {
      final raw = prefs.getString('$kAcademicRemoteFilePrefix$name');
      if (raw == null) continue;
      final parsed = _accept(name, raw, asset);
      if (parsed != null) b = _replace(b, parsed);
    }
    bundle.value = b;
  }

  /// 통과하면 파싱한 값, 아니면 null.
  static Object? _accept(String name, String raw, AcademicBundle asset) {
    try {
      final parsed = parseAcademicFile(name, raw);
      final ok = useOverride(
        assetAsOf: _asOf(_part(asset, name)),
        remoteAsOf: _asOf(parsed),
      );
      return ok ? parsed : null;
    } on FormatException catch (e) {
      debugPrint('학사 덮어쓰기 거절 $name: $e');
      return null;
    }
  }

  /// 하루 한 번 수집 사이트를 본다. 실패하면 지금 자료를 그대로 둔다.
  static Future<void> syncRemote({http.Client? client, DateTime? now}) async {
    final asset = _asset;
    if (asset == null) return;
    final at = now ?? DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final last = DateTime.tryParse(
      prefs.getString(kAcademicRemoteCheckedKey) ?? '',
    );
    if (!shouldCheckRemote(last, at)) return;

    final c = client ?? http.Client();
    final base = academicBaseFrom(NoticeFeedSettings.base);
    Future<String> get(String file) async {
      final res = await c
          .get(Uri.parse('$base/$file'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw http.ClientException('HTTP ${res.statusCode}', res.request?.url);
      }
      return utf8.decode(res.bodyBytes);
    }

    try {
      final index = jsonDecode(await get('index.json'));
      if (index is! Map || index['schema'] != 1 || index['files'] is! Map) {
        throw const FormatException('index 형식');
      }
      final files = index['files'] as Map;
      final hashes = _readHashes(prefs);
      var b = bundle.value ?? asset;
      for (final name in kAcademicFiles) {
        final hash = files[name];
        if (hash is! String || hash == hashes[name]) continue;
        final raw = await get(name);
        final parsed = _accept(name, raw, asset);
        // 거절한 파일은 해시를 적지 않는다 — 고쳐 올리면(해시가 바뀌면) 다시 받는다.
        if (parsed == null) continue;
        await prefs.setString('$kAcademicRemoteFilePrefix$name', raw);
        hashes[name] = hash;
        b = _replace(b, parsed);
      }
      await prefs.setString(kAcademicRemoteHashesKey, jsonEncode(hashes));
      await prefs.setString(kAcademicRemoteCheckedKey, at.toIso8601String());
      bundle.value = b;
    } catch (e) {
      // 받기 실패는 확인 시각을 적지 않는다 — 다음에 열 때 다시 본다.
      debugPrint('학사 자료 확인 실패: $e');
    } finally {
      if (client == null) c.close();
    }
  }

  static Map<String, String> _readHashes(SharedPreferences prefs) {
    try {
      final j = jsonDecode(prefs.getString(kAcademicRemoteHashesKey) ?? '{}');
      return {
        for (final e in (j as Map).entries) e.key as String: e.value as String,
      };
    } catch (_) {
      return {};
    }
  }

  static Future<AcademicProfile?> readProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kAcademicProfileKey);
    if (raw == null) return null;
    try {
      return AcademicProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveProfile(AcademicProfile p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kAcademicProfileKey, jsonEncode(p.toJson()));
  }

  /// 남은 학기 수는 적은 뒤로 지난 학기를 뺀 값으로 준다.
  static Future<ProgressInput> readInput({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kAcademicInputKey);
    if (raw == null) return const ProgressInput();
    final term = registrationTermIndex(now ?? DateTime.now());
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      // 적은 때를 모르는 옛 저장값은 지금 적은 것으로 보고 여기서부터 센다.
      if (j['semestersLeft'] != null && j[_semestersLeftTermKey] == null) {
        await prefs.setString(
          kAcademicInputKey,
          jsonEncode({...j, _semestersLeftTermKey: term}),
        );
      }
      return progressInputFromJson(j, term: term);
    } catch (_) {
      return const ProgressInput();
    }
  }

  static Future<void> saveInput(ProgressInput i, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      kAcademicInputKey,
      jsonEncode(
        progressInputToJson(
          i,
          term: registrationTermIndex(now ?? DateTime.now()),
        ),
      ),
    );
  }
}
