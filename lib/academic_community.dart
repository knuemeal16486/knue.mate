// 선배 팁·비교과 정보(2026-12-13). 자취방 제보와 같은 방식: 학생이 쓰고, 읽기는 공개,
// 쓰기는 로그인한 기기만(익명 로그인), 고치고 지우기는 관리자만(firestore.rules).
// 이 파일은 모델·검증·거르기 순수 함수와 Firestore 호출을 모은다.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_cache.dart';

/// 비교과 분류. 규칙(firestore.rules)의 허용 목록과 같아야 한다.
const List<String> kExtraCategories = ['해외교육실습', '해외교육연수', '봉사·실습', '기타'];

const int kTipTitleMax = 60;
const int kTipBodyMax = 1000;
const int kTipFieldMax = 40;
const int kTipCoursesMax = 300;
const int kExtraFieldMax = 60;
const int kExtraEligibilityMax = 200;
const int kExtraLinkMax = 300;

/// 선배 팁 한 건. 복수전공 선발 후기.
class SeniorTip {
  final String id;
  final String title;
  final String body;
  final String dept;
  final int? admissionYear;
  final int? college;
  final String? doubleMajor;
  final String? doubleCourses;
  final String? gpa;
  final String? outcome;
  final DateTime? createdAt;

  const SeniorTip({
    required this.id,
    required this.title,
    required this.body,
    required this.dept,
    this.admissionYear,
    this.college,
    this.doubleMajor,
    this.doubleCourses,
    this.gpa,
    this.outcome,
    this.createdAt,
  });

  /// 문서가 깨졌으면 null — 목록 전체가 죽지 않게 한 건만 버린다.
  static SeniorTip? fromDoc(String id, Map<String, dynamic>? d) {
    if (d == null) {
      return null;
    }
    final title = d['title'];
    final body = d['body'];
    final dept = d['dept'];
    if (title is! String || body is! String || dept is! String) {
      return null;
    }
    final ts = d['createdAt'];
    return SeniorTip(
      id: id,
      title: title,
      body: body,
      dept: dept,
      admissionYear: _intOrNull(d['admissionYear']),
      college: _intOrNull(d['college']),
      doubleMajor: _strOrNull(d['doubleMajor']),
      doubleCourses: _strOrNull(d['doubleCourses']),
      gpa: _strOrNull(d['gpa']),
      outcome: _strOrNull(d['outcome']),
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}

/// 비교과 정보 한 건(해외교육실습·해외교육연수 등).
class ExtraProgram {
  final String id;
  final String category;
  final String title;
  final String body;
  final String? period;
  final String? cost;
  final String? eligibility;
  final String? link;
  final DateTime? createdAt;

  const ExtraProgram({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    this.period,
    this.cost,
    this.eligibility,
    this.link,
    this.createdAt,
  });

  static ExtraProgram? fromDoc(String id, Map<String, dynamic>? d) {
    if (d == null) {
      return null;
    }
    final category = d['category'];
    final title = d['title'];
    final body = d['body'];
    if (category is! String || title is! String || body is! String) {
      return null;
    }
    final ts = d['createdAt'];
    return ExtraProgram(
      id: id,
      category: category,
      title: title,
      body: body,
      period: _strOrNull(d['period']),
      cost: _strOrNull(d['cost']),
      eligibility: _strOrNull(d['eligibility']),
      link: _strOrNull(d['link']),
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}

int? _intOrNull(Object? v) => v is int ? v : (v is num ? v.toInt() : null);

String? _strOrNull(Object? v) {
  if (v is! String) {
    return null;
  }
  final t = v.trim();
  return t.isEmpty ? null : t;
}

/// 쓰기 전 입력. 빈 칸은 null.
class SeniorTipDraft {
  final String title;
  final String body;
  final String dept;
  final int? admissionYear;
  final int? college;
  final String? doubleMajor;
  final String? doubleCourses;
  final String? gpa;
  final String? outcome;

  const SeniorTipDraft({
    required this.title,
    required this.body,
    required this.dept,
    this.admissionYear,
    this.college,
    this.doubleMajor,
    this.doubleCourses,
    this.gpa,
    this.outcome,
  });

  /// 검증을 통과하면 null, 아니면 사용자에게 보일 문장.
  String? validate() {
    if (title.trim().isEmpty || title.trim().length > kTipTitleMax) {
      return '제목을 1~$kTipTitleMax자로 적어 주세요.';
    }
    if (body.trim().isEmpty || body.trim().length > kTipBodyMax) {
      return '내용을 1~$kTipBodyMax자로 적어 주세요.';
    }
    if (dept.trim().isEmpty || dept.trim().length > kTipFieldMax) {
      return '학과를 골라 주세요.';
    }
    if (admissionYear != null &&
        (admissionYear! < 2015 || admissionYear! > 2030)) {
      return '입학년도가 맞지 않아요.';
    }
    if (college != null && (college! < 1 || college! > 4)) {
      return '대학은 제1~4대학 중에서 골라 주세요.';
    }
    if (!_fitsMax(doubleMajor, kTipFieldMax)) {
      return '복수전공 이름이 너무 길어요.';
    }
    if (!_fitsMax(doubleCourses, kTipCoursesMax)) {
      return '복수전공 과목은 $kTipCoursesMax자 안으로 적어 주세요.';
    }
    if (!_fitsMax(gpa, kTipFieldMax)) {
      return '학점은 $kTipFieldMax자 안으로 적어 주세요.';
    }
    if (!_fitsMax(outcome, kTipFieldMax)) {
      return '결과는 $kTipFieldMax자 안으로 적어 주세요.';
    }
    return null;
  }

  Map<String, dynamic> toFirestore() => {
    'title': title.trim(),
    'body': body.trim(),
    'dept': dept.trim(),
    if (admissionYear != null) 'admissionYear': admissionYear,
    if (college != null) 'college': college,
    if (_strOrNull(doubleMajor) != null) 'doubleMajor': doubleMajor!.trim(),
    if (_strOrNull(doubleCourses) != null)
      'doubleCourses': doubleCourses!.trim(),
    if (_strOrNull(gpa) != null) 'gpa': gpa!.trim(),
    if (_strOrNull(outcome) != null) 'outcome': outcome!.trim(),
    'createdAt': FieldValue.serverTimestamp(),
  };
}

class ExtraProgramDraft {
  final String category;
  final String title;
  final String body;
  final String? period;
  final String? cost;
  final String? eligibility;
  final String? link;

  const ExtraProgramDraft({
    required this.category,
    required this.title,
    required this.body,
    this.period,
    this.cost,
    this.eligibility,
    this.link,
  });

  String? validate() {
    if (!kExtraCategories.contains(category)) {
      return '분류를 골라 주세요.';
    }
    if (title.trim().isEmpty || title.trim().length > kTipTitleMax) {
      return '제목을 1~$kTipTitleMax자로 적어 주세요.';
    }
    if (body.trim().isEmpty || body.trim().length > kTipBodyMax) {
      return '내용을 1~$kTipBodyMax자로 적어 주세요.';
    }
    if (!_fitsMax(period, kExtraFieldMax)) {
      return '기간은 $kExtraFieldMax자 안으로 적어 주세요.';
    }
    if (!_fitsMax(cost, kExtraFieldMax)) {
      return '비용은 $kExtraFieldMax자 안으로 적어 주세요.';
    }
    if (!_fitsMax(eligibility, kExtraEligibilityMax)) {
      return '지원 조건은 $kExtraEligibilityMax자 안으로 적어 주세요.';
    }
    final l = _strOrNull(link);
    if (l != null && (!l.startsWith('https://') || l.length > kExtraLinkMax)) {
      return '링크는 https://로 시작하는 주소만 받아요.';
    }
    return null;
  }

  Map<String, dynamic> toFirestore() => {
    'category': category,
    'title': title.trim(),
    'body': body.trim(),
    if (_strOrNull(period) != null) 'period': period!.trim(),
    if (_strOrNull(cost) != null) 'cost': cost!.trim(),
    if (_strOrNull(eligibility) != null) 'eligibility': eligibility!.trim(),
    if (_strOrNull(link) != null) 'link': link!.trim(),
    'createdAt': FieldValue.serverTimestamp(),
  };
}

bool _fitsMax(String? v, int max) => v == null || v.trim().length <= max;

/// 최신순. 시각이 없는 건(방금 쓴 것)은 맨 위.
List<T> sortNewestFirst<T>(List<T> items, DateTime? Function(T) at) {
  final out = [...items];
  out.sort((a, b) {
    final ta = at(a), tb = at(b);
    if (ta == null && tb == null) {
      return 0;
    }
    if (ta == null) {
      return -1;
    }
    if (tb == null) {
      return 1;
    }
    return tb.compareTo(ta);
  });
  return out;
}

/// 학과별 거르기. [dept]가 null이거나 비면 전체.
List<SeniorTip> filterTipsByDept(List<SeniorTip> tips, String? dept) {
  if (dept == null || dept.isEmpty) {
    return tips;
  }
  return [
    for (final t in tips)
      if (t.dept == dept) t,
  ];
}

List<ExtraProgram> filterProgramsByCategory(
  List<ExtraProgram> items,
  String? category,
) {
  if (category == null || category.isEmpty) {
    return items;
  }
  return [
    for (final p in items)
      if (p.category == category) p,
  ];
}

/// 글 하나를 가리키는 이름(`senior_tips/문서id`). 두 목록의 id가 섞이지 않게 묶음 이름을 붙인다.
String communityPostKey(String collection, String id) => '$collection/$id';

/// 숨긴 글을 뺀 목록과 숨긴 글 수. [showHidden]이면 숨긴 글도 자리 그대로 넣는다.
/// 순수 함수 — 테스트 대상.
({List<T> shown, int hiddenCount}) splitHiddenPosts<T>(
  List<T> items,
  Set<String> hidden,
  String Function(T) keyOf, {
  bool showHidden = false,
}) {
  final visible = [
    for (final x in items)
      if (!hidden.contains(keyOf(x))) x,
  ];
  return (
    shown: showHidden ? items : visible,
    hiddenCount: items.length - visible.length,
  );
}

/// 열기 전에 보여 줄 링크의 도메인. https가 아니거나 주소가 깨졌으면 null.
/// `https://knue.ac.kr@evil.example`처럼 앞에 다른 이름을 붙인 주소도 실제로 가는
/// 곳(evil.example)을 준다. 순수 함수 — 테스트 대상.
String? externalLinkDomain(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri.host;
}

/// "이 글 숨기기"로 숨긴 글. 이 기기에만 저장한다.
class HiddenCommunityPosts {
  HiddenCommunityPosts._();

  static const String prefsKey = 'academic_hidden_posts';

  static Future<Set<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(prefsKey) ?? const <String>[]).toSet();
  }

  static Future<void> save(Set<String> keys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(prefsKey, keys.toList()..sort());
  }
}

/// Firestore 읽기·쓰기. 목록은 한 번에 100건, 10분 동안 기기에 붙여 둔다(읽기 한도 보호).
class AcademicCommunityService {
  AcademicCommunityService._();

  static const String tipsCollection = 'senior_tips';
  static const String programsCollection = 'extra_programs';
  static const Duration _cacheAge = Duration(minutes: 10);
  static const int _limit = 100;

  static List<SeniorTip>? _tips;
  static DateTime? _tipsAt;
  static List<ExtraProgram>? _programs;
  static DateTime? _programsAt;

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  static Future<List<SeniorTip>> tips({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _tips != null &&
        _tipsAt != null &&
        now.difference(_tipsAt!) < _cacheAge) {
      return _tips!;
    }
    final snap = await _db
        .collection(tipsCollection)
        .orderBy('createdAt', descending: true)
        .limit(_limit)
        .get()
        .timeout(const Duration(seconds: 8));
    final out = [
      for (final d in snap.docs)
        if (SeniorTip.fromDoc(d.id, d.data()) case final t?) t,
    ];
    _tips = out;
    _tipsAt = now;
    FirestoreHealth.reportSuccess();
    return out;
  }

  static Future<List<ExtraProgram>> programs({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _programs != null &&
        _programsAt != null &&
        now.difference(_programsAt!) < _cacheAge) {
      return _programs!;
    }
    final snap = await _db
        .collection(programsCollection)
        .orderBy('createdAt', descending: true)
        .limit(_limit)
        .get()
        .timeout(const Duration(seconds: 8));
    final out = [
      for (final d in snap.docs)
        if (ExtraProgram.fromDoc(d.id, d.data()) case final p?) p,
    ];
    _programs = out;
    _programsAt = now;
    FirestoreHealth.reportSuccess();
    return out;
  }

  /// 검증을 통과한 것만 보낸다. 성공하면 목록 캐시를 비운다.
  static Future<String?> submitTip(SeniorTipDraft draft) async {
    final err = draft.validate();
    if (err != null) {
      return err;
    }
    try {
      await _db
          .collection(tipsCollection)
          .add(draft.toFirestore())
          .timeout(const Duration(seconds: 8));
      _tips = null;
      FirestoreHealth.reportSuccess();
      return null;
    } catch (_) {
      FirestoreHealth.reportFailure();
      return '저장하지 못했어요. 잠시 뒤 다시 시도해 주세요.';
    }
  }

  static Future<String?> submitProgram(ExtraProgramDraft draft) async {
    final err = draft.validate();
    if (err != null) {
      return err;
    }
    try {
      await _db
          .collection(programsCollection)
          .add(draft.toFirestore())
          .timeout(const Duration(seconds: 8));
      _programs = null;
      FirestoreHealth.reportSuccess();
      return null;
    } catch (_) {
      FirestoreHealth.reportFailure();
      return '저장하지 못했어요. 잠시 뒤 다시 시도해 주세요.';
    }
  }
}
