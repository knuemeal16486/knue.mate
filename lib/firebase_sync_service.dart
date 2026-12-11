import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'building_data.dart';
import 'offline_cache.dart';
import 'meal_rating.dart';
import 'constants.dart';

class FirebaseSyncService {
  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  /// 이 기기가 마지막으로 올린 건물 데이터의 지문.
  static const String _uploadedHashKey = 'knue_buildings_uploaded_hash';

  /// 문자열 지문(FNV-1a 32비트). String.hashCode는 실행마다 같다는 보장이
  /// 없어 기기에 저장해 두고 비교하는 용도로는 못 쓴다. 순수 함수 — 테스트 대상.
  static String contentFingerprint(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16);
  }

  /// [건물 정보] 로컬 JSON 데이터를 Firestore로 업로드합니다.
  ///
  /// ⚠️ 예전엔 **모든 기기가 앱을 켤 때마다** 16건을 다시 썼다. 무료
  /// 요금제의 하루 쓰기 한도(2만 건)를 이것만으로 금방 먹어서, 한도가 차면
  /// 관리자 편집까지 저장이 안 됐다. 이제 기기마다 데이터가 바뀌었을 때
  /// 한 번만 올린다.
  static Future<void> uploadBuildingsToFirestore() async {
    try {
      if (Firebase.apps.isEmpty) {
        debugPrint('FirebaseSyncService: Firebase가 초기화되지 않았습니다.');
        return;
      }
      final String jsonString = await rootBundle.loadString(
        'assets/buildings/knue_buildings.json',
      );
      final fingerprint = contentFingerprint(jsonString);
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_uploadedHashKey) == fingerprint) return;
      final dynamic decoded = json.decode(jsonString);
      final Map<String, dynamic> jsonData = Map<String, dynamic>.from(decoded);
      final List<dynamic> buildingsJson = jsonData['buildings'] ?? [];

      final batch = _firestore.batch();
      final collection = _firestore.collection('knue_buildings');

      for (var bJson in buildingsJson) {
        if (bJson is! Map) continue;
        final Map<String, dynamic> buildingData = Map<String, dynamic>.from(bJson);
        final String? name = buildingData['name'];
        if (name == null || name.isEmpty) continue;
        final safeDocId = name.replaceAll('/', '_');
        final docRef = collection.doc(safeDocId);
        batch.set(docRef, {
          ...buildingData,
          'lastUpdated': FieldValue.serverTimestamp(),
        });
      }

      // 서버가 받았을 때만 "올렸음"으로 적는다. 시간 안에 못 받으면 다음에
      // 켤 때 다시 시도한다(TimeoutException → 아래 catch).
      await batch.commit().timeout(const Duration(seconds: 10));
      await prefs.setString(_uploadedHashKey, fingerprint);
      debugPrint('FirebaseSyncService: 건물 정보 ${buildingsJson.length}개 Batch 업로드 완료');
    } catch (e) {
      debugPrint('FirebaseSyncService: 건물 정보 업로드 실패: $e');
    }
  }

  /// [건물 정보] Firestore에서 데이터를 가져와 BuildingData 리스트를 반환합니다.
  static Future<List<BuildingData>?> fetchBuildingsFromFirestore() async {
    try {
      if (Firebase.apps.isEmpty) return null;
      final snapshot = await _firestore
          .collection('knue_buildings')
          .get()
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              debugPrint('FirebaseSyncService: fetchBuildingsFromFirestore 타임아웃');
              throw TimeoutException('fetchBuildingsFromFirestore 타임아웃');
            },
          );
      if (snapshot.docs.isEmpty) return null;

      List<BuildingData> firestoreBuildings = [];
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final String name = (data['name'] as String?) ?? doc.id;
        final dynamic floorsRaw = data['floors'];
        if (floorsRaw is! List) continue;

        final List<FloorData> floors = [];
        for (var fJson in floorsRaw) {
          if (fJson is! Map) continue;
          final dynamic facList = fJson['facilities'];
          final List<String> rooms = [];
          if (facList is List) {
            for (var fac in facList) {
              if (fac is Map) {
                final String? roomNum = fac['room']?.toString();
                final String facName = fac['name']?.toString() ?? '';
                if (roomNum != null && roomNum.isNotEmpty) {
                  rooms.add('$roomNum $facName'.trim());
                } else if (facName.isNotEmpty) {
                  rooms.add(facName.trim());
                }
              } else if (fac is String && fac.isNotEmpty) {
                rooms.add(fac.trim());
              }
            }
          }

          floors.add(FloorData(floor: fJson['floor'] ?? '1F', rooms: rooms));
        }

        firestoreBuildings.add(
          BuildingData(
            name: name,
            shortName: '',
            description: '',
            position: const LatLng(36.61, 127.35),
            color: Colors.grey,
            floors: floors,
          ),
        );
      }
      return firestoreBuildings;
    } catch (e) {
      debugPrint('FirebaseSyncService: 건물 정보 가져오기 실패: $e');
      return null;
    }
  }

  /// [식단 정보] 한 주치를 한 번에 올린다(식단 API가 주 단위로 준다).
  ///
  /// 메뉴가 있는 날만 올린다 — 빈 값으로 덮어쓰면 나중에 올라온 메뉴를
  /// 다른 기기가 "이미 있다"고 믿게 된다. 날마다 따로 쓰지 않고 batch 한 번으로
  /// 보낸다(쓰기는 문서 수만큼 세지만 왕복은 한 번).
  static Future<void> saveMealWeekToFirestore(
    MealSource source,
    Map<DateTime, Map<String, dynamic>> byDate,
  ) async {
    try {
      if (Firebase.apps.isEmpty) return;
      final batch = _firestore.batch();
      var count = 0;
      for (final e in byDate.entries) {
        final meals = e.value['meals'];
        if (meals is! Map || !meals.values.any((l) => l is List && l.isNotEmpty)) {
          continue;
        }
        final d = e.key;
        final dateStr =
            "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";
        batch.set(_firestore.collection('daily_meals').doc("${dateStr}_${source.name}"), {
          'date': dateStr,
          'source': source.name,
          'meals': meals,
          'lastUpdated': FieldValue.serverTimestamp(),
          'cacheVersion': 2,
        });
        count++;
      }
      if (count == 0) return;
      await batch.commit().timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('FirebaseSyncService: 주간 식단 저장 실패: $e');
    }
  }

  /// 공용 식단 문서를 그대로 믿어도 되는지.
  ///
  /// 지난 날짜의 식단은 더 바뀌지 않으니 언제 저장됐든 그대로 쓴다. 문제는
  /// 오늘 이후다 — 이 문서는 그 날짜를 처음 열어본 사람이 한 번 쓰면 아무도
  /// 다시 쓰지 않는다. 실제로 8월 31일에 저장된 교직원 식당 메뉴가 9월 중순까지
  /// 모든 사용자에게 내려가고 있었다. lastUpdated는 줄곧 저장만 하고 아무도
  /// 읽지 않았다.
  static bool _isMealDocStale(DateTime date, Map<String, dynamic>? data) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    if (target.isBefore(today)) return false;

    final ts = data?['lastUpdated'];
    if (ts is! Timestamp) return true; // 언제 쓴 값인지 모르면 새로 긁는다
    return now.difference(ts.toDate()) > const Duration(hours: 12);
  }

  /// [식단 정보] Firestore에서 특정 날짜의 식단을 가져옵니다.
  static Future<Map<String, dynamic>?> getMealFromFirestore(
    DateTime date,
    MealSource source,
  ) async {
    try {
      if (Firebase.apps.isEmpty) return null;
      final dateStr =
          "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
      final docId = "${dateStr}_${source.name}";

      final doc = await _firestore.collection('daily_meals').doc(docId).get();
      if (doc.exists) {
        final data = doc.data();
        if (_isMealDocStale(date, data)) return null; // 새로 긁어오게 둔다
        return data;
      }
    } catch (e) {
      // 규칙 미배포·네트워크 문제 — 잠시 Firestore를 건너뛰도록 표시한다.
      FirestoreHealth.reportFailure();
      debugPrint('FirebaseSyncService: 식단 가져오기 실패: $e');
    }
    return null;
  }

  // ==================== 식단 별점 기능 ====================

  /// [식단 별점] 한 끼니의 평균 별점·참여자 수·배식 방식 투표를 한 번에 가져온다.
  /// 홈 카드처럼 화면을 막으면 안 되는 곳에서 쓰므로 짧은 타임아웃을 걸고,
  /// Firestore가 이미 실패한 상태면 아예 건너뛴다.
  static Future<MealRatingSummary?> getMealRatingSummary({
    required DateTime date,
    required MealSource source,
    required MealType mealType,
  }) async {
    if (Firebase.apps.isEmpty || !FirestoreHealth.isAvailable) return null;
    try {
      final dateStr =
          "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
      final snap = await _firestore
          .collection('meal_ratings')
          .where('date', isEqualTo: dateStr)
          .where('source', isEqualTo: source.name)
          .where('mealType', isEqualTo: mealType.stdKey)
          .get()
          .timeout(const Duration(seconds: 3));
      FirestoreHealth.reportSuccess();
      return MealRatingSummary.fromDocs(snap.docs.map((d) => d.data()));
    } catch (e) {
      FirestoreHealth.reportFailure();
      debugPrint('FirebaseSyncService: 별점 집계 실패: $e');
      return null;
    }
  }
}
