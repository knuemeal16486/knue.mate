import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:home_widget/home_widget.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/services.dart';
import 'firebase_sync_service.dart';
import 'home_widgets.dart' show pushNoticeWidget, redrawBusNoticeWidgets, widgetLinkAllowed;
import 'package:url_launcher/url_launcher.dart';
import 'meal_widget.dart'
    show clearMealWidgetSourceOverride, pushMealWidgetWeek;
import 'meal_alarm_plan.dart' show kMealAlarmIds;
import 'meal_api.dart';
import 'offline_cache.dart';
import 'schedule_model.dart';
import 'features/notice/notice_bookmark_service.dart';

// [1] 전역 설정
const String kBaseUrl = "https://knue-meal-api.onrender.com";
const String kHomeWidgetChannel = 'home_widget';

final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier(
  ThemeMode.system,
);
final ValueNotifier<Color> themeColor = ValueNotifier(const Color(0xFF2563EB));
final ValueNotifier<bool> auroraBgEnabled = ValueNotifier(true);
final ValueNotifier<double> auroraBgIntensity = ValueNotifier(1.0);
final ValueNotifier<bool> auroraPeekCards = ValueNotifier(false);
final ValueNotifier<KnueWeatherInfo?> currentWeatherNotifier = ValueNotifier(
  null,
);
final ValueNotifier<MealSource> defaultSourceNotifier = ValueNotifier(
  MealSource.a,
);

final ValueNotifier<double> widgetTransparency = ValueNotifier(0.0);

/// iOS 위젯 바탕(0 기본·1 테마색·2 회색, `widgetBgColor`). iOS는 위젯 뒤 배경화면을 앱에 주지 않아
/// 투명도를 올리면 시스템 회색이 비쳐 뿌옇게만 됐다(2026-11-25) — iOS는 투명도 대신 이걸 쓴다.
/// Android는 실제로 배경화면이 비치므로 투명도 그대로.
final ValueNotifier<int> widgetBgStyle = ValueNotifier(0);
final ValueNotifier<ThemeMode> widgetTheme = ValueNotifier(ThemeMode.system);
final ValueNotifier<MealSource> widgetSource = ValueNotifier(MealSource.a);

/// 테마 색상 팔레트 — 선명하고 밝은 톤.
///
/// ⚠️ 의도적으로 대비보다 색감을 택한 팔레트다.
/// 이 색들은 헤더·앱바 배경으로 깔리고 그 위에 흰 글씨가 올라가므로, 밝은
/// 색(노랑 1.40:1, 라임 1.79:1)에서는 글씨가 잘 읽히지 않는다. 대비를 맞추려
/// 어둡게 낮춰봤더니 노랑이 머스타드가 되는 등 팔레트 전체가 탁해져서,
/// **선명함을 유지하기로 결정했다.**
///
/// 대신 [KnueTokens.headerTextShadow]로 아주 옅은 그림자를 깔아 글자 가장자리만
/// 잡아준다. 밝은 색을 "읽히게" 만들 만큼 진한 그림자는 그 자체로 지저분해서
/// 쓰지 않는다 — 즉 밝은 테마색을 고르면 헤더 글씨가 흐린 건 감수한 결과다.
const List<Color> kColorPalette = [
  Color(0xFF2563EB), // 청람 블루 (기본)
  Color(0xFFEF5350), // 레드
  Color(0xFFEC407A), // 핑크
  Color(0xFFC77AD3), // 오키드
  Color(0xFFAB47BC), // 퍼플
  Color(0xFF7E57C2), // 딥퍼플
  Color(0xFF5C6BC0), // 인디고
  Color(0xFF039BE5), // 라이트블루
  Color(0xFF00ACC1), // 시안
  Color(0xFF00897B), // 틸
  Color(0xFF43A047), // 그린
  Color(0xFF7CB342), // 라이트그린
  Color(0xFFC0CA33), // 라임
  Color(0xFFFDD835), // 노랑
  Color(0xFFFFB300), // 앰버
  Color(0xFFFB8C00), // 오렌지
  Color(0xFFF4511E), // 딥오렌지
  Color(0xFF6D4C41), // 브라운
  Color(0xFF757575), // 그레이
  Color(0xFF000000), // 블랙
];

/// 무지개 모드용 팔레트 — 색상환을 고르게 도는 12색.
/// 하루에 한 색씩 돌아가며 쓰인다([colorOfDay]).
/// [kColorPalette]에서 그대로 뽑아 써서 어느 날 걸려도 앱 색감이 유지된다.
const List<Color> kRainbowPalette = [
  Color(0xFFEF5350), // 0  빨강
  Color(0xFFF4511E), // 1  주홍
  Color(0xFFFB8C00), // 2  주황
  Color(0xFFFDD835), // 3  노랑
  Color(0xFFC0CA33), // 4  라임
  Color(0xFF7CB342), // 5  연두
  Color(0xFF43A047), // 6  초록
  Color(0xFF00897B), // 7  청록
  Color(0xFF00ACC1), // 8  시안
  Color(0xFF039BE5), // 9  파랑
  Color(0xFF5C6BC0), // 10 남색
  Color(0xFFAB47BC), // 11 보라
];

/// 무지개 모드 on/off. 켜면 사용자가 고른 색 대신 [colorOfDay]가 쓰인다.
/// 수동으로 고른 색은 그대로 저장돼 있어, 끄면 원래 색으로 돌아온다.
final ValueNotifier<bool> rainbowModeNotifier = ValueNotifier(false);

/// 그날의 색. 날짜에서 결정되므로 **하루 동안은 고정**이고, 앱을 껐다 켜도
/// 같은 색이 나온다. "무작위"지만 화면을 볼 때마다 바뀌면 어지럽기 때문이다.
///
/// 연속한 날이 비슷한 색으로 이어지지 않게 7(팔레트 길이 12와 서로소)을
/// 곱해 건너뛴다 — 12일 주기로 모든 색을 한 번씩 돈다.
Color colorOfDay(DateTime date) {
  final epochDay =
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
          Duration.millisecondsPerDay;
  final idx = (epochDay * 7) % kRainbowPalette.length;
  return kRainbowPalette[idx];
}

/// 식단을 긁어오는 실제 출처.
///
/// a는 www.knue.ac.kr이 "사도교육원식당"이라 부르는 그 식당인데, 학교의 다른
/// 공식 페이지(pot.knue.ac.kr)는 **같은 메뉴를 "기숙사 식당"**으로 싣고
/// 학생들도 "긱식"이라 부른다. 두 페이지의 메뉴가 글자까지 같은 것을 확인했다.
/// 한때 "사도교육원 식당"으로 바꿔 달았더니 학생들이 자기가 먹는 식당이
/// 아닌 줄 알고 "식단이 안 맞는다"고 했다. 그래서 학생이 쓰는 이름으로 둔다.
///
/// b는 pot.knue.ac.kr 첫 번째 표인 "교직원 식당"이다.
/// 라벨을 화면마다 삼항연산자로 흩어두면 또 어긋나므로 여기 한 곳에만 둔다.
///
/// ⚠️ enum 순서는 SharedPreferences에 index로 저장되므로 바꾸거나 중간에
/// 끼워넣지 말 것 ([PreferencesService.keyMealSource]).
enum MealSource {
  a("기숙사 식당", "기숙사"),
  b("교직원 식당", "교직원");

  /// 전체 이름. 다이얼로그·토스트·알림 문구용.
  final String label;

  /// 좁은 자리(앱바 토글, 위젯, 홈 카드 배지)용 축약 이름.
  final String shortLabel;

  const MealSource(this.label, this.shortLabel);
}

enum MealType {
  breakfast("아침", Icons.wb_twilight_rounded, "07:30 ~ 09:00", "breakfast"),
  lunch("점심", Icons.wb_sunny_rounded, "11:30 ~ 13:30", "lunch"),
  dinner("저녁", Icons.nights_stay_rounded, "17:30 ~ 19:00", "dinner");

  final String label;
  final IconData icon;
  final String timeRange;
  final String stdKey;
  const MealType(this.label, this.icon, this.timeRange, this.stdKey);
}

enum ServeStatus { open, waiting, closed, notToday }

/// 공지 알림을 올라오는 즉시 받을지, 하루 중 정해둔 시각에 모아서 받을지.
enum NoticeAlertMode { instant, scheduled }

enum AppTab {
  home("홈", Icons.home_rounded, Colors.indigo),
  meal("식단", Icons.restaurant_menu_rounded, Colors.orange),
  bus("버스", Icons.directions_bus_rounded, Colors.blue),
  run("런", Icons.directions_run_rounded, Colors.green),
  map("지도", Icons.map_rounded, Colors.deepPurple),
  settings("설정", Icons.settings_rounded, Colors.grey);

  final String label;
  final IconData icon;
  final Color color;
  const AppTab(this.label, this.icon, this.color);
}

/// 화면을 옆으로 쓸어 이 탭에서 옆 탭으로 넘어갈 수 있는지.
/// 지도 탭은 한 손가락 끌기가 지도 이동이라 뺀다(넘어가려면 하단 탭을 누른다).
bool tabAllowsPageSwipe(AppTab tab) => tab != AppTab.map;

/// 인사말에 쓰는 학사 시기. 기기에 저장된 학사일정으로 정한다
/// (`academicPhaseOf`, academic_calendar.dart).
enum AcademicPhase { none, semesterStart, exam, semesterEnd, summerVacation }

/// 홈 히어로의 인사말 후보. 시간대별/요일별로 풍부하게 준비하여 접속할 때마다
/// 매일매일 살아 숨쉬는 느낌을 준다.
const Map<String, List<String>> kGreetings = {
  'dawn': [ // 0~5시 (새벽/심야)
    '아직 깨어 있군요',
    '무리하지 말고\n조금 쉬어요',
    '새벽 공기가 찹니다',
    '곧 해가 떠요',
    '오늘 밤도 깊어가네요',
    '잠 못 이루는 밤인가요?',
    '충분한 수면도\n실력이에요',
    '새벽 감성에 취하는 시간',
    '조용한 캠퍼스의\n고요한 밤',
    '따뜻한 물 한 잔 마셔요',
    '내일을 위해\n이제 눈을 붙여요',
    '오늘 하루도\n참 고생 많았어요',
    '도서관의 불빛처럼\n빛나는 밤',
  ],
  'morning': [ // 5~11시 (아침/등교)
    '좋은 아침이에요',
    '오늘도 잘 부탁해요',
    '상쾌한 하루 시작해요',
    '아침 챙겨 드셨나요',
    '오늘은\n어떤 하루가 될까요',
    '기분 좋은 하루 되세요',
    '아침 공기 마시며\n기지개 쭉!',
    '오늘 1교시도\n파이팅이에요',
    '캠퍼스에 부는\n싱그러운 바람',
    '오늘 하루도 힘차게 출발!',
    '따뜻한 햇살\n가득한 아침이에요',
    '등굣길 발걸음 가볍게!',
    '오늘 하루도\n당신을 응원해요',
    '매일 한 걸음씩\n나아가는 중',
  ],
  'lunch': [ // 11~14시 (점심시간)
    '점심 시간이에요',
    '오늘 학식 메뉴는 뭘까요?',
    '맛있게 드세요',
    '잘 챙겨 먹어야 힘이 나요',
    '점심 먹고 힘내요',
    '오늘 점심도 든든하게!',
    '식곤증 조심! 오후도 힘내요',
    '청람광장 벤치에서\n커피 한 잔 어때요?',
    '밥심으로 달리는 청람인',
    '맛점하시고 충전하세요!',
    '점심 든든히 먹고\n남은 하루도 파이팅',
    '잠깐 햇살 받으며\n힐링해요',
  ],
  'afternoon': [ // 14~18시 (오후/수업)
    '오늘도 파이팅!',
    '조금만 더 힘내요',
    '나른할 땐 잠깐 걸어요',
    '커피 한 잔 어때요?',
    '오후도 잘 보내고 있나요?',
    '거의 다 왔어요, 힘내요!',
    '스트레칭 한번\n쭉 해볼까요?',
    '오후 수업도 집중력 발휘!',
    '미호천 노을이\n기다리고 있어요',
    '잠깐 쉬어가는\n여유를 가져요',
    '오늘 할 일\n차근차근 해내요',
    '뿌듯한 오후를\n만들어가요',
    '당신의 노력이\n빛을 발할 거예요',
  ],
  'evening': [ // 18~22시 (저녁/하교)
    '오늘 하루도\n수고 많으셨어요',
    '오늘 하루 어땠나요?',
    '저녁은 맛있게 드셨어요?',
    '이제 편안하게 쉬어요',
    '오늘도 열심히\n잘 버텼어요',
    '노을 지는 교원대 캠퍼스',
    '저녁 바람이\n기분 좋게 불어요',
    '오늘의 작은 성취를\n칭찬해요',
    '따뜻하고 포근한\n저녁 보내세요',
    '하굣길 발걸음\n조심히 가세요',
    '오늘도\n한 걸음 더 성장했어요',
    '지친 하루 끝\n맛있는 저녁 챙겨요',
  ],
  'night': [ // 22~24시 (밤/휴식)
    '편안한 밤 되세요',
    '오늘 하루도\n정말 고생했어요',
    '푹 자고 내일 만나요',
    '좋은 꿈 꾸세요',
    '하루의 끝, 온전한 나만의 시간',
    '오늘 있었던 걱정은\n훌훌 털어내요',
    '내일은 더 좋은 일이\n생길 거예요',
    '별이 빛나는 청람의 밤',
    '오늘 하루도 참 애썼어요',
    '포근한 이불 속으로 쏙!',
    '달콤한 휴식 시간\n보내세요',
    '내일을 위해 푹 쉬어요',
  ],
  'monday': [ // 월요일 특별 멘트
    '새로운 한 주의 시작, 힘내요!',
    '월요병 이겨내고 파이팅!',
    '이번 주도\n기분 좋게 출발해봐요',
  ],
  'friday': [ // 금요일 특별 멘트
    '드디어 금요일! 오늘만 버텨요',
    '신나는 불금, 조금만 더 힘내요!',
    '주말이 코앞이에요, 파이팅!',
  ],
  'weekend': [ // 주말 특별 멘트
    '여유로운 주말, 푹 쉬세요',
    '행복하고 따뜻한\n주말 보내요',
    '주말엔 좋아하는 걸\n마음껏 즐겨요',
    '재충전하는\n꿀 같은 주말 되세요',
  ],
  'rain': [ // 비/소나기 날씨 멘트
    '강내면에 비가 내려요. 우산 꼭 챙기세요! ☔',
    '촉촉하게 젖은 청람 캠퍼스, 빗길 조심하세요',
    '비 오는 날엔\n따뜻한 학식 국물이 딱이죠 🍲',
    '빗소리 들으며\n도서관에서 책 한 권 어때요?',
    '갑작스러운 소나기 조심! 우산 챙기셨나요?',
    '비 내리는 강내면, 미끄러우니 발걸음 조심해요',
  ],
  'snow': [ // 눈/한파 날씨 멘트
    '하얗게 눈 덮인 교원대, 빙판길 조심하세요! ❄️',
    '청람광장이\n겨울 왕국이 되었어요 ☃️',
    '눈이 펑펑 내려요! 미끄럼 주의하고 따뜻하게 입어요',
    '오늘 날씨가 매섭게 추워요! 핫팩 챙기셨나요? 🔥',
    '추운 날엔 도서관·학생회관\n실내에서 포근하게!',
  ],
  'wind_cold': [ // 바람/쌀쌀/환절기 멘트
    '강내면에 쌀쌀한 바람이 불어요. 겉옷 챙기세요! 🧣',
    '캠퍼스 바람이 매서워요! 옷 따뜻하게 여미세요',
    '일교차가 큰 날씨예요. 외투 꼭 챙기기!',
    '감기 조심하세요! 따뜻한 차 한 잔 어때요? 🍵',
    '바람이 많이 부네요. 날아가지 않게 조심! 💨',
    '환절기 건강 유의하시고\n따뜻한 하루 보내요',
  ],
  'hot': [ // 무더위/폭염 멘트
    '오늘 날씨가 꽤 더워요. 시원한 물 자주 마셔요! 🧊',
    '햇빛이 쨍쨍 뜨거워요! 도서관 에어컨 힐링 추천 📖',
    '더위에 지치지 않게\n시원한 음료로 당 충전해요 🥤',
    '폭염 주의! 실내에서\n시원하고 쾌적하게 보내요',
  ],
  'sunny': [ // 맑고 화창한 날 멘트
    '햇살이 눈부신 맑은 날! 미호천 산책 어때요? ☀️',
    '파란 하늘이 예쁜 날, 청람광장에서 광합성해요 🌱',
    '날씨가 정말 쾌청해요! 창밖 풍경 한번 바라보세요',
    '선선한 바람과 따뜻한 햇살, 기분 좋은 하루 되세요',
    '오늘따라 교원대 캠퍼스가\n더 푸르고 예뻐요 ✨',
  ],
  'cloudy_fog': [ // 흐림/안개 멘트
    '구름 가득 흐린 날이지만, 마음만은 맑음! ☁️',
    '새벽 안개가 자욱해요. 등굣길 발걸음 조심해요',
    '흐린 날엔 차분한 음악과 함께\n집중해봐요 🎧',
  ],
  'winter_vacation': [ // 겨울방학 전용 멘트 (12/10 ~ 2월 말)
    '알차고 포근한\n겨울방학 보내세요',
    '방학엔 푹 쉬는 것도\n중요한 일정이에요',
    '계절학기 듣는\n청람인도 파이팅!',
    '따뜻한 이불 밖은\n위험한 계절이에요',
    '겨울방학, 나만의 속도로 채워가는 시간',
    '올겨울 목표\n하나씩 이뤄가는 중',
    '추운 겨울, 몸도 마음도 따뜻하게 챙겨요',
    '여유로운 방학, 하고 싶었던 일에 도전해봐요',
  ],
  'sunny_winter': [ // 겨울철 맑은 날 멘트
    '겨울 햇살이 맑은 날, 잠깐 환기해볼까요? ☀️',
    '공기는 차지만\n햇살만큼은 포근해요 ✨',
    '맑고 청명한 겨울 하늘, 기분 좋은 하루 되세요',
    '따뜻한 겨울 햇볕 아래\n잠시 쉬어가요',
  ],
  'thunderstorm': [ // 뇌우·번개 날씨 멘트
    '천둥 번개가 쳐요! 안전하게 실내에 머무르세요 ⛈️',
    '비바람과 번개가 거세요, 외출 시 각별히 조심하세요',
    '강내면에 뇌우가 지나가고 있어요. 안전 제일!',
  ],
  'drizzle': [ // 보슬비 날씨 멘트
    '강내면에\n잔잔한 보슬비가 내려요 🌦️',
    '촉촉한 보슬비, 가벼운 우산 챙기세요',
    '보슬비가 내리는 날, 따뜻한 음료 한 잔 어때요? ☕',
  ],
  'christmas': [ // 성탄절 (12/24~25)
    '메리 크리스마스! 따뜻하고 행복한 성탄절 보내세요 🎄',
    '포근한 크리스마스, 소중한 사람들과 함께해요 ✨',
  ],
  'year_end': [ // 연말 (12/31)
    '올 한 해도\n정말 수고 많으셨어요 ✨',
    '따뜻한 연말 보내고\n기분 좋게 한 해 마무리해요',
  ],
  'new_year': [ // 새해 첫날 (1/1)
    '새해 복 많이 받으세요! 올해도 청람인을 응원해요 🌅',
    '희망찬 새해의 시작, 원하는 일 모두 이루세요 ✨',
  ],
  'semester_start': [ // 개강일
    '개강 첫날이에요. 이번 학기도 잘 부탁해요 🌱',
    '새 학기 시작! 강의실 위치부터 확인해 봐요',
  ],
  'exam': [ // 중간·기말고사 기간
    '시험 기간이에요. 밥은 꼭 챙겨 먹어요 🍚',
    '한 과목씩, 차근차근 해봐요',
    '조금만 더 힘내요. 끝이 보여요!',
    '잠깐 쉬어 가는 것도\n시험 준비예요',
  ],
  'semester_end': [ // 종강일
    '종강이에요! 한 학기 정말 수고했어요 🎉',
    '드디어 종강! 오늘은 푹 쉬어요',
  ],
  'summer_vacation': [ // 여름방학(종강 다음 날 ~ 2학기 개강 전날)
    '시원하고 알찬\n여름방학 보내세요',
    '방학엔\n조금 늦게 일어나도 괜찮아요',
    '여름방학, 하고 싶었던 일 하나 골라봐요',
    '더운 날엔\n물 자주 마셔요 🧊',
  ],
};

/// 강수/강설 강도 단계 (Open-Meteo WMO weatherCode 기반)
enum WeatherPrecipIntensity { none, drizzle, light, moderate, heavy }

/// 강내면 실시간 날씨 데이터 모델
class KnueWeatherInfo {
  final double temp;
  final int weatherCode;
  final double windSpeed;

  const KnueWeatherInfo({
    required this.temp,
    required this.weatherCode,
    required this.windSpeed,
  });

  bool get isThunderstorm => weatherCode >= 95 && weatherCode <= 99;

  bool get isDrizzle => weatherCode >= 51 && weatherCode <= 57;

  bool get isHeavyRain =>
      weatherCode == 65 || weatherCode == 67 || weatherCode == 82 || isThunderstorm;

  bool get isHeavySnow => weatherCode == 75 || weatherCode == 86;

  bool get isBreezy => windSpeed >= 10.0 && windSpeed < 20.0;

  bool get isStrongWind => windSpeed >= 20.0;

  double get windFactor => ((windSpeed - 4.0) / 30.0).clamp(0.0, 1.0);

  WeatherPrecipIntensity get precipIntensity {
    if (isHeavyRain || isHeavySnow) return WeatherPrecipIntensity.heavy;
    if (weatherCode == 63 || weatherCode == 73 || weatherCode == 81) {
      return WeatherPrecipIntensity.moderate;
    }
    if (weatherCode == 61 ||
        weatherCode == 66 ||
        weatherCode == 71 ||
        weatherCode == 77 ||
        weatherCode == 80 ||
        weatherCode == 85) {
      return WeatherPrecipIntensity.light;
    }
    if (isDrizzle) return WeatherPrecipIntensity.drizzle;
    return WeatherPrecipIntensity.none;
  }

  bool get isRaining =>
      (weatherCode >= 51 && weatherCode <= 67) ||
      (weatherCode >= 80 && weatherCode <= 82) ||
      (weatherCode >= 95 && weatherCode <= 99);

  bool get isSnowing =>
      (weatherCode >= 71 && weatherCode <= 77) ||
      (weatherCode >= 85 && weatherCode <= 86);

  bool get isColdOrWindy => temp <= 8.0 || windSpeed >= 18.0;

  bool get isHot => temp >= 28.0;

  bool get isFoggyOrCloudy =>
      weatherCode == 45 || weatherCode == 48 || weatherCode == 3;

  bool get isSunny => weatherCode == 0 || weatherCode == 1;

  String get emoji {
    if (isSnowing) return '❄️';
    if (isRaining) return weatherCode >= 95 ? '⛈️' : '🌧️';
    if (weatherCode == 45 || weatherCode == 48) return '🌫️';
    if (weatherCode == 0) return '☀️';
    if (weatherCode <= 2) return '🌤️';
    if (weatherCode == 3) return '☁️';
    return '🌤️';
  }
}

/// 강내면(교원대) 실시간 날씨 데이터 가져오기 (Open-Meteo)
Future<KnueWeatherInfo?> fetchGangnaeWeather() async {
  try {
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast?latitude=36.6093&longitude=127.3585&current_weather=true&timezone=Asia%2FSeoul',
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 5));
    if (res.statusCode == 200) {
      final j = json.decode(res.body) as Map;
      final cw = j['current_weather'] as Map;
      return KnueWeatherInfo(
        temp: (cw['temperature'] as num).toDouble(),
        weatherCode: (cw['weathercode'] as num).toInt(),
        windSpeed: (cw['windspeed'] as num).toDouble(),
      );
    }
  } catch (e) {
    debugPrint('fetchGangnaeWeather 실패: $e');
  }
  return null;
}

/// Firestore `app_settings/home_greeting` 문서에서 홈 인사말을 읽는다. 순수 함수.
///
/// - `text`: 표시할 문구(비어 있으면 무시 → 기본 인사말 사용)
/// - `date`: 선택 필드 `"YYYY-MM-DD"`. 지정하면 해당 날짜 하루만 표시.
/// - `endDate`: 선택 필드 `"YYYY-MM-DD"`. 지정하면 해당 날짜(포함)까지만 표시되고
///   다음 날(예: 11/30)부터 자동으로 원래 시간대/날씨 인사말로 돌아간다.
String? parseRemoteHomeGreeting(Map<String, dynamic>? data, DateTime now) {
  final raw = data?['text'];
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  final today =
      '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  final dateStr = data?['date'];
  if (dateStr is String && dateStr.trim().isNotEmpty) {
    if (dateStr.trim() != today) return null;
  }
  final endStr = data?['endDate'];
  if (endStr is String && endStr.trim().isNotEmpty) {
    if (today.compareTo(endStr.trim()) > 0) return null;
  }
  return text;
}

/// 겨울방학 기간 여부 (매년 12월 10일 ~ 3월 1일, 3월 2일 개강 전까지).
bool isWinterVacation(DateTime now) =>
    (now.month == 12 && now.day >= 10) ||
    now.month == 1 ||
    now.month == 2 ||
    (now.month == 3 && now.day == 1);

/// 방학(겨울·여름)엔 안 어울리는 학기·등하교 문구.
const Set<String> _kVacationExcludedGreetings = {
  '오늘 1교시도\n파이팅이에요',
  '등굣길 발걸음 가볍게!',
  '캠퍼스에 부는\n싱그러운 바람',
  '청람광장 벤치에서\n커피 한 잔 어때요?',
  '오후 수업도 집중력 발휘!',
  '하굣길 발걸음\n조심히 가세요',
  '새벽 안개가 자욱해요. 등굣길 발걸음 조심해요',
  '환절기 건강 유의하시고\n따뜻한 하루 보내요',
};

/// [now]의 시간대, 요일, [weather] 날씨에 맞는 인사말 하나를 무작위로 고른다.
/// [phase]는 학사 시기 — 개강·종강 당일엔 그 문구만, 시험 기간엔 절반쯤 시험 문구가 나온다.
/// [random]을 주면 결과가 고정되므로 테스트에서 쓸 수 있다.
String pickGreeting(
  DateTime now, {
  KnueWeatherInfo? weather,
  AcademicPhase phase = AcademicPhase.none,
  Random? random,
}) {
  final rng = random ?? Random();

  // 성탄절 · 연말 · 새해 시즌 특별 인사말
  if (now.month == 12 && (now.day == 24 || now.day == 25)) {
    final pool = kGreetings['christmas']!;
    return pool[rng.nextInt(pool.length)];
  }
  if (now.month == 12 && now.day == 31) {
    final pool = kGreetings['year_end']!;
    return pool[rng.nextInt(pool.length)];
  }
  if (now.month == 1 && now.day == 1) {
    final pool = kGreetings['new_year']!;
    return pool[rng.nextInt(pool.length)];
  }

  // 개강·종강 당일과 시험 기간
  final phasePool = switch (phase) {
    AcademicPhase.semesterStart => kGreetings['semester_start']!,
    AcademicPhase.semesterEnd => kGreetings['semester_end']!,
    AcademicPhase.exam when rng.nextDouble() < 0.5 => kGreetings['exam']!,
    _ => null,
  };
  if (phasePool != null) return phasePool[rng.nextInt(phasePool.length)];

  final hour = now.hour;
  final weekday = now.weekday; // 1: 월, ..., 5: 금, 6: 토, 7: 일
  final winterVac = isWinterVacation(now);
  final summerVac = phase == AcademicPhase.summerVacation;
  final isWinter =
      now.month == 12 ||
      now.month == 1 ||
      now.month == 2 ||
      (now.month == 3 && now.day == 1);

  // 1. 강한 날씨 조건(뇌우, 보슬비, 비, 눈, 강풍, 한파 등)일 때 높은 확률로 날씨 멘트 직접 반환
  if (weather != null) {
    if (weather.isThunderstorm) {
      final storms = kGreetings['thunderstorm'] ?? [];
      if (storms.isNotEmpty && rng.nextDouble() < 0.7) {
        return storms[rng.nextInt(storms.length)];
      }
    } else if (weather.isDrizzle) {
      final drizzles = kGreetings['drizzle'] ?? [];
      if (drizzles.isNotEmpty && rng.nextDouble() < 0.55) {
        return drizzles[rng.nextInt(drizzles.length)];
      }
    } else if (weather.isRaining) {
      final rains = kGreetings['rain'] ?? [];
      if (rains.isNotEmpty && rng.nextDouble() < 0.6) {
        return rains[rng.nextInt(rains.length)];
      }
    } else if (weather.isSnowing) {
      final snows = kGreetings['snow'] ?? [];
      if (snows.isNotEmpty && rng.nextDouble() < 0.6) {
        return snows[rng.nextInt(snows.length)];
      }
    } else if (weather.isColdOrWindy && hour >= 6 && hour <= 23) {
      final colds = (kGreetings['wind_cold'] ?? [])
          .where(
            (s) =>
                !isWinter || s != '환절기 건강 유의하시고\n따뜻한 하루 보내요',
          )
          .toList();
      if (colds.isNotEmpty && rng.nextDouble() < 0.45) {
        return colds[rng.nextInt(colds.length)];
      }
    } else if (weather.isHot && hour >= 11 && hour <= 18) {
      final hots = kGreetings['hot'] ?? [];
      if (hots.isNotEmpty && rng.nextDouble() < 0.45) {
        return hots[rng.nextInt(hots.length)];
      }
    }
  }

  final List<String> candidates = [];

  // 2. 시간대별 기본 멘트 풀 추가 (방학 중엔 학기·등하교 전용 문구 제외)
  final String slot;
  if (hour < 5) {
    slot = 'dawn';
  } else if (hour < 11) {
    slot = 'morning';
  } else if (hour < 14) {
    slot = 'lunch';
  } else if (hour < 18) {
    slot = 'afternoon';
  } else if (hour < 22) {
    slot = 'evening';
  } else {
    slot = 'night';
  }
  final slotPool = kGreetings[slot] ?? [];
  if (winterVac || summerVac) {
    candidates.addAll(
      slotPool.where((s) => !_kVacationExcludedGreetings.contains(s)),
    );
  } else {
    candidates.addAll(slotPool);
  }

  // 3. 요일별·겨울방학 특별 멘트 풀 가중치 추가
  if (weekday == DateTime.monday && hour >= 6 && hour <= 18) {
    candidates.addAll(kGreetings['monday'] ?? []);
  } else if (weekday == DateTime.friday && hour >= 10 && hour <= 22) {
    candidates.addAll(kGreetings['friday'] ?? []);
  } else if ((weekday == DateTime.saturday || weekday == DateTime.sunday) &&
      hour >= 8 &&
      hour <= 22) {
    candidates.addAll(kGreetings['weekend'] ?? []);
  }
  if (winterVac && hour >= 7 && hour <= 23) {
    candidates.addAll(kGreetings['winter_vacation'] ?? []);
  }
  if (summerVac && hour >= 7 && hour <= 23) {
    candidates.addAll(kGreetings['summer_vacation'] ?? []);
  }

  // 4. 온화한 날씨(맑음, 흐림) 멘트 믹스
  if (weather != null && hour >= 7 && hour <= 19) {
    if (weather.isSunny) {
      candidates.addAll(
        isWinter
            ? (kGreetings['sunny_winter'] ?? [])
            : (kGreetings['sunny'] ?? []),
      );
    } else if (weather.isFoggyOrCloudy) {
      final cloudyPool = kGreetings['cloudy_fog'] ?? [];
      if (winterVac || summerVac || hour >= 10) {
        candidates.addAll(
          cloudyPool.where(
            (s) => s != '새벽 안개가 자욱해요. 등굣길 발걸음 조심해요',
          ),
        );
      } else {
        candidates.addAll(cloudyPool);
      }
    }
  }

  return candidates[rng.nextInt(candidates.length)];
}

// [2] 유틸리티
bool isSameDate(DateTime dt1, DateTime dt2) =>
    dt1.year == dt2.year && dt1.month == dt2.month && dt1.day == dt2.day;

List<String> asStringList(dynamic data) {
  if (data is List) return data.map((e) => e.toString()).toList();
  return [];
}

/// 식당(source)별 실제 운영 시간. 사도교육원 식당(a)은 [MealType.timeRange]와 같지만,
/// 교직원 식당(b)은 시간이 다르고 조식을 운영하지 않는다 — _isRatingAllowed/_getTimeRangeText
/// (meal_screen.dart)와 같은 값으로 맞춰뒀다.
String? mealTimeRangeFor(MealType type, MealSource source) {
  if (source == MealSource.a) return type.timeRange;
  switch (type) {
    case MealType.breakfast:
      return null; // 교직원 식당 조식 미운영
    case MealType.lunch:
      return "11:00 ~ 14:00";
    case MealType.dinner:
      return "17:00 ~ 18:30";
  }
}

/// 지금이 [type](이 식당 기준) 운영 종료 10분 전부터 종료 시각까지인지.
/// 순수 함수 — 테스트 대상. meal_reminder.dart의 "식사하셨나요?" 팝업이
/// 언제 뜰지 판단하는 데 쓴다.
bool isMealEndingSoon(MealType type, MealSource source, DateTime now) {
  final range = mealTimeRangeFor(type, source);
  if (range == null) return false; // 이 식당은 이 끼니를 운영 안 함
  final endStr = range.split("~")[1].trim().split(":");
  final end = DateTime(
    now.year,
    now.month,
    now.day,
    int.parse(endStr[0]),
    int.parse(endStr[1]),
  );
  final tenMinBefore = end.subtract(const Duration(minutes: 10));
  return !now.isBefore(tenMinBefore) && !now.isAfter(end);
}

/// 지금 곧 끝나가는 끼니 하나(있으면). 아침/점심/저녁 사이 간격이 넉넉해
/// 두 끼가 동시에 "곧 끝남" 구간에 걸칠 일은 없다.
MealType? mealEndingSoonNow(MealSource source, DateTime now) {
  for (final type in MealType.values) {
    if (isMealEndingSoon(type, source, now)) return type;
  }
  return null;
}

/// 홈 위젯이 지금 보여줄 끼니.
///
/// 규칙: **지금 파는 끼니 → 오늘 남은 다음 끼니 → 내일 첫 끼니** 순.
///
/// 예전에는 위젯이 시간대를 따로 하드코딩했는데([_updateWidgetDataInternal]),
/// 그 값이 [mealTimeRangeFor]와 어긋나 있었다. 학생회관 저녁은 18:30까지인데
/// 위젯은 18시에 이미 "내일 점심"으로 넘어가서, **아직 파는 저녁을 숨겼다.**
/// 이제 운영 시간 한 곳에서만 끼니를 정한다.
///
/// 순수 함수 — 테스트 대상.
({MealType type, bool isTomorrow}) widgetMealSlot(
  MealSource source,
  DateTime now,
) {
  DateTime? endOf(MealType t) {
    final range = mealTimeRangeFor(t, source);
    if (range == null) return null;
    final parts = range.split("~")[1].trim().split(":");
    return DateTime(
      now.year,
      now.month,
      now.day,
      int.parse(parts[0]),
      int.parse(parts[1]),
    );
  }

  // 그 식당이 운영하는 끼니만, 이른 순서대로 본다.
  final served = MealType.values
      .where((t) => mealTimeRangeFor(t, source) != null)
      .toList();

  for (final t in served) {
    final end = endOf(t);
    // 아직 안 끝난 끼니를 만나면 그게 지금 보여줄 끼니다.
    // (시작 전이어도 "다음 끼니"로 미리 보여주는 게 맞다)
    if (end != null && !now.isAfter(end)) {
      return (type: t, isTomorrow: false);
    }
  }
  // 오늘 치를 다 지났으면 내일 첫 끼니.
  return (type: served.first, isTomorrow: true);
}

/// 식단 탭을 열었을 때(또는 식당을 바꿨을 때) 고를 끼니. [widgetMealSlot]과 같은
/// 규칙이다 — 다만 오늘 끼니가 다 끝났으면 내일로 넘기지 않고 오늘 마지막 끼니를
/// 고른다(식단 탭은 오늘 날짜를 연다). 순수 함수 — 테스트 대상.
///
/// 예전엔 식단 탭이 9시·14시로 따로 정해서, 조식이 없는 교직원 식당을 9시 전에
/// 열면 "아침"이 골라졌고 기숙사 점심이 13:30에 끝나도 14시까지 "점심"이었다.
MealType mealTabDefaultType(MealSource source, DateTime now) {
  final slot = widgetMealSlot(source, now);
  if (!slot.isTomorrow) return slot.type;
  return MealType.values.lastWhere((t) => mealTimeRangeFor(t, source) != null);
}

/// "11:30 ~ 13:30" 같은 문자열을 [day]의 실제 시작·종료 시각으로 푼다.
/// 그 식당이 그 끼니를 운영하지 않으면 null. 순수 함수(테스트 대상).
///
/// 운영 시간을 쓰는 곳마다 문자열을 따로 쪼개다 보니 값이 어긋난 적이 있다
/// ([widgetMealSlot] 주석 참고). 쪼개는 일은 여기서만 한다.
({DateTime start, DateTime end})? mealServiceWindow(
  MealType type,
  MealSource source,
  DateTime day,
) {
  final range = mealTimeRangeFor(type, source);
  if (range == null) return null;
  final times = range.split("~");
  final startStr = times[0].trim().split(":");
  final endStr = times[1].trim().split(":");
  return (
    start: DateTime(
      day.year,
      day.month,
      day.day,
      int.parse(startStr[0]),
      int.parse(startStr[1]),
    ),
    end: DateTime(
      day.year,
      day.month,
      day.day,
      int.parse(endStr[0]),
      int.parse(endStr[1]),
    ),
  );
}

/// 배식이 끝난 뒤에도 별점을 받아주는 시간.
///
/// 먹고 나와서 남기는 사람이 대부분이라 종료 시각에 딱 맞춰 닫으면 거의 다
/// 놓친다. 종료 10분 전에 뜨는 "식사하셨나요?" 팝업([isMealEndingSoon])을
/// 보고 뒤늦게 누르는 경로도 이 여유 안에 들어와야 한다.
const Duration kRatingGracePeriod = Duration(minutes: 30);

/// 별점을 **새로** 남길 수 있는 시간인지. 순수 함수(테스트 대상).
///
/// 마감된 뒤에도 **결과는 볼 수 있다** — 닫히는 건 새 등록뿐이고, 별점
/// 팝업은 읽기 전용으로 열린다(meal_screen.dart의 `_showRatingDialog`).
bool isRatingOpen(
  MealType type,
  MealSource source,
  DateTime now,
  DateTime targetDate,
) {
  if (!isSameDate(now, targetDate)) return false;
  final window = mealServiceWindow(type, source, now);
  if (window == null) return false; // 이 식당은 이 끼니를 운영 안 함
  final closesAt = window.end.add(kRatingGracePeriod);
  return !now.isBefore(window.start) && !now.isAfter(closesAt);
}

ServeStatus statusFor(
  MealType type,
  DateTime now,
  DateTime targetDate, {
  MealSource source = MealSource.a,
}) {
  if (!isSameDate(now, targetDate)) return ServeStatus.notToday;
  final window = mealServiceWindow(type, source, now);
  if (window == null) return ServeStatus.closed;

  if (now.isBefore(window.start)) return ServeStatus.waiting;
  if (now.isAfter(window.end)) return ServeStatus.closed;
  return ServeStatus.open;
}

Future<void> shareMenu(
  BuildContext context,
  DateTime date,
  MealSource source,
  MealType type,
  List<String>? items, {
  String? calories,
}) async {
  // 예전엔 여기서 그냥 return했다. 메뉴가 없는 날 공유를 누르면 **아무 일도
  // 일어나지 않아** 기능이 고장 난 것처럼 보였다.
  if (items == null || items.isEmpty) {
    showToast(context, "공유할 메뉴가 없어요");
    return;
  }

  final sourceLabel = source.shortLabel;
  final dateStr = "${date.month}/${date.day}";
  final menuList = items.map((e) => "· $e").join("\n");

  String shareText = "[$dateStr ${type.label} | $sourceLabel]\n$menuList";

  if (calories != null && calories.isNotEmpty) {
    shareText += "\n\n⚡ 예상: $calories";
  }

  // 아이패드·맥은 공유 시트가 **팝오버**라 어디서 튀어나올지 알려줘야 한다.
  // 안 주면 시트가 엉뚱한 자리에 뜨거나 아예 안 뜬다(다른 기기는 무시한다).
  // context를 받아 놓고 여태 쓰지 않던 자리가 여기다.
  final box = context.findRenderObject() as RenderBox?;
  final origin = (box != null && box.hasSize)
      ? box.localToGlobal(Offset.zero) & box.size
      : null;

  try {
    await SharePlus.instance.share(
      ShareParams(text: shareText.trim(), sharePositionOrigin: origin),
    );
  } catch (e) {
    // 공유 앱이 없거나 시트를 못 띄우는 기기가 있다. 조용히 삼키면
    // 사용자는 버튼이 고장 났다고 여긴다.
    debugPrint('shareMenu 실패: $e');
    if (context.mounted) showToast(context, "공유할 수 없어요");
  }
}

/// 설정 화면에 보여줄 앱 버전. [loadAppVersion]이 채운다.
///
/// 예전엔 설정 화면 두 곳에 "5.8.0"이 손으로 박혀 있었다. pubspec은 1.6.1인데
/// 화면은 5.8.0을 보여줬고, 릴리스마다 어긋남이 커지기만 했다. 이제 빌드된
/// 값을 그대로 읽는다.
final ValueNotifier<String> appVersionLabel = ValueNotifier<String>('');

/// 앱 시작 시 한 번. 실패해도 라벨이 빈 문자열로 남을 뿐 화면은 멀쩡하다.
Future<void> loadAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    appVersionLabel.value = info.buildNumber.isEmpty
        ? info.version
        : '${info.version} (${info.buildNumber})';
  } catch (e) {
    debugPrint('loadAppVersion 실패: $e');
  }
}

void showToast(BuildContext context, String msg) {
  showToastOn(ScaffoldMessenger.of(context), msg);
}

/// 화면을 닫으면서 토스트를 띄울 때 쓴다.
///
/// [showToast]는 `ScaffoldMessenger.of(context)`를 그 자리에서 부르는데,
/// `Navigator.pop` 뒤의 context는 이미 트리에서 떨어져 있어서 그때 부르면
/// "deactivated widget's ancestor" 예외가 난다. pop **전에** messenger를
/// 잡아 두었다가 이 함수에 넘기면 된다 — messenger는 닫히는 화면이 아니라
/// 그 위쪽에 살아 있으므로 토스트가 그대로 보인다.
void showToastOn(ScaffoldMessengerState messenger, String msg) {
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(msg, textAlign: TextAlign.center),
      duration: const Duration(seconds: 1),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      backgroundColor: Colors.grey.withValues(alpha: 0.9),
    ),
  );
}

OverlayEntry? _overlayToast;

/// 바텀시트가 열려 있어도 보이는 토스트.
///
/// [showToast]의 SnackBar는 화면 Scaffold에 그려져서, 모달 바텀시트가 열려
/// 있으면 **시트 아래에 깔려 안 보인다**(눌림도 닿지 않는 것을 테스트로
/// 확인했다). 자취방 상세·제보·비교 창처럼 시트 안에서 알릴 때는 이걸 쓴다.
/// 앱 맨 위 오버레이에 올리므로, 창을 닫는 중에 불러도 그대로 보인다 —
/// 닫기 전에 [overlayOf]로 잡아 두었다가 [showOverlayToastOn]에 넘기면 된다.
void showOverlayToast(BuildContext context, String msg) {
  final overlay = overlayOf(context);
  if (overlay != null) showOverlayToastOn(overlay, msg);
}

OverlayState? overlayOf(BuildContext context) =>
    Overlay.maybeOf(context, rootOverlay: true);

void showOverlayToastOn(OverlayState overlay, String msg) {
  _overlayToast?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) {
      final mq = MediaQuery.of(ctx);
      return Positioned(
        left: 24,
        right: 24,
        bottom: mq.viewInsets.bottom + mq.padding.bottom + 28,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  msg,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  _overlayToast = entry;
  overlay.insert(entry);
  Timer(const Duration(milliseconds: 1800), () {
    if (entry.mounted) entry.remove();
    if (identical(_overlayToast, entry)) _overlayToast = null;
  });
}

// [3] API 및 위젯 로직
/// 위젯이 받아와야 할 날짜.
///
/// ⚠️ 반드시 [widgetMealSlot]과 같은 판단을 써야 한다. 예전엔 여기서 시간을
/// 따로 하드코딩해서, 학생회관 18:00~18:30에는 "오늘 저녁" 라벨을 붙여 놓고
/// **내일 메뉴를 받아오는** 어긋남이 생길 수 있었다.
DateTime getWidgetTargetDate(MealSource source) =>
    getWidgetTargetDateAt(source, DateTime.now());

/// [getWidgetTargetDate]의 시각 주입형. "라벨과 받아올 날짜가 항상 같은
/// 하루를 가리키는지"를 테스트로 고정하기 위해 따로 뺐다.
DateTime getWidgetTargetDateAt(MealSource source, DateTime now) {
  final slot = widgetMealSlot(source, now);
  return slot.isTomorrow ? now.add(const Duration(days: 1)) : now;
}

/// KNUE 식당 HTML 스크래퍼
/// 주간 캘린더 테이블에서 요청된 날짜의 조식/중식/석식 메뉴를 추출
/// 식단 로컬 캐시. 공지·동아리와 같은 "캐시 먼저, 갱신은 뒤에서" 방식.
///
/// 예전에는 매번 Firestore(최대 3초) → HTML 스크래핑 순서로 네트워크를 두 번
/// 타서, 홈 화면이 7초 가까이 스피너만 보여줬다. 이제 두 번째 실행부터는
/// 저장해둔 값으로 즉시 그리고 갱신은 뒤에서 한다.
class MealCache {
  /// 백그라운드 갱신이 끝나면 값이 바뀐다. 화면은 이걸 구독해 다시 그린다.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static final Map<String, Map<String, dynamic>> _mem = {};

  static String _key(DateTime date, MealSource source) =>
      'mealCache_${date.year}-${date.month}-${date.day}_${source.name}';

  /// 메모리 캐시에서 동기적으로 즉시 꺼낸다(위젯 빌드 첫 프레임 스켈레톤 방지).
  static Map<String, dynamic>? peek(DateTime date, MealSource source) =>
      _mem[_key(date, source)];

  @visibleForTesting
  static void clearMemory() => _mem.clear();

  static Future<Map<String, dynamic>?> load(
      DateTime date, MealSource source) async {
    final key = _key(date, source);
    // 지난 식단은 바뀌지 않으므로 넉넉히 잡는다. 오래된 값이라도
    // 빈 화면보다는 낫고, 어차피 뒤에서 갱신된다.
    final raw = await JsonCache.load(key, maxAge: const Duration(days: 7));
    if (raw is Map<String, dynamic>) {
      // 깨진 글자가 섞인 채 저장된 예전 값도 읽을 때 정리한다(cleanMealData).
      final clean = cleanMealData(raw);
      _mem[key] = clean;
      return clean;
    }
    _mem.remove(key);
    return null;
  }

  static Future<void> save(
      DateTime date, MealSource source, Map<String, dynamic> data) async {
    final key = _key(date, source);
    _mem[key] = data;
    // 내용이 그대로면 revision을 올리지 않는다 — 올리면 화면이 다시 로드하고,
    // 그게 또 갱신을 부르는 무한 루프가 된다.
    if (await JsonCache.save(key, data)) {
      revision.value++;
      unawaited(pushMealWidgetWeek()); // 위젯이 스스로 끼니를 넘기게 한 주치를 넣는다
    }
  }

  /// 한 주치를 한꺼번에 저장한다. 하나라도 바뀌었으면 revision은 **한 번만**
  /// 올린다 — 날마다 올리면 화면이 일곱 번 다시 로드한다.
  static Future<void> saveWeek(
    MealSource source,
    Map<DateTime, Map<String, dynamic>> byDate,
  ) async {
    var changed = false;
    for (final e in byDate.entries) {
      final key = _key(e.key, source);
      _mem[key] = e.value;
      if (await JsonCache.save(key, e.value)) changed = true;
    }
    if (changed) {
      revision.value++;
      unawaited(pushMealWidgetWeek());
    }
  }
}

/// 같은 주·식당의 식단을 한 기기가 학교에서 다시 받는 최소 간격.
/// 너무 길면 늦게 올라온 메뉴가 그만큼 늦게 뜬다(다른 기기가 먼저 받아
/// 공용 캐시에 올리면 그 전에 뜬다). 학교는 "정보 없음"도 캐시하되 갱신
/// 주기는 유지해 달라고 했다(2026-10-02) — 그래서 없애지 않고 1시간으로 둔다.
const Duration kMealSchoolGap = Duration(hours: 1);

/// 식단 API의 식당 값(meal_api.dart). a = 사도교육원식당, b = 교직원식당.
String dietSiteSeOf(MealSource source) => source == MealSource.a ? 'one' : 'cafe';

/// 지난 날짜의 식단은 더 바뀌지 않는다. 순수 함수 — 테스트 대상.
bool isPastMealDate(DateTime date, DateTime now) =>
    DateTime(date.year, date.month, date.day)
        .isBefore(DateTime(now.year, now.month, now.day));

/// 받아 둔 식단에 메뉴가 하나라도 있는지. 순수 함수 — 테스트 대상.
bool mealHasMenu(Map<String, dynamic>? cached) {
  final meals = cached?['meals'];
  return meals is Map && meals.values.any((l) => l is List && l.isNotEmpty);
}

/// 받아 둔 식단을 다시 확인할 필요가 없는지. 순수 함수 — 테스트 대상.
///
/// 지난 날짜이고 **메뉴가 들어 있을 때만** 건너뛴다. 비어 있는 지난 날짜는
/// 다시 확인한다 — 메뉴가 올라오기 전에 미리 열어 봐서 빈 값이 저장된 날이
/// 지나고 나서도 계속 비어 보이면 안 된다(예전에도 다시 확인했다).
bool mealCacheIsFinal(Map<String, dynamic>? cached, DateTime date, DateTime now) =>
    isPastMealDate(date, now) && mealHasMenu(cached);

/// 식단 요청 결과. [failed]는 네트워크에서 못 받았고 받아 둔 것도 없었다는 뜻이다
/// (메뉴가 원래 없는 날과 구별한다). 전역 상태가 아니라 요청마다 따로 들고 다닌다.
class MealFetch {
  final dynamic data;
  final bool failed;
  const MealFetch(this.data, {this.failed = false});
}

const String kMealOfflineMessage = '식단을 불러오지 못했어요.\n인터넷 연결을 확인하고 다시 시도해 주세요.';

/// 식단 한 날 가져오기. 화면은 [MealFetch.failed]로 "연결 실패"를 따로 보여 준다.
Future<MealFetch> fetchMealResult(
  DateTime date,
  MealSource source, {
  bool forceRefresh = false,
}) async {
  if (!forceRefresh) {
    final cached = await MealCache.load(date, source);
    if (cached != null) {
      // 메뉴가 있는 지난 날짜는 받아 둔 것을 그대로 쓴다 — 다시 물어도 같은 답이다.
      if (mealCacheIsFinal(cached, date, DateTime.now())) return MealFetch(cached);
      final key = MealCache._key(date, source);
      if (!mealHasMenu(cached)) {
        // 빈 값이 캐시에 남아 있을 땐 2초 대기(warmupDelay) 없이 바로 백그라운드 확인.
        if (RefreshThrottle.shouldRefresh(key)) {
          unawaited(
            _fetchMealFromNetwork(date, source).catchError((Object e) {
              debugPrint('배경 식단 갱신 실패($key): $e');
              return MealFetch(_emptyMeals(), failed: true);
            }),
          );
        }
      } else {
        // 캐시를 즉시 돌려주고 갱신은 await 없이 뒤에서 — 화면이 안 기다린다.
        // throttle이 없으면 갱신→재로드→갱신으로 계속 네트워크를 두드린다.
        RefreshThrottle.deferred(
          key,
          () => _fetchMealFromNetwork(date, source),
        );
      }
      return MealFetch(cached);
    }
  }
  return _fetchMealFromNetwork(date, source);
}

/// 식단 한 날 가져오기(값만). 실패 구분이 필요 없는 곳(홈 위젯 등)이 쓴다.
Future<dynamic> fetchMealApi(
  DateTime date,
  MealSource source, {
  bool forceRefresh = false,
}) async =>
    (await fetchMealResult(date, source, forceRefresh: forceRefresh)).data;

/// 같은 주·식당을 동시에 두 화면이 물으면 학교에는 한 번만 간다(식단 탭과 월간 표가 함께 연다).
final Map<String, Future<DietWeek?>> _weekInFlight = {};

Future<DietWeek?> _sharedWeekFetch(String siteSe, DateTime date, String key) =>
    _weekInFlight.putIfAbsent(
      key,
      // 블록 본문으로 쓴다: remove()는 방금 만든 이 Future를 돌려주는데, 화살표로 쓰면
      // whenComplete가 자기 자신을 기다려 영원히 끝나지 않는다.
      () => fetchDietWeek(siteSe, date).whenComplete(() {
        _weekInFlight.remove(key);
      }),
    );

Future<MealFetch> _fetchMealFromNetwork(DateTime date, MealSource source) async {
  try {
    // 1. 파이어베이스에서 먼저 확인.
    //    로컬 캐시가 앞단에 생겨서 여기까지 오는 건 "처음 보는 날짜"뿐이다.
    //    실패(권한 오류 등) 시 오래 매달리지 않도록 1.5초로 줄였다.
    //    규칙 미배포 등으로 이미 실패한 적이 있으면 아예 건너뛴다.
    // 공용 문서는 한 번 쓰이면 굳으므로(깨진 글자가 섞인 채 올라간 것도) 읽을 때 정리한다.
    final fromFirestore = FirestoreHealth.isAvailable
        ? await FirebaseSyncService.getMealFromFirestore(date, source)
            .timeout(const Duration(milliseconds: 1500), onTimeout: () {
            FirestoreHealth.reportFailure();
            return null;
          })
        : null;

    final cachedMeal = fromFirestore == null ? null : cleanMealData(fromFirestore);
    if (cachedMeal != null) {
      FirestoreHealth.reportSuccess();
      // Firestore 문서에는 lastUpdated(Timestamp)처럼 JSON으로 못 바꾸는 값이
      // 섞여 있다. 통째로 캐시에 넣으면 jsonEncode가 터지므로 메뉴만 남긴다.
      MealCache.save(date, source, {'meals': cachedMeal['meals']});
      unawaited(fillUpcomingMeals(source));
      if (_isWidgetMeal(date, source)) {
        // 위젯 업데이트는 비동기로 진행하고 데이터를 즉시 반환
        _updateWidgetDataInternal(cachedMeal, source, date);
      }
      return MealFetch(cachedMeal);
    }

    // 2. 학교 식단 API(meal_api.dart). 한 번에 그 주 월~일 7일치가 온다.
    //    같은 주·식당은 기기당 [kMealSchoolGap]에 한 번만 학교에 간다.
    //    메뉴가 없는 날(주말·방학)은 공용 캐시에 올리지 않아서, 이게 없으면
    //    그런 날엔 열 때마다(위젯은 15분마다) 학교에 다시 물었다.
    //    처음 보는 날짜(기기 캐시 없음)는 기다리게 할 수 없으니 그대로 받는다.
    final siteSe = dietSiteSeOf(source);
    final monday = dietMondayOf(date);
    final local = await MealCache.load(date, source);
    final allowed = await PersistentThrottle.tryAcquire(
      'meal_school',
      '${source.name}_${dietYmd(monday)}',
      kMealSchoolGap,
    );
    if (!allowed && local != null) return MealFetch(local);

    final week = await _sharedWeekFetch(siteSe, date, '${source.name}_${dietYmd(monday)}');
    if (week != null) {
      // 3. 7일을 한꺼번에 저장한다. 예전엔 날짜마다 따로 캐시해서, 같은 주의
      //    다른 날을 열 때마다 같은 페이지(약 215KB)를 또 받았다.
      //    결과가 비어 있어도 저장한다 — "이 날은 급식이 없다"도 정답이다.
      final byDate = <DateTime, Map<String, dynamic>>{
        for (var i = 0; i < 7; i++)
          monday.add(Duration(days: i)): {
            'meals': week.mealsOn(monday.add(Duration(days: i))),
          },
      };
      await MealCache.saveWeek(source, byDate);
      // 공용 Firestore에는 실제 메뉴가 있는 날만 올린다(빈 값으로 덮지 않게).
      // 한 기기가 받은 한 주가 다른 기기들의 7일을 채운다.
      FirebaseSyncService.saveMealWeekToFirestore(source, byDate); // await 없이

      final result = <String, dynamic>{'meals': week.mealsOn(date)};
      if (_isWidgetMeal(date, source)) {
        _updateWidgetDataInternal(result, source, date);
      }
      return MealFetch(result);
    }
    // 받지 못했으면 받아 둔 것이라도 보여 준다.
    if (local != null) return MealFetch(local);
  } catch (e) {
    debugPrint('fetchMealApi error: $e');
  }
  return MealFetch(_emptyMeals(), failed: true);
}

/// 알림과 위젯이 미리 갖고 있어야 하는 날: 오늘부터 내일이 든 주의 일요일까지(일요일엔 다음 주까지).
/// 순수 함수 — 테스트 대상.
List<DateTime> mealFillDays(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final monday = dietMondayOf(today.add(const Duration(days: 1)));
  return [
    for (var d = today; d.difference(monday).inDays < 7; d = d.add(const Duration(days: 1))) d,
  ];
}

final Map<MealSource, Future<void>> _fillInFlight = {};

/// 아직 안 받은 [mealFillDays]를 공용 문서에서 채운다. 학교에는 묻지 않는다.
///
/// 학교에서 받으면 한 주가 들어오지만 공용 문서는 하루씩이라, 오늘 것만 받아 둔 기기는
/// 내일 식단 알림이 울리지 않고 위젯도 다음 끼니로 못 넘어갔다.
/// 이미 채우는 중이면 그것을 기다린다.
Future<void> fillUpcomingMeals(
  MealSource source, {
  DateTime? now,
  Future<Map<String, dynamic>?> Function(DateTime, MealSource) read =
      FirebaseSyncService.getMealFromFirestore,
}) => _fillInFlight.putIfAbsent(
  source,
  () => _fillUpcomingMeals(source, now ?? DateTime.now(), read).whenComplete(() {
    _fillInFlight.remove(source);
  }),
);

Future<void> _fillUpcomingMeals(
  MealSource source,
  DateTime now,
  Future<Map<String, dynamic>?> Function(DateTime, MealSource) read,
) async {
  try {
    final missing = [
      for (final d in mealFillDays(now))
        // 교직원식당은 주말에 쉰다.
        if ((source != MealSource.b || d.weekday <= DateTime.friday) &&
            await MealCache.load(d, source) == null)
          d,
    ];
    if (missing.isEmpty || !FirestoreHealth.isAvailable) return;
    // 메뉴가 없는 날은 공용 문서가 없어 늘 빈다. 켤 때마다 다시 읽으면 하루 읽기 한도를 먹는다.
    if (!await PersistentThrottle.tryAcquire(
      'meal_fill',
      source.name,
      const Duration(hours: 6),
    )) {
      return;
    }
    // 백그라운드 작업은 시간이 짧다(아이폰 30초). 느린 통신에 다 쓰지 않는다.
    final docs = await Future.wait(
      missing.map((d) => read(d, source)),
    ).timeout(const Duration(seconds: 5));
    await MealCache.saveWeek(source, {
      for (final (i, d) in missing.indexed)
        if (docs[i] case final doc?) d: {'meals': cleanMealData(doc)['meals']},
    });
  } catch (e) {
    debugPrint('fillUpcomingMeals 실패: $e');
  }
}

/// 주간 표에서 다시 물어볼 날: 안 받은 날, 그리고 받았지만 메뉴가 없던 오늘 이후 평일
/// (학교가 올리기 전에 받으면 빈 채로 저장된다). 순수 함수 — 테스트 대상.
List<DateTime> mealWeekMissingDays(
  Iterable<DateTime> dates,
  Map<DateTime, Map<String, dynamic>> byDate,
  DateTime now,
) => [
  for (final d in dates)
    if (!byDate.containsKey(d) ||
        (!mealHasMenu(byDate[d]) &&
            d.weekday <= DateTime.friday &&
            !isPastMealDate(d, now)))
      d,
];

/// 한 주(월~일) 식단을 캐시·Firestore·학교 API 순으로 채운다.
/// 기존처럼 월요일 1일만 Firestore에서 히트하고 화~일이 비는 구멍을 막는다.
Future<MealFetch> fetchMealWeekResult(
  MealSource source,
  DateTime weekDate, {
  bool forceRefresh = false,
}) async {
  final monday = dietMondayOf(weekDate);
  final dates = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
  final operatingDates =
      source == MealSource.b ? dates.take(5).toList() : dates;
  final byDate = <DateTime, Map<String, dynamic>>{};
  var failed = false;

  try {
    if (!forceRefresh) {
      final cachedList = await Future.wait(
        dates.map((d) => MealCache.load(d, source)),
      );
      for (var i = 0; i < dates.length; i++) {
        final c = cachedList[i];
        if (c != null) byDate[dates[i]] = c;
      }
    }

    final now = DateTime.now();
    final missingOp = mealWeekMissingDays(operatingDates, byDate, now);

    if (missingOp.isNotEmpty || forceRefresh) {
      final fsTargets = forceRefresh ? operatingDates : missingOp;
      final fsHits = <DateTime, Map<String, dynamic>>{};
      if (FirestoreHealth.isAvailable && fsTargets.isNotEmpty) {
        try {
          final results = await Future.wait(
            fsTargets.map(
              (d) => FirebaseSyncService.getMealFromFirestore(d, source),
            ),
          ).timeout(const Duration(milliseconds: 1500));
          for (var i = 0; i < fsTargets.length; i++) {
            final data = results[i];
            if (data != null) {
              fsHits[fsTargets[i]] = {'meals': data['meals']};
            }
          }
          if (fsHits.isNotEmpty) {
            FirestoreHealth.reportSuccess();
            byDate.addAll(fsHits);
            await MealCache.saveWeek(source, fsHits);
          }
        } on TimeoutException {
          FirestoreHealth.reportFailure();
        } catch (e) {
          debugPrint('fetchMealWeekResult firestore error: $e');
        }
      }

      final stillMissing = mealWeekMissingDays(operatingDates, byDate, now);

      if (stillMissing.isNotEmpty || (forceRefresh && fsHits.isEmpty)) {
        final weekKey = '${source.name}_${dietYmd(monday)}';
        final allowed = await PersistentThrottle.tryAcquire(
          'meal_school',
          weekKey,
          kMealSchoolGap,
        );
        if (allowed || byDate.isEmpty) {
          final week = await _sharedWeekFetch(
            dietSiteSeOf(source),
            monday,
            weekKey,
          );
          if (week != null) {
            final weekByDate = <DateTime, Map<String, dynamic>>{
              for (final d in dates) d: {'meals': week.mealsOn(d)},
            };
            await MealCache.saveWeek(source, weekByDate);
            unawaited(
              FirebaseSyncService.saveMealWeekToFirestore(source, weekByDate),
            );
            byDate.addAll(weekByDate);
          } else if (byDate.isEmpty) {
            failed = true;
          }
        }
      }
    }
  } catch (e) {
    debugPrint('fetchMealWeekResult error: $e');
    if (byDate.isEmpty) failed = true;
  }

  return MealFetch(byDate, failed: failed);
}

/// 받아 온 식단이 위젯이 보여 줄 식단(위젯 설정의 식당 · 위젯 끼니의 날)인지.
/// 예전엔 식당을 안 봐서, 식단 탭에서 다른 식당을 열면 위젯이 그 식당으로 바뀌었다.
bool _isWidgetMeal(DateTime date, MealSource source) =>
    source == widgetSource.value &&
    DateUtils.isSameDay(date, getWidgetTargetDate(source));

/// 받아 둔 것에 메뉴가 없으면 새로 받을 때까지 기다린다. 백그라운드 작업이 쓴다 —
/// 안 기다리면 작업이 먼저 끝나, 늦게 올라온 메뉴의 알림이 예약되지 않는다.
Future<dynamic> fetchMealAndWait(DateTime date, MealSource source) async =>
    fetchMealApi(
      date,
      source,
      forceRefresh: !mealHasMenu(await MealCache.load(date, source)),
    );

/// 홈 위젯 식단을 지금 다시 채운다. 메뉴가 있으면 true.
///
/// [fetchMealApi]는 네트워크로 받았을 때만 위젯을 고친다 — 캐시가 있으면 캐시만
/// 돌려주고 끝이라, "위젯 데이터 즉시 업데이트"·위젯 설정 변경이 위젯을 안
/// 고쳤다(설정 변경은 먼저 넣은 "불러오는 중..."이 그대로 남았다). 그리고 저녁
/// 이후엔 위젯이 내일 끼니를 보여 주는데 오늘 날짜로 받고 있었다.
/// 여기서는 위젯 날짜로 받고, 받은 값(캐시든 네트워크든)으로 항상 다시 쓴다.
Future<bool> refreshMealWidgetNow([MealSource? source]) async {
  final s = source ?? widgetSource.value;
  final date = getWidgetTargetDate(s);
  final data = await fetchMealAndWait(date, s);
  if (data is! Map) return false;
  final meals = Map<String, dynamic>.from(data);
  await _updateWidgetDataInternal(meals, s, date);
  return mealHasMenu(meals);
}

Map<String, dynamic> _emptyMeals() => {
  'meals': {'breakfast': <String>[], 'lunch': <String>[], 'dinner': <String>[]},
};

/// iOS 홈 위젯의 WidgetKit kind 문자열.
///
/// ios/MealWidget/MealWidget.swift의 `let kind`와 **반드시 같아야 한다**.
/// 다르면 앱이 데이터를 저장해도 위젯이 다시 그려지지 않아, 예전 메뉴가
/// 그대로 남아 있는 것처럼 보인다(조용히 틀리는 종류의 버그).
const String kIosMealWidgetKind = 'MealWidget';

// [핵심] 위젯 데이터 가공 및 저장
Future<void> _updateWidgetDataInternal(
  Map<String, dynamic> data,
  MealSource source,
  DateTime requestedDate,
) async {
  try {
    final now = DateTime.now();
    final isTomorrow =
        requestedDate.day != now.day || requestedDate.month != now.month;

    String sourceName = source.label;

    // 끼니는 운영 시간(mealTimeRangeFor) 한 곳에서만 정한다. 예전엔 여기서
    // 시간대를 따로 하드코딩했는데 실제 운영 시간과 어긋나 있었다.
    final slot = widgetMealSlot(source, now);
    final timeText = "${slot.isTomorrow ? '내일' : '오늘'} ${slot.type.label}";
    final mealKey = slot.type.stdKey;

    // 데이터 파싱
    final meals = data['meals'] ?? {};
    dynamic targetList;

    // 키 매핑 (API 응답 유연성 확보)
    if (mealKey == 'breakfast') {
      targetList = meals['조식'] ?? meals['아침'] ?? meals['breakfast'];
    } else if (mealKey == 'lunch') {
      targetList = meals['중식'] ?? meals['점심'] ?? meals['lunch'];
    } else {
      targetList = meals['석식'] ?? meals['저녁'] ?? meals['dinner'];
    }

    List<String> menuItems = asStringList(targetList ?? []);
    String menuText = menuItems.isNotEmpty
        ? menuItems.map((e) => "· ${e.trim()}").join("\n")
        : "등록된 메뉴가 없습니다.";

    // 학생회관의 경우, "내일"이 주말(토/일)이거나 공휴일이면 예외 문구 처리
    if (source == MealSource.b && isTomorrow) {
      final isWeekend =
          requestedDate.weekday == DateTime.saturday ||
          requestedDate.weekday == DateTime.sunday;
      // Note: 간단히 주말만 체크. 공휴일을 완벽히 체크하려면 법정공휴일 API가 필요하지만, 데이터(menuItems)가 없으면 엎어버릴 수 있음
      if (isWeekend || menuItems.isEmpty) {
        menuText = "내일은 식당을 운영하지 않아요 🥺";
      }
    }

    // 위젯이 스스로 끼니를 넘기는 한 주치(meal_widget.dart). 아래 옛 키는
    // JSON을 못 읽는 경우(업데이트 직후 등)에 쓰인다.
    await pushMealWidgetWeek(redraw: false);

    // 데이터 저장
    await HomeWidget.saveWidgetData<String>('widget_title', sourceName);
    await HomeWidget.saveWidgetData<String>('widget_time', timeText);
    await HomeWidget.saveWidgetData<String>('widget_menu', menuText);

    // 설정 저장
    await HomeWidget.saveWidgetData<int>('themeMode', widgetTheme.value.index);
    await HomeWidget.saveWidgetData<String>(
      'transparency',
      widgetTransparency.value.toString(),
    );
    await HomeWidget.saveWidgetData<int>('bgStyle', widgetBgStyle.value);

    // [수정] 위젯 업데이트 시 전체 패키지명 사용 (가장 확실한 방법)
    // iOSName은 WidgetKit의 kind 문자열 — ios/MealWidget/MealWidget.swift의
    // `let kind`와 같아야 앱이 갱신할 때 위젯이 다시 그려진다.
    await HomeWidget.updateWidget(
      name: 'MealWidgetProvider',
      androidName: 'MealWidgetProvider',
      qualifiedAndroidName: 'com.knue.knuemate.MealWidgetProvider',
      iOSName: kIosMealWidgetKind,
    );
    // 테마·투명도는 모든 위젯이 같이 쓴다.
    unawaited(redrawBusNoticeWidgets());

    debugPrint("위젯 업데이트 완료: $sourceName / $timeText");
  } catch (e) {
    debugPrint("위젯 업데이트 실패: $e");
  }
}

/// 위젯 테마·투명도만 바꿀 때. 식단은 다시 받지 않는다 — 값만 넣고 위젯 네 종류를
/// 바로 다시 그린다. 예전엔 테마 버튼·투명도 슬라이더도 식단을 받아 온 뒤에야 값을
/// 써서(공용 캐시 최대 1.5초·학교 서버까지) 위젯이 늦게 바뀌었다.
Future<void> applyWidgetAppearance({ThemeMode? theme, double? transparency, int? bgStyle}) async {
  if (theme != null) widgetTheme.value = theme;
  if (transparency != null) widgetTransparency.value = transparency;
  if (bgStyle != null) {
    widgetBgStyle.value = bgStyle;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(PreferencesService.keyWidgetBgStyle, bgStyle);
  }
  await PreferencesService.saveWidgetSettings(
    widgetTransparency.value,
    widgetTheme.value,
    widgetSource.value,
  );
  try {
    await HomeWidget.saveWidgetData<int>('themeMode', widgetTheme.value.index);
    await HomeWidget.saveWidgetData<String>(
      'transparency',
      widgetTransparency.value.toString(),
    );
    await HomeWidget.saveWidgetData<int>('bgStyle', widgetBgStyle.value);
    await HomeWidget.updateWidget(
      name: 'MealWidgetProvider',
      androidName: 'MealWidgetProvider',
      qualifiedAndroidName: 'com.knue.knuemate.MealWidgetProvider',
      iOSName: kIosMealWidgetKind,
    );
  } catch (e) {
    debugPrint('위젯 모양 적용 실패: $e');
  }
  await redrawBusNoticeWidgets();
}

// [4] 설정 저장 및 강제 업데이트
Future<void> saveWidgetSettingsAndUpdate(
  double trans,
  ThemeMode theme,
  MealSource source,
  BuildContext context,
) async {
  widgetTransparency.value = trans;
  widgetTheme.value = theme;
  widgetSource.value = source;

  await PreferencesService.saveWidgetSettings(trans, theme, source);
  // 위젯 버튼으로 골라 둔 식당보다 방금 앱에서 고른 식당이 먼저다.
  await clearMealWidgetSourceOverride();

  try {
    // 예전엔 "불러오는 중..."을 먼저 넣었는데, 캐시로 끝나면 위젯이 그 글자에
    // 머물렀다. 받은 값으로 바로 덮는다.
    await refreshMealWidgetNow(source);
    if (context.mounted) showToast(context, "위젯 설정이 적용되었습니다.");
  } catch (e) {
    if (context.mounted) showToast(context, "데이터 갱신 실패");
  }
}

Future<void> forceUpdateWidgetWithCurrentSettings() async {
  await PreferencesService.loadSettings();
  await refreshMealWidgetNow();
}

Future<void> testBasicWidgetFunction() async {
  // 테스트용 함수
  await HomeWidget.saveWidgetData<String>('widget_title', '테스트 식당');
  await HomeWidget.saveWidgetData<String>('widget_time', '테스트 시간');
  await HomeWidget.saveWidgetData<String>(
    'widget_menu',
    '· 쌀밥\n· 김치찌개\n· 계란말이\n· 깍두기',
  );
  await HomeWidget.updateWidget(
    name: 'MealWidgetProvider',
    androidName: 'MealWidgetProvider',
    iOSName: kIosMealWidgetKind,
  );
}

// [5] 설정 저장 서비스
class PreferencesService {
  static const String keyThemeColor = 'theme_color';
  static const String keyRainbowMode = 'rainbow_mode';
  static const String keyAuroraBgEnabled = 'aurora_bg_enabled';
  static const String keyAuroraBgIntensity = 'aurora_bg_intensity';
  static const String keyAuroraPeekCards = 'aurora_peek_cards';
  static const String keyThemeMode = 'theme_mode';
  static const String keyMealSource = 'meal_source';
  static const String keyWidgetTrans = 'widget_trans';
  static const String keyWidgetBgStyle = 'widget_bg_style';
  static const String keyWidgetTheme = 'widget_theme';
  static const String keyWidgetSource = 'widget_source';
  static const String keyTabOrder = 'tab_order_v2'; // v1 → v2
  /// 홈 "빠른 실행" 칸 순서(quick_action_grid.dart).
  static const String keyQuickOrder = 'home_quick_order_v1';
  static const String keyNoticeKeywords = 'notice_keywords';
  static const String keyFavBoards = 'fav_boards';
  static const String keyNoticeAlarm = 'notice_alarm_on';
  static const String keyNoticeAlertMode = 'notice_alert_mode';
  static const String keyNoticeAlertHours = 'notice_alert_hours';
  static const String keyDdayItems = 'dday_items';
  static const String keyPersonalEvents = 'personal_events';

  static final ValueNotifier<List<AppTab>> tabOrder = ValueNotifier([
    AppTab.home,
    AppTab.meal,
    AppTab.bus,
    AppTab.map,
    AppTab.settings,
  ]);

  static final ValueNotifier<List<String>> noticeKeywords = ValueNotifier([
    '장학',
    '수강',
    '졸업',
  ]);
  static final ValueNotifier<List<String>> favoriteBoards = ValueNotifier([
    '대학소식',
    '학사공지',
  ]);
  static final ValueNotifier<bool> noticeAlarmOn = ValueNotifier(true);
  static final ValueNotifier<NoticeAlertMode> noticeAlertMode =
      ValueNotifier(NoticeAlertMode.instant);
  /// scheduled 모드일 때 알림을 모아 보낼 시각(0~23시, 정렬됨).
  static final ValueNotifier<List<int>> noticeAlertHours =
      ValueNotifier([9, 18]);
  static final ValueNotifier<List<DdayItem>> ddayItems = ValueNotifier([]);
  static final ValueNotifier<List<PersonalEvent>> personalEvents =
      ValueNotifier([]);

  /// 하단 탭에 배치 가능한 탭 (run은 캠퍼스런 화면으로만 진입, 하단 탭엔 없음)
  static const List<AppTab> navigableTabs = [
    AppTab.home,
    AppTab.meal,
    AppTab.bus,
    AppTab.map,
    AppTab.settings,
  ];

  /// 저장된 탭 이름 목록 → 5탭 구조로 정규화. 순수 함수(테스트 대상).
  /// home은 완전히 사라진 경우에만 맨 앞에 재삽입되고, 나머지 탭 순서(설정 포함)는
  /// 사용자가 자유롭게 정할 수 있다 — 강제로 고정되는 위치는 없다.
  static List<AppTab> migrateTabOrder(List<String> savedNames) {
    final mapped = savedNames
        .map((name) {
          try {
            return AppTab.values.firstWhere((t) => t.name == name);
          } catch (_) {
            return null;
          }
        })
        .whereType<AppTab>()
        .where((t) => navigableTabs.contains(t))
        .toList();
    final result = <AppTab>[];
    for (final t in mapped) {
      if (!result.contains(t)) result.add(t);
    }
    if (!result.contains(AppTab.home)) result.insert(0, AppTab.home);
    for (final t in navigableTabs) {
      if (!result.contains(t)) result.add(t);
    }
    return result;
  }

  static Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final int? colorValue = prefs.getInt(keyThemeColor);
    if (colorValue != null) themeColor.value = Color(colorValue);
    // 무지개 모드는 저장된 색을 덮어쓰지 않고 런타임 값만 바꾼다 —
    // 꺼면 사용자가 고른 색으로 그대로 돌아온다.
    rainbowModeNotifier.value = prefs.getBool(keyRainbowMode) ?? false;
    if (rainbowModeNotifier.value) {
      themeColor.value = colorOfDay(DateTime.now());
    }
    auroraBgEnabled.value = prefs.getBool(keyAuroraBgEnabled) ?? true;
    auroraBgIntensity.value =
        (prefs.getDouble(keyAuroraBgIntensity) ?? 1.0).clamp(0.3, 1.6);
    auroraPeekCards.value = prefs.getBool(keyAuroraPeekCards) ?? false;
    final int? modeIndex = prefs.getInt(keyThemeMode);
    if (modeIndex != null) {
      themeModeNotifier.value = ThemeMode.values[modeIndex];
    }
    final int? sourceIndex = prefs.getInt(keyMealSource);
    if (sourceIndex != null) {
      defaultSourceNotifier.value = MealSource.values[sourceIndex];
    }

    widgetTransparency.value = prefs.getDouble(keyWidgetTrans) ?? 0.0;
    widgetBgStyle.value = prefs.getInt(keyWidgetBgStyle) ?? 0;
    final int? wTheme = prefs.getInt(keyWidgetTheme);
    if (wTheme != null) widgetTheme.value = ThemeMode.values[wTheme];
    final int? wSource = prefs.getInt(keyWidgetSource);
    if (wSource != null) widgetSource.value = MealSource.values[wSource];

    final savedV2 = prefs.getStringList(keyTabOrder);
    final savedV1 = prefs.getStringList('tab_order_v1');
    if (savedV2 != null) {
      tabOrder.value = migrateTabOrder(savedV2);
    } else if (savedV1 != null) {
      tabOrder.value = migrateTabOrder(savedV1);
      await prefs.setStringList(
        keyTabOrder,
        tabOrder.value.map((t) => t.name).toList(),
      );
    }
    noticeKeywords.value =
        prefs.getStringList(keyNoticeKeywords) ?? ['장학', '수강', '졸업'];
    favoriteBoards.value =
        prefs.getStringList(keyFavBoards) ?? ['대학소식', '학사공지'];
    noticeAlarmOn.value = prefs.getBool(keyNoticeAlarm) ?? true;
    final savedMode = prefs.getString(keyNoticeAlertMode);
    noticeAlertMode.value = savedMode == NoticeAlertMode.scheduled.name
        ? NoticeAlertMode.scheduled
        : NoticeAlertMode.instant;
    final savedHours = prefs.getStringList(keyNoticeAlertHours);
    if (savedHours != null && savedHours.isNotEmpty) {
      final parsedHours = savedHours
          .map((s) => int.tryParse(s))
          .whereType<int>()
          .where((h) => h >= 0 && h <= 23)
          .toSet()
          .toList()
        ..sort();
      // 저장된 원본 목록은 비어있지 않았지만(isNotEmpty 통과) 파싱 후
      // 전부 걸러질 수 있다(손상된 값 등) — 그 경우 기본값으로 되돌린다.
      // 안 그러면 scheduled 모드인데 지정 시각이 0개가 되어 isDigestDue가
      // 항상 false를 반환해, 알림이 영영 안 오는데 원인이 안 보이는 상태가 된다.
      noticeAlertHours.value = parsedHours.isNotEmpty ? parsedHours : [9, 18];
    }

    // 별도 try/catch — 한쪽 JSON이 손상되어도 다른 쪽까지 조용히 날아가지 않도록.
    try {
      final ddayRaw = prefs.getString(keyDdayItems);
      if (ddayRaw != null) {
        ddayItems.value = (jsonDecode(ddayRaw) as List)
            .map((e) => DdayItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('dday load error: $e');
    }
    try {
      final peRaw = prefs.getString(keyPersonalEvents);
      if (peRaw != null) {
        personalEvents.value = (jsonDecode(peRaw) as List)
            .map((e) => PersonalEvent.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('personal event load error: $e');
    }
    await NoticeBookmarkService.load();
  }

  static Future<void> saveTabOrder(List<AppTab> order) async {
    final prefs = await SharedPreferences.getInstance();
    tabOrder.value = order;
    await prefs.setStringList(keyTabOrder, order.map((e) => e.name).toList());
  }

  static Future<void> saveNoticeKeywords(List<String> keywords) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(keyNoticeKeywords, keywords);
    noticeKeywords.value = List.from(keywords);
  }

  static Future<void> saveFavoriteBoards(List<String> boards) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(keyFavBoards, boards);
    favoriteBoards.value = List.from(boards);
    unawaited(pushNoticeWidget());
  }

  static Future<void> saveNoticeAlarm(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyNoticeAlarm, on);
    noticeAlarmOn.value = on;
  }

  static Future<void> saveNoticeAlertMode(NoticeAlertMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyNoticeAlertMode, mode.name);
    noticeAlertMode.value = mode;
  }

  static Future<void> saveNoticeAlertHours(List<int> hours) async {
    final sorted = hours.toSet().toList()..sort();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      keyNoticeAlertHours,
      sorted.map((h) => h.toString()).toList(),
    );
    noticeAlertHours.value = sorted;
  }

  static Future<void> saveDdayItems(List<DdayItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyDdayItems,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
    ddayItems.value = List.from(items);
  }

  static Future<void> savePersonalEvents(List<PersonalEvent> events) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      keyPersonalEvents,
      jsonEncode(events.map((e) => e.toJson()).toList()),
    );
    personalEvents.value = List.from(events);
  }

  static Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyThemeMode, mode.index);
  }

  static Future<void> saveThemeColor(Color color) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyThemeColor, color.toARGB32());
  }

  static Future<void> saveAuroraBgEnabled(bool on) async {
    auroraBgEnabled.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyAuroraBgEnabled, on);
  }

  static Future<void> saveAuroraBgIntensity(double value) async {
    final v = value.clamp(0.3, 1.6);
    auroraBgIntensity.value = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(keyAuroraBgIntensity, v);
  }

  static Future<void> saveAuroraPeekCards(bool on) async {
    auroraPeekCards.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyAuroraPeekCards, on);
  }

  /// 무지개 모드 토글. 켜면 오늘의 색을 즉시 적용하고, 끄면 저장해둔
  /// 사용자 선택 색으로 되돌린다.
  static Future<void> setRainbowMode(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyRainbowMode, on);
    rainbowModeNotifier.value = on;
    if (on) {
      themeColor.value = colorOfDay(DateTime.now());
    } else {
      final saved = prefs.getInt(keyThemeColor);
      themeColor.value = saved != null ? Color(saved) : kColorPalette.first;
    }
  }

  /// 날짜가 바뀌었는지 확인해 오늘의 색으로 갱신한다.
  /// 앱을 켜 둔 채로 자정을 넘긴 경우를 위해 재개(resume) 시점에 부른다.
  static void refreshRainbowColorIfNeeded() {
    if (!rainbowModeNotifier.value) return;
    final today = colorOfDay(DateTime.now());
    if (themeColor.value != today) themeColor.value = today;
  }

  static Future<void> saveMealSource(MealSource source) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyMealSource, source.index);
    // 홈/월간 탭 등 defaultSourceNotifier를 구독하는 화면이 재시작 없이 바로 반영되게.
    defaultSourceNotifier.value = source;
  }

  static Future<void> saveWidgetSettings(
    double trans,
    ThemeMode theme,
    MealSource source,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(keyWidgetTrans, trans);
    await prefs.setInt(keyWidgetTheme, theme.index);
    await prefs.setInt(keyWidgetSource, source.index);
    widgetTransparency.value = trans;
    widgetTheme.value = theme;
    widgetSource.value = source;
  }

  /// [resetSettings]가 지우는 키 — **설정만**. 개인 일정·D-day, 식단·공지 캐시,
  /// 학교 요청 간격(PersistentThrottle), 알림 기록(이미 알린 글)은 남긴다.
  /// 예전 `clearAll`은 `prefs.clear()`로 이것들까지 지웠다(2026-11-25 바로잡음).
  static const List<String> kSettingKeys = [
    keyThemeColor,
    keyRainbowMode,
    keyAuroraBgEnabled,
    keyAuroraBgIntensity,
    keyAuroraPeekCards,
    keyThemeMode,
    keyMealSource,
    keyWidgetTrans,
    keyWidgetBgStyle,
    keyWidgetTheme,
    keyWidgetSource,
    keyTabOrder,
    'tab_order_v1',
    keyQuickOrder,
    keyNoticeKeywords,
    keyFavBoards,
    keyNoticeAlarm,
    keyNoticeAlertMode,
    keyNoticeAlertHours,
  ];

  /// 설정을 기본값으로. 저장소의 설정 키만 지우고, 화면들이 구독 중인 알림자도
  /// 기본값으로 되돌려 재시작 없이 반영되게 한다.
  static Future<void> resetSettings() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in kSettingKeys) {
      await prefs.remove(k);
    }
    themeColor.value = const Color(0xFF2563EB);
    rainbowModeNotifier.value = false;
    auroraBgEnabled.value = true;
    auroraBgIntensity.value = 1.0;
    auroraPeekCards.value = false;
    themeModeNotifier.value = ThemeMode.system;
    widgetTransparency.value = 0.0;
    widgetBgStyle.value = 0;
    widgetTheme.value = ThemeMode.system;
    widgetSource.value = MealSource.a;
    defaultSourceNotifier.value = MealSource.a;
    tabOrder.value = [
      AppTab.home,
      AppTab.meal,
      AppTab.bus,
      AppTab.map,
      AppTab.settings,
    ];
    noticeKeywords.value = ['장학', '수강', '졸업'];
    favoriteBoards.value = ['대학소식', '학사공지'];
    noticeAlarmOn.value = true;
    noticeAlertMode.value = NoticeAlertMode.instant;
    noticeAlertHours.value = [9, 18];
  }
}

// [6] 알림 서비스 (변동 없음)
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
    } catch (_) {
      // 시간대를 못 찾으면 기기 기본값을 쓴다.
    }

    // flutter_local_notifications는 아이콘 이름을 drawable 타입으로만 찾는다
    // (res/drawable-*/ic_stat_notify.png). "@mipmap/..." 같은 XML 참조 문법이
    // 아니라 순수 리소스 이름만 받는다 — 접두사가 붙어 있으면 조회에 실패해
    // 기본(뭉개진) 아이콘으로 조용히 대체된다.
    const android = AndroidInitializationSettings('ic_stat_notify');
    // [수정] 초기화 시점에 자동으로 권한을 요청하지 않음.
    // 권한이 거부된 상태에서 requestAlert/Badge/SoundPermission: true(기본값)이면
    // initialize() 자체가 PlatformException을 던집니다.
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    try {
      await flutterLocalNotificationsPlugin.initialize(
        settings: const InitializationSettings(android: android, iOS: ios),
        onDidReceiveNotificationResponse: (r) => openNoticeAlertLink(r.payload),
      );
    } on PlatformException catch (e) {
      debugPrint(
        "Native Notification Platform Error (Likely permission denied): $e",
      );
    } catch (e) {
      debugPrint("Local Notifications initialize error: $e");
    }
  }

  Future<void> requestPermissions() async {
    if (kIsWeb) return;
    try {
      if (Platform.isAndroid) {
        await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (Platform.isIOS || Platform.isMacOS) {
        await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } catch (e) {
      debugPrint("Notification permission request error: $e");
    }
  }

  /// 권한을 요청하고 실제 허가 여부를 반환합니다.
  /// iOS는 requestPermissions()의 결과(bool?)를 직접 사용,
  /// Android는 예외 없이 완료되면 granted로 간주합니다.
  Future<bool> checkAndRequestPermission() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final result = await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
        return result ?? true; // null이면 이미 허용된 것으로 간주
      } else if (Platform.isIOS) {
        final result = await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
        return result ?? false;
      }
    } catch (e) {
      debugPrint("checkAndRequestPermission error: $e");
      return false;
    }
    return false;
  }

  /// 알림을 켤 때 부른다. 권한을 묻고, 막혀 있으면 어디서 켜는지 알려 준다.
  Future<bool> askPermission(BuildContext context) async {
    final ok = await checkAndRequestPermission();
    if (!ok && context.mounted) {
      showToast(context, '알림 권한이 필요합니다. 설정 > 앱 > 알림에서 허용해주세요.');
    }
    return ok;
  }

  /// 권한을 묻지 않고 지금 알림을 띄울 수 있는지만 본다. 모르면 null.
  Future<bool?> notificationsAllowed() async {
    if (kIsWeb) return null;
    try {
      if (Platform.isAndroid) {
        return await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.areNotificationsEnabled();
      }
      if (Platform.isIOS) {
        final o = await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        return o?.isEnabled;
      }
    } catch (e) {
      debugPrint('알림 권한 확인 실패: $e');
    }
    return null;
  }

  /// 식단 알림만 지운다: 예전 매일 반복 알림과 앞으로 7일치 예약([kMealAlarmIds]).
  /// 버스 알람과 이미 뜬 공지 알림은 남긴다.
  Future<void> cancelMealAlarms() async {
    for (final id in kMealAlarmIds) {
      await cancelAlarm(id);
    }
  }

  /// 권한을 묻지 않고 정확 알람이 지금 쓸 수 있는지만 본다(예약 때 쓴다).
  Future<bool> exactAlarmsAllowed() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final android = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return false;
    }
  }

  /// 정확한 시각에 울릴 수 있는지. Android 14부터는 사용자가 따로 허용해야
  /// 해서, 아니면 설정 화면을 열어 묻는다.
  Future<bool> ensureExactAlarms() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final android = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.canScheduleExactNotifications() ?? true) return true;
      return await android?.requestExactAlarmsPermission() ?? false;
    } catch (e) {
      debugPrint("정확한 알람 권한 확인 실패: $e");
      return false;
    }
  }

  Future<void> cancelAlarm(int id) async {
    try {
      await flutterLocalNotificationsPlugin.cancel(id: id);
    } catch (e) {
      debugPrint("cancelAlarm error: $e");
    }
  }

  Future<void> scheduleAlarm({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required bool daily,
    bool exact = false,
  }) async {
    if (daily && scheduledTime.isBefore(DateTime.now())) {
      scheduledTime = scheduledTime.add(const Duration(days: 1));
    }
    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(scheduledTime, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'meal_alarm_channel',
            '식단 알림',
            importance: Importance.max,
            icon: 'ic_stat_notify',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: daily ? DateTimeComponents.time : null,
      );
    } catch (e) {
      debugPrint("알림 예약 실패: $e");
    }
  }

  /// 앱이 꺼져 있다가 공지 알림을 눌러 열렸으면 그 글을 연다. 메인 isolate에서만 부른다
  /// (백그라운드 작업도 [init]을 부르므로 거기에 두지 않는다).
  Future<void> openLaunchNotice() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      final details =
          await flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        await openNoticeAlertLink(details!.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint("알림으로 연 공지 열기 실패: $e");
    }
  }

  // FCM 포그라운드 수신용 즉시 알림 메서드
  /// [payload]에 공지 링크를 실으면 알림을 눌렀을 때 그 글을 연다([openNoticeAlertLink]).
  Future<void> showNotification(int id, String title, String body,
      {String? payload}) async {
    const android = AndroidNotificationDetails(
      'fcm_general_channel',
      '기본 알림',
      importance: Importance.max,
      priority: Priority.high,
      icon: 'ic_stat_notify',
    );
    const ios = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    try {
      await flutterLocalNotificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: android,
          iOS: ios,
        ),
        payload: payload,
      );
    } catch (e) {
      // 알림 권한이 없거나 플랫폼 제약으로 실패한 경우 — 앱 크래시 방지
      debugPrint("showNotification 실패 (권한 없음 또는 플랫폼 오류): $e");
    }
  }
}

/// 공지 알림을 눌렀을 때 — 실린 링크가 https·knue.ac.kr 계열이면 인앱 브라우저로 연다.
/// 링크가 없거나(여러 건 묶음·다른 알림) 허용 밖이면 아무것도 안 한다(앱만 열린다).
Future<void> openNoticeAlertLink(String? payload) async {
  if (payload == null || !widgetLinkAllowed(payload)) return;
  final uri = Uri.parse(payload);
  try {
    if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) return;
  } catch (_) {}
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint("공지 알림 링크 열기 실패: $e");
  }
}
