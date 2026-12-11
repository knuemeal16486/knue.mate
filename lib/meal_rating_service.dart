import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'admin_auth_service.dart';
import 'constants.dart';
import 'meal_rating.dart';

/// 별점 제출과 "이미 평가함" 로컬/서버 중복 방지를 한 곳에 모은다.
///
/// meal_screen.dart의 식단 상세 카드와 meal_reminder.dart의 "식사하셨나요?"
/// 알림 팝업 둘 다 여기를 통해 제출한다 — 중복 방지 키가 어긋나면 한쪽에서
/// 평가해도 다른 쪽에서 또 평가할 수 있게 된다.
class MealRatingService {
  MealRatingService._();

  static String ratingPath({
    required MealSource source,
    required MealType type,
    required DateTime date,
  }) {
    final dateStr = _dateStr(date);
    return "ratings_${source.name}_${type.stdKey}_$dateStr";
  }

  static String _dateStr(DateTime date) =>
      "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";

  /// 투표 문서 번호. firestore.rules의 검사식과 같아야 한다. 순수 함수 — 테스트 대상.
  static String ratingDocId({
    required DateTime date,
    required MealSource source,
    required MealType type,
    required String uid,
  }) => '${_dateStr(date)}_${source.name}_${type.stdKey}_$uid';

  /// 이 끼니에 이미 별점을 남겼는지(로컬 기기 기준).
  static Future<bool> alreadyRated({
    required MealSource source,
    required MealType type,
    required DateTime date,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final path = ratingPath(source: source, type: type, date: date);
    return prefs.getBool("rated_$path") ?? false;
  }

  /// 결과: null이면 성공, 아니면 사용자에게 보여줄 안내 메시지.
  static Future<String?> submit({
    required MealSource source,
    required MealType type,
    required DateTime date,
    required double rating,
    ServingStyle? style,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final path = ratingPath(source: source, type: type, date: date);
    final localKey = "rated_$path";

    if (prefs.getBool(localKey) ?? false) {
      return "이미 이 식단에 별점을 남기셨어요! ✨";
    }

    // 투표 문서 번호에 로그인 uid가 들어간다 — 같은 끼니에 두 번 쓰면 규칙이
    // 막는다(firestore.rules). 예전엔 앱이 지어낸 값이라 바꿔 가며 투표할 수 있었다.
    await AdminAuthService.ensureSignedIn();
    final uid = AdminAuthService.currentUser?.uid;
    if (uid == null) return "서버에 연결하지 못했어요. 잠시 후 다시 시도해 주세요";

    final dateStr = _dateStr(date);
    final ref = FirebaseFirestore.instance
        .collection('meal_ratings')
        .doc(ratingDocId(date: date, source: source, type: type, uid: uid));

    // 이미 투표했는지 확인은 안내용이다. 느리면 건너뛴다 — 중복은 규칙이 막는다.
    try {
      final existing = await ref.get().timeout(const Duration(seconds: 3));
      if (existing.exists) {
        await prefs.setBool(localKey, true);
        return "이미 참여하셨습니다. (중복 방지 정책)";
      }
    } on TimeoutException {
      debugPrint('MealRatingService: 중복 확인이 느려 건너뛴다');
    } catch (e) {
      debugPrint('MealRatingService: 중복 확인 실패: $e');
    }

    // 쓰기는 **기다리지 않는다.**
    //
    // Firestore는 로컬 캐시에 먼저 적고 서버에는 알아서 따라 보낸다. 그래서
    // 화면(같은 컬렉션을 보는 StreamBuilder)에는 이미 반영돼 보이고, 신호가
    // 끊겨 있어도 다음에 연결될 때 올라간다. 서버 응답까지 기다리면 그동안
    // 스피너만 도는데, 기다려서 얻는 게 없다.
    final write = ref.set({
      'fingerPrint': uid,
      'date': dateStr,
      'source': source.name,
      'mealType': type.stdKey,
      'rating': rating,
      // 고르지 않았으면 필드 자체를 넣지 않는다 — 집계에서 "무응답"과
      // "빈 문자열 응답"을 구분할 필요가 없어진다.
      if (style != null) 'servingStyle': style.key,
      'createdAt': FieldValue.serverTimestamp(),
    });
    unawaited(
      write.then<void>(
        (_) {},
        onError: (Object e) => debugPrint('MealRatingService: 전송 실패: $e'),
      ),
    );

    await prefs.setBool(localKey, true);
    return null;
  }
}
