import 'package:flutter/material.dart';

import 'guide_tour.dart';

/// 톺아보기에서 직접 해볼 수 있는 것. 열쇠는 `kFeatureGuide`의 제목 그대로다.
/// 여기 없는 것은 설명만 나온다(때가 되어야 보이는 것, 전화·결제처럼 시험 삼아 누르면
/// 안 되는 것).
///
/// 별점·제보·글 올리기·전화·삭제는 정말로 하게 하지 않는다 — 바로 앞에서 멈추고 말로 알린다.
const Map<String, GuideTour> kFeatureTours = {
  // ── 숨은 이스터에그 ──

  // 걸음마다 봄·여름·가을·겨울 시작 화면을 틀고, 누르면 닫힌다.
  '손글씨 시작 화면': GuideTour(TourFrom.splash, [
    TourStep(Spot.key('splash'), '봄 시작 화면이에요. 톡 누르면 여름으로 넘어가요.'),
    TourStep(Spot.key('splash'), '여름이에요. 톡 누르면 가을로 넘어가요.'),
    TourStep(Spot.key('splash'), '가을이에요. 톡 누르면 겨울로 넘어가요.'),
    TourStep(Spot.key('splash'), '마지막은 겨울이에요. 톡 누르면 끝나요.'),
  ]),

  // 할로윈 · 성탄절 · 3월 2일 · 2027년 1월 순서.
  '특별한 날 시작 화면': GuideTour(TourFrom.specialSplash, [
    TourStep(Spot.key('splash'), '할로윈엔 박쥐가 날아다녀요. 톡 누르면 성탄절로 넘어가요.'),
    TourStep(Spot.key('splash'), '성탄절이에요. 톡 누르면 개강 날로 넘어가요.'),
    TourStep(Spot.key('splash'), '개강 날이에요. 톡 누르면 1주년 화면으로 넘어가요.'),
    TourStep(Spot.key('splash'), '1주년 케이크가 떨어져요. 다 보고 톡 누르면 끝나요.'),
  ]),

  '화면 위쪽에 내리는 날씨': GuideTour(TourFrom.snow, [
    TourStep(
      Spot.key('tour-greeting'),
      '연습으로 눈을 내려 봤어요. 화면 위쪽을 살펴보세요.',
      move: TourMove.look,
    ),
    TourStep(Spot.tip('식단 탭'), "아래의 '식단'을 누르세요. 식단 위쪽에도 눈이 내려요."),
  ], done: '연습이 끝나면 다시 지금 날씨로 돌아가요.'),

  '톡 누르면 튀는 날씨': GuideTour(TourFrom.snow, [
    TourStep(Spot.key('tour-greeting'), '연습으로 눈을 내려 봤어요. 인사말을 톡 눌러 보세요.'),
    TourStep(Spot.key('tour-greeting'), '누른 자리에서 눈꽃이 퍼졌어요. 한 번 더 눌러 보세요.'),
  ]),

  // 없음: '벚꽃잎 날리기' — 3월 25일~4월 14일에만 나온다.
  '그때그때 다른 인사말': GuideTour(TourFrom.home, [
    TourStep(
      Spot.key('tour-greeting'),
      '날짜 아래가 인사말이에요. 지금은 어떤 말인지 읽어 보세요.',
      move: TourMove.look,
    ),
  ], done: '아침, 점심, 저녁에 한 번씩 열어 보세요.'),

  '당기면 써지는 M': GuideTour(TourFrom.home, [
    TourStep(
      Spot.key('tour-greeting'),
      '인사말을 누른 채 천천히 아래로 끝까지 당겨 보세요. 위에 M이 써져요.',
      move: TourMove.down,
    ),
  ]),

  // 오늘 시간표에 남은 차가 있을 때만 보인다.
  '걷다가 뛰는 사람': GuideTour(TourFrom.busTime, [
    TourStep(
      Spot.key('tour-next-bus'),
      '다음 차 옆의 이 사람을 보세요. 출발이 가까워지면 움직여요.',
      move: TourMove.look,
      absent: '지금 보는 시간표에는 오늘 남은 차가 없어요. 버스가 다니는 시간에 다시 해 보세요.',
    ),
  ]),

  // 당기면 진짜 날씨를 다시 받는다(연습 눈은 영하 2도).
  '또르르 구르는 숫자': GuideTour(TourFrom.snow, [
    TourStep(
      Spot.key('tour-greeting'),
      '기온을 잠깐 영하 2도로 바꿔 뒀어요. 인사말을 잡고 아래로 끝까지 당기세요.',
      move: TourMove.down,
    ),
    TourStep(
      Spot.key('tour-temp'),
      '여기를 보세요. 지금 기온을 받으면 숫자가 굴러가요.',
      move: TourMove.look,
      absent: '날씨를 아직 못 받아서 기온이 안 보여요. 인터넷 연결을 확인해 주세요.',
    ),
  ]),

  // 북마크는 켜고 끌 때 이름이 바뀐다.
  '통통 튀는 북마크': GuideTour(TourFrom.home, [
    TourStep(Spot.text('공지'), "빠른 실행에서 '공지'를 누르세요."),
    TourStep(
      Spot.tip('공지 북마크 저장'),
      '날짜 옆의 북마크를 누르세요. 통통 튀면서 색이 채워져요.',
      absent: '아직 공지가 안 보여요. 인터넷 연결을 확인하고 잠시 기다려 주세요.',
    ),
    // 전에 저장한 글이 위에 있으면 그것을 짚으므로 누르게 하지 않는다.
    TourStep(
      Spot.tip('북마크 해제'),
      '색이 찬 북마크를 다시 누르면 저장이 풀려요. 지금은 보기만 하세요.',
      move: TourMove.look,
    ),
  ], done: "저장한 공지는 오른쪽 위 '저장한 공지'에 모여요."),

  // ── 홈 ──
  '한눈에 보는 오늘': GuideTour(TourFrom.home, [
    TourStep(Spot.text('오늘의 식단'), "'오늘의 식단' 칸을 누르세요. 식단 탭이 열려요."),
    TourStep(Spot.tip('홈 탭'), "아래의 '홈'을 눌러 돌아오세요."),
    TourStep(Spot.text('다음 버스'), "이번에는 '다음 버스' 칸을 누르세요. 실시간 위치가 열려요."),
  ]),

  // 칸이 떨리는 동안은 0.15초만 눌러도 끌린다.
  '빠른 실행 순서 바꾸기': GuideTour(TourFrom.home, [
    TourStep(
      Spot.text('시간표'),
      "'시간표'를 꾹 누르세요. 그림들이 떨리면 손을 떼세요.",
      move: TourMove.hold,
    ),
    TourStep(
      Spot.key('시간표'),
      "'시간표'를 잠깐 누른 채 오른쪽으로 끌어 옮겨 보세요.",
      move: TourMove.right,
    ),
    TourStep(Spot.text('완료'), "'완료'를 누르면 이 순서로 저장돼요."),
  ], done: '되돌리려면 같은 방법으로 다시 끌어 옮기세요.'),

  // 홈의 수업 카드는 방학이면 숨는다.
  '다음 수업': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(
      Spot.key('timetable-add'),
      "여기서 수업을 넣으면 홈에 '다음 수업'이 생겨요.",
      move: TourMove.look,
    ),
    TourStep(Spot.tip('뒤로'), '왼쪽 위 화살표를 눌러 홈으로 돌아가세요.'),
    TourStep(
      Spot.key('next-class-card'),
      '다음 수업이 여기 나와요. 누르면 강의실을 볼 수 있어요.',
      move: TourMove.look,
      absent: '지금은 방학이거나 넣은 수업이 없어서 안 보여요. 학기 중에 다시 봐 주세요.',
    ),
  ]),

  '다가오는 일정과 D-day': GuideTour(TourFrom.home, [
    TourStep(
      Spot.key('tour-upcoming'),
      '다가오는 학사일정과 내 D-day가 여기 모여요.',
      move: TourMove.look,
    ),
    TourStep(Spot.tip('학사일정 & D-DAY 전체보기'), "'전체보기'를 누르세요. 달력이 열려요."),
    TourStep(
      Spot.tip('D-day 추가'),
      '이 단추로 D-day를 넣으면 홈에도 나와요.',
      move: TourMove.look,
    ),
  ]),

  // 낱말을 하나라도 넣으면 그때부터 그 낱말이 든 공지만 알려 준다. 모르고 바뀌면 안 되니
  // '추가'는 보기만 한다.
  '키워드로 모은 공지': GuideTour(TourFrom.home, [
    TourStep(Spot.tip('키워드 알림 설정'), "'키워드 알림' 옆의 '설정'을 누르세요."),
    TourStep(Spot.text('키워드 관리'), "'키워드 관리'를 누르세요."),
    TourStep(Spot.text('키워드 입력 (예: 장학금)'), '입력 칸을 누르세요. 키보드가 올라와요.'),
    TourStep(
      Spot.text('추가'),
      "“교환학생”처럼 적고 '추가'를 누르면 목록의 낱말이 든 공지만 알려 줘요. 지금은 보기만 하세요.",
      move: TourMove.look,
    ),
  ], done: "정말 넣으려면 지금 '추가'를 누르세요. 낱말 옆의 지우기 단추로 뺄 수 있어요."),

  '즐겨찾기한 게시판의 공지': GuideTour(TourFrom.home, [
    TourStep(Spot.tip('청람 공지사항 전체보기'), "'청람 공지사항' 옆의 '전체보기'를 누르세요."),
    TourStep(
      Spot.icon(Icons.star_border_rounded),
      '게시판 이름 앞의 별을 누르세요. 즐겨찾기에 들어가요.',
    ),
    TourStep(Spot.tip('뒤로'), '왼쪽 위 화살표를 눌러 홈으로 돌아가세요.'),
    TourStep(
      Spot.text('청람 공지사항'),
      '이 아래에 방금 고른 게시판의 글이 나와요.',
      move: TourMove.look,
    ),
  ], done: '게시판 이름 앞의 별을 다시 누르면 즐겨찾기에서 빠져요.'),

  '당겨서 새로 고침': GuideTour(TourFrom.home, [
    TourStep(
      Spot.key('tour-greeting'),
      '인사말을 잡고 아래로 끝까지 당겼다가 놓으세요.',
      move: TourMove.down,
    ),
  ]),

  // 홈은 처음 순서에서 맨 왼쪽이다.
  '옆으로 쓸어 탭 옮기기': GuideTour(TourFrom.home, [
    TourStep(
      Spot.key('tour-greeting'),
      '인사말을 왼쪽으로 쓸어 보세요. 옆 탭으로 넘어가요.',
      move: TourMove.left,
    ),
    TourStep(Spot.tip('홈 탭'), "아래의 '홈'을 누르면 다시 홈으로 와요."),
  ]),

  // 없음: '뒤로 가기' — 해보는 중에 뒤로 가면 해보기부터 끝난다.
  // ── 식단 ── 시작은 식단 탭의 '오늘'.
  '하루, 한 주, 한 달': GuideTour(TourFrom.meal, [
    TourStep(Spot.tip('주간 식단 보기'), "위쪽의 '주간'을 누르세요. 일주일 식단이 나와요."),
    TourStep(Spot.tip('월간 식단 보기'), "이번에는 '월간'을 누르세요. 달력이 나와요."),
    TourStep(Spot.tip('오늘 식단 보기'), "'오늘'을 눌러 하루 식단으로 돌아오세요."),
    TourStep(Spot.text('저녁'), "끼니도 바꿔 봐요. '저녁'을 누르세요."),
  ]),

  '홈에 나오는 식당 바꾸기': GuideTour(TourFrom.meal, [
    TourStep(Spot.text('교직원 식당'), "'교직원 식당'을 누르세요. 고른 식당은 기억해 둬요."),
    TourStep(Spot.tip('홈 탭'), "'홈'을 누르세요. 홈 식단도 교직원 식당으로 바뀌었어요."),
  ], done: "되돌리려면 식단 탭에서 '기숙사 식당'을 누르세요."),

  // '오늘로 돌아가기'는 다른 날에만 있다.
  '다른 날 식단': GuideTour(TourFrom.meal, [
    TourStep(
      Spot.key('tour-meal-card'),
      '식단 카드를 왼쪽으로 휙 밀어 보세요. 다음 날 식단이 나와요.',
      move: TourMove.left,
      absent: '식단을 아직 불러오지 못했어요. 인터넷 연결을 확인해 주세요.',
    ),
    TourStep(Spot.tip('오늘 식단으로 돌아가기'), '날짜 위 글자를 누르세요. 오늘로 돌아와요.'),
  ], done: '오른쪽으로 밀면 전날 식단이 나와요.'),

  // 처음 4점이라 빈 별은 맨 끝 하나다. 보내는 단추는 보기만 한다.
  // 평가 시간이 아니면 별과 단추가 없다.
  '별점과 배식 투표': GuideTour(TourFrom.meal, [
    TourStep(
      Spot.key('tour-meal-rating'),
      '식단 카드 위쪽의 별을 누르세요. 별점 창이 열려요.',
      absent: '이 끼니는 별점을 받지 않아요. 다른 끼니를 골라 보세요.',
    ),
    TourStep(
      Spot.icon(Icons.star_outline_rounded),
      '맨 끝 별을 누르세요. 5점으로 바뀌어요.',
      absent: '지금은 평가 시간이 아니라 결과만 보여요. 배식이 시작되면 다시 해보세요.',
    ),
    TourStep(Spot.text('자율배식'), "'자율배식'을 눌러 보세요. 다시 누르면 선택이 풀려요."),
    TourStep(
      Spot.text('평가하기'),
      "'평가하기'를 누르면 별점이 보내져요. 지금은 보기만 하세요.",
      move: TourMove.look,
    ),
  ], done: "연습이면 '취소'를 눌러 창을 닫으세요."),

  // 평균 점수 줄은 별점이 있을 때만 눌린다.
  '몇 점이 몇 명인지 보기': GuideTour(TourFrom.meal, [
    TourStep(
      Spot.key('tour-meal-rating'),
      '식단 카드 위쪽의 별을 누르세요.',
      absent: '이 끼니는 별점을 받지 않아요. 다른 끼니를 골라 보세요.',
    ),
    TourStep(
      Spot.key('tour-rating-average'),
      '평균 점수 줄을 누르세요. 점수마다 몇 명인지 펼쳐지거나 접혀요.',
      absent: '이 끼니에는 아직 별점이 없어요. 누군가 별점을 남기면 볼 수 있어요.',
    ),
  ]),

  // 없음: '식사하셨나요?' — 식사가 끝나기 10분 전에 저절로 뜨는 창이라 열 수 없다.

  // 기기에만 저장한다. 켤 때 알림 허용을 묻는다.
  '좋아하는 메뉴 알림': GuideTour(TourFrom.meal, [
    TourStep(Spot.tip('좋아하는 메뉴'), '위쪽의 하트를 누르세요. 이번 주 메뉴가 모여 나와요.'),
    TourStep(
      Spot.key('tour-fav-menu'),
      '메뉴를 눌러 체크해 보세요. 알림을 물으면 허용해 주세요.',
      absent: '이번 주 식단이 아직 없어요. 식단이 올라오면 여기서 고를 수 있어요.',
    ),
  ], done: '같은 메뉴를 다시 누르면 체크가 풀려요.'),

  // 처음엔 알림·알람 허용 창이 뜰 수 있다.
  '식사 시간 알림': GuideTour(TourFrom.meal, [
    TourStep(Spot.tip('식사 시간 알림'), '위쪽의 종을 누르세요. 허용을 묻는 창이 뜨면 허용해 주세요.'),
  ], done: '종을 누를 때마다 켜지고 꺼져요. 원하는 쪽으로 맞춰 두세요.'),

  // 공유는 앱 밖으로 나가서 보기만 한다. 둘 다 메뉴가 있을 때만 있다.
  '칼로리 계산과 공유': GuideTour(TourFrom.meal, [
    TourStep(
      Spot.text('AI 칼로리 계산'),
      "'AI 칼로리 계산'을 누르고 잠깐 기다리세요.",
      absent: '이 끼니에는 메뉴가 없어요. 카드를 옆으로 밀어 메뉴가 있는 날로 가 보세요.',
    ),
    TourStep(
      Spot.text('공유'),
      "열량이 나왔으면 '공유'로 친구에게 보낼 수 있어요. 지금은 보기만 하세요.",
      move: TourMove.look,
    ),
  ]),

  // 화면에만 표시되고 저장하지 않는다.
  '메뉴 눌러 표시하기': GuideTour(TourFrom.meal, [
    TourStep(
      Spot.key('tour-meal-menu'),
      '첫 메뉴 이름을 누르세요. 굵은 색 글씨로 바뀌어요.',
      absent: '이 끼니에는 메뉴가 없어요. 카드를 옆으로 밀어 메뉴가 있는 날로 가 보세요.',
    ),
    TourStep(Spot.key('tour-meal-menu'), '한 번 더 누르면 원래 글씨로 돌아와요.'),
  ]),

  // ⓘ의 이름은 새 소식 점이 있으면 달라져 그림으로 찾는다.
  // 상시 메뉴는 교직원 식당에만 있다.
  '식당 위치와 가격': GuideTour(TourFrom.meal, [
    TourStep(Spot.text('교직원 식당'), "'교직원 식당'을 누르세요."),
    TourStep(Spot.icon(Icons.info_outline), "'청람밥상' 옆의 ⓘ를 누르세요. 식당 안내가 열려요."),
    TourStep(
      Spot.text('선택식 상시 메뉴'),
      '위에는 위치와 운영일, 이 아래에는 메뉴별 가격이 있어요.',
      move: TourMove.look,
    ),
  ], done: "'기숙사 식당'을 누르면 식당이 원래대로 돌아와요."),

  // '점심'은 표 머리글에도 있지만 끼니 단추가 더 위라 먼저 잡힌다.
  '한 끼만 모아 보기': GuideTour(TourFrom.meal, [
    TourStep(Spot.tip('주간 식단 보기'), "위쪽의 '주간'을 누르세요."),
    TourStep(Spot.text('점심'), "'점심'을 누르세요. 점심만 일주일 치가 나와요."),
    TourStep(
      Spot.key('tour-week-meal'),
      '하루를 누르세요. 그날 점심 메뉴가 크게 열려요.',
      absent: '이 주에는 올라온 식단이 없어요. 위쪽 화살표로 다른 주를 골라 보세요.',
    ),
  ], done: "창을 닫고 '전체'를 누르면 모든 끼니를 다시 한 표로 봐요."),

  // 되돌리기 그림은 이번 주가 아닐 때만 있다.
  '지난주와 다음 주': GuideTour(TourFrom.meal, [
    TourStep(Spot.tip('주간 식단 보기'), "위쪽의 '주간'을 누르세요."),
    TourStep(Spot.tip('이전 주'), '왼쪽 화살표를 누르세요. 지난주 식단으로 넘어가요.'),
    TourStep(Spot.icon(Icons.undo_rounded), '가운데 날짜를 누르세요. 이번 주로 돌아와요.'),
  ], done: '오른쪽 화살표를 누르면 다음 주로 넘어가요.'),

  // ── 버스 ──
  '실시간 위치': GuideTour(TourFrom.busLive, [
    TourStep(Spot.tip('새로고침'), '오른쪽 위 새로고침을 누르세요. 버스 위치를 바로 다시 받아요.'),
    TourStep(
      Spot.key('tour-bus-card'),
      '버스마다 카드가 하나씩 나와요. 지금 있는 곳과 남은 시간을 읽어 보세요.',
      move: TourMove.look,
      absent: '지금은 오는 버스가 없거나 정보를 못 받았어요. 버스가 다닐 때 다시 해 보세요.',
    ),
  ]),

  '가까운 정류장': GuideTour(TourFrom.busLive, [
    TourStep(
      Spot.key('tour-nearby-1'),
      '옆 정류장을 눌러 보세요. 그곳에 오는 버스로 바뀌어요.',
      absent: '위치를 허용하고 정류장 1km 안에 있어야 나와요. 근처 정류장이 하나뿐일 수도 있어요.',
    ),
    TourStep(
      Spot.key('tour-nearby-stop'),
      '큰 글씨로 적힌 정류장 이름을 누르세요. 정류장 화면이 열려요.',
      absent: '위치를 허용하고 정류장 1km 안에 있어야 나와요.',
    ),
  ]),

  '정류장·버스 번호 검색': GuideTour(TourFrom.busLive, [
    TourStep(Spot.text('정류장·버스 번호 검색'), "'정류장·버스 번호 검색'을 누르세요."),
    TourStep(
      Spot.icon(Icons.directions_bus_rounded),
      '“513”을 치고 키보드의 검색을 누르세요. 결과가 나오면 맨 위 버스를 누르세요.',
    ),
  ], done: '같은 칸에 “교원대”처럼 정류장 이름을 쳐도 돼요.'),

  '정류장 즐겨찾기': GuideTour(TourFrom.busLive, [
    TourStep(Spot.text('정류장·버스 번호 검색'), "'정류장·버스 번호 검색'을 누르세요."),
    TourStep(
      Spot.icon(Icons.place_outlined),
      '“교원대”를 치고 키보드의 검색을 누르세요. 결과가 나오면 맨 위 정류장을 누르세요.',
    ),
    TourStep(
      Spot.tip('즐겨찾기'),
      '오른쪽 위 별을 누르세요. 이 정류장이 즐겨찾기에 들어가요.',
      absent: '이미 즐겨찾기한 정류장이에요. 별을 누르면 빠지고, 한 번 더 누르면 다시 들어가요.',
    ),
  ], done: '별을 한 번 더 누르면 즐겨찾기에서 빠져요.'),

  // 별은 글자도 이름도 없어 그림으로 찾는다.
  '노선 즐겨찾기': GuideTour(TourFrom.busLive, [
    TourStep(
      Spot.icon(Icons.star_border),
      '자주 타는 버스 카드의 별을 누르세요. 별이 노랗게 바뀌어요.',
      absent: '지금은 별을 누를 버스 카드가 없어요. 버스가 다닐 때 다시 해 보세요.',
    ),
  ], done: '노란 별을 다시 누르면 즐겨찾기에서 빠져요.'),

  // 정류장 줄을 길게 눌러 정한 것은 이 폰에만 저장된다.
  '노선도': GuideTour(TourFrom.busLive, [
    TourStep(
      Spot.key('tour-bus-card'),
      '버스 카드를 누르세요. 그 버스의 노선도가 열려요.',
      absent: '지금은 오는 버스가 없거나 정보를 못 받았어요. 버스가 다닐 때 다시 해 보세요.',
    ),
    TourStep(
      Spot.key('tour-route-stop'),
      "정류장을 길게 누르세요. 누를 때마다 이름 옆에 '주요거점'이 붙었다 떨어져요.",
      move: TourMove.hold,
    ),
  ], done: '같은 정류장을 다시 길게 누르면 표시가 없어져요.'),

  '버스 시간표': GuideTour(TourFrom.busTime, [
    TourStep(Spot.text('514번'), "'514번'을 누르세요. 514번 시간표로 바뀌어요."),
    TourStep(Spot.text('평일'), "'평일'을 누르세요. 평일에 다니는 시각이 나와요."),
    TourStep(Spot.text('동부종점 출발'), "'동부종점 출발'을 누르세요. 학교로 들어오는 차로 바뀌어요."),
  ]),

  '내가 타는 정류장 시각': GuideTour(TourFrom.busTime, [
    TourStep(Spot.text('513번'), "'513번'을 누르세요."),
    TourStep(Spot.text('동부종점 출발'), "'동부종점 출발'을 누르세요. 아래에 중간 정류장이 나와요."),
    TourStep(Spot.text('고속버스터미널'), "'고속버스터미널'을 누르세요. 아래 시각이 그곳을 지나는 때로 바뀌어요."),
  ]),

  // 종을 누르면 시스템 권한 화면이 뜰 수 있어 보기만 한다.
  '출발 알람': GuideTour(TourFrom.busTime, [
    TourStep(
      Spot.icon(Icons.notifications_none_rounded),
      '탈 버스의 시각 옆 종을 누르세요.',
      absent: "오늘 남은 차가 없으면 종이 안 보여요. '평일'과 '휴일' 가운데 다른 쪽을 눌러 보세요.",
    ),
    TourStep(
      Spot.text('10분 전'),
      "'10분 전'을 누르면 알람이 맞춰져요. 연습이면 다 본 뒤 '닫기'를 누르세요.",
      move: TourMove.look,
    ),
  ], done: "맞춘 알람은 같은 종을 눌러 '알람 취소하기'로 없애요."),

  // 막차 칩은 목록 맨 끝이라 아래로 내려야 생긴다.
  '막차와 첫차': GuideTour(TourFrom.busTime, [
    TourStep(Spot.text('513번'), "'513번'을 누르세요."),
    TourStep(
      Spot.text('막차'),
      "시간표 맨 아래까지 내려 보세요. 마지막 시각 옆에 '막차'가 붙어 있어요.",
      move: TourMove.look,
      absent: "맨 아래에도 없으면 오늘 차가 끝난 거예요. '평일'과 '휴일' 가운데 다른 쪽을 눌러 보세요.",
    ),
  ]),

  // 콜버스 창에는 예약·전화 단추가 없다.
  '콜버스 시간표': GuideTour(TourFrom.busTime, [
    TourStep(Spot.text('콜버스'), "노선 줄 오른쪽 끝의 '콜버스'를 누르세요."),
    TourStep(
      Spot.text('오송콜버스 (前 52번)'),
      "'오송콜버스 (前 52번)'을 누르세요. 오송 쪽 시간으로 바뀌어요.",
    ),
  ]),

  // 오는 차 가운데 저상버스가 있을 때만 보인다. 버스가 많은 정류장으로 찾는다.
  '저상버스 표시': GuideTour(TourFrom.busLive, [
    TourStep(Spot.text('정류장·버스 번호 검색'), "'정류장·버스 번호 검색'을 누르세요."),
    TourStep(
      Spot.icon(Icons.place_outlined),
      '“고속버스터미널”을 치고 키보드의 검색을 누르세요. 결과에서 맨 위 정류장을 누르세요.',
    ),
    TourStep(
      Spot.text('저상'),
      "줄 오른쪽 끝에 '저상'이 적힌 차가 저상버스예요.",
      move: TourMove.look,
      absent: '지금은 이 정류장으로 오는 저상버스가 없어요. 낮에 다시 보세요.',
    ),
  ]),

  // ── 캠퍼스맵 ── 누를 곳은 assets/map3d/index.html의 선택자다. 폰에서는 아래 카드가 접힌 채 시작한다.
  // 검색 결과 단추의 글자는 앞 딱지 + 이름이라 '장소정문', '3F302'처럼 붙는다.
  '3D 지도 움직이기': GuideTour(TourFrom.map, [
    TourStep(
      Spot.web('#cv'),
      '한 손가락으로 지도를 왼쪽으로 밀어 보세요. 지도가 따라 움직여요.',
      move: TourMove.left,
    ),
    TourStep(
      Spot.web('#cv'),
      '이번에는 두 손가락을 벌려 보세요. 건물이 가까워져요.',
      move: TourMove.pinch,
    ),
  ]),

  // 전화 줄은 a라 .row[data-r]에서 빠진다.
  '길찾기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “도서관”을 적어 보세요.'),
    TourStep(Spot.web('#body .row[data-r]'), '“도서관”을 적고 맨 위의 결과를 누르세요.'),
    TourStep(Spot.web('#go'), "'길찾기'를 누르세요. 위치를 물으면 허용해 주세요."),
    TourStep(
      Spot.web('#head'),
      "걷는 시간이 여기에 나와요. 내 위치를 모르면 '출발' 줄에서 출발지를 골라요.",
      move: TourMove.look,
    ),
  ]),

  '정문, 후문, 대운동장 찾기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “정문”을 적어 보세요.'),
    TourStep(Spot.web('장소정문'), "“정문”을 적고 '장소'라고 적힌 결과를 누르세요."),
    TourStep(
      Spot.web('#go'),
      "정문으로 왔어요. 걸어가려면 여기 '길찾기'를 누르면 돼요.",
      move: TourMove.look,
    ),
  ]),

  // 지도 밖이면 안내만 뜬다.
  '내 위치': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#mb'), '과녁 모양 단추를 누르세요. 위치를 물으면 허용해 주세요.'),
    TourStep(
      Spot.web('#mb'),
      '학교 둘레에 있으면 지도에 파란 점이 나타나요. 밖에 있으면 안내만 나와요.',
      move: TourMove.look,
    ),
  ]),

  // 자연과학관은 1~4층이 있다.
  '강의실과 층 찾기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “자연관 302”를 적어 보세요.'),
    TourStep(Spot.web('3F302'), '“자연관 302”를 적고 302호 결과를 누르세요.'),
    TourStep(Spot.web('#rail [data-l="2"]'), "3층이 열렸어요. '2F'를 누르면 2층으로 바뀌어요."),
  ]),

  '초성과 줄임말로 찾기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “ㄷㅅ”만 적어 보세요.'),
    TourStep(
      Spot.web('#body .row[data-r]'),
      '“ㄷㅅ”을 적으면 도서관처럼 초성이 맞는 곳이 나와요. 하나를 누르세요.',
    ),
  ]),

  // 연락처 줄을 누르면 전화로 나가므로 보기만 한다.
  '지도에서 전화 걸기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “학적”을 적어 보세요.'),
    TourStep(
      Spot.web('#body a.row'),
      '“학적”을 적으면 담당자 번호가 나와요. 이 줄을 누르면 전화로 이어져요.',
      move: TourMove.look,
    ),
  ]),

  // 자료에 없는 호수를 적어도 그 층을 연다.
  '구름다리로 건너가기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “인문관 201”을 적어 보세요.'),
    TourStep(Spot.web('2F201'), '“인문관 201”을 적고 201호 결과를 누르세요. 인문과학관 2층이 열려요.'),
    TourStep(Spot.web('#rl [data-go]'), '구름다리로 이어진다는 줄을 누르세요.'),
    TourStep(Spot.web('#head'), '다리를 건너 종합교육관 1층으로 왔어요.', move: TourMove.look),
  ]),

  '편의시설': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#seg [data-m="f"]'), "위쪽의 '편의시설'을 누르세요."),
    TourStep(
      Spot.web('#body .row[data-f]'),
      '이름 아래에 여는 시간이 나와요. 가 보고 싶은 곳을 누르세요.',
    ),
    TourStep(
      Spot.web('#head'),
      '그 자리로 왔어요. 지금 여는지도 여기에 나와요.',
      move: TourMove.look,
    ),
  ]),

  '계절 바꿔 보기': GuideTour(TourFrom.map, [
    TourStep(
      Spot.web('#sn'),
      '오른쪽의 계절 이름을 누르세요.',
      absent: '단추가 안 보이면 아래 카드를 쓸어내려 접어 보세요.',
    ),
    TourStep(Spot.web('봄'), "'봄'을 누르세요. 잠시 뒤 봄 풍경으로 바뀌어요."),
    TourStep(Spot.web('#sn'), '되돌려 볼게요. 계절 이름을 한 번 더 누르세요.'),
    TourStep(Spot.web('날짜에 맞춤'), "'날짜에 맞춤'을 누르면 지금 계절로 돌아와요."),
  ]),

  // 낮은 화면에서는 카드가 펴져 있으면 이름표 단추가 숨는다.
  '이름표 끄기, 전체 보기, 나침반': GuideTour(TourFrom.map, [
    TourStep(
      Spot.web('#nb'),
      '이름표 단추를 누르세요. 건물 이름이 사라져요.',
      absent: '단추가 안 보이면 아래 카드를 쓸어내려 접어 보세요.',
    ),
    TourStep(Spot.web('#nb'), '한 번 더 누르면 이름이 다시 나와요.'),
    TourStep(Spot.web('#all'), '이 단추를 누르면 학교 전체가 한눈에 보여요.'),
    TourStep(Spot.web('#north'), '나침반을 누르면 북쪽이 위로 와요.'),
  ]),

  // 카드는 접힌 채 시작하므로 펴기부터 한다.
  '카드 접어 넓게 보기': GuideTour(TourFrom.map, [
    TourStep(
      Spot.web('#head'),
      '아래 카드의 머리를 위로 쓸어올리세요. 목록이 펴져요.',
      move: TourMove.up,
    ),
    TourStep(
      Spot.web('#head'),
      '이제 아래로 쓸어내리세요. 카드가 접혀 지도가 넓어져요.',
      move: TourMove.down,
    ),
  ]),

  '그림 지도로 바꾸기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#bk'), '검색창 왼쪽의 단추를 누르세요. 그림 지도로 바뀌어요.'),
    TourStep(Spot.tip('3D 둘러보기'), "'3D'를 누르면 3D 지도로 돌아와요."),
  ]),

  // 3D 지도가 꺼져 있으면 첫 걸음은 저절로 넘어간다.
  '건물 그림자와 걷는 거리': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#bk'), '검색창 왼쪽의 단추를 눌러 그림 지도로 바꾸세요.'),
    TourStep(Spot.tip('지도 도구 더보기'), '점 세 개 단추를 누르면 도구가 펼쳐져요.'),
    TourStep(Spot.tip('시간별 그림자 보기'), '해 모양을 누르세요. 건물마다 그림자가 생겨요.'),
    TourStep(
      Spot.key('tour-shadow-time'),
      '막대를 옆으로 끌어 보세요. 시각에 따라 그림자가 움직여요.',
      move: TourMove.right,
    ),
  ], done: "해 모양을 한 번 더 누르면 꺼지고, '3D'를 누르면 3D 지도로 돌아가요."),

  '한 번에 찾는 돋보기': GuideTour(TourFrom.map, [
    TourStep(Spot.tip('검색'), '오른쪽 위의 돋보기를 누르세요.'),
    TourStep(Spot.text('자연과학관'), "“자연관”을 적고 '자연과학관'을 누르세요. 건물 안내가 열려요."),
  ]),

  // '지금 연 곳'은 한 번 더 누르면 풀린다.
  '장소 목록과 지금 연 곳': GuideTour(TourFrom.map, [
    TourStep(Spot.text('장소'), "위쪽의 '장소'를 누르세요."),
    TourStep(Spot.text('부속시설'), "'부속시설'을 누르면 식당과 카페 목록이 나와요."),
    TourStep(Spot.text('지금 연 곳'), "'지금 연 곳'을 누르세요. 문 연 곳만 남아요."),
    TourStep(Spot.text('지금 연 곳'), '한 번 더 누르면 모두 다시 나와요.'),
  ]),

  '목록을 내 마음대로': GuideTour(TourFrom.map, [
    TourStep(Spot.text('장소'), "위쪽의 '장소'를 누르세요."),
    TourStep(Spot.text('건물'), "'건물'을 누르면 건물 목록이 나와요."),
    TourStep(
      Spot.text('대학본부'),
      "'대학본부' 줄을 왼쪽으로 밀어 보세요. 목록에서 숨겨져요.",
      move: TourMove.left,
    ),
    TourStep(
      Spot.text('숨김 1개 해제'),
      "'숨김 1개 해제'를 누르면 다시 나타나요.",
      absent: '위쪽의 숨김 해제 단추를 누르면 숨긴 건물이 모두 나타나요.',
    ),
  ]),

  // ── 숨은 이스터에그 ──

  // 버스의 기점이 교원문화관 앞이라 거기로 간 뒤 카드를 접고 본다.
  '길을 달리는 버스': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “교원문화관”을 적어 보세요.'),
    TourStep(Spot.web('#body .row[data-r]'), '“교원문화관”을 적고 맨 위의 결과를 누르세요.'),
    TourStep(Spot.web('#head'), '카드를 쓸어내려 지도를 넓게 보세요.', move: TourMove.down),
    TourStep(
      Spot.web('#cv'),
      '앞길을 잠시 지켜보세요. 버스가 와서 서고 다시 떠나요.',
      move: TourMove.look,
    ),
  ]),

  '일하는 공사장': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#q'), '검색창을 누르고 “융합교육센터”를 적어 보세요.'),
    TourStep(Spot.web('#body .row[data-r]'), "“융합교육센터”를 적고 'AI 융합교육센터'를 누르세요."),
    TourStep(
      Spot.web('#body [data-plan="1"]'),
      "크레인이 일하고 있어요. '완공 후'를 눌러 보세요.",
    ),
    TourStep(Spot.web('#cv'), '건물이 층층이 올라가요. 끝까지 지켜보세요.', move: TourMove.look),
  ], done: "'지금 (공사 중)'을 누르면 공사장으로 돌아가요."),

  '철마다 옷 갈아입는 캠퍼스': GuideTour(TourFrom.map, [
    TourStep(
      Spot.web('#sn'),
      '다른 계절을 미리 볼까요? 오른쪽의 계절 이름을 누르세요.',
      absent: '단추가 안 보이면 아래 카드를 쓸어내려 접어 보세요.',
    ),
    TourStep(Spot.web('가을'), "'가을'을 누르세요. 잠시 뒤 나무에 단풍이 들어요."),
    TourStep(Spot.web('#sn'), '되돌려 볼게요. 계절 이름을 한 번 더 누르세요.'),
    TourStep(Spot.web('날짜에 맞춤'), "'날짜에 맞춤'을 누르면 지금 계절로 돌아와요."),
  ]),

  // ── 자취방 ──

  // '모든 구역' 단추는 값이 비었다.
  '3D 지도에서 집 고르기': GuideTour(TourFrom.map, [
    TourStep(Spot.web('#seg [data-m="h"]'), "위쪽의 '자취방'을 누르세요."),
    TourStep(
      Spot.web('#body .chips [data-zone]:not([data-zone=""])'),
      '구역 하나를 누르세요. 그 구역의 집만 남아요.',
    ),
    TourStep(
      Spot.web('#body .row[data-h]'),
      '마음에 드는 집을 누르세요. 위의 막대로 금액도 정할 수 있어요.',
      absent: '조건에 맞는 집이 없어요. 막대를 오른쪽으로 끌어 금액을 올려 보세요.',
    ),
    TourStep(Spot.web('#body [data-open]'), "'앱에서 이 집 열기'를 누르면 집 상세가 열려요."),
  ]),
  // 모두 홈의 '자취방'에서 '목록 보기'로 들어간다. 첫 집은 연락처와 시세가 다 있는 집이다.
  '자취방 지도': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('원룸 이름 검색 (예: ㄷㅅ, 다솜빌, 해오름)'),
      '지도에서 바로 눌러도 되지만, 이번엔 검색 칸을 눌러 보세요.',
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(Spot.text('상세보기 ›'), '“다솜빌”을 적고, 아래에 나온 집을 눌러 보세요.'),
  ], done: '“ㄷㅅ”처럼 첫소리만 적어도 찾아져요.'),
  '내 조건에 맞는 집': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(Spot.tip('내 조건 찾기'), '오른쪽 위의 조절 단추를 눌러 보세요.'),
    TourStep(Spot.text('원룸'), "방 구조에서 '원룸'을 눌러 보세요."),
    TourStep(Spot.key('tour-house-filter'), '맞는 집이 몇 곳인지 나와요. 눌러서 목록을 보세요.'),
  ], done: "지도 위쪽의 '초기화'를 누르면 조건이 풀려요."),
  '시세를 지도에 띄우기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('시세 뱃지'),
      "'시세 뱃지'를 눌러 보세요. 지도의 원룸에 금액이 떠요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(Spot.text('목록 보기'), "이번엔 아래의 '목록 보기'를 눌러 보세요."),
    TourStep(Spot.icon(Icons.sort_rounded), '여기를 누르고 줄 세울 순서를 골라 보세요.'),
  ], done: "'시세 뱃지'를 한 번 더 누르면 금액이 사라져요."),
  // 찜 단추는 글자에 숫자가 들어 표시로 찾는다.
  '찜과 비교함': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house-heart'),
      '하트를 눌러 보세요. 빨갛게 차면 찜한 집이에요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(Spot.key('tour-house-favs'), '위쪽의 찜 단추를 눌러 보세요. 찜한 집만 남아요.'),
  ], done: '찜 단추를 다시 누르면 모두 보이고, 하트를 다시 누르면 찜이 풀려요.'),
  '발품 수첩': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house'),
      '이 집을 눌러 보세요. 집 상세가 열려요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(
      Spot.text('발품 수첩'),
      "'발품 수첩'을 눌러 보세요. 확인할 것들이 나와요.",
      absent: '이 집에는 수첩이 없어요. 창을 닫고 다른 집을 눌러 보세요.',
    ),
  ], done: "표시한 뒤 '내 발품 수첩 저장하기'를 눌러야 남아요."),
  // 전화·문자 앱은 열지 않는다.
  '집주인에게 연락하기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house'),
      '이 집을 눌러 보세요. 집 상세가 열려요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(
      Spot.text('직거래 문자'),
      "'직거래 문자'를 눌러 보세요. 바로 보내지지 않고 글부터 보여 줘요.",
      absent: '이 집은 등록된 번호가 없어요. 창을 닫고 다른 집을 눌러 보세요.',
    ),
  ], done: "글을 고치거나 '내용 복사'로 옮겨 쓸 수도 있어요."),
  // 시세가 있는 집에만 있다.
  '기숙사비와 견주기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house'),
      '이 집을 눌러 보세요. 집 상세가 열려요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(
      Spot.text('주거비만'),
      "'주거비만'을 눌러 보세요. 기숙사 밥값을 더해 다시 견줘요.",
      absent: '이 집은 아직 시세가 없어요. 창을 닫고 금액이 적힌 집을 눌러 보세요.',
    ),
  ]),
  '계약 전에 볼 것': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house'),
      '이 집을 눌러 보세요. 집 상세가 열려요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(
      Spot.text('자취방 직거래 계약 7대 체크리스트'),
      '이 줄을 눌러 보세요. 계약 전에 챙길 것이 하나씩 나와요.',
      absent: '이 집에는 없어요. 창을 닫고 다른 집을 눌러 보세요.',
    ),
  ]),
  // 적는 창만 연다. 보내는 단추는 가리키지 않는다.
  '시세와 후기 알려 주기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house'),
      '이 집을 눌러 보세요. 집 상세가 열려요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(
      Spot.text('제보하기'),
      "'제보하기'를 눌러 보세요. 적는 창만 열리고 아직 보내지 않아요.",
      absent: '이 집은 제보를 받지 않아요. 창을 닫고 다른 집을 눌러 보세요.',
    ),
  ], done: '지금 알려 줄 것이 없으면 창을 그냥 닫으세요.'),
  // 누르면 휴대폰의 공유 창이 떠서 보기만 한다.
  '집 정보 보내기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('자취방'), "빠른 실행에서 '자취방'을 눌러 보세요."),
    TourStep(
      Spot.text('목록 보기'),
      "아래의 '목록 보기'를 눌러 보세요.",
      absent: '지도를 불러오고 있어요. 잠시만 기다려 주세요.',
    ),
    TourStep(
      Spot.key('tour-house'),
      '이 집을 눌러 보세요. 집 상세가 열려요.',
      absent: "목록이 비었어요. 위쪽의 '초기화'를 눌러 조건을 풀어 보세요.",
    ),
    TourStep(
      Spot.tip('공유하기'),
      '이 단추로 집 정보를 보내요. 누르면 보낼 앱을 고르는 창이 떠요.',
      move: TourMove.look,
    ),
  ]),
  // ── 시간표 ── 모두 홈 빠른 실행에서 시작한다.

  // 추천은 적는 동안만 뜬다. “교육심리”를 적으면 추천이 '교육심리학' 하나뿐이다.
  '내 시간표': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(Spot.key('timetable-add'), "'수업 추가'를 누르세요. 수업을 적는 창이 열려요."),
    TourStep(Spot.key('course-name'), "'과목 이름' 칸을 누르세요."),
    TourStep(Spot.text('교육심리학'), '“교육심리”를 적고, 아래에 뜬 추천 이름을 누르세요.'),
  ], done: "요일과 시각을 고르고 '저장'을 누르면 표에 들어가요. 연습이면 그냥 닫으세요."),

  // '메뉴 표시'는 안드로이드 기본 메뉴 단추의 이름이다. 사진을 고른 뒤에도 확인 화면에서
  // 눌러야 저장된다.
  '캡처로 한 번에 넣기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(Spot.tip('메뉴 표시'), '오른쪽 위 메뉴를 누르세요.'),
    TourStep(
      Spot.text('캡처로 가져오기'),
      "'캡처로 가져오기'를 누르면 사진첩이 열려요. 에브리타임 시간표 캡처를 고르세요.",
    ),
  ], done: '캡처가 없으면 사진첩을 닫아도 돼요. 밝은 화면을 캡처한 것만 읽어요.'),

  // 목록 단추는 호실 자료가 있는 건물을 골라야 생긴다. '교양학관'은 자료가 있고
  // 목록 위쪽이라 바로 보인다.
  '강의실 골라 넣기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(Spot.key('timetable-add'), "'수업 추가'를 누르세요."),
    TourStep(Spot.text('건물'), "'건물' 칸을 누르세요."),
    TourStep(Spot.text('교양학관'), "목록에서 '교양학관'을 누르세요."),
    TourStep(Spot.tip('목록에서 고르기'), "'강의실' 칸에 목록 단추가 생겼어요. 눌러 보세요."),
  ], done: '호실을 누르면 강의실 칸에 들어가요. 연습이면 저장하지 않고 닫으세요.'),

  // 저장 전이라 남는 것이 없다.
  '여러 번 듣는 수업, 시간 없는 수업': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(Spot.key('timetable-add'), "'수업 추가'를 누르세요."),
    TourStep(Spot.text('시간 추가'), "'시간 추가'를 누르세요. 요일마다 시각과 강의실을 따로 정해요."),
    TourStep(Spot.tip('이 시간 빼기'), '필요 없는 시간은 이 단추로 빼요. 하나 빼 보세요.'),
  ], done: '교육실습처럼 시간이 없는 과목은 시간을 모두 빼고 저장해요. 표 아래에 나와요.'),

  // '지도에서 보기'는 건물이 있는 수업에만 있다.
  '강의실을 지도에서 보기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(
      Spot.key('tour-class-on-map'),
      '표에서 이 수업을 누르세요.',
      absent: "건물을 고른 수업이 아직 없어요. '수업 추가'로 건물까지 넣은 뒤 다시 해보세요.",
    ),
    TourStep(Spot.text('지도에서 보기'), "'지도에서 보기'를 누르세요. 강의실 건물이 지도에 나와요."),
  ], done: '수업을 고치거나 지우는 단추도 방금 그 창에 있어요.'),

  // 메뉴 항목은 보기만 한다. 잘못 눌러도 확인 창이 먼저 뜬다.
  '새 학기 시작': GuideTour(TourFrom.home, [
    TourStep(Spot.text('시간표'), "빠른 실행에서 '시간표'를 누르세요."),
    TourStep(Spot.tip('메뉴 표시'), '오른쪽 위 메뉴를 누르세요.'),
    TourStep(
      Spot.text('새 학기 시작'),
      '새 학기가 되면 여기를 눌러 시간표를 모두 비워요. 지금은 보기만 하세요.',
      move: TourMove.look,
    ),
  ], done: '눌러도 정말 지울지 먼저 물어봐요. 지운 시간표는 되돌릴 수 없어요.'),

  // ── 일정 ──
  // '전체보기'는 청람 공지사항에도 있어 화면 읽기 이름(제목 + 단추 글자)으로 찾는다.
  '학사일정 달력': GuideTour(TourFrom.home, [
    TourStep(Spot.tip('학사일정 & D-DAY 전체보기'), "'학사일정 & D-DAY' 옆 '전체보기'를 누르세요."),
    TourStep(Spot.icon(Icons.chevron_right), '이 단추를 눌러 다음 달로 넘겨 보세요.'),
    TourStep(
      Spot.key('tour-calendar-legend'),
      '날짜 아래 점은 학사일정이에요. 색을 보면 시험인지 방학인지 알 수 있어요.',
      move: TourMove.look,
    ),
  ], done: '달력 아래 학사일정 목록에서 하나를 누르면 그날로 가요.'),

  // 추가는 보기만 한다. 제목이 비면 저장되지 않는다.
  'D-day(디데이) 만들기': GuideTour(TourFrom.home, [
    TourStep(Spot.tip('학사일정 & D-DAY 전체보기'), "'학사일정 & D-DAY' 옆 '전체보기'를 누르세요."),
    TourStep(Spot.tip('D-day 추가'), '오른쪽 위 알람 단추를 누르세요.'),
    TourStep(Spot.icon(Icons.calendar_today), '“종강”처럼 제목을 적고, 날짜를 눌러 바꿔 보세요.'),
    TourStep(
      Spot.text('추가'),
      "날짜를 고른 뒤 '추가'를 누르면 남은 날을 세어 줘요. 제목이 있어야 만들어져요.",
      move: TourMove.look,
    ),
  ], done: "'취소'를 누르면 만들지 않아요. 만든 D-day는 왼쪽으로 밀면 지워져요."),

  // 15일은 어느 달에나 있다. 첫 줄은 제목에 날짜가 붙어 설명으로 찾는다.
  '개인 일정': GuideTour(TourFrom.home, [
    TourStep(Spot.tip('학사일정 & D-DAY 전체보기'), "'학사일정 & D-DAY' 옆 '전체보기'를 누르세요."),
    TourStep(Spot.text('15'), '일정을 넣을 날짜를 골라요. 15일을 눌러 보세요.'),
    TourStep(Spot.tip('일정·D-day 추가'), '오른쪽 아래 + 단추를 누르세요.'),
    TourStep(
      Spot.text('선택한 날짜에 개인 메모·일정 기록'),
      "'개인 일정 추가'를 누르세요. 제목을 적는 창이 열려요.",
    ),
  ], done: "제목을 적고 '추가'를 누르면 들어가요. 넣은 일정은 길게 누르면 지울 수 있어요."),
  // 둘째 걸음은 학과를 아직 안 고른 사람이 다 고를 때까지 기다린다. 이미 골랐으면 바로
  // 넘어간다. 2월에는 입학년도부터 골라야 학과 칸이 나와서 칸 하나를 짚지 않는다.
  '학사 길잡이': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.icon(Icons.expand_more_rounded),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(
      Spot.icon(Icons.expand_more_rounded),
      '제목 아래의 학번과 학과를 눌러 보세요. 고치는 창이 열려요.',
    ),
  ], done: "바꾼 뒤 '저장'을 눌러야 적용돼요. 바꿀 게 없으면 창을 닫으세요."),
  // 모든 학년도·학과 표에 있는 칸이다.
  '졸업까지 남은 학점': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.text('졸업요건'),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(Spot.text('졸업요건'), "위쪽의 '졸업요건'을 눌러 보세요."),
    TourStep(
      Spot.key('earned:교양>청람역량'),
      '청람역량에서 들은 학점을 이 칸에 적어 보세요.',
      absent: "'교양'을 눌러 펼치면 적는 칸이 나와요.",
    ),
  ], done: "숫자를 넣으면 맨 위의 '남은 학점'이 줄어요. 지우면 돌아와요."),
  // 처음엔 늘 접혀 있다.
  '교원자격·졸업 점검': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.text('졸업요건'),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(Spot.text('졸업요건'), "위쪽의 '졸업요건'을 눌러 보세요."),
    TourStep(Spot.text('점검 항목'), "아래쪽의 '점검 항목'을 눌러 펼쳐 보세요."),
  ]),
  '남은 학기 설계': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.text('졸업요건'),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(Spot.text('졸업요건'), "위쪽의 '졸업요건'을 눌러 보세요."),
    TourStep(
      Spot.text('남은 학기 설계'),
      "'남은 학기 설계'를 눌러 보세요. 안 들은 과목을 남은 학기에 나눠 줘요.",
    ),
  ]),
  // 줄의 제목은 학기라 바뀐다.
  '학기별 과목': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.key('open-semesters'),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(Spot.key('open-semesters'), "'학기별 과목'을 눌러 보세요. 지금 학기 과목부터 나와요."),
    TourStep(Spot.key('sem-3-1'), '3학년 1학기를 눌러 보세요. 그 학기 과목으로 바뀌어요.'),
  ], done: "들은 과목의 네모를 누르면 '졸업요건' 학점에 더해져요. 학점으로 이미 넣은 과목은 누르지 마세요."),
  // 답은 기기 안에서만 찾는다.
  '학사 질문하기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.text('찾아보기'),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(Spot.text('찾아보기'), "위쪽의 '찾아보기'를 눌러 보세요."),
    TourStep(Spot.text('남은 학점은?'), "'남은 학점은?'을 눌러 보세요. 내 정보로 바로 답해 줘요."),
  ], done: '아래 칸에 직접 적어서 물어봐도 돼요.'),
  // 글쓰기는 시키지 않는다.
  '선배 팁과 비교과 정보': GuideTour(TourFrom.home, [
    TourStep(Spot.text('학사'), "빠른 실행에서 '학사'를 눌러 보세요."),
    TourStep(
      Spot.text('찾아보기'),
      "입학년도와 학과를 고르고 '저장'을 누르세요.",
      move: TourMove.wait,
    ),
    TourStep(Spot.text('찾아보기'), "위쪽의 '찾아보기'를 눌러 보세요."),
    TourStep(Spot.text('선배 팁 · 비교과 정보'), "맨 아래의 '선배 팁 · 비교과 정보'를 눌러 보세요."),
  ], done: "위쪽의 '비교과 정보'를 누르면 해외교육실습이나 봉사 글을 볼 수 있어요."),
  // ── 공지 ──
  '학교와 학과 공지를 한곳에서': GuideTour(TourFrom.home, [
    TourStep(Spot.text('공지'), "빠른 실행에서 '공지'를 눌러 보세요."),
    TourStep(
      Spot.text('전체 공지에서 제목 검색'),
      '찾는 공지가 있으면 여기에 제목의 낱말을 적어요.',
      move: TourMove.look,
    ),
    TourStep(Spot.text('학과·대학원'), "'학과·대학원'을 눌러 우리 과 공지로 가 보세요."),
    TourStep(Spot.text('공지사항'), "'공지사항'을 누르면 학교 공지로 돌아와요."),
  ]),
  // 즐겨찾기가 앞에 서고 그다음이 첫 빈 별이다.
  '게시판 즐겨찾기': GuideTour(TourFrom.home, [
    TourStep(Spot.text('공지'), "빠른 실행에서 '공지'를 눌러 보세요."),
    TourStep(
      Spot.icon(Icons.star_border_rounded),
      '게시판 이름 옆의 빈 별을 눌러 보세요. 별이 채워져요.',
      absent: '게시판 이름 줄을 왼쪽으로 밀면 빈 별이 나와요.',
    ),
  ], done: '채워진 별을 다시 누르면 즐겨찾기가 풀려요.'),
  '공지 저장': GuideTour(TourFrom.home, [
    TourStep(Spot.text('공지'), "빠른 실행에서 '공지'를 눌러 보세요."),
    TourStep(
      Spot.tip('공지 북마크 저장'),
      '글 오른쪽 위의 북마크를 눌러 저장해 보세요.',
      absent: '공지를 아직 못 불러왔어요. 인터넷 연결을 확인하고 기다려 주세요.',
    ),
    TourStep(Spot.tip('저장한 공지'), '위쪽의 북마크 단추를 누르면 저장한 글이 모여 있어요.'),
    TourStep(
      Spot.tip('북마크 해제'),
      '필요 없어진 글은 이 단추로 목록에서 빼요.',
      move: TourMove.look,
    ),
  ]),
  '키워드 알림': GuideTour(TourFrom.settings, [
    TourStep(Spot.text('공지 알림'), "'공지 알림'을 눌러 보세요."),
    TourStep(
      Spot.text('키워드 관리'),
      "'키워드 관리'를 눌러 보세요.",
      absent: "위쪽의 '새 공지 알림 받기'를 켜야 누를 수 있어요.",
    ),
    TourStep(Spot.text('키워드 입력 (예: 장학금)'), '이 칸을 누르고 “교환학생”을 적어 보세요.'),
    TourStep(
      Spot.text('추가'),
      "'추가'를 누르면 그때부터 목록의 낱말이 든 공지만 알려 줘요. 지금은 보기만 하세요.",
      move: TourMove.look,
    ),
  ], done: "정말 넣으려면 지금 '추가'를 누르세요. 넣은 낱말은 옆의 X를 누르면 지워져요."),
  // '시각 추가'는 모아 받기일 때만 있다.
  '알림을 정한 시각에 모아 받기': GuideTour(TourFrom.settings, [
    TourStep(Spot.text('공지 알림'), "'공지 알림'을 눌러 보세요."),
    TourStep(
      Spot.text('하루 중 지정한 시각에 모아서'),
      "'하루 중 지정한 시각에 모아서'를 눌러 보세요.",
      absent: "위쪽의 '새 공지 알림 받기'를 켜야 누를 수 있어요.",
    ),
    TourStep(
      Spot.text('시각 추가'),
      '받고 싶은 시각은 여기서 더해요. 여러 개도 돼요.',
      move: TourMove.look,
    ),
    TourStep(Spot.text('올라오는 즉시'), "'올라오는 즉시'를 누르면 바로 받기로 돌아가요."),
  ], done: '모아서 받으려면 다시 골라 두세요.'),

  // ── 그 밖에 ──
  '교직원 연락처': GuideTour(TourFrom.home, [
    TourStep(Spot.text('연락처'), "빠른 실행에서 '연락처'를 눌러 보세요."),
    TourStep(Spot.text('과 사무실'), "'과 사무실'을 누르면 학과만 모아 봐요."),
    TourStep(Spot.icon(Icons.school_rounded), '대학 이름을 눌러 펼쳐 보세요. 학과가 나와요.'),
    TourStep(
      Spot.icon(Icons.call),
      '이 줄을 누르면 전화 앱이 열려요. 지금은 보기만 해요.',
      move: TourMove.look,
    ),
  ]),
  '법률상식': GuideTour(TourFrom.home, [
    TourStep(Spot.text('법률상식'), "빠른 실행에서 '법률상식'을 눌러 보세요."),
    TourStep(Spot.text('계약할 때'), "위쪽의 '계약할 때'를 눌러 글을 추려 보세요."),
    TourStep(Spot.text('약속은 특약에 글로 남겨요'), "'약속은 특약에 글로 남겨요'를 눌러 보세요."),
    TourStep(Spot.tip('문구 복사'), '복사 단추를 눌러 보세요. 계약서에 붙여 넣을 수 있어요.'),
  ]),
  // 이 기관은 모든 주제에 나온다.
  '무료 상담 기관': GuideTour(TourFrom.home, [
    TourStep(Spot.text('법률상식'), "빠른 실행에서 '법률상식'을 눌러 보세요."),
    TourStep(
      Spot.text('대한법률구조공단'),
      '누르면 전화 앱이 열려요. 지금은 어디 있는지만 봐 두세요.',
      move: TourMove.look,
      absent: '목록을 맨 아래까지 내리면 상담 기관이 나와요.',
    ),
  ]),
  '공연·행사': GuideTour(TourFrom.home, [
    TourStep(Spot.text('공연·행사'), "빠른 실행에서 '공연·행사'를 눌러 보세요."),
    TourStep(
      Spot.key('tour-event'),
      '행사 카드를 눌러 보세요. 자세한 내용이 열려요.',
      absent: '지금은 올라온 행사가 없어요. 생기면 여기에 카드로 나와요.',
    ),
    TourStep(
      Spot.icon(Icons.schedule),
      '날짜와 장소를 여기서 확인해요.',
      move: TourMove.look,
    ),
  ]),

  // ── 홈 위젯 ──
  // 없음: 위젯 넣기 · 식단 위젯 · 버스 위젯 두 가지 · 위젯 넓게 쓰기 · 공지 위젯 ·
  // 잠금화면 위젯 — 휴대폰 홈 화면과 잠금화면에서 하는 일이다.
  // 투명도는 아이폰에 없어 건너뛴다.
  '위젯 꾸미기': GuideTour(TourFrom.settings, [
    TourStep(Spot.text('홈 위젯'), "'홈 위젯'을 눌러 보세요."),
    TourStep(
      Spot.key('tour-widget-alpha'),
      '동그라미를 오른쪽으로 밀어 보세요. 위쪽 미리보기가 비쳐 보여요.',
      move: TourMove.right,
    ),
    TourStep(Spot.text('다크'), "'다크'를 눌러 보세요. 위젯이 어두워져요."),
    TourStep(Spot.text('시스템'), "'시스템'을 누르면 휴대폰 밝기를 따라가요."),
  ], done: '바꾼 모양은 홈 화면 위젯에 바로 적용돼요. 언제든 다시 고르면 돼요.'),
  '위젯이 예전 내용일 때': GuideTour(TourFrom.settings, [
    TourStep(Spot.text('홈 위젯'), "'홈 위젯'을 눌러 보세요."),
    TourStep(Spot.text('위젯 데이터 즉시 업데이트'), "'위젯 데이터 즉시 업데이트'를 누르면 식단을 새로 받아요."),
  ]),

  // ── 설정 ──
  '탭 순서와 시작 화면': GuideTour(TourFrom.settings, [
    TourStep(Spot.text('하단 탭 순서 및 시작화면'), "'하단 탭 순서 및 시작화면'을 눌러 보세요."),
    TourStep(
      Spot.icon(Icons.drag_handle_rounded),
      '맨 위 탭의 줄무늬를 잡고 아래로 끌어 보세요. 순서가 바뀌어요.',
      move: TourMove.down,
    ),
    TourStep(Spot.text('완료'), "'완료'를 누르면 아래 탭 순서가 바뀌어요."),
  ], done: '되돌리려면 같은 화면에서 다시 끌어 옮기세요.'),
  '다크 모드와 앱 색': GuideTour(TourFrom.settings, [
    TourStep(Spot.text('다크'), "'앱 테마'에서 '다크'를 눌러 보세요. 화면이 어두워져요."),
    TourStep(Spot.text('라이트'), "이번에는 '라이트'를 눌러 밝게 돌려 보세요."),
    TourStep(
      Spot.key('tour-colors'),
      '마음에 드는 색을 누르면 앱 색이 바로 바뀌어요.',
      move: TourMove.look,
      absent: "'무지개 모드'가 켜져 있으면 색을 고를 수 없어요.",
    ),
  ], done: "휴대폰 밝기를 따라가게 하려면 '시스템'을 고르세요."),
  '오로라 배경': GuideTour(TourFrom.settings, [
    TourStep(
      Spot.key('tour-aurora'),
      '여기를 눌러 보세요. 누른 자리에서 빛이 퍼져요. 홈, 식단, 버스에서도 그래요.',
    ),
    TourStep(
      Spot.text('배경 자세히 보기'),
      "'배경 자세히 보기'를 켜면 카드 뒤로도 빛이 비쳐요. 진하기는 '배경 강도'로 골라요.",
      move: TourMove.look,
    ),
  ], done: "빛이 없는 게 좋으면 '오로라 블리드'를 끄세요."),
  // 켤 때 광고가 나올 수 있어 보기만 한다.
  '무지개 모드': GuideTour(TourFrom.settings, [
    TourStep(
      Spot.key('tour-rainbow'),
      '이 스위치로 켜고 꺼요. 지금은 어디 있는지만 봐 두세요.',
      move: TourMove.look,
    ),
  ]),
  // 창에서 보내면 메일 앱이 열려 줄만 보여 준다.
  '의견 보내기': GuideTour(TourFrom.settings, [
    TourStep(
      Spot.text('사용자 의견 보내기'),
      '여기를 누르면 의견 적는 창이 열려요. 지금은 보기만 해요.',
      move: TourMove.look,
    ),
  ]),
  // 누르면 확인 창이 뜬다. 초기화는 시키지 않는다.
  '설정 초기화': GuideTour(TourFrom.settings, [
    TourStep(
      Spot.text('설정 초기화'),
      '여기를 누르면 정말 되돌릴지 한 번 더 물어봐요. 지금은 보기만 해요.',
      move: TourMove.look,
    ),
  ]),
};
