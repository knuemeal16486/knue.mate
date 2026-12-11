import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

class GeminiService {
  /// 백엔드 프록시 엔드포인트. 앱은 AI 키를 들지 않는다(APK에서 꺼낼 수 있다).
  /// 설정이 없으면 공용 캐시와 자체 어림값만 쓴다.
  /// 예: --dart-define=CALORIE_API_URL=https://knue-meal-api.onrender.com/api/calories
  static String get _proxyUrl {
    const defined = String.fromEnvironment('CALORIE_API_URL');
    if (defined.isNotEmpty) return defined;
    if (dotenv.isInitialized) return dotenv.env['CALORIE_API_URL'] ?? '';
    return '';
  }

  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  // 인메모리 캐시 (앱 세션 내 중복 Firestore 조회 방지)
  static final Map<String, String> _cache = {};

  // Firestore 문서 ID용 키 생성 (슬래시 등 금지 문자 제거, 최대 500자)
  static String _docKey(String cacheKey) {
    return cacheKey
        .replaceAll('/', '_')
        .replaceAll('.', '_')
        .replaceAll('[', '_')
        .replaceAll(']', '_')
        .replaceAll('*', '_')
        .replaceAll('`', '_')
        .substring(0, cacheKey.length.clamp(0, 500));
  }

  // 메뉴 리스트로 칼로리 예상하기
  static Future<String> estimateCalories(List<String> menuItems) async {
    if (menuItems.isEmpty) return "";

    final validItems = menuItems.where((item) {
      final trimmed = item.trim();
      return trimmed.isNotEmpty &&
          !trimmed.contains("없음") &&
          !trimmed.contains("미운영") &&
          !trimmed.contains("정보가");
    }).toList();

    if (validItems.isEmpty) return "";

    final cacheKey = validItems.join('|');

    // 1. 인메모리 캐시 확인
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;

    // 2. Firestore 캐시 확인 (모든 사용자 공유)
    try {
      final doc = await _firestore
          .collection('calorie_cache')
          .doc(_docKey(cacheKey))
          .get()
          .timeout(const Duration(seconds: 3));
      if (doc.exists) {
        final calories = doc.data()?['calories'] as String?;
        if (calories != null && calories.isNotEmpty) {
          _cache[cacheKey] = calories;
          return calories;
        }
      }
    } catch (e) {
      debugPrint('gemini_service 칼로리 캐시 읽기 실패: $e');
    }

    // 3. 백엔드 프록시가 설정되어 있으면 클라이언트 키 노출 없이 서버에서 추산
    final proxyUrl = _proxyUrl;
    if (proxyUrl.isNotEmpty) {
      try {
        final res = await http
            .post(
              Uri.parse(proxyUrl),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({'items': validItems}),
            )
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          final raw = decoded is Map ? (decoded['calories']?.toString() ?? '') : '';
          if (raw.isNotEmpty) {
            final result = _normalizeCalorieResponse(raw, validItems);
            // 이후 사용자들은 공용 캐시에서 읽는다.
            _firestore.collection('calorie_cache').doc(_docKey(cacheKey)).set({
              'calories': result,
              'menu': cacheKey,
              'createdAt': FieldValue.serverTimestamp(),
            }).catchError((Object e) {
              debugPrint('칼로리 캐시 저장 실패: $e');
            });
            _cache[cacheKey] = result;
            return result;
          }
        }
      } catch (e) {
        debugPrint('gemini_service 프록시 호출 실패, 폴백 진행: $e');
      }
    }

    // 완전히 실패 시 자체 계산
    final fallback = _generateFallbackCalories(validItems);
    _cache[cacheKey] = fallback;
    return fallback;
  }

  static String _normalizeCalorieResponse(
    String rawResponse,
    List<String> validItems,
  ) {
    // 1. 공백 및 불필요 문자 정리
    String clean = rawResponse.replaceAll(RegExp(r'[*#_]'), '').trim();

    // 2. 숫자 추출 (가장 유연하게)
    final allNumbers = RegExp(
      r'\d+',
    ).allMatches(clean).map((m) => m.group(0)!).toList();

    if (allNumbers.length >= 2) {
      // 숫자 범위인 경우 (예: 600, 700)
      return "${allNumbers[0]}~${allNumbers[1]}kcal";
    } else if (allNumbers.isNotEmpty) {
      // 단일 숫자인 경우 결과 조절
      final val = int.tryParse(allNumbers[0]) ?? 0;
      if (val > 100) return "${val - 50}~${val + 50}kcal";
    }

    // AI가 숫자를 아예 응답하지 않았을 때 때려맞추기
    return _generateFallbackCalories(validItems);
  }

  // 예측 실패나 API 장애 시 메뉴 이름으로 대강의 칼로리를 끼워맞추는 메서드
  static String _generateFallbackCalories(List<String> validItems) {
    int baseCalorie = 450;
    for (var item in validItems) {
      if (item.contains('고기') ||
          item.contains('돈까스') ||
          item.contains('튀김') ||
          item.contains('치킨') ||
          item.contains('카츠') ||
          item.contains('삼겹') ||
          item.contains('갈비') ||
          item.contains('불고기') ||
          item.contains('제육') ||
          item.contains('함박')) {
        baseCalorie += 250;
      } else if (item.contains('국') ||
          item.contains('찌개') ||
          item.contains('탕') ||
          item.contains('전골')) {
        baseCalorie += 120;
      } else if (item.contains('면') ||
          item.contains('우동') ||
          item.contains('짬뽕') ||
          item.contains('짜장') ||
          item.contains('스파게티')) {
        baseCalorie += 150;
      } else if (item.contains('밥') ||
          item.contains('죽') ||
          item.contains('볶음') ||
          item.contains('비빔')) {
        baseCalorie += 120;
      } else if (item.contains('떡') || item.contains('만두')) {
        baseCalorie += 100;
      } else {
        baseCalorie += 40; // 밑반찬 류
      }
    }

    // 너무 높거나 낮은 값 극단값 필터링 (식단이라는 가정)
    if (baseCalorie > 1150) baseCalorie = 1150;
    if (baseCalorie < 550) baseCalorie = 550;

    // 10단위로 깔끔하게 떨어지게 맞춤
    int startRange = (baseCalorie ~/ 10) * 10;
    return "$startRange~${startRange + 100}kcal";
  }

  static void clearCache() => _cache.clear();
}
