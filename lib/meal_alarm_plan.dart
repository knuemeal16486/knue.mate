// 식단 알림 시각표(순수 함수). 시각은 식당 운영 시간([mealTimeRangeFor])에서 나온다 —
// 시작 시각은 운영 시작, 마감 임박은 운영 종료 10분 전. test/meal_alarm_plan_test.dart가 이를 고정한다.

import 'constants.dart';

class MealAlarmSlot {
  final int id;
  final int hour;
  final int minute;
  final String title;
  final String body;
  const MealAlarmSlot({
    required this.id,
    required this.hour,
    required this.minute,
    required this.title,
    required this.body,
  });
}

/// 식당별 식단 알림 여섯 개(ID 1~6). 교직원 식당은 조식을 운영하지 않아 ID 1·2가 없다.
List<MealAlarmSlot> mealAlarmPlan(MealSource source) {
  // 식당 이름은 MealSource에서 가져온다 — 문구에 직접 박아두면 출처가 바뀔 때 또 어긋난다.
  final name = source.shortLabel;
  if (source == MealSource.a) {
    return [
      MealAlarmSlot(
        id: 1,
        hour: 7,
        minute: 30,
        title: "$name 아침 식사 ☀️",
        body: "아침 식사가 시작되었습니다. 든든하게 챙겨 드세요!",
      ),
      MealAlarmSlot(
        id: 2,
        hour: 8,
        minute: 50,
        title: "$name 아침 마감 임박 ⏰",
        body: "10분 뒤 배식이 종료됩니다.",
      ),
      MealAlarmSlot(
        id: 3,
        hour: 11,
        minute: 30,
        title: "$name 점심 식사 🍽️",
        body: "맛있는 점심 시간입니다!",
      ),
      MealAlarmSlot(
        id: 4,
        hour: 13,
        minute: 20,
        title: "$name 점심 마감 임박 🏃‍♂️",
        body: "10분 뒤 점심 식사가 종료됩니다.",
      ),
      MealAlarmSlot(
        id: 5,
        hour: 17,
        minute: 30,
        title: "$name 저녁 식사 🌙",
        body: "저녁 식사가 준비되었습니다.",
      ),
      MealAlarmSlot(
        id: 6,
        hour: 18,
        minute: 50,
        title: "$name 저녁 마감 임박 ⚠️",
        body: "10분 뒤 저녁 배식이 끝납니다.",
      ),
    ];
  }
  return [
    MealAlarmSlot(
      id: 3,
      hour: 11,
      minute: 0,
      title: "$name 점심 시작 🍽️",
      body: "$name 점심 식사가 시작되었습니다!",
    ),
    MealAlarmSlot(
      id: 4,
      hour: 13,
      minute: 50,
      title: "$name 점심 마감 임박 🏃‍♂️",
      body: "10분 뒤 식당이 문을 닫습니다.",
    ),
    MealAlarmSlot(
      id: 5,
      hour: 17,
      minute: 0,
      title: "$name 저녁 시작 🌙",
      body: "$name 저녁 식사 시간입니다.",
    ),
    MealAlarmSlot(
      id: 6,
      hour: 18,
      minute: 20,
      title: "$name 저녁 마감 임박 ⚠️",
      body: "10분 뒤 저녁 운영이 종료됩니다.",
    ),
  ];
}
