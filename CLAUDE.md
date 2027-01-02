# KNUE Mate — 작업 지침

한국교원대학교 학생용 Flutter 앱(`com.knue.knuemate`). Android는 Play 스토어,
iOS는 Codemagic으로 빌드한다(로컬 iOS 빌드 없음).

장애 대응(휴대폰만 있을 때)은 [docs/RUNBOOK.md](docs/RUNBOOK.md).
출시 순서는 [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md).

이 파일은 **어느 기기에서 열어도** 같이 읽히는 인수인계 노트다. 기기에 저장된
메모리는 따라오지 않으므로, 저장소를 따라다녀야 할 것은 여기 적는다.

## 확인 절차

고친 뒤에는 이 순서로 돌린다. 하나라도 건너뛰지 않는다.

```bash
flutter analyze lib test     # error·warning 0
flutter test                 # 전부 통과
flutter build apk --debug    # 실제로 빌드되는지
```

Android 리소스 축소: `android.r8.optimizedResourceShrinking=true`(gradle.properties).
이름 문자열로만 찾는 리소스(알림 아이콘 `ic_stat_notify`, 네이티브 광고 레이아웃)는
`res/raw/keep.xml`에 남겨 둔다 — 새로 이런 리소스를 쓰면 거기 더한다.
스플래시 `styles.xml`의 `windowLayoutInDisplayCutoutMode shortEdges`는 Android 15에서
지원 중단이라 뺐다. `flutter_native_splash:create`를 다시 돌리면 도로 생기니 또 지운다.

시작 화면 로고는 `SeasonSplash`(`lib/features/splash/season_splash.dart`)가 계절별 손글씨로 쓰고,
그 밑에 계절 이름(Spring·Summer·Autumn·Winter)을 먹색으로 이어 쓴다(사용자 결정, 2026-12-15).
`MaterialApp.builder`에서 홈 위에 덮으므로 앱 로딩은 밑에서 그대로 진행된다. 여름 = 기존 로고 색.
애니메이션은 `assets/splash/splash_{계절}_{light|dark}.webp`(53프레임 × 33ms, 1회 재생 —
프레임 수가 바뀌면 `splashFrameCountOf`도). 특별한 날(`splashSpecialOf`)엔 계절 이름 대신 다른 글씨를 쓴다:
할로윈(10/31) `Happy Halloween`·성탄절(12/24~25) `Merry Christmas`·3/2 `Welcome`(61프레임), 1주년 `1st Anniversary`(86프레임 — 케이크가 떨어지고 촛불이 켜진다).
**1주년은 2027년 1월 한 달만**이고 날짜는 코드에 있다(사용자 결정, 2027-01-02 — 2월 1일부터 저절로 겨울 그림). 홈 1주년 카드만 여전히
`app_settings/anniversary`를 따른다. 계절 이름 글씨체는 Satisfy(Apache 2.0, 그림으로만 들어감).
**프레임 길이는 그림에 적은 값보다 길게 나온다** — Flutter가 다음 화면 갱신까지 기다려서, 60Hz에서 33ms로 적은 칸은 33~50ms(가운데 값 47ms),
25ms로 적은 칸은 33ms로 나왔다(에뮬레이터에서 잼, 2027-01-02). 그래서 1주년·할로윈 그림만 25ms로 적었다. 나머지는 아직 33ms라 만든 속도보다 느리게
써진다(고치려면 `webpmux -duration 25`로 시간만 바꾼다). 느린 폰에선 덮개 밑의 홈까지 매 장 같이 그리느라 86장 중 36장만 나오고 걷혔다(코어 1개·그래픽
가속 없는 에뮬레이터). 그래서 덮인 동안 밑은 불러오기만 하고 그리지 않으며(`Visibility.maintain`), 무조건 걷는 시간은 `머무는 시간 + 400 + 70 × 프레임 수`ms다(머무는 시간 = 글씨를 다 쓴 뒤 250ms, 할로윈만 1300ms).
**할로윈의 박쥐·달은 그림이 아니라 앱이 그린다**(`halloween_bats.dart`, 사용자 요청 "박쥐가 퍼덕퍼덕 날아다니게" — 로고 상자 밖까지 날아야 해서).
자리는 순수 함수 `batPoseAt`이고 길목 표(`_bats`)로 정한다. 글씨가 다 써진 뒤엔 글자 앞을 막지 않는다(`halloween_bats_test`). 시작 화면은
`SPLASH_DAY=2027-10-31 flutter test test/splash_preview.dart`로 에뮬레이터 없이 그려 볼 수 있다(→ build/splash_preview/).
할로윈 글씨를 만든 코드는 `~/Work/40_KNUE_Mate/할로윈_시안/만드는_코드`(읽어보기.txt)에 있다. 밝은 그림은 뒤로 나는 박쥐가 비치지 않게 글씨를 불투명하게 구웠다.
한 번만 도는 그림은 `ImageCache`에 남아 있으면 다시 틀 때 마지막 장만 나온다 — 그래서 걷힐 때 `evict`한다(`_forget`).
**기기의 '동작 줄이기'는 따르지 않는다**(사용자 결정, 2027-01-02 — 켠 폰에서 M자·눈·자동차가 안 나와 고장으로 보였다). 끄는 곳은 둘이고 둘 다 있어야 한다(knue_motion.dart):
`IgnoreReduceMotion`(`MaterialApp.builder`)은 `MediaQuery.disableAnimationsOf`를 늘 거짓으로, `KnueBinding`(`main`)은 Flutter가 움직임을 20배 빨리 끝내는 것을 막는다.
3D 지도 페이지도 `prefers-reduced-motion`을 안 본다. 다만 자동차·버스는 가벼운 화질(`tier` 2 — 느린 폰은 저절로 내려가고 14일 기억한다)이나 90초 동안 안 만졌을 때는 여전히 쉰다. 위젯마다 남아 있는 `disableAnimationsOf` 갈래는 앱에서는 안 쓰인다 — 다시 따르게 하려면 이 둘을 뗀다.
1주년 그림만 투명이 아니라 시작 화면 바탕색이 칠해져 있다 — 바탕색을 바꾸면 그림도 다시 만든다(`season_splash_test`가 잡는다).
네이티브 스플래시는 바탕색만 깐다(`splash_blank.png`). 로고를 넣으면 로고가 두 번 나온다.

**이벤트 앱 아이콘**(2026-12-27, 사용자가 고름, 1024px, `assets/icons/knue_icon_<이벤트>.png`): 기존 로고는 그대로 두고 글씨 색·작은 장식만 바꿨다.
`christmas`(KNUE 진초록·Mate 빨강·금별) · `anniversary`(KNUE 초콜릿색·Mate는 분홍 크림 얹은 케이크 무늬 + 불 켠 숫자 1 초 + 색종이, 2027-01-02에 다시 그림) · `spring`(개강, 원래 로고 + 꽃잎 조금) ·
`halloween`(Mate 주황→보라·KNUE 검정 + 박쥐) · `halloween_night`(짙은 보라 바탕·주황 Mate·달과 박쥐). 스승의 날·추석은 아직 고르는 중.
만든 도구는 저장소에 없다(그림을 코드로 그려 합성) — 1주년 것만 `~/Work/40_KNUE_Mate/1주년_시안/만드는_코드`에 있고, 나머지를 고치려면 이 PNG를 바탕으로 다시 만든다.
pubspec 에셋 목록에 없어 앱 안에는 안 들어간다. **2027년 1월에 나가는 버전의 앱 아이콘은 `anniversary`다**(사용자 결정 — 1월 안에만).
되돌릴 땐 이 문장을 넣은 커밋(`git log --oneline -- test/app_icon_test.dart`)을 `git revert`한다 — `knue_icon.png`로 다시 만들면 파일 6개가 예전과 달라진다.
1월 25일부터 `app_icon_test`가 깨져서 잊지 않게 한다(그때 만드는 버전은 심사를 거쳐 2월에 나간다).
**아이콘은 날짜에 맞춰 저절로 바꿀 수 없다**: iOS는 사용자가 고를 때만 바꿀 수 있고(바꿀 때마다 시스템 알림 창), Android activity-alias는 런처에 따라
홈 아이콘이 빠지거나 앱이 닫힐 수 있다. 그래서 그 달에 나가는 업데이트로 바꾸고 다음 업데이트로 되돌린다.

`flutter clean` 뒤 처음 빌드는 느리다. 플러그인을 추가하면 Gradle이 옛 상태를
들고 있어 "cannot find symbol"이 나는데, `flutter clean && flutter pub get`이면
풀린다(실제 의존성 문제가 아니다).

색을 칠한 상자(`Container(decoration: BoxDecoration(color: …))`) 바로 안의 `ListTile`·`ExpansionTile`은
누를 때 물결이 상자에 가려 안 보인다. Flutter 새 버전(3.50에서 확인)은 이를 assert로 잡아 테스트가 깨진다 —
상자와 타일 사이에 `Material(type: MaterialType.transparency)`를 둔다(자취방 시트들·`_infoCard`·공지 알림 설정).

`await showDialog(…)` 바로 뒤에서 그 창의 `TextEditingController`를 dispose하지 않는다. 창이 사라지는 동안 입력칸이 아직 쓰고 있어 오류가 나고,
그 뒤로 화면이 깨진 채 남는다(달력 일정·D-day 창에서 확인, 2027-01-02). `ErrorWidget.builder`(`brokenPart`, main.dart)는 반드시 그리는 위젯을
돌려준다 — 다른 위젯으로 감싸면 목록 한 칸이 깨졌을 때 끝없이 되풀이돼 앱이 멎는다(`broken_part_test`).

## 순수 함수 + 테스트

로직은 화면에서 떼어내 순수 함수로 두고 테스트를 붙이는 게 이 저장소의 관행이다
(`dedupeCalendarEvents`, `widgetMealSlot`, `housingMapStyle`, `pickHomeBusSummary` …).
화면 안에만 있는 로직은 확인할 방법이 없어서 조용히 틀린 채로 남는다.

## 자취방 지도

### 눈으로 확인할 땐 앱 painter로

```bash
flutter test test/map_preview.dart   # → build/map_preview.png, build/map_preview_dark.png
dart run tool/crop_ov.dart build/map_preview.png <x> <y> <w> <h> <배율> <out.png>
```

`test/map_preview.dart`는 앱의 `HousingMapPainter`를 **그대로** 호출한다.
`tool/preview_iso.dart`는 칠하는 순서를 따로 흉내 낸 재구현이라 앱과 어긋난다 —
실제로 OSM 도로를 교내 지형이 덮어 가리는 버그를 그쪽으로는 못 봤다.

map_preview는 google_fonts 예외로 "실패"가 찍히지만 **PNG는 정상 생성된다**.
이름표는 대체 글꼴이라 검은 네모로 보인다.

### 3D 캠퍼스맵 (2026-12-31)

**지도 탭의 기본 화면이다**(2027-01-01, 사용자 결정). `HousingScreen`이 끼워진 탭이면 `_load` 뒤에 `_inline3D`로
바로 띄운다. 지도의 ‹ 단추로 닫으면 기존 지도(개발자 도구·층 보기·그림자)가 나오고, 3D 버튼(`_openView3D`)으로 다시
연다. 저절로 뜬 것이 실패하면 기존 지도로, 단추로 연 것이 실패하면 아래의 3D 둘러보기로 돌아간다.
홈의 자취방(끼우지 않은 `HousingScreen`)은 기존 지도로 시작한다(`lib/features/map/map3d_screen.dart`, `map3d_data.dart`).

- **`--dart-define=MAP3D_URL=https://knue-mate-map3d.pages.dev/map3d/2/`가
  없으면 꺼져 있다** — 기존 3D 둘러보기만 나온다. Cloudflare Pages 프로젝트 `knue-mate-map3d`다.
- 화면 코드는 `assets/map3d/index.html` 하나다. 렌더 작업 폴더에서 만들어 넣으니
  되도록 여기서 직접 고치지 않는다. ⚠️ 2027-01-01에 원본이 이 Mac에 없어 **여기서 직접 고친 것이 있다** — 이름표 켜고
  끄기(`#nb`, `names`), 편의시설의 층 보기(`spot`, `fac`), 내 위치 단추, 카드 쓸어내려 닫기(`swDown`…), 길찾기(`way`…)·장소(`PLACE`), 받는 동안 1초마다 알리기(`body`), 좌표로 옮겨 갈 때 카드 닫기(`focus`), 모델에 없어 코드로 세운 것(아래). 작업 폴더에서 다시 만들어 넣기 전에 원본에 옮긴다. 건물 모양은 `MAP3D_URL`에서 처음 한 번 받아(약 10MB)
  웹뷰 저장소에 둔다. 뒤의 `2`는 형식 번호(`kMap3dFormat`)다.
- **모델에 없어 `index.html`이 코드로 세운 것**(2027-01-01, 사용자가 알려 준 곳): 자연빌·가온빌 사이 곧은 나무 계단(`STAIR`),
  태성탑연로(후문 길)와 다락탑연길(쪽문 길)이 만나는 삼거리(`ROAD_A`·`ROAD_B`), 다감관 뒤 아스팔트 길(`BACK` — 퇴계관 옆을 돌아 다정관 앞 모델 길 끝까지), 퇴계관 앞 주차장(`LOT`).
  좌표는 페이지의 `[x, z]`다(앱 좌표 → `at(x, y)`). **폭·차로·칸 수·계단 수는 잰 값이 아니다.** 세운 것은 `DECK`에 쌓이고, 그 자리의
  나무를 비우고(`plant`) 땅을 깎고(시작할 때 `gr`를 고친다) 길찾기 선을 그 위로 올린다(`top`). 다락탑연길과
  뒷길은 모델의 다락탑연길(다감관 옆)과 같은 모양이다(짙은 아스팔트·주황 선, 겨울엔 눈). 바닥 그림에 있으나 없는 길은 `P0`가 옆 풀밭 그림으로
  덮는다: 계단 옆 굽은 샛길, 다감관 주차장에서 큰길로 뻗던 길과 그 아래 샛길(사용자 요청). 기존 2D 지도에는 아직 남아 있다. Blender 원본에 넣으면 여기 것은 지운다 — 안 지우면 두 번 그려진다.
  삼거리 둘레 나무 약 100그루는 `grove()`가 그 계절의 옆 숲 나무를 본떠 심는다(계절을 바꿀 때마다 다시). **실제 나무 자리가 아니라 꾸밈이다.**
- **지도 끝 다듬기**(2027-01-02, 역시 `index.html`에서 직접): 자세한 땅 그림은 가로세로 1600m 네모와 북쪽에 덧댄 네모뿐이라 끝이 자로 자른 듯했다.
  `P0`가 가장자리 90m를 바깥 들판으로 번지게 하고(남쪽은 `all.webp`가 800m에서 끝나 먼 땅 그림을 쓴다), 먼 땅(`P3`)에도 같은 색 보정을 하고,
  가까운 땅 밑에 깔린 먼 땅 꼭짓점을 12m 내린다(뚫고 나오던 회색 조각). 삼거리 도로는 첫 32m와 끝 60m가 점점이 옅어진다(`gone`).
  강가는 `RIV`(여름 땅 그림의 물 색에서 떠 매끈하게 편 작은 그림, 네 계절이 같이 쓴다)로 `P0`가 물가 3.5m를 다시 칠한다. 폭 5m가 안 되는 개울은
  아직 톱니다. 대운동장 동쪽 들판과 강을 가로지르던 줄은 네이버에 점선으로만 있고 OSM에 없는 길이라 `G`가 옆 들판으로 덮는다 — 길이 실제로 생기면 `G`의 그 줄을 지운다.
  **나중에 사진을 찍어 고칠 것**(사용자 결정): 다감관·다정관 옆 풀밭. 공원 같은 곳이고 바둑판 무늬 길은 실제와 다르다. 그때까지 그대로 둔다.
- **브라우저**(개발용): 웹뷰 대신 iframe(`map3d_frame_web.dart`, postMessage)으로 연다. IDE 실행은
  `.vscode/settings.json`의 `dart.flutterRunAdditionalArgs`가 `MAP3D_URL`을 넣어 준다. iframe은 탭을 옮겼다 오면 다시 열린다.
- 안 보이는 동안(다른 탭·장소 탭·검색·위에 덮인 창)은 그리기와 GPS를 쉰다(`_syncPause`, TickerMode로 안다).
- **편의시설을 누르면 그 건물·층이 보인다**: `MapFacility.place`(건물 안내 자료의 이름 그대로)를 `at`으로 넘긴다.
  층을 모르는 시설은 비워 둔다(연수원 공감). 관리동은 층별 자료가 없어 건물만 고른다.
- **길찾기**(2027-01-01): 카드의 '길찾기' 단추. 출발은 내 위치(또는 고른 곳), 10m 넘게 움직이면 다시 잰다. 길은 앱이 찾는다
  (`lib/features/map/walk_route.dart`의 `WalkNet`, 순수 함수 — `campus_roads.json` + 샛길 `paths` + 손으로 넣은 `kWalkLinks`).
  페이지가 `way`를 보내면 앱이 점과 거리를 돌려준다(`map3dWay`). 걸리는 시간은 1분에 67m(`walkingMinutes`와 같은 값).
  **오르막·출입구·공사로 막힌 길은 모른다**(화면에도 적는다). 어떤 집까지 직선의 두 배로 돌면 OSM에 골목이 빠진 것일 수 있다 —
  `tool/mapsrc/core.jpg`에서 길을 눈으로 확인하고 `kWalkLinks`에 더한다. 안 보이는 길을 짐작으로 잇지 않는다.
  건물이 아닌 도착지(대운동장·정문·후문)는 `index.html`의 `PLACE`에 있다.
- 캠퍼스맵 위쪽 아이콘 단추(`_TopBarBtn`)는 `Semantics(container: true)`로 떼어 놓는다. 안 그러면 화면 읽기를 켠 기기에서
  '캠퍼스맵' 판 전체가 검색 단추가 되어 아무 데나 눌러도 검색이 열린다(`campus_search_test`).
- **시세·연락처·호실은 받는 파일에 넣지 않는다.** 앱이 지금 가진 값을 `map3dData`로
  넘긴다. 임대인 번호가 공개 주소에 올라가면 안 된다.
- 여는 도중 앱이 꺼지면 다음엔 가벼운 화질, 두 번 꺼지면 14일 동안 기존 3D(`Map3dGuard`).
  처음 자료를 받는 동안 끈 것은 세지 않고, 그리기 시작한 뒤부터 센다.
- 첫 응답이 12초, 받는 중 소식이 30초 없으면 기존 3D로 돌아가며 까닭을 알린다.
- 급히 끄려면 호스팅의 `manifest.json`에서 `off`를 `true`로 바꾼다.
- 안드로이드 에뮬레이터에서만 확인했다. 실제 폰과 아이폰은 아직이다.

### 3D 둘러보기 (2026-11-15)

```bash
flutter test test/view3d_preview.dart   # → build/view3d/*.png (위에서·언덕)
```

지도 HUD의 3D 버튼(`_openView3D`)으로 여는 별도 화면이다
(`lib/housing_view3d.dart` 렌더러·순수 함수, `lib/housing_view3d_screen.dart` 조작).
기존 지도는 시점마다 건물 모양을 미리 만드는 아이소메트릭이라 손가락을 따라
매 프레임 돌리거나 눈높이로 내려갈 수 없어서, 카메라 하나로 매 프레임 전부
투영하는 원근 렌더러를 따로 뒀다. 기존 지도의 회전은 여전히 버튼(45°)이다.

- **위에서 보기**: 한 손가락 이동, 두 손가락 비틀기(회전)·벌리기(확대)·위아래(기울이기).
- **걸어보기는 없앴다**(2026-11-16, 사용자 결정). 눈높이로 내려가 조이스틱으로
  걷던 모드다. 커밋된 적이 없어 git 기록에도 없다.
- **땅** = 언덕 격자(20m)에 위에서 본 지도 그림을 입힌 것. 그림은 앱의
  `HousingMapPainter`(평면 시점, 건물 없이)로 한 번 굽는다 — 미터당 1.5픽셀,
  2670×2490(약 27MB). 올리면 메모리가 적은 폰에서 위험하다. 눈높이에선 그림이
  번지므로 카메라 240m 안의 길만 도형으로 덧그린다.
- **언덕은 실측 고도다**(`assets/housing/campus_dem.json`, 30m 격자 64×60,
  해발 12~105m). `dart run tool/fetch_dem.dart`로 다시 만든다 — AWS Terrain
  Tiles(SRTM) 타일 2장을 받는다(키 없음). 정문이 34m로 알려진 값과 맞는다.
  SRTM은 지표면 높이라 건물·숲이 조금 섞이고 물 위에도 잡음이 있어 한 번
  고른다. 실제 비탈이 2~8%라 그대로는 평지처럼 보여서 **높이를 1.6배
  과장한다**(`kView3ReliefScale`, 건물 높이는 그대로).
- **기존 지도는 여전히 손 모델**(`CampusElevation`, 봉우리 5개)이다. 봉우리
  자리부터 실측과 다르다(모델의 "청람동산 정상" 자리는 실제 40m). 기존 지도는
  땅은 평평한 채 건물·도로만 띄우는 방식이라 실측을 넣으면 어긋나 보일 수
  있어 바꾸지 않았다.
- 벽 밑동은 그려지는 땅
  (20m 격자의 평평한 삼각형, `meshHeightAt`)보다 0.6m 아래까지 내린다 —
  부드럽게 보간한 높이(`groundAt`)에 맞추면 비탈에서 벽 밑에 틈이 뜬다.
- 건물을 눌러 상세를 여는 기능은 없다(이름표만 뜬다).
- 기기에서 조작감·속도는 확인하지 못했다(미리보기 PNG와 위젯 테스트로만 봤다).

### 지도 데이터 다시 만들기

```bash
dart run tool/trace_map.dart     # 캡처 → tool/mapsrc/traced_raw.json  (약 15초)
dart run tool/build_index.dart   # → assets/housing/campus_traced.json
node tool/fetch_osm_roads.js     # OSM 도로 → assets/housing/campus_roads.json
```

두 dart 도구는 **결정적**이다. 고치기 전에 그대로 돌려 같은 파일이 나오는지
먼저 확인하면, 이후 차이가 내 변경 때문임을 알 수 있다.

⚠️ **지금은 같은 파일이 안 나온다(2026-09-26 확인).** 커밋된
`campus_traced.json`에는 원본에서 다시 만들 수 없는 **교내 21동의 이름·용도**
(황새생태연구원·제2대학·부설중학교 …)가 들어 있어서, `build_index`를 돌리면
그 값이 사라진다. 그 값이 어느 입력에서 왔는지 찾아 원본에 옮기기 전까지는
다시 만들지 말고, 이름 하나 고칠 땐 `building_names.json`과
`campus_traced.json`을 둘 다 손으로 고친다.

### 개발자 수정 굽기

개발자 모드에서 고친 **외형·위치**(외곽선·층수·삭제·병합·추가 건물)는
Firestore에 쌓인다. 앱은 에셋으로 먼저 그리고 수정을 받아 다시 그리므로,
확정된 외형은 에셋에 구워 둘 수 있다.

⚠️ **아직 굽지 않았다(2026-09-26).** 구우면 `campus_traced_test`가 깨진다.
합친 건물이 교내 여부·용도를 잃던 건 고쳤다(`mergedCampusTraits`·
`inheritMergedCampus`, 굽기 도구도 같은 규칙). 남은 건 두 가지다:
교내 건물을 합치면 **교내 번호(1..N)**가 비고, 층고 때문에 층수를 올려 둔
건물(종합교육관 11층, 실제 7층)은 층수를 되돌리고 **지도 높이(mapFloors)**로
옮겨야 한다 — 표시 층수와 지도 높이는 따로다. 들어갈 때 건물이 바뀌어 보이던
건 굽지 않아도 된다 — 화면이 첫 수정 데이터를 받은 뒤에 지도를 보여준다.

```bash
dart run tool/bake_overrides.dart           # 바뀔 내용만 본다
dart run tool/bake_overrides.dart --write   # campus_traced.json에 쓴다
```

반복해서 돌려도 안전하다(두 번째엔 바뀌는 게 0). Firestore 수정 문서는
지우지 않는다 — 같은 모양을 한 번 더 덮을 뿐이고, 이름·색·이름표 숨김·
가게·시세는 계속 거기서 온다. 구운 에셋은 **새 버전을 배포해야** 사용자에게
간다.

레이어마다 맡는 일이 다르다:

- **도로** = OSM 중심선(ODbL)을 굵기로 그어 그린다. 래스터에서 면으로 떠내던
  방식은 천장이 있었다 — 충실도를 올리면 굽고, 곧게 펴면 길이 제자리를 벗어났다.
- **포장면** = 교내 포장면 전체(`pavementFull` — 광장·건물 앞마당·주차장 바닥·
  보행로)를 **도로와 다른 크림색으로 도로 아래에** 깐다(2026-11-16). 그 전엔
  포장면을 아예 안 그려서 교내가 파란 바탕에 길과 건물만 뜬 것처럼 휑했다.
  색이 다르니 도로선 옆으로 나온 가장자리는 보도·마당으로 읽힌다 — 예전에 같은
  흰색으로 칠했을 땐 톱니로 보여서 OSM 통로를 뺀 조각(`pavement`)만 남겼던
  것이다. 조각은 에셋에 남아 있지만 앱은 더 안 쓴다.
  **면은 포장 픽셀이 아니라 잔디 쪽 경계에서 뜬다**(2026-11-16):
  `부지 − (바탕색 덩어리 ∪ 녹지 ∪ 물)`. 포장 픽셀은 건물·이름표 글씨 자리가
  비어 있어, 그걸로 뜨면 건물 둘레와 글씨마다 가장자리가 뜯겨 계단처럼
  보였다. 캡처에서 반듯한 건 잔디·화단(학교용지 바탕색) 경계다. 건물 자리는
  포장면에 든다(건물은 그 위에 그린다). 바탕색에 둘러싸인 섬 중 포장·건물색이
  40% 미만인 것은 이름표 글씨라 바탕으로 친다.
  `pavementFull`은 `trace_map`이 내고(주차 구획선을 메우고 세게 편다),
  `build_index`를 못 돌리는 동안은 `traced_raw.json`의 그 키만
  `campus_traced.json`에 옮겨 넣는다(다른 키는 건드리지 않는다).
- **바닥 구조물**(2026-11-16) = 코트·주차 구획·샛길. 캡처에서는 **치수만** 재고
  선은 앱이 긋는다(1픽셀짜리 선을 면으로 뜨면 얼룩이 된다).
  - `courts` — 초록 직사각형(중심·길이·폭·각도) 15곳. `courtLines`가 크기로
    종류를 갈라(축구장·테니스·일반 코트) 규격 비율로 선을 긋는다. 그 자리의
    뭉친 잔디·선 얼룩은 뺀다. 이름표 글씨에 가린 3곳("테니스장" 2면·"농구장")은
    `trace_map`의 `hidden`에 사람이 채웠다. 대운동장은 둥근 트랙 안이라 안 잡힌다.
  - `stallStrips` — 길가 주차칸의 사다리 띠 227개. `stallLadder`가 양쪽 줄과
    2.5m 간격 가로대를 긋는다. 캡처에서 잰 방향·위치는 띠마다 몇 도·1~2m씩
    흔들려서 **`trace_map`이 도로에 맞춰 낸다**(`lib/stall_align.dart`,
    순수 Dart — 도구와 테스트가 같이 쓴다): 가까운 차도와 나란히 돌리고,
    길에 걸쳤거나 3m 안으로 뜬 띠는 **그려지는 도로 가장자리에 딱 붙이고**,
    차도가 없는 띠는 옆 띠 방향을 따르고, 겹친 토막은 합치고, 모서리·
    가로지르는 도로 위로 나온 끝은 줄인다. 도로 폭 규칙(`osmRoadBaseWidth`)을
    앱의 `projectOsmRoads`와 같이 쓰므로 **도로 굵기나 `campus_roads.json`을
    바꾸면 `trace_map` → `merge_ground_layers.py`를 다시 돌린다.**
    주차칸 바닥과, 마주 보는 두 줄 사이 통로(`stallAisles` — 앱이 읽을 때
    계산, OSM에 없는 주차장 통로)는 포장면 색으로 깐다.
    코트 위에 잡힌 띠(코트 선을 잘못 읽은 것)는 뺀다. 기울어진 시점에서 도로는
    언덕 높이만큼 띄워 그리므로, 주차칸·통로·횡단보도도 **같은 높이로**
    투영한다(`projectOnRoadLevel`) — 바닥에 붙이면 언덕에서 길과 어긋난다.
  - `crosswalks`(2026-11-16) — 캡처의 횡단보도는 방향이 0°/90°뿐이고 126개 중
    97개가 도로 밖(계단·주차선을 잘못 읽은 것)이었다. `trace_map`이 차도 위의
    것만 남겨 중심선으로 옮기고 도로를 가로지르게 돌린다(`snapCrosswalks`,
    29개). 도로 노면이 흰색이라 줄은 회색으로, **도로를 그린 뒤에** 그린다.
    이 키도 `merge_ground_layers.py`가 옮긴다. 예전 주차장 면·빗살(7구역, 방향이 0°/90°뿐)과
    띠 위의 가짜 횡단보도는 이게 있으면 안 그린다.
  - `paths` — 폭 2m 안팎 샛길의 가운데 선 77줄(약 3.4km). OSM 도로·보행로가
    지나는 자리는 빠져 있다(그건 OSM 선으로 그린다). 폭은 `kFootpathWidth`.
    뼈대 138줄을 `lib/footpath_clean.dart`로 다듬은 것이다: OSM 길과 몇 m
    어긋나 그 옆에 나란히 뜬 조각(같은 길을 두 번 그린 것)을 빼고, 끝이 8m
    안으로 마주 본 토막을 잇고, 어디에도 닿지 않는 30m 미만 토막을 뺀다.
  - 에셋에 넣는 법: `dart run tool/trace_map.dart` 뒤
    `python tool/merge_ground_layers.py`. `build_index`를 못 돌리는 동안
    이 네 키(`pavementFull` 포함)만 글자 그대로 옮긴다 — 다른 키는 안 바뀐다.
  - 확인은 `flutter test test/map_topdown_preview.dart` — 캡처와 같은 범위·배율의
    `build/topdown_{core,north,south}.png`와 확대본 `topdown_zoom_*.png`.
- **건물** = 캡처에서 뽑아 직각으로 세운다.

### 교내 건물 외곽선 다시 뜨기 (2026-12-18)

교내 건물이 찌그러져 보여서 고해상도 캡처 8장으로 외곽선만 다시 떴다.

```bash
python3 -I tool/retrace_fetch_seeds.py       # Firestore(읽기만) → tool/mapsrc/retrace_seed_live.json
dart run tool/retrace_campus.dart            # 바뀔 내용만 본다 (build/retrace/*.png에 겹쳐 그림)
dart run tool/retrace_campus.dart --write    # campus_traced.json의 교내 건물 ring만 바꾼다
node tool/retrace_push_rings.js              # Firestore에 넣을 내용만 본다 (--write면 실제로 쓴다 — 승인 뒤에만)
```

- **앱 화면의 교내 건물은 대부분 에셋이 아니라 Firestore 개발자 수정에서 온다.** 에셋 교내 56동 중
  에셋 모양이 그대로 보이는 건 7동쯤이고, 나머지는 지워졌거나(`isDeleted`·`mergedWith`) 손으로 그린
  `customRing`·추가 건물(`housing_custom_buildings`)로 덮여 있다. 찌그러진 건 그 손 그림이었다
  (교육연구관 3396㎡, 실제 1409㎡). **에셋만 고쳐서는 화면이 안 바뀐다** — 새 외곽선을
  `housing_building_overrides/{id}`의 `customRing`(`[{x,y}]`, 미터)에 넣고
  `app_settings/housing_data`의 `version`을 올려야 한다. `customRing`만 고친다(문서를 통째로 덮지 않는다).
  `retrace_push_rings.js`가 그 일을 한 번의 commit으로 한다(firebase CLI 로그인을 쓴다. 문서가 없으면 전체 실패).
  **2026-12-18에 45동을 넣었다**(판 번호 38 → 39). 넣기 전 세 문서 묶음은
  `~/Work/_보관/knue_mate_firestore_backup_2026-12-18/`에 있다(연락처가 들어 있어 저장소에 넣지 않는다).
  되돌리려면 그 파일의 `customRing`을 같은 방식으로 다시 쓴다.
- 그래서 두 번 뜬다. **asset** = 에셋 교내 56동을 씨앗으로(결과는 에셋에), **live** = 지금 화면에 보이는
  49동(Firestore 수정 적용)을 씨앗으로 → `build/retrace/live_rings.json`(Firestore에 넣을 값).
  씨앗은 파일에 고정돼 있어(`retrace_seed.json` = 고치기 전 에셋, `retrace_seed_live.json` = 받은 날의
  Firestore) 다시 돌려도 같은 결과가 나온다. 씨앗은 "어느 건물이 어디쯤"만 알려 주고 모양은 캡처에서 온다.
  `retrace_fetch_seeds.py`는 건물이 새로 생기거나 합쳐졌을 때만 다시 돌린다 — 씨앗이 바뀌면 결과도 조금 달라진다.
- 캡처(`tool/mapsrc/hires/`)는 **저장소에 없다**(.gitignore) — 사용자 위치가 찍혀 있고, 네이버 캡처는
  추적 원본으로만 쓴다. 새 캡처를 넣으면 `dart run tool/retrace_register.dart`로 월드 좌표에 맞춰
  `kHiShots`에 적는다(기준은 예전 캡처 3장의 학교용지 바탕).
- 손댄 예외: `kKeep`(다감관 — 네이버엔 아직 주차장이라 기존 건물 그대로, 사용자 결정),
  `kJoined`(호연관·미래도서관 — 네이버가 한 면으로 그려 씨앗으로 가른다). 기숙사 남쪽 옛 생활관 자리는
  씨앗이 없어 안 뜬다(사용자 결정 "무시"). 대운동장 본부석·교수아파트 가동·나동은 온전히 찍힌 캡처가 없어 그대로다.
- 이름표 글씨가 건물 가장자리에 걸치면 홈이 파인다 — 글씨 색(`kText`)을 따로 분류해 그 자리만 메운다.
- 옛 north 캡처가 작게 맞춰져 있던 건 고쳤다 — 아래 "북쪽 구역 이사". 씨앗·캡처 좌표(`kHiShots`의 north)도
  새 틀로 옮겼고, 그 틀에서 다시 떠도 옮긴 윤곽과 2m 안으로 같다.
- `manual_fixes.json`의 첫 통합 항목(다정관 + 관리동 서쪽 조각)은 길 건너 조각을 붙여 없애던 것이라
  관리동 서쪽 절반이 비어 있었다. 다시 뜬 관리동이 그 자리를 덮으므로 `campus_traced_test`가 그 항목만 건너뛴다.

### 북쪽 구역 이사 (2026-12-18) — ⚠️ Firestore 쪽은 아직

`trace_map`은 캡처 세 장이 같은 배율(0.619 m/px)이라고 보고 위치만 맞췄는데, **north.png만 0.67925**였다.
그래서 북쪽 구역(대략 y < -203: 기숙사·부설고·연수원·교수아파트·대운동장)의 바닥·교내 건물이
(516, -402)를 중심으로 8.9% 줄어 있었고, 서쪽 끝은 OSM 도로와 50m 넘게 어긋났다(부설고 운동장이 태성탑연로 밑).
교외 건물(지적도)과 도로(OSM)는 원래 제자리였다.

```bash
dart run tool/register_osm.dart     # 옛 캡처 세 장의 배율·위치를 OSM 도로로 잰다(확인용, 30초)
```

- 새 값(`kShots`): north `[-309.75, -742.75]`, 0.67925. core 틀에 맞춘 고해상도 캡처(h3·h4)와 학교용지 바탕이
  97.7% 겹치는 자리다(예전 값 73.5%). OSM으로 따로 잰 배율은 0.677. core 틀 자체가 OSM보다 (1.5, 2)m쯤
  치우쳐 있는 건 그대로 뒀다(south는 0.5m 안).
- **에셋**(`tool/fix_north_frame.py`, 한 번 쓰는 도구 — 머리말에 순서): 바닥 16개 키는 고친 배율로 다시 뜬
  결과(`trace_map` → `build_index`)에서 가져오고, 교내 건물 21동과 손으로 넣은 것(대운동장 트랙·잔디, 주차 띠
  7개)은 좌표만 옮겼다. 에셋에 `northFrame: 2`가 표식이다. 격자 원점을 옮기면서(200칸·72칸 — 거친 격자의
  정수배) core·south 쪽도 꼭짓점이 0.5m 안에서 달라졌다.
- **Firestore는 아직 옛 틀이다.** 개발자 수정의 북쪽 교내 건물 외곽선 24개(건물 수정 16 · 추가 건물 8)를 같은
  식으로 옮겨야 새 바닥과 맞는다. 에셋은 앱 버전을 따라가고 Firestore는 모든 버전이 같이 보므로,
  **새 에셋이 든 버전이 스토어에 올라온 뒤에** 실행한다(사용자 승인 필요):
  ```bash
  python3 -I tool/fix_north_frame_firestore.py                      # 계획만 만든다(읽기만)
  node tool/retrace_push_rings.js build/retrace/north_move.json     # 보기만 (--write면 쓴다)
  ```
  일찍 실행하면 옛 버전에서, 늦게 실행하면 새 버전에서 북쪽 교내 건물이 바닥과 10~50m 어긋나 보인다.
  실행하면 `app_settings/housing_data`에 `northFrame: 2`가 적히고, 그 전에는 `retrace_fetch_seeds.py`와
  `retrace_push_rings.js`(계획 파일 없이)가 틀이 다르다며 멈춘다. 계획은 실행하는 날의 Firestore 값으로
  만드니, 그 사이 개발자 모드에서 고친 모양도 같이 옮겨진다.
- 위치 표시(`housing_landmarks`)는 위도·경도라 옮길 게 없다.
- **코드에 적힌 좌표도 옛 틀이었다**(2026-12-20에 고침): 대운동장 레인·축구장 상수(`kMainStadiumCenter` 등,
  campus_greenery.dart)가 (10, 13)m 밀리고 8.9% 작아 레인이 트랙을 비스듬히 가로질렀고, 녹지 구역(`kCampusGreenZones`)의
  북쪽 꼭짓점 47개도 옛 틀이었다 — `fix_north_frame.py`의 `fix()`로 옮겼다. `test/main_stadium_test.dart`가 상수를 에셋 트랙과
  대조한다. 그림: `map_topdown_preview`의 `topdown_zoom_stadium.png`.
- `merge_ground_layers.py`는 `stallStrips`를 통째로 바꾸므로 손으로 넣은 주차 띠 7개가 빠진다 —
  돌린 뒤 다시 넣는다(길이가 26·22·18m로 딱 떨어지고 폭 4.8인 것).

### 주차칸 띠 고치기 (2026-12-20)

개발자 모드 도구 **주차칸**: 띠를 누르면 지우고, 빈 곳 두 점을 누르면 그 두 점을 가운데 선으로 하는 폭 5m 띠를 넣는다
(`lib/features/map/stall_edits.dart` 순수 함수, 테스트 `stall_edits_test`). 에셋 `stallStrips`는 건드리지 않고
Firestore **`housing_landmarks`**에 문서로 쌓는다 — `kind: stallAdd`(`c`·`l`·`w`·`a`) / `stallHide`(`c` — 그 중심 1.5m 안의
에셋 띠를 안 그린다). 위치 표시와 같은 컬렉션이라 규칙·판 번호·학생 기기 읽기를 그대로 타고, 옛 버전은 모르는 kind를 건너뛴다.
지도는 `_terrain`(띠를 입힌 바닥, 통로도 다시 낸다)으로 그리고 3D 둘러보기에도 넘긴다. 에셋을 다시 뽑아 띠가 1.5m 넘게
움직이면 숨김이 풀린다. 넣은 띠는 도로에 맞추지 않는다(`stall_align`은 `trace_map` 때만 돈다). 기기에서 조작은 아직 확인 못 했다.

### 헐린 건물 자국 (2026-12-20)

다정관 남쪽 옛 생활관 4동은 헐렸는데 네이버 캡처엔 남아 있어서, 바닥 층이 그 자리를 포장면(크림색)과 가짜 주차칸으로
그렸다. `lib/features/map/demolished.dart`의 `kDemolishedFootprints`(캡처 건물 색을 떠 2.7m 넓힌 윤곽)를 **그릴 때
포장면에서 파고**(`Path.combine` difference) **읽을 때 그 안의 띠를 뺀다**(`isOnDemolished` — 가운데와 모서리 셋 이상이
안. 자리를 가로질러 나간 손 주차장 띠는 남는다). 에셋을 다시 만들어도 되살아나지 않게 코드에 둔다. 헐린 건물이 더 생기면
윤곽을 여기 더한다. 에셋의 '다감관 A동·B동'(오른쪽 두 동의 옛 윤곽, 이름이 잘못 붙음)은 Firestore 수정이 이미 지워서
화면엔 안 나온다 — 교내 번호가 비지 않게 에셋에선 지우지 않았다. 그림: `map_topdown_preview`의 `topdown_zoom_dagam.png`.

### 녹지 구역을 땅 블록에 맞추기 (2026-12-20)

`kCampusGreenZones`(위성사진을 보고 손으로 그린 숲·잔디 21곳)는 가장자리가 길로 둘러싸인 맨땅 블록(포장면 구멍
`pavementHoles`) 한가운데를 곧은 선으로 가로질러, 블록 반쪽만 초록이라 녹지가 밀려 보였다. 이제 읽을 때
`snapGreenZonesToBlocks`(`lib/features/map/green_snap.dart`)가 블록마다 덮인 비율을 재서, 한 종류가 절반 넘으면 블록
전체를 그 종류로, 아니면 그 블록에선 녹지를 뺀다(`BaseTerrain.greenSnap`, 칠할 때 `Path.combine`). 포장면 바깥의 큰 숲은
그대로다. 블록에서 빠진 땅의 나무도 뺀다(`onSnappedGreen`). 구역 다각형을 고쳐도 블록 단위로만 결과가 바뀐다.

도로(OSM)와 캡처 층의 어긋남은 1~3m이고 자리마다 방향이 달라(core 타일별 −4~+2m) 한 번에 옮길 값이 없다 —
옮기지 않았다(`tool/register_osm.dart`로 다시 잰다).

### 누를 수 있는 건물·시세 제보 (2026-10-08)

손님 화면에서는 **색이 칠해진 건물과 교내 건물만** 눌린다(`isHousingTappable`).
예외로 `kHousingUntappableNames`(퇴계관 — 철거 예정, 지도 데이터 이름은
청람천문대)는 교내여도 안 눌리고 지도 검색에도 안 나온다.
흰 건물은 눌러도 아무 일이 없다 — 개발자(관리자)는 흰 건물에도 이름·색을
붙여야 하므로 전부 눌린다. 시세 제보·연락처·비교 같은 자취방 부분은 색이 칠해진
**주거 건물**에만 나온다(`isHousingReportable`). **파란색(`kHousingShopColor`,
#2196F3)이 상가 색**이라 제보를 받지 않는다 — 다만 상가주택
(`kHousingMixedUseNames`: 가온빌·디저트 39·원더빌)과 이미 시세가 있는 건물은
받는다. 색이 있어도 주거가 아닌 건물은 `kHousingNonResidentialNames`(월탄2리
경로당)에 이름을 넣는다. 둘 다 지도에 뜨는 이름으로 맞추고 사용자가 정했다.
새 건물을 원룸으로 열려면 개발자 모드에서 파란색이 아닌 색을 칠하면 된다.

### 원룸 임대 문의 연락처 (2026-10-16)

원룸촌을 직접 돌며 모은 연락처 33곳을 `housing_building_overrides`의
`landlordPhone`·`landlordPhone2`(`010-0000-0000` 형식)에 넣었다. 관리자 번호가
있는 건물은 **그 번호만** 보여 주고(`effectiveLandlordPhones` — 예전 학생 제보와
섞지 않는다) 연락처 제보를 받지 않는다(수정/제보·2번째 번호 제보 숨김). 시세 제보는
그대로 받는다. 대신 "연락처 수정·삭제 요청" 링크가 보인다(2026-12-11, `contactRequestMailUri` — 제목을 채운
메일, Firestore에 안 쓴다). 당사자가 삭제를 요청하면 그 건물 문서의 번호를 지운다. Firestore에 직접 쓴 뒤에는 `app_settings/housing_data`의 `version`을
올려야 학생 기기가 다시 받는다(앱 관리자 화면으로 고치면 저절로 올라간다).

`setOverride`는 문서를 **통째로 덮어쓴다**. 건물을 고치는 화면(지도 편집 시트,
관리자 목록 화면 `adminListEditedOverride`)은 화면에 칸이 없는 값을 기존
문서에서 옮겨야 한다 — 안 옮기면 외곽선·병합·가게·시세·2번째 번호가 지워진다
(2026-11-12에 관리자 목록 화면이 그랬다). 필드를 새로 더하면 두 곳에 다 넣는다.

### 원본 캡처는 벡터 지도다

`tool/mapsrc/*.jpg|png`는 항공사진이 아니라 네이버가 **벡터로 그린 지도**다.
모서리가 이미 칼같이 서 있으니 흐리면 그걸 우리 손으로 뭉개는 셈이다. 래스터
계단은 흐리기가 아니라 단순화 허용오차(`preEps`)로 타 넘는다. **`preEps`는
미터가 아니라 셀 단위**다(`res` = 0.3m).

네이버는 **한 건물 안에도** 날개를 나누는 칸막이 선을 긋는다. 그걸 건물 사이
틈으로 읽으면 한 동이 여러 조각으로 쪼개진다. 폭으로 가른다 — 칸막이는 약 2셀,
진짜 틈은 6~10셀.

### 라이선스 (필수)

OSM 데이터·타일은 ODbL이라 **"© OpenStreetMap 기여자" 표기가 의무**다.
3D 지도(자취방·캠퍼스맵 지도 탭 공용)와 캠퍼스맵 건물 상세의 작은 지도에 있다.
지도를 새로 띄우는 화면을 만들면 같이 넣는다.

캠퍼스맵의 일반 지도(flutter_map 타일 위 시설 마커·산책로·내 위치·날씨)는
2026-09-26에 3D 지도 하나로 합치면서 걷어냈다. 캠퍼스맵 **지도** 탭은
`HousingScreen(campusMode: true)`이고, 장소 탭의 "지도에서 보기"는
`HousingFocusRequest`로 건물이면 캠퍼스맵 위도·경도를, 편의시설이면 그 건물·층(`MapFacility.place`,
모르면 좌표)을 넘긴다(`facilityFocusRequest`). 좌표만 온 가게 자리에서는 건물을 열지 않고 지도만 옮긴다(`focusFlies`). 교내 건물 정보(설명·
층별 호실)는 `matchCampusInfo`로 이름 먼저, 안 되면 좌표로 3D 건물에 잇는다
— 캠퍼스맵 좌표는 마커 한 점이라 건물 윤곽에서 10~65m 떨어져 있다.

네이버 캡처는 **추적 원본으로만** 쓴다. 이미지를 앱에 담아 배포하면 저작권
문제가 된다 — 그래서 벡터로 추출하는 파이프라인이 있는 것이다.

## Firestore 보안

저장소의 `firestore.rules`는 **2단계**다(`studentWrite()` = `signedIn()`). 2026-11-29에 배포했다
(되돌릴 땐 커밋 `2d883fc`의 규칙). 그 뒤의 배포 상태는 파일만 보고 알 수 없으니 콘솔에서
확인하고, `firebase deploy --only firestore:rules`로 규칙만 올린다.
익명 로그인이 없는 1.6.1 이하의 별점·제보는 화면상 성공한 것처럼 보이며 조용히 실패한다.

규칙을 고치면 에뮬레이터 검사를 돌린다(실제 프로젝트에 접속하지 않는다):

```bash
firebase emulators:exec --only firestore --project demo-knue "node --test tool/rules_test/firestore.test.mjs"
```

- **별점 문서 번호**는 `{날짜}_{식당}_{끼니}_{uid}`(`MealRatingService.ratingDocId`)이고
  규칙이 uid를 대조한다. 무작위 번호(구버전)는 아직 받는다 — 구버전이 사라지면
  `meal_ratings`의 create에서 그 줄을 뺀다. 그 전까지는 중복 투표를 완전히 못 막는다.
- **App Check**는 콘솔에 등록했고(2026-11-29, Play Integrity·DeviceCheck) 1.6.8부터 릴리스
  빌드에서 저절로 켜진다. **강제(Enforce)는 아직 끈다** — 1.6.7 이하는 토큰이 없어 막힌다.
  보급된 뒤 콘솔의 확인된 요청 비율을 보고 켠다. Play Console의 Cloud 프로젝트는
  `958518376868`이다(이름이 같은 `374…`가 아니다).
- **AI 키는 앱에 넣지 않는다**(2026-11-29). `.env`는 에셋이라 APK에서 그대로 꺼내진다.
  칼로리는 공용 캐시 → 프록시(`CALORIE_API_URL`) → 자체 어림값 순서다.
- `storage.rules`는 관리자만 쓴다(Firestore `admin_grants` 대조).
- 백그라운드 작업은 `AdminAuthService.ensureSignedIn()`만 부른다. `initialize()`는 권한 문서를
  읽어서, 15분마다 부르던 때는 기기당 하루 96건을 읽었다. 위젯 작업은 6시간 간격이다.
- 자취방 제보(`fetchReportsByBuilding`)는 하루에 한 번만 서버에서 받고, 그때도 **마지막으로 받은 뒤의 것만**
  받아 기기 캐시와 합친다(`needsFullReportsSync`, 2026-12-11). 관리자 화면은 매번 전부. 관리자가 고치거나 지우면
  `app_settings/housing_data`의 `reportsVersion`이 올라 학생 기기가 다음 동기화 때 전부 다시 받는다 —
  **콘솔에서 제보를 직접 고치거나 지웠으면 `reportsVersion`을 손으로 올린다.** 전체 수신은 7일에 한 번은 한다.
  기준점은 `reportedAt`이라, 기기가 미래 시각을 넣은 제보 하나로 모든 기기의 새 제보 받기가 막힐 수 있었다 —
  앱은 5분 넘게 미래인 시각을 기준점에 안 쓰고(`reportsWatermark`), 규칙은 create에 `reportedAt == request.time`을 요구한다
  (**규칙은 배포해야 적용된다**).
- 버스 조회 실패(`RouteRemaining.failed`)와 "운행 차량 없음"을 구별한다. 전부 실패하면 공용
  문서에 쓰지 않고, 일부 실패한 노선은 이전 값을 3분까지 잇는다.

알람: 식단은 ID 300~341·날짜마다 한 번씩(1~6은 1.6.8까지 쓰던 매일 반복 — 지우기만 한다), 좋아하는 메뉴는 200~299,
버스는 1000번 이상·한 번·정확(Android 14+는 허용을 묻는다). 식단 쪽에서 `cancelAll()`을 쓰지 않는다(버스 알람까지 지워진다).
식단 알림은 받아 둔 7일로 짠다(`mealAlarmOccurrences`, 2027-01-02에 고침): 받았는데 메뉴가 없는 끼니는 건너뛰고, **아직 못 받은 평일은 시각만**
알린다(공휴일·방학은 빼고) — 건너뛰면 며칠 앱을 안 연 아이폰은 알림이 끊긴다. 다시 짜기는 지우고 새로 거는 일이라 `oneAtATime`으로 겹치지 않게 돌린다.
학교에서 받으면 한 주가 들어오지만 공용 문서는 하루씩이라, 나머지 날은 `fillUpcomingMeals`가 **공용 문서에서만** 채운다(식당마다 6시간에 한 번,
학교에는 묻지 않는다). 좋아하는 메뉴는 두 식당을 다 보므로 고른 것이 있을 때만 `loadFavoriteMeals`가 나머지 식당도 받아 둔다.

`campus_roads.json`의 다감관 진입로·원형정원·중앙정원 산책로 4개는 손으로 넣은 길이다 —
`fetch_osm_roads.js`를 다시 돌리면 사라진다.
2027-01-01에 더 손댄 것: 다락탑연길 북쪽 끝 한 토막(삼거리까지), 다감관 뒤 길(다정관 앞 다사랑길까지 이음), 다감관을 뚫고 큰길까지 가던 OSM 길을 건물 앞에서 끊고 거기 붙은 샛길을 뺀 것 —
`walk_route_test`의 '손으로 넣은 길'이 사라지면 잡는다.
다정관 남쪽 옛 생활관 사이 길 2토막(`[492.4,-355]`에서 남동·북서로)은 공사로 넓어져 보행로 2.6m → 차도 4.5m로
손으로 바꿨다(2026-12-20, 사용자 확인) — OSM을 다시 받으면 되돌아간다.

**하루 쓰기 한도(무료 요금제 2만 건)**가 차면 읽기는 되는데 쓰기만 멈춘다.
Firestore는 한도에 걸린 쓰기를 끝없이 재시도해서 저장 창이 안 닫히는 식으로
보인다. 한국 시각 오후 4~5시에 풀린다. 모든 기기가 반복해서 쓰는 코드를
넣지 않는다(예전엔 앱을 켤 때마다 건물 16건을 다시 써서 한도를 먹었다).
버스 화면은 사용자마다 30초에 한 번 `realtime/bus_locations`를 쓴다.

**하루 읽기 한도(무료 요금제 5만 건)**도 찬다 — 2026-10-08 오후에 실제로 차서
식단 공용 캐시·버스·자취방이 한국 시각 16시까지 안 됐다. 9/20(1.6.1)부터
하루 2만~7만 건이다(그 전엔 4천 건). 읽기 수는 Cloud Monitoring의
`firestore.googleapis.com/document/read_count`로 본다(컬렉션별 구분은 안 된다).
줄인 것:
- 3D 지도(자취방·캠퍼스맵 지도 탭)가 열 때마다 관리자 수정 세 컬렉션(약 270건)을
  통째로 받던 것 → 학생 기기는 판 번호(`app_settings/housing_data`의 `version`)
  하나만 읽고, 바뀌었을 때·하루가 지났을 때만 서버에서 받는다
  (`HousingService.loadAdminEdits`). 관리자 쓰기(`setOverride`·`clearOverride`·
  위치 표시 저장/삭제)가 번호를 올린다. 관리자 기기는 실시간 리스너 그대로.
  **관리자 수정 컬렉션에 쓰는 코드를 새로 만들면 `bumpAdminEditsVersion()`을 부른다**(제보를 고치거나 지우는 코드는 `_bumpReportsVersion()`).
- 하단 탭을 건너뛰면 사이 탭이 전부 만들어지던 것(홈→설정이 지도 탭을 지나며
  270건) → 떨어진 탭은 바로 넘어간다(`RootNavigationScreen._onTabTapped`).
- 1.6.3 이하는 업데이트 전까지 예전처럼 읽는다.

**읽기 경로 표**(2026-12-11, 코드를 읽어 추정 — 실측은 Cloud Monitoring `document/read_count`로 본다).
리스너는 첫 스냅샷 문서 수로 센다. R = 그 끼니 별점 문서 수, E = 행사 수, S = 스폰서 문서 수, Rep = 자취방 제보 수.

| 언제 | 경로 | 문서 수 |
| --- | --- | --- |
| 앱 실행 | `admin_grants/{uid}`(로그인 알림 → `refreshAdminStatus`) | 1 |
| 앱 실행 | `app_settings/app_version`(돌아올 때도, 1시간 간격) | 1 |
| 앱 실행 | `app_settings/notice_feed`·`app_settings/anniversary` | 2 |
| 앱 실행 | `knue_buildings` — Firebase가 뜨기 전에 불려 **실제로는 0** | 0 |
| 홈 진입(돌아올 때마다) | `app_settings/home_greeting` 리스너 | 1 |
| 홈 진입 | `meal_ratings` 지금 끼니 집계(`getMealRatingSummary`) | R |
| 홈 진입 | `club_events` 전체(캐시 먼저, 실행 중 2분에 한 번) | E |
| 홈 진입 | `academic_calendar/{학년도}`(기기 캐시가 묵었을 때만) | 0~1 |
| 광고 카드가 처음 뜰 때 | `sponsors` 리스너(카드가 다 사라졌다 다시 뜨면 다시) | S |
| 식단 탭 | `notices` 최신 1건 리스너 | 1 |
| 식단 탭 | `meal_ratings` 보는 끼니 리스너(카드·평가 창 공용) | R |
| 식단 탭 | `daily_meals/{날짜}_{식당}`(기기 캐시에 없을 때) | 0~1 |
| 식단을 공용 문서에서 받은 뒤·백그라운드 | `daily_meals` 아직 안 받은 이번 주 날(`fillUpcomingMeals`, 식당마다 6시간에 한 번) | 0~8 |
| 식단 탭 | `calorie_cache`(칼로리 버튼, 메모리 캐시 먼저) | 0~1 |
| 버스 탭 | `realtime/bus_locations` 리스너(+누가 쓸 때마다 1, 약 30초) | 1+ |
| 지도 탭 | `app_settings/housing_data` 판 번호 | 1 |
| 지도 탭 | 관리자 수정 세 컬렉션(판 번호가 바뀌었거나 **7일**이 지났을 때) | 약 270 |
| 지도 탭 | `housing_data` 판 번호 + `housing_reports` 새 제보(기기당 하루 한 번, 7일마다 전체) | 1 + 새 것 |

가장 컸던 건 **지도 탭을 하루 처음 여는 기기마다 약 270 + Rep**였다(지도를 매일 여는 기기 80대면 하루 3만 건 안팎).
2026-12-11에 업데이트 속도를 늦추지 않는 두 가지만 했다(사용자가 맡김):
- 관리자 수정의 안전 재수신 24시간 → 7일(`kHousingEditsSafetyRefetch`). 관리자 쓰기는 전부 판 번호를 올리고
  판 번호가 바뀌면 바로 받으므로 평소엔 그대로다. 판 번호 올리기가 실패하면(쓰기 한도) 그 수정은 7일 안에 퍼진다 —
  그럴 땐 아무 건물이나 한 번 더 저장하면 번호가 오른다.
- 제보는 새 것만(위 Firestore 보안 절). 하루 동기화 비용이 Rep → 1 + 새 제보.
하지 않은 것: 홈 별점 집계를 메모리에 두기 — 홈 카드 별점이 늦게 바뀌어서.

고친 것: 식단 카드의 `meal_ratings` 리스너를 다시 그릴 때마다 새로 만들던 것(칼로리 로딩·굵게 표시 한 번에도
구독을 끊고 다시 붙었다) → 날짜·식당·끼니가 같으면 같은 스트림(`KeyedStream`, 카드와 평가 창이 나눠 듣는다).
다시 붙을 때 Firestore가 이어받기 토큰으로 바뀐 문서만 받는 경우가 많아 실제 절감 폭은 실측으로 본다.

**강제 업데이트**(1.6.4부터, `lib/app_update.dart`): `app_settings/app_version`의
`androidBuild`·`iosBuild`(정수)보다 앱의 **빌드 번호**가 낮으면 닫을 수 없는 창을
띄워 스토어로 보낸다. 버전 이름이 아니라 빌드 번호로 비교한다 — App Store에
보이는 버전(1.8)은 App Store Connect의 표시 번호라 앱 안의 버전(1.6.x)과 다르다.
**스토어에서 실제로 받을 수 있게 된 뒤에** 그 플랫폼 번호만 올린다(심사 중·단계적
출시 중에 올리면 스토어에 아직 새 버전이 없는 사람이 창에 갇힌다). 문서가 없으면
아무것도 안 한다. App Store 앱 번호는 6757637319.
App Store에서 **승인된 버전 이름(pubspec의 1.6.x)은 다시 못 올린다** — "train version is closed"
(90186)·"must contain a higher version"(90062)으로 거부된다. 한 버전이 승인되면 다음 업로드
전에 이름도 올린다(1.6.5 → 1.6.6). 빌드 번호만 올리면 같은 이름 안에서 TestFlight용으로만 된다.

**iOS 빌드 번호는 Codemagic이 정한다**(2026-11-25): Workflow Editor의 iOS Build arguments에
`--build-number=$((BUILD_NUMBER + 200))`(Codemagic 빌드 횟수 + 200, 첫 적용 274). pubspec의 `+N`은 iOS에선
덮어써진다. 같은 번호를 다시 올리면 409(-19232)로 거부된다. `app-store-connect get-latest-testflight-build-number`는
빌드 단계에 업로드 키(`APP_STORE_CONNECT_PUBLISHER_PRIVATE_KEY`)가 없어 인자 처리에서 실패했다. 버전 이름은 여전히
pubspec에서 올린다. codemagic.yaml 방식은 쓰지 않기로 했다(사용자 결정).

관리자 인증: 비밀번호를 앱이 들고 있지 않다. `admin_grants/{uid}` 문서를 만들 때
**보안 규칙이 서버에서** `app_config/admin`과 대조한다.

이름이 비슷한 두 컬렉션을 헷갈리지 않는다:

- `app_config` — 관리자 비밀번호. **읽기까지 막혀 있다.** 콘솔에서만 건드린다.
- `app_settings` — 관리자가 앱 안에서 켜고 끄는 **공개** 설정. 모든 앱이 읽어야
  화면이 맞춰지므로 읽기는 열려 있고 쓰기만 `isAdmin()`이다.
  (`exit_promo`는 종료 팝업을 없애면서 앱이 더는 읽지 않는다 — 2026-12-11 코드 삭제)

## 학교 서버 부담 (필수)

2026-09-28 정보전산원(강동욱)이 메일을 보냈다. 이 앱의 공지 요청이 학교 게시판
목록 전송량의 약 70%(하루 약 7.5GB, 9/23 약 8만 3천 건)를 차지한다는 내용이다.
원인은 기기마다 2시간마다 48개 게시판을 한꺼번에 받던 백그라운드 작업이었다.
학교는 막지 않고 협조를 구했으니 **다시 늘리지 않는다.**

- 학교 서버(knue.ac.kr 계열)로 가는 요청에는 `SchoolHttp.headers()`로
  `KNUE-Mate/<버전> (KNUE MOA; +knuemeal16486@gmail.com)`을 붙인다.
- 같은 서버에는 동시에 4개까지만 보낸다(`kSchoolMaxConcurrent`). 하나씩 보내면
  새로 고침이 10~20초 걸려 불편했다. 요청 간격은 기기에 저장된
  `PersistentThrottle`로 제한하고, 메모리에만 있는 `RefreshThrottle`로 대신하지
  않는다(앱을 다시 켜면 풀린다).
- **사용자가 불편을 느끼지 않는 선에서만 줄인다(사용자 결정, 2026-09-29).**
  당겨서 새로 고침(공지 화면·홈 화면)은 제한 없이 매번 받는다.
- 공지: **기기는 학교가 아니라 수집 파일을 받는다**(`lib/notice_feed.dart`,
  1.6.4부터). 목록(`index.json`, 7KB)을 보고 지문이 바뀐 게시판 파일만 받는다.
  자동 확인은 5분 간격(`kNoticeFeedAutoGap`), 당겨서 새로 고침은 매번. 실측:
  처음 48개 2.8초, 바뀐 게 없으면 46ms. 마지막 수집이 3시간 넘은 게시판을
  보고 있으면 "공지 갱신이 늦어지고 있어요" 안내만 띄우고 **학교로 가지 않는다**.
- 백그라운드는 1시간마다(`kNoticeCheckInterval`, iOS는 AppDelegate.swift에도
  같은 값) 수집 파일을 받아 알릴 게시판(`feedAlertBoards`)을 본다 — 즐겨찾기,
  없고 키워드만 있으면 전체, 둘 다 없으면 기본 4개. **키워드는 처음엔 하나도 없다**(사용자 결정, 2027-01-02). 글 번호가 바뀌어서(아래)
  업데이트 뒤 첫 실행은 알림 없이 적어만 둔다(`notice_alert_seeded_feed`).
- **비상 직접 모드**: 수집기가 멈췄을 때만 Firestore `app_settings/notice_feed`에
  `direct: true`를 넣는다(콘솔). 앱이 켜질 때 읽어 기기에 적고, 그때부터 예전처럼
  **보고 있는 게시판만** 학교에서 받는다(`noticeFetchScope` — [공지사항] 탭은 그
  탭의 게시판, [대학/대학원]은 고른 대학·학과, "전체"면 ★ 학과만, 게시판마다
  30분). 백그라운드는 알릴 게시판만 4시간에 한 번(`backgroundNoticeBoards`,
  키워드만 있으면 대표 홈페이지 13개). 같은 문서의 `base`로 수집 파일 주소를
  옮길 수 있다(https만). 학과 선택 화면은 넣지 않기로 했다(사용자 결정).
- 학사일정: `academic_calendar/{학년도}` 공용 캐시를 쓰고, 하루 한 번 기기 한 대만
  학교에서 받는다. 학교 페이지는 **학년도(3월~이듬해 2월)** 단위다.
- 식단: 학교가 알려 준 API를 쓴다(`lib/meal_api.dart`,
  `rssDietInfoList.do?siteSe=one|cafe&stdde=YYYYMMDD` → 그 주 월~일 XML 약 5KB.
  예전 HTML 페이지는 215KB였다). 식당마다 한 주에 한 번 받아 7일을 채우고,
  같은 주·식당은 기기당 1시간에 한 번만 다시 받는다. 지난 날짜는 다시 안 받는다.
  값 앞뒤 공백·"조식 : " 머리글·CDATA 안 `&amp;`·"정보 없음"을 처리하고,
  응답의 날짜 범위·식당 이름이 요청과 다르면 버린다(200만 믿지 않는다).
  메뉴 줄은 `cleanMenuLines`가 정리한다(2026-12-18, 실제 응답에서 본 것): 여러 줄 칸을 감싼 따옴표가
  `&#034;`로 오고, `물닭갈비` / `&우동면사리`처럼 칸 안 줄이 갈려 오며, 입력 실수로 홀로 남은 자모(`작으납ㅂ`)가 섞인다.
  공용 문서·기기 캐시는 깨진 채 굳어 있으므로 **읽을 때도** `cleanMealData`를 거친다.
- 기기마다 학교 서버를 긁는 기능이나 주기를 새로 넣지 않는다.
- 1.3.0~1.6.1은 원격으로 끌 방법이 없어서, 업데이트될 때까지 옛 방식으로 요청한다.

### 2단계 — 공지 중앙 수집 (수집기 2026-10-02에 켬 · 앱은 1.6.4부터 수집 파일을 읽음)

학교는 해외 IP를 막지 않으며 GitHub Actions 수집을 허락했다(2026-10-02 메일).

```bash
dart run tool/collect_notices.dart --out build/feed --force   # 손으로 한 번(학교에 48건)
gh run list --workflow collect-notices.yml --limit 5          # 최근 회차
gh workflow run collect-notices.yml                           # 지금 한 번 돌리기
gh workflow disable collect-notices.yml                       # 멈추기(배포본은 남는다)
```

**감시**(2026-12-11): `.github/workflows/feed-health.yml`이 매시 23분 `tool/feed_health.mjs`로 GitHub Pages의
`index.json` 하나만 받아, 대표 게시판(MAIN, 기본 알림 4개 포함)의 마지막 수집이 3시간을 넘으면 실패한다
(GitHub가 소유자에게 메일, 첫 줄 "공지 수집이 N시간째 멈춤 — RUNBOOK §1"). 학교에는 요청하지 않는다.
판정 테스트는 `node --test tool/feed_health.test.mjs`. 예약 실행은 하루 한두 번만 돌아서(12/11~12 실측 13시간에 1번)
cron-job.org가 수집과 같은 토큰으로 매시 23분에 `workflow_dispatch`로 부른다(설정은 RUNBOOK §1).

한 회차는 Flutter 캐시가 있으면 40초쯤, 전부 받는 회차는 2~4분 걸린다.
첫 회차에 `tot.knue.ac.kr`(종합연수원·영유아연수원)만 20초 시간 초과가 났고
4분 뒤 회차에는 받혔다 — 가끔 그런다. 실패한 게시판은 다음 회차에 다시 받는다.

- `.github/workflows/collect-notices.yml`이 30분마다(매시 7·37분) 돌려
  GitHub Pages(`https://knuemeal16486.github.io/knue.mate/feed/`)에 올린다.
  **타이머는 cron-job.org다**(사용자 계정): 30분마다 GitHub API로
  `workflow_dispatch`를 부른다. GitHub 예약 실행은 켜 두었지만 실측 3~5시간에
  한 번꼴로만 돌아서(2026-10-03, 27시간에 7번) 예비일 뿐이다. 토큰은 이 저장소
  하나·Actions 권한만 가진 fine-grained 토큰이고 만료가 있다 — **만료되면 수집이
  멈춘다**(cron-job.org가 실패 메일을 보낸다). 헤더 `X-GitHub-Api-Version`은
  `2026-03-10`(응답 200 + 실행 번호). 옛 `2022-11-28`(응답 204)은 2028-03-10에
  끊긴다. 워크플로에 입력값(force 등)을
  두지 않는다 — 토큰이 새도 정해진 간격 이상으로 학교를 두드리지 못하게.
  `index.json`(게시판별 마지막 수집 시각·지문) + `b/<id>.json`(제목·링크·날짜·
  부서만, 본문 없음). 전체 416KB.
- **학교에 가는 양은 `kCollectIntervalMinutes`(lib/notice_collector.dart)로만
  정해진다.** 이용자 수와 무관하다. 전부 30분이면 하루 1,920건·약 1.5GB
  (한 회차 실측 30.8MB — MAIN·LIFE 8MB, DEPT·GRAD 22MB). 간격은 사용자가 정한다.
- knue.ac.kr 게시판 40개는 학교가 권한 RSS(`/rssBbsNtt.do?bbsNo=N`)로 받는다.
  게시판당 50건, 56KB~2.5MB(94%가 본문). ETag·개수 파라미터·압축이 없어
  "바뀐 것만 받기"가 안 된다. 나머지 8개(도서관·기숙사 등 다른 서버)는 목록 화면.
- 서버마다 한 번에 하나씩, 1.5초 간격. 한 서버가 3번 연달아 실패하면 그 회차는
  그만둔다. 실패·차례 아님은 지난 배포본 내용을 다시 싣는다(배포가 사이트를
  통째로 갈아 끼운다). User-Agent는 `KNUE-Mate-Collector/1.0 (+메일)`.
- 글 번호는 `stableNoticeId`(그룹|게시판|링크의 FNV-1a) — 앱이 직접 받던 때의
  번호(`Object.hash`)와 다르다. 그래서 백그라운드 알림이 수집 파일로 처음 돌 때
  "이미 알린 글"을 조용히 다시 채운다(받기에 실패하면 채우지 않고 다음에).
- 수집 파일이 묵어도 **모든 기기가 직접 긁게 하지 않는다**(학교 요청) —
  마지막 데이터 + 지연 안내(3시간 넘으면).
- 공개 저장소는 **60일 동안 커밋이 없으면 예약 실행이 꺼진다.** 꺼지는 건
  예비인 schedule뿐이고 cron-job.org가 부르는 실행은 계속 돈다. **예약 실행을
  살리려고 빈 커밋·재활성화 API를 자동으로 돌리지 않는다** — 그 용도로 널리
  쓰이던 `keepalive-workflow` 저장소가 약관 위반으로 GitHub에 차단됐다(2025-04).
- 학교는 **버전·일정·두 User-Agent**를 알려 주면 로그로 효과를 확인해 주기로
  했다. 수집기를 켠 사실과 앱 배포 일정을 회신한다. 간격이나 수집기 이름을
  바꾸면 다시 알린다.

## 홈 위젯 (식단·버스·공지)

- 식단: 앱·백그라운드가 넣은 값(`widget_title`·`widget_time`·`widget_menu`)을 그린다.
- 버스: 앱이 켜질 때 시간표 JSON(`bus_timetable_json`, `busWidgetTimetableJson`)을
  넣고, 위젯이 **스스로** 다음 차를 고른다. 학교에서 나가는 차만(513·514·518
  교원문화관 출발, 913 교원대 경유 평동행·미호행). iOS는 출발 시각마다 타임라인
  엔트리, Android는 `AlarmManager`(정확 알람 아님, 다음 출발이나 5분 뒤).
- 공지: 즐겨찾기 게시판마다 최신 글 1개를 먼저, 남는 자리는 그 게시판들의 다음 글을
  최신순으로(`noticeWidgetRows`, 최대 10줄 — 위젯 높이만큼 보이고 줄 사이를 벌려
  아래까지 채운다). 게시판 이름 색은 즐겨찾기 순서대로 8색(`noticeBoardColorIndex`,
  색 목록은 Swift·Kotlin에 따로 있어 일관성 테스트가 맞춰 본다). 앱이 공지 캐시를 바꿀
  때(`NoticeCache.save`)·즐겨찾기를 바꿀 때 `notice_rows_json`을 넣는다. **iOS
  위젯은 수집 파일(GitHub Pages)을 직접 받는다**(1시간, 지문이 바뀐 게시판만) —
  비상 직접 모드(`notice_feed_direct`)면 받지 않는다. Android 위젯도 같은 규칙으로 받는다(그릴 때, 15분에 한 번까지).
  `notice_collected_at`은 **수집한 시각**이다(`noticeWidgetCollectedAt`) — 지금 시각을 넣으면 수집이 멈춰도 늦어짐 안내가 안 뜬다.
- Android 식단 위젯은 한 `TextView`에 여러 줄을 넣으므로 긴 메뉴는 폭을 재서 줄여 넣는다(`formatMenuColumn`).
  줄이 바뀌면 마지막 메뉴가 말없이 사라진다. 공지 위젯의 모자라는 줄은 `GONE`이 아니라 `INVISIBLE`로 자리를 지킨다.
- **위젯은 학교 서버·Firestore에 요청하지 않는다.** 받는 곳은 `notice_feed_base`뿐.
- 규칙이 세 곳에 있다: Dart(`lib/home_widgets.dart`, 테스트 있음)·Swift
  (`ios/MealWidget/`)·Kotlin(`BusWidgetProvider.kt`·`NoticeWidgetProvider.kt`).
  다음 차 규칙(같은 분은 지난 차)·링크 허용(https + knue.ac.kr 계열)을 바꾸면 셋 다.
  키 이름·kind·Manifest는 `test/native_id_consistency_test.dart`가 확인한다.
- 테마·투명도(`themeMode`·`transparency`)는 식단 위젯 설정 하나로 세 위젯에 같이. 투명도 0.7 이상이면
  배경화면 위 글씨로 보고 흐린 글씨·주황을 진하게 쓴다(`onWallpaper`, 기준값은 일관성 테스트).
- **iOS는 투명도를 쓰지 않는다**(2026-11-25 기기 확인). iOS는 위젯 뒤 배경화면을 앱에 주지 않아 반투명 바탕 뒤로
  시스템 회색이 비쳐 뿌옇게만 됐다. iOS는 불투명한 **위젯 바탕**(`bgStyle` — 0 기본·1 테마색·2 회색, Dart
  `widgetBgStyle`·`widgetBgColor`, Swift `WidgetPalette.background`)을 고르고, 설정 화면도 iOS면 슬라이더 대신 3칸을
  보인다. 진짜 투명은 사용자가 홈 화면 편집 → 사용자화(착색·투명)로만 된다. Android는 실제로 비치므로 투명도 그대로.
  Swift 색 계산은 식을 짧게 나눈다 — 튜플·삼항·나눗셈을 한 식에 섞으면 타입 검사 시간 초과로 빌드가 깨진다.
- **모양(2026-11-24, 에브리타임식)**: 크고 굵은 머리글("점심"·"버스"·"공지", 제목색) + 흐린 보조 줄,
  항목 왼쪽에 옅은 색 막대(iOS `WidgetBar`·`WidgetBigHeader`, Android `drawable/widget_bar` +
  `WidgetColors.applyBar`). 식단은 세로 막대 대신 "점심" 밑에 가로 막대(앱 테마 색, small 48·medium 72, iOS
  `WidgetBigHeader(underline:)`, Android `meal_top_line`·`meal_side_line`). 막대 색: 버스는 노선 색(`kBusRouteColorIndex` /
  `ROUTE_COLOR_INDEX` — 게시판 색 목록에서 고름, 일관성 테스트), 공지는 게시판 색. 넓은 위젯(medium,
  Android 220dp 이상)은 머리글이 왼쪽 칸, 좁으면 위. 공지는 높이가 낮아 머리글이 한 줄.
  "오늘 점심"은 위젯이 "점심"(큰 글씨)·"오늘"(보조)로 나눠 쓴다(`mealHeaderParts`/`headerParts`).
- 앱 테마 색(`accent_light`·`accent_dark`): 앱이 켜질 때와 `themeColor`가 바뀔 때 `pushWidgetAccent`가
  넣는다(`widgetAccentHex` — 흰 배경엔 너무 밝은 색을 어둡게, 검은 배경엔 너무 어두운 색을 밝게).
  무지개 모드의 날마다 바뀌는 색은 앱을 열어야 위젯에 반영된다.
- 버스 위젯은 **두 종류**를 위젯 고르는 화면에서 사용자가 고른다: 노선별(`BusWidget` /
  `BusWidgetProvider`)과 곧 떠나는 차(`BusNextWidget` / `BusNextWidgetProvider`, 모든 노선을 합쳐 시각 순
  `upcomingDepartures`). 곧 떠나는 차는 **small·잠금화면만**(medium은 노선별과 겹쳐 뺐다, 2026-11-25 사용자 결정 —
  Android는 가로로 못 늘리고, 이미 넓힌 것도 small 모양으로 그린다). 같은 시간표·레이아웃을 쓰고, Dart는 둘 다 다시 그린다(`_updateBusWidgets`).
  가장 먼저 오는 차는 주황(`highlight`, `soonestRoutes`).
- Android 위젯 레이아웃에 맨 `View`를 쓰면 "Can't load widget"이 난다(RemoteViews 허용 목록) —
  빈 칸은 `FrameLayout`으로.
- iOS 17부터 시스템이 위젯 가장자리에 여백을 자동으로 넣는다. 각 위젯이 `.padding(14)`를 직접
  주므로 위젯 구성에 `.ownContentMargins()`(WidgetShared.swift)를 붙여 시스템 여백을 끈다 —
  새 위젯도 붙인다. 안 붙이면 여백이 두 번 들어가 small 식단 위젯에 메뉴가 3줄만 보였다.
- 식단 medium은 메뉴 하나에 한 줄, 넘치면 두 열(`mealMenuColumns`, 두 열에도 넘치면 "외 N개").
  small은 다 들어가면 한 줄에 하나씩, 넘치면 줄 폭에 맞춰 " · "로 묶는다(`mealMenuFlowLines`,
  메뉴가 줄 끝에서 끊기지 않고 마지막 줄은 "외 N개").
- iOS 위젯에 `Text(date, style: .relative)`(문자열 끼워 넣기 포함)를 쓰지 않는다 — 그걸 쓰던 버스 위젯
  (노선별 medium·곧 떠나는 차 둘 다)이 iPad에서 흰 화면이었다(2026-11-25). "N분 뒤"는 엔트리 시각 기준
  고정 글자(`busEtaLabel`)이고, 타임라인에 앞으로 120분 동안 매 분 엔트리를 넣어 줄인다.
- **식단 위젯은 스스로 끼니를 넘긴다**(2026-11-25, `lib/meal_widget.dart`). 앱이 두 식당의 오늘~7일
  식단과 끼니 끝나는 시각을 `meal_week_json`에 넣고(`pushMealWidgetWeek` — 캐시만 읽고 학교·Firestore에 묻지
  않는다. `MealCache.save/saveWeek`·위젯 갱신·앱 시작 때), 위젯이 지금 시각으로 고른다(`resolveMealWidget`).
  iOS는 끼니가 끝난 1초 뒤·자정마다 엔트리, Android는 그때 `AlarmManager`(`MEAL_TICK`). 규칙은 Dart 하나가 기준이고
  Swift·Kotlin은 옮긴 것 — `test/meal_widget_test.dart` 표를 바꾸면 둘 다. 끝나는 시각은 `mealTimeRangeFor`에서만 온다.
  옛 키(`widget_title`·`widget_time`·`widget_menu`)는 JSON이 없을 때(업데이트 직후)만 쓰인다.
  Swift·Kotlin 포트는 Linux에서도 돌려 볼 수 있다: swift.org 툴체인·kotlinc로 순수 함수만 떼어 같은 표를 넣는다.
- 위젯 **테마·투명도**는 `applyWidgetAppearance()` — 식단을 다시 받지 않고 값 두 개만 넣고 위젯 네 종류를 다시
  그린다(2026-11-25). 예전엔 테마 버튼·투명도 슬라이더도 식단을 받은 뒤에야 적용돼 늦게 바뀌었다.
- **설정 → 홈 위젯 화면**(2026-11-25, `lib/widget_settings_screen.dart`): 위젯 설정(식당·테마·투명도·즉시 업데이트)과
  추가 방법 안내를 설정 첫 화면에서 옮겼다(사용자 결정). 맨 위 미리보기(`lib/widget_preview.dart`): 배경화면 같은 판 위에
  식단·버스 small 두 개를 예시 글자로 그리고, 테마·투명도(슬라이더를 끄는 동안에도)·앱 테마 색·식당을 바로 따른다.
  색은 `widgetPreviewPalette` — iOS `WidgetPalette`·Android `WidgetColors`와 같은 값이라 위젯 색을 바꾸면 여기도.
  그림 확인: `KNUE_FONT_DIR=<NotoSansKR_*.ttf 폴더> flutter test test/widget_preview_png.dart` → build/widget_preview.png.
- 식단 위젯을 앱에서 고칠 땐 `refreshMealWidgetNow()`를 부른다. `fetchMealApi`는 네트워크로 받았을 때만
  위젯을 쓰고 캐시면 그냥 돌려줘서, "위젯 데이터 즉시 업데이트"가 아무것도 안 바꿨다(2026-11-25).
  위젯 식당은 `widgetSource`다 — 식단 탭에서 다른 식당을 열어도 위젯은 안 바뀐다.
- **위젯에서 식당 바꾸기(2026-11-25)**: 식단 위젯 오른쪽 위(넓으면 왼쪽 칸 아래) 동그란 버튼. 앱을 열지 않고
  `meal_widget_source`(Dart `kMealWidgetSourceKey`)에 식당 id를 적는다 — iOS 17+는 위젯 확장 안
  `ToggleMealSourceIntent`(MealWidget.swift — 새 파일을 만들면 project.pbxproj에 넣어야 해서 같은 파일에 뒀다),
  iOS 15·16은 버튼이 없다. Android는 `MEAL_TOGGLE_SOURCE` 브로드캐스트. 이 값이 앱 설정(`widgetSource`)보다
  먼저고, 앱에서 위젯 식당을 바꾸면 지운다(`clearMealWidgetSourceOverride`). 다음 식당 규칙은
  `nextMealWidgetSource`(Dart·Swift·Kotlin 같다).
- **글자·여백 규칙(2026-11-25)**: iOS `WidgetType`·`WidgetSpace`(WidgetShared.swift) = Android
  `res/values/widget_dimens.xml`. 머리글 24(넓은 칸)/20(좁은 칸), 강조 16/14, 본문 13, 보조 12, 캡션 11, 여백 14.
  화면 코드·레이아웃에 숫자를 직접 쓰지 않는다(일관성 테스트가 잡는다). 안내 문구는 `WidgetMessage` 하나.
- **시스템이 칠하는 모드**: 위젯 구성은 `WidgetEnvReader { env in …EntryView(env: env) }`로 감싼다.
  틴트 홈 화면·잠금화면(fullColor 아님)에선 막대를 진하게, 머리글·막대·가장 빠른 차는 `widgetAccentableCompat()`.
  StandBy처럼 배경이 빠지면 앱 테마 대신 기기 설정을 따른다(라이트 고정이면 검은 바탕에 검은 글씨가 됐다).
- **잠금화면 위젯(2026-11-25, iOS 16+)**: 새 kind가 아니라 같은 위젯에 잠금화면 크기를 더했다
  (`widgetFamilies(home:lock:)`). 곧 떠나는 차(`BusLockView` — inline·circular·rectangular)와 식단
  (`MealLockView` — inline·rectangular)만. 노선별 버스·공지는 넣지 않았다. 화면은 `family.isAccessory`로
  가르고, 시스템이 한 색으로 칠하므로 색 막대·배경 없이 글자만 쓴다(배경은 `.widgetBackground(Color.clear)` —
  빼면 iOS 17에서 빈 위젯). 버스 "N분 뒤"는 기존 매 분 엔트리를 그대로 탄다. Android엔 잠금화면 위젯이 없다.
- iOS 위젯은 모두 `MealWidget` 확장 하나(`MealWidgetBundle`)에 들어 있다 — 새 파일은
  MealWidget 타깃 Sources에도 넣는다.
  번들 id `com.knue.knuemate.MealWidget`, 구성 `Flutter/Generated.xcconfig`라 버전·빌드 번호가 앱과 같다.
  App Group `group.knue.meal`(Runner·위젯 둘 다 entitlements). Codemagic이 위젯용 배포 프로파일도 받아
  업로드까지 된다(2026-11-25 확인).
- Android 위젯 확인: 에뮬레이터 `HomeWidgetPreferences.xml`을 `run-as`로 덮고
  `adb install -r`이면 다시 그린다.

## 당겨서 새로 고침 — 손글씨 M (2026-12-15)

홈·식단(오늘·주간·월간)은 `InkRefresh`(`lib/features/refresh/ink_refresh.dart`)를 쓴다. 당긴 만큼 로고의 M이 써지고,
불러오는 동안 반복해 써진다. **언제 새로 고칠지는 `RefreshIndicator.noSpinner`가 정하고** 여기선 그리기만 한다. M이 다 써지는
거리(`inkPullProgress`)를 그 기준에 맞춰 뒀다 — Android는 화면 높이의 1/4, iPhone은 그 2/3다(Flutter 3.41.2 소스).
Flutter를 올리면 `refresh_indicator.dart`의 `_kDragContainerExtentPercentage`·`_kDragSizeFactorLimit`을 다시 본다.
글씨는 `assets/refresh/ink_m.webp` 한 장(흰 모양 30칸, 18KB)에 코드로 색을 입힌다: 홈은 머리글 글씨 색, 식단은 계절 색.
버스·공지 등 나머지 화면은 아직 기본 동그라미다.

## 홈 인사말·벚꽃 (2026-12-15)

- **인사말**(`pickGreeting`)은 학사 시기(`AcademicPhase`)를 본다. `academicPhaseOf`(academic_calendar.dart)가 **기기에
  저장된 학사일정**의 이름(개강·중간/기말고사·종강·하계방학)으로 고르고 새 요청은 하지 않는다. 개강·종강 당일은 그 문구만,
  시험 기간은 절반. 이름이 안 맞으면 조용히 평소 문구가 나온다. ⚠️ 실제 학교 일정의 이름으로는 아직 확인하지 못했다.
- **인사말 줄바꿈**(2027-01-01, `lib/features/home/greeting_text.dart`): 한 줄에 안 들어가면 문장부호 뒤나 문구에 `\n`을 넣어 둔
  자리에서만 줄을 바꾼다(들어가면 한 줄이라 `\n`은 띄어쓰기로 보인다). 문장부호 없는 긴 문구를 새로 넣으면 `\n`도 넣는다 —
  `greeting_text_test`가 빠진 것을 잡는다. 같은 글자로 거르는 곳(`_kVacationExcludedGreetings`·`pickGreeting`)도 `\n`까지 똑같이 적는다.
  원격 문구(`app_settings/home_greeting`)도 같은 규칙이다.
- **벚꽃**: 3/25~4/14(`isCherryBlossomSeason`)엔 날씨 입자의 낙엽을 꽃잎으로 바꾸고, 바람 없는 맑은·흐린 날에도 7장만 날린다.
  비·눈이 먼저다. 홈·식단·버스·설정 머리글이 같은 오버레이라 네 곳 다 나온다(캠퍼스맵 상단은 눈·비만).

## 탭 상단 — 둥근 모서리와 날씨 (2027-01-02)

- 아래 모서리는 `KnueTokens.headerRadius`(18) 하나다. 홈·식단·버스·캠퍼스맵이 쓰고, `AppleAppBarFlexibleSpace`(설정·공지와 하위 화면)는 기본값이다.
  배경을 따로 안 주는 화면(내 시간표·버스 정류장 등)은 앱 테마 `KnueTokens.appBarTheme`이 같은 모서리를 준다. 막대 위의 글자·아이콘에는
  카드용 색(`caption`·`warm`)을 쓰지 않는다 — 바탕이 앱 색이라 묻힌다. 색을 안 적으면 막대의 글자색을 물려받는다(입력칸은 `appBarTheme.foregroundColor`).
  홈의 28을 모든 탭에 쓰니 얇은 막대가 두꺼워 보여서 줄였다(사용자 요청). 높이는 어느 화면도 늘리지 않았다 — 모서리만 깎는다.
- 눈·비는 홈·식단·버스·설정·캠퍼스맵에 나온다. `AppleAppBarFlexibleSpace`는 `weather`를 넘긴 곳만 나온다(지금은 설정 하나).
  날씨는 **홈이 받아** `currentWeatherNotifier`에 넣는다 — 다른 탭은 따로 받지 않는다.
  `WeatherParticlesOverlay`는 맑고 바람 없는 날 크기가 0이다 — 배경 `Container`의 자식으로 두면 배경까지 사라지므로 `SizedBox.expand`로 감싼다.
- 캠퍼스맵 상단은 바탕색을 그대로 두고 눈·비만 그린다(사용자 결정). 바람까지 그리면 추운 철 내내 지도 위에서 쉬지 않고 돈다.
  흰 판에 흰 눈이 안 보여서 밝은 모드에선 `WeatherParticlesOverlay.color`로 푸른 회색을 준다. 막대 뒤로 지나가는 것이 없어 흐림(`BackdropFilter`)은
  뺐다 — 두면 눈이 오는 동안 매 프레임 다시 흐린다. 탭에 끼운 3D 지도는 어두운 모드에서도 바탕이 하늘색이다 — 막대와 같은 색이면 둥근 모서리가 묻힌다.
- 식단 상단의 색과 눈·비는 `FlexibleSpaceBar` **밖**에 둔다. 안에 두면 위로 밀어 접을 때 같이 투명해진다. 접혔을 때 투명해진 식당 단추는
  눌리지 않게 막는다(`IgnorePointer` — 예전엔 안 보이는 단추가 눌려 식당이 바뀌었다).
- 새 탭·머리글을 만들면 `tab_header_test`에 더한다.

## 오로라 배경 (2027-01-02)

홈·식단·버스 본문 뒤에 앱 색과 날씨빛이 번진다. `AuroraBleedShell`(ui_utils.dart)로 본문을 감싸면 된다. 기본은 켬이고, 설정의 '배경 효과'에서
끄기·강도·'배경 자세히 보기'(카드를 반투명하게)를 고른다.

- **이 세 탭의 카드는 색과 그림자를 `KnueTokens.cardSurfaceOf`·`cardShadowOf`로 준다.** 색을 직접 쓰면 '배경 자세히 보기'에서 그 카드만 안 비친다.
  감싼 것보다 **안쪽** context를 넘겨야 한다. 1주년 카드는 그림으로 공유하므로 일부러 불투명하다. 버스의 불러오는 중 빈 카드(`_buildSkeleton…`)는 아직 불투명하다.
- 불빛 자리는 `auroraSway`로 갔다가 되돌아온다 — 나머지(`%`)를 쓰면 500px마다 배경이 번쩍였다. 스크롤은 위치가 아니라 **움직인 만큼**을 더한다 —
  식단은 머리글과 본문이 따로 움직여서 위치를 쓰면 넘어가는 순간 뛴다.
- 본문은 설정이 무엇이든 늘 `Theme`으로 감싼다. 켰을 때만 감싸면 설정을 바꿀 때 식단 탭이 새로 만들어져 보던 자리를 잃는다.
- 카드 없이 바탕에 바로 쓰는 작은 제목(`KnueSectionHeader`)은 밝은 화면에서 캡션 색보다 진하다 — 캡션 색은 불빛 한가운데서 대비가 3.4까지 떨어졌다.
  지금은 기본 강도에서 4.5 이상이다(검은 테마만 3.9, `aurora_bleed_test`).

## 건물 층별 보기 (2026-12-18)

지도에서 교내 건물을 고르면 **왼쪽에 층 줄**(네이버 실내 지도식)이 뜬다. 칸을 누르면 건물이 유리(12%)가 되고
그 층만 앞이 트인 청록 쟁반으로 보이며, 아래 카드에 그 층 호실이 뜬다. 지하층은 땅속 상자를 점선으로 그리고 그 안에 놓는다.
같은 칸을 다시 누르거나 카드 X면 풀리고, 다른 건물을 고르면 저절로 풀린다(`HousingScreen`의 build가 본다).
장소 탭 강의실 검색 결과는 `HousingFocusRequest.room`으로 그 건물·층이 골라진 채 열린다(`classroomFocusRequest`).

- 순수 함수: `lib/features/map/building_levels.dart`(`buildingLevels` — 건물 안내 자료의 층 글자 → 층 목록),
  `lib/features/map/floor_focus.dart`(`buildFloorFocus` — 층 도형). 화면 조각은 `floor_levels_ui.dart`(`FloorRail`·`FloorLevelCard`).
- **층 글자 규칙**: `3F`·`3`·`3층` → 지상 3층, `B1`·`지하 1층`·`R (B1)` → 지하 1층. 층 표기를 뺀 나머지가 구역 이름이다
  (`12F (남자)` → 남자, `본관 2F` → 본관). **못 읽는 줄은 빠진다**(틀린 층을 칠하지 않는다). 지상층을 하나도 못 읽으면 층 줄이 안 뜬다.
- 한 층 높이 = 지도 높이 ÷ **자료의 지상 층수**. 지도 층수(`floors`)가 실제와 달라도(종합교육관 11 vs 7) 건물 높이 안에서 맞는다.
- **구역은 카드 글자로만 나뉜다.** 음악관 본관/후관, 기숙사 남/여는 지도에서 건물을 쪼개지 않는다(구역 경계 자료가 없다).
  음악관 `후관 2F·3F`는 본관 층 번호 기준이고(후관은 2층짜리, 본관 2층 = 후관 1층) 미래도서관 `R (B1)`은 지하가 맞다(사용자 확인, 2026-12-18).
- painter: `HousingMapPainter.floorFocus`. 바닥 층은 그 건물을 건너뛰기만 하고(건물 id가 같으면 층이 바뀌어도 다시 안 그린다),
  이름표 층이 유리 건물 + 층을 맨 위에 그린다. 화면은 `FloorFocusPaint`를 (건물 목록, 건물, 층)이 같으면 **같은 객체**로 넘긴다 —
  매번 새로 만들면 바닥 층이 build마다 다시 그려진다.
- 층 카드의 목록을 build 중에 `jumpTo`로 되돌리지 않는다 — 스크롤 알림을 듣는 AppBar가 "setState during build"로 죽는다(목록에 층별 key).
- 그림 확인: `flutter test test/floor_focus_preview.dart`(지도 그림, build/floor_focus_*.png) ·
  `flutter test test/floor_screen_preview.dart`(실제 화면의 층 줄·카드, build/floor_screen_*.png). google_fonts 예외로 "실패"가 찍혀도 PNG는 나온다.
- 실제 에셋의 지도 건물을 읽는 일반 `test`는 같은 파일의 위젯 테스트보다 **먼저** 둔다(`housing_floor_focus_test`) — 뒤에 두면 rootBundle 캐시 때문에 끝나지 않는다.
- **구름다리**(2026-12-19, `lib/features/map/sky_bridges.dart`): 사용자가 알려 준 두 곳 — 인문과학관 2층 ↔ 종합교육관(종교관)
  1층, 융합과학관 4층 ↔ 자연과학관 4층(`kSkyBridges`, 이름은 건물 안내 자료 이름). 다리가 있는 층은 층 줄 칸에 점, 층 카드에
  '구름다리 · 건너편 건물 N층' 줄(누르면 `_applyFocus`로 그 건물·층으로 간다), 지도엔 두 건물 윤곽의 **가장 가까운 두 점**을
  잇는 청록 상자와 '구름다리' 이름표. 실제 다리 자리를 잰 게 아니라 위치가 조금 다를 수 있다. 다리는 **보고 있는 층 높이로
  수평하게** 놓는다 — 기존 지도의 손 언덕 모델에선 인문 2층(5.4)과 종교관 1층(3.2) 바닥 높이가 달라 기울이면 비탈이 된다.
  틈이 5m보다 짧으면 양쪽 벽 안으로 들여 최소 길이를 채운다(인문·종교관은 0.1m). 다리가 더 생기면 표에 한 줄.
  그림: `floor_focus_preview`의 `floor_focus_bridge_*.png`, `floor_screen_preview`의 `floor_screen_bridge_*.png`.
- **2단계(방 배치 그리기)는 아직 없다.** 층 판(`FloorFocusShape.plate`) 위에 방을 얹을 자리만 있다. 층별 안내판·피난안내도 사진을 받아 한 동부터 한다.
- 기기에서 조작감은 확인하지 못했다(미리보기 PNG와 위젯 테스트로만 봤다).

## 검색 — 건물 약칭·"자연관 302호" (2026-12-18)

캠퍼스맵 통합 검색(위쪽 돋보기)과 지도 탭 검색창 둘 다 `lib/features/map/place_query.dart`를 쓴다.
- **약칭**(`kBuildingAliases`, 사용자가 알려 준 것): 자연관·자관 = 자연과학관, 종교관 = 종합교육관, 학관 = 제1·제2학생회관,
  교양관 = 교양학관, 인문관 = 인문과학관, 응용관·응관 = 응용과학관, 융합관 = 융합과학관. 건물 `shortName`도 같이 찾힌다.
  약칭이 더 생기면 여기에 넣는다.
- **"건물 + 호실"**(`parseRoomQuery`): '자연관 302호'·'자연관302'·포털 표기 '자연과학관-440-0'·'도서관 B104'·'종교관 505-1'.
  건물 안내 자료에 그 방이 있으면 그 층, 없으면 번호로 층을 짐작한다(`floorFromRoom` — 시간표와 같이 쓴다).
  결과를 누르거나(지도 탭은 엔터도) 지도에서 그 건물·층이 골라진 채 열린다(`HousingFocusRequest.room`).

## 신입생 점검 반영 (2026-12-18)

신입생이 처음 켰다고 보고 돌아본 뒤 고친 것: 홈 빠른 실행 두 줄(시간표·강의실·학사·연락처 / 공지·공연·자취방·법률상식 —
강의실은 지도 탭으로), 지도 탭 검색창 안내가 캠퍼스 모드에선 "건물·강의실 검색", 가까운 정류장 카드 아래에 어느 정류장
도착 예정인지(노선 카드와 숫자가 달라 보여서), 공지 탭 이름 '대학/대학원' → **보이는 글자만** '학과·대학원'
(데이터 키는 그대로 — 코드 여러 곳이 키로 쓴다). 법률상식은 홈 빠른 실행에서만 들어가므로 빼지 않는다.

## 시설 "지금 열렸나" (2026-12-18)

캠퍼스맵 장소 탭의 시설 13곳은 운영 시간을 구조(`FacilityHours`, `lib/features/map/facility_hours.dart`)로 적고,
`facilityStatus`가 지금 시각으로 영업 중·곧 닫음(30분 안)·닫힘·24시간을 낸다. 목록 칩·"지금 연 곳" 필터·시설 상세가 쓴다.
`MapFacility.detail` 글자는 그 구조에서 만들어진다 — 시간을 고칠 땐 `hours`만 고친다(`test/facility_data_test.dart`의 글자도).
방학 값(`vacation`)이 있으면 방학에 그 값을 쓴다: 겨울은 날짜 규칙(`isWinterVacation`), 여름은 기기에 저장된 학사일정
(`isVacationOn`). 새 요청은 없다. **공휴일은 일요일과 같다고 본다**
(`isKoreanHoliday`, `lib/korean_holidays.dart`). 공휴일이거나 방학 시간을 모르는 방학이면 평소와 다를 수 있다고 알린다(`facilityUnusualDay`).
⚠️ 13곳의 값은 예전 글자를 그대로 옮긴 것이고 출처를 모른다(기숙사 식당 07:00~19:00 등). 사용자가 실제 시간(학기/방학)을 확인해 주기로 했다.
그래서 목록 위·상세에 `kFacilityHoursCaveat`("아직 확인 중이에요")를 띄운다 — 확인되면 문구를 되돌린다.
시간을 모르는 시설에는 칩을 붙이지 않는다.
그림 확인: `flutter test test/facility_preview.dart` → build/facility_preview_{list,open_now,detail}.png(상태는 돌리는 시각 기준, google_fonts 예외로 "실패"가 찍혀도 PNG는 나온다).

## 내 시간표·홈 '다음 수업' (2026-12-18)

설계는 `docs/superpowers/specs/2026-12-18-my-timetable-design.md`. 코드는 `lib/features/timetable/`
(모델 `timetable_model.dart`, 순수 함수 `timetable_logic.dart`, 저장 `timetable_store.dart`, 화면 `timetable_screen.dart`·
`course_edit_sheet.dart`, 홈 카드 `next_class_card.dart`). 홈 빠른 실행(시간표)과 그 아래 카드로 들어간다(학사 길잡이 안의 입구는 2026-12-20에 뺐다 — 홈과 겹쳤다).

- **기기에만 저장한다**(SharedPreferences `my_timetable_v1`, `{v:1, courses:[…]}`). 학교·Firestore 요청 없음.
  `kSettingKeys`에 넣지 않는다 — 설정 초기화에도 남는다. 새 학기엔 화면 메뉴 '새 학기 시작'으로 비운다.
- **입력은 손으로, 시각으로**(요일 + 시작·끝 시각). 학교 교시표를 모르니 "교시로 고르기"는 없다 — 교시표를 받으면 붙인다.
  과목 이름 자동완성은 `assets/academic/courses.json`의 과목명, 강의실은 건물 안내 자료의 호실(`roomCandidates` —
  캠퍼스맵 강의실 검색과 같은 함수)이다. 시간이 겹치면 경고만 하고 저장은 막지 않는다.
- **에브리타임 실제 시간표로 맞춘 것**(사용자 시간표 5학기 캡처, 2026-12-18): 수업은 한 시간 단위라 새 시간의 기본 길이는
  1시간, 시각 글자는 12시간(13시 → 1), 블록엔 이름·교수·건물+호실(1시간 칸에서 넘치면 아래를 자른다), 밤 10시까지 수업이 있다.
  교육실습·참관실습처럼 **시간 없는 과목**이 있어 시간을 모두 빼고 저장할 수 있고, 격자 아래 줄에 나온다.
  포털 강의실은 `자연과학관-440-0`(건물-호실-분반) 꼴이라 호실만 적으면 번호로 층을 채운다(`floorFromRoom`).
  지도 건물 자료에 없는 이름이 있다(제2체육관). 캡처 원본은 사용자 개인 시간표라 저장소에 넣지 않는다.
- **최종 목표는 C**(사용자 결정): 포털 시간표 캡처를 읽어 채우기. 화면 메뉴·빈 시간표의 '캡처로 가져오기'
  (`capture_import_screen.dart`). 읽기는 두 단계다: `capture_reader.dart`(순수 Dart)가 격자 선·색 상자로 **요일·시각**을
  읽고, 기기 안 글자 인식(ML Kit, 2026-12-18 사용자 결정 "ML Kit 써 보자")이 상자 안 글자를 이름·교수·강의실로 미리 채운다
  (`capture_text.dart` 순수 함수 — `parseBlockText`·`linesInside`·`hourFromLabel`). 사람이 상자 그림을 보며 확인·고친다
  (같은 이름은 한 과목). 첫 줄 시각도 읽고(6~12만), 못 읽으면 기본 9시. 인식이 실패하면 빈 칸으로 원래 흐름 그대로.
  사진은 기기 밖으로 안 보내고 저장하지 않는다. 사진 고르기는 `requestFullMetadata: false`라 iOS 사진 권한 문구가 필요 없다.
  테스트는 그림을 코드로 그리고 글자 줄을 손으로 넣어 한다(`test/timetable_capture_test.dart`·`timetable_capture_text_test.dart`)
  — 사용자 캡처는 개인 자료라 저장소에 넣지 않는다. **실제 기기에서 글자 인식은 아직 확인하지 못했다.**
  - ML Kit은 **한국어 모델을 앱에 넣는다**(다운로드 없음): Android `com.google.mlkit:text-recognition-korean`
    (arm64 기준 네이티브 11MB + 모델 2.4MB, 압축 전), iOS pod `GoogleMLKit/TextRecognitionKorean`. 플러그인이 중국어·일본어·
    데바나가리 클래스를 참조해서 `proguard-rules.pro`에 `-dontwarn`을 넣었다(R8 통과 확인).
  - **iOS 최소 버전 15.5**(ML Kit 요구, 예전 15.0) — Podfile·project.pbxproj 6곳. GoogleMLKit 9가 GTMSessionFetcher < 4를
    요구해서 Podfile.lock이 5.3.1 → 3.5.0으로 내려갔다(Firebase는 ≥ 3.4 <6이라 괜찮다). Firebase를 올릴 때 이 둘이 다시
    부딪치면 `pod update GTMSessionFetcher`로 푼다.
- 홈 카드: 수업 중이면 "수업 중 · N분 남음", 오늘 다음 수업이면 "N분 뒤 · HH:MM"(1시간 안)·"오늘 HH:MM", 아니면
  "내일 …"·"X요일 …". 끝나는 분은 지난 것으로 본다. 방학(`isVacationOn`, 기기에 저장된 학사일정)엔 숨긴다.
  시간표가 비었으면 안내 한 줄(닫으면 `timetable_home_hint_dismissed`로 다시 안 뜬다). 안내는 **방학에도** 보인다 —
  신입생은 2월(겨울방학)에 앱을 깐다.
- 카드·시간표 블록의 '지도에서 보기'는 `CampusMapScreen.externalFocus`(정적 ValueNotifier)에 `HousingFocusRequest.room`을
  넣고 지도 탭으로 간다. 지도 탭이 꺼져 있으면 캠퍼스맵 화면을 새로 연다.
- 그림 확인: `flutter test test/timetable_preview.dart` → build/timetable_preview_{grid,edit,home}.png.

## 시간표 캡처 글자 인식 (2026-12-18~19)

흐름(`capture_import_screen.dart` `_recognize`): 픽셀로 상자·시간 줄 찾기(`capture_reader`) → **상자마다 잘라 3배로
키워 ML Kit으로 읽기**(`capture_ocr`, 임시 PNG는 읽고 바로 지운다, 실패하거나 빈 상자는 캡처 한 장째로 읽은 것으로
채운다) → 단어를 상자에 나누고 줄을 다시 짜기(`rowsByRect`) → 이름·교수·강의실 가르기(`parseBlockText`) → 같은 색
상자끼리 이름·교수 맞추기(`capture_merge` `shareByColor`). 읽는 동안 "시간표를 읽고 있어요" 창을 띄운다.

- 캡처 한 장째로 읽으면 11~12픽셀 글자를 많이 틀렸고, ML Kit **줄**이 옆 요일 칸 글자를 한 줄로 묶었다 —
  그래서 자르고, 단어(element)째로 나누고 두 상자에 걸친 단어는 글자(symbol)로 가른다.
- 첫 줄 시각은 모든 줄의 시각 숫자로 투표한다(`firstHourFromLabels`).
- 과목 이름은 교육과정 이름(1,586개)에 **자모 편집 거리**로 맞춘다(`_closest`, 자모 7개마다 1, 가장 가까운 것이
  하나일 때만, 로마 숫자·영문·숫자가 다르면 안 맞춘다). 인식이 로마 숫자 I를 'ㅣ'로 자주 읽는다(`_norm`).
- 줄바꿈으로 끊긴 강의실은 건물 이름 목록(`kPortalBuildingNames` + 건물 안내 자료)으로 잇고, 건물 이름 오타도 맞춘다.
- **교양 과목 이름**(2026-12-19): `assets/academic/courses.json`엔 교양이 없어서 `assets/academic/liberal_courses.json`
  (`{schema: 1, names}`, 2022~2026 교육과정 안내의 교양 과목표에서 뽑은 389개)을 `TimetableStore.courseNames`가 더한다.
  PDF가 표 칸 글자를 한 자씩 벌려 놓아 띄어쓰기를 다 살리지 못했다(`공동체인성의함양`) — 비교는 띄어쓰기를 무시하므로
  맞추기엔 상관없다. 원문 오타 셋은 고쳤다(대준→대중, 커뮤니테이션→커뮤니케이션, 근대사화→근대사회). 뽑는 도구는
  저장소에 없다(Drive에서 PDF 글자를 읽어 손으로 정리) — 새 학년도 교양 과목이 나오면 이 파일의 `names`에 더한다.
- 같은 과목인지(`sameCourseName`)는 **교육과정 이름을 같이 줘야** 기술교육론·미술교육론(자모 1)을 가른다.
- 같은 색이라도 뚜렷이 다른 이름이 둘이면 손대지 않는다. 다만 색을 돌려 쓴 다른 과목의 **못 읽은** 상자는 채워질 수
  있다(확인 화면에서 사람이 고친다). 강의실은 나누지 않는다.
- 같은 색으로 붙어 한 상자로 읽힌 두 수업은 글자 묶음 사이 빈틈으로 가른다(`splitBlocksByText`).
- **상자 색 테마가 두 가지다**(2026-12-19 사용자 캡처로 확인): 아주 옅은 색 + 짙은 글자, 진한 색(연어색·노랑·초록) +
  흰 굵은 글자. 예전 픽셀 판정(`_kind`)은 옅은 색만 상자로 봐서, 진한 상자는 흰 글자 둘레만 잡혀 글자 줄마다 띠로
  잘렸다(9:00~9:15 같은 조각, 이름 없는 카드). 진한 색도 상자 색으로 보고, 흰색과 섞인 글자 테두리 색은 같은 상자로
  친다(`_isWhiteMix`). 테스트 그림은 `vividBlock`.
- 그 캡처에서 본 인식 오류: '초등수학교' / '육방법론★'을 '조능수학!' / '육방법론'으로, '교양학' / '관-416-0'을
  '교양학' / '과A16-0'으로 읽었다. 번호 자리의 A·S·B를 4·5·8로, 끊긴 건물 이름은 끝 글자가 한 자모 틀려도 잇고
  (`_fuzzyTail`), 여섯 글자 넘는 이름은 가장 가까운 과목이 둘째보다 2 넘게 가까우면 허용 오차 + 2까지 맞춘다
  (`_clearlyClosest`). 이 캡처는 교수 이름이 없다(에브리타임 설정).
- **기기에서는 한 번 써 봤다**(2026-12-19, 위 결과). 고친 뒤로는 아직 다시 확인하지 못했다. 상자 20개면 ML Kit을 20번 넘게 부른다 — 속도도 기기에서 볼 것.

## 홈 빠른 실행 순서 (2026-12-18)

`lib/quick_action_grid.dart` — 꾹 누르면 떨리고(아이폰 홈 화면처럼) 끌어서 옮긴다. 순서는
`PreferencesService.keyQuickOrder`(설정 초기화에 들어 있다), id는 칸 이름이다. 떨리는 동안 인식기를 짧은 누름으로
바꾸되 **끌고 있는 제스처 중에는 바꾸지 않는다** — 바꾸면 꾹 눌러 바로 끌기가 끊긴다.

## 탭 수명 (2026-11-25 확인)

하단 탭은 `PageView`(root_screen.dart)다. **화면에서 벗어난 탭은 dispose된다** — 버스 탭의 30초 갱신·
Firestore 구독, 런 탭 타이머는 다른 탭으로 가면 같이 끝난다. 예외는 `wantKeepAlive` 탭(식단·지도)으로,
살아남아도 `TickerMode`가 애니메이션만 멈춘다(`Timer.periodic`은 안 멈춘다 — keepAlive 탭에 주기 타이머를
넣으면 직접 멈출 것). 예전 주석이 "모든 탭을 한꺼번에 마운트"라고 잘못 적어 숨은 탭 폴링을 의심한 적이 있다.

**"지금 끼니"는 `widgetMealSlot` 하나**(constants.dart): 위젯·홈 카드가 그대로 쓰고, 식단 탭은
`mealTabDefaultType`(같은 규칙, 오늘 끼니가 끝나면 오늘 마지막 끼니)을 쓴다. 시각을 따로 하드코딩하지 않는다.

## 설정 탭 (2026-11-25)

`lib/settings_screen.dart`(예전엔 4천 줄짜리 meal_screen.dart 안에 있었다). 첫 화면은 목록 위주 —
모든 기능 톺아보기(맨 위, 아래 절)·하단 탭 순서·공지 알림·**홈 위젯**(별도 화면)·앱 테마·테마 색·앱 정보.

- **설정 초기화는 설정 키만 지운다**(`PreferencesService.resetSettings`, 키 목록 `kSettingKeys`). 예전 `clearAll`은
  `prefs.clear()`라 **개인 일정·D-day·식단/공지 캐시·학교 요청 간격(PersistentThrottle)·알림 기록**까지 지웠다.
  누르면 확인 창을 먼저 띄운다. 설정 키를 새로 만들면 `kSettingKeys`에 넣는다(`test/settings_test.dart`).
- "위젯에 테스트 데이터 넣기"(`testBasicWidgetFunction`)는 관리자 메뉴(버전 7번 탭)에만 있다.

## 모든 기능 톺아보기 (2027-01-02)

설정 맨 위의 줄. 숨은 재미와 기능마다 쓰는 법을 한 화면에서 펼쳐 보고 찾고, '해보기'로 그 화면에 가서 직접 해본다(아래). 글은
`lib/features/guide/feature_guide.dart`의 `kFeatureGuide` 하나이고 화면(`feature_guide_screen.dart`)은 그것을 그리기만 한다. 요청·저장 없음.

- **기능을 더하거나 단추 이름을 바꾸면 이 글도 고친다.** 작은따옴표(`'…'`) 안은 화면에 실제로 있는 글자다 — `feature_guide_test`가 코드에서
  찾아 없으면 깨진다. 학생이 입력하는 말은 큰따옴표(`“…”`)에 쓴다.
- 기기마다 다른 것은 `only`로 가른다: `GuideOnly.android`·`ios`, 새 3D 지도가 있어야 되는 것은 `map3d`. **아이폰 화면에는 '안드로이드'라는 말을
  쓰지 않는다**(App Store 심사 지침 2.3.10 — 테스트가 잡는다).
- 찾기는 띄어쓰기를 가리지 않고, 붙여 쓴 두 낱말(“버스알람”)과 알람·알림을 같게 본다(`searchGuide`).
- 관리자·개발자 기능(들어가는 법 포함)은 적지 않는다.

**해보기**(사용자 결정: 나열하지 말고 그 화면에 가서 진짜로 해보게). 누를 곳만 밝게 남기고 움직임으로 시범을 보이다가, 학생이 직접 하면
다음 걸음으로 간다. 내용은 `feature_tours.dart`의 `kFeatureTours`(열쇠 = `kFeatureGuide`의 제목), 모양은 `guide_tour.dart`, 띄우는 곳은
`guide_tour_host.dart`(`MaterialApp.builder`에서 모든 화면 위에 덮는다).

- **묶음을 누르면 그 안의 기능을 차례로 다 해본다**(`startAll`, 사용자 결정: "이스터에그 누르면 13개 다 실행됨. 건너뛰기 가능"). 읽기만 할 사람은
  오른쪽 화살표로 펼치고, 펼친 줄의 '해보기'는 그것 하나만 한다. 묶음째 할 때 '건너뛰기'는 다음 **기능**으로 간다(하나만 할 때는 다음 걸음).
  해보기가 없는 것은 설명 카드로 나온다. 마치면 읽을 만큼(`readingTime`) 있다가 저절로 넘어가는데, 화면을 만졌거나 자판·권한 창이 떠 있거나
  화면 읽기를 켰으면 기다린다. 묶음이 끝나면 다음 묶음은 단추를 눌러야 시작한다.
- **움직임은 잔잔한 수면파다**(사용자 결정: "손가락 말고 수면파 같은 느낌", 이어서 "동심원이 너무 과하다. 눈아프게"). 손 그림을 넣지 않는다.
  물방울이 떨어져 흐린 고리가 한 번 번지고 1초쯤 쉰다. 고리는 한 번에 둘까지, 반지름 64 안팎이고 명암을 세게 주지 않는다. 밀기는 옅은 물살을
  남기며 미끄러지고, 벌리기는 물방울 둘이다.
- **단추를 바꾸면 해보기도 고친다.** 누를 곳은 보이는 글자(`Spot.text`)·툴팁(`tip`)·그림(`icon`)으로 찾고, 그럴 것이 없을 때만 그 위젯에
  `ValueKey('tour-…')`를 단다. 3D 지도 안은 `web`(CSS 선택자나 단추 글자)이다. 코드에서 사라진 이름은 `guide_tour_test`가 잡는다.
- 누를 곳이 0.7초 안 보이고 뒤 걸음의 것이 보이면 건너뛴다. 때에 따라 없는 것은 `absent`에 까닭을 적는다(건너뛰지 않고 그 까닭을 보인다).
  글자를 적는 걸음은 글에 “…”를 넣는다(적는 동안 건너뛰지 않는다). `wait`는 화면을 막지 않고 나타나기를 기다린다.
- **별점·제보·전화·문자·삭제·초기화·광고는 정말로 하게 하지 않는다.** 그 앞까지만 가고 `look`(보기만 — 눌러도 안 눌린다)으로 끝낸다.
  눌러서 학생이 전에 해 둔 것이 사라지거나(북마크 해제) 알림이 바뀌는 것(키워드 '추가' — 하나만 넣어도 그 낱말이 든 공지만 온다)도 `look`이다.
  켜고 끄는 단추는 아직 안 켠 것을 짚는다(찜하지 않은 집, 고르지 않은 메뉴). `guide_tour_state_test`가 잡는다.
- 늘 같은 데서 시작한다. 식단 탭은 떠나도 살아 있어 보던 주간 표나 다른 날짜가 남으므로 `switchTab(AppTab.meal, fresh: true)`로 새로 만든다.
- 진짜 그 단추가 눌렸을 때만 한 것으로 친다. 글자 사이 빈틈이 안 눌리는 줄에는 `HitTestBehavior.opaque`를 준다.
- 3D 지도에는 자리를 묻고(`spot`) 처음 모습으로 돌린다(`home`). 크롬에서는 iframe이 누름을 가로채서, 도는 동안만 앱이 받아 옮긴다
  (`Map3dScreen.guided`, `Map3dFrame.touch`). 지도 페이지의 전역 함수는 `window`의 같은 이름을 덮는다(`focus`가 그렇다).
- 해보기가 없는 것(설명만): 벚꽃잎, 뒤로 가기, '식사하셨나요?' 창, 홈·잠금화면 위젯.

## 사용 통계 (2026-11-15)

Firebase Analytics(`lib/analytics.dart`)로 **하단 탭 조회만** 센다 — "식단만 보고
끈다"를 숫자로 보려고 넣었다. 화면 이름은 `tab_home`·`tab_meal`·… 고정이고
(바꾸면 추세가 끊긴다), 탭을 옮길 때·앱을 켤 때·백그라운드에서 돌아올 때 적는다.
개발 빌드는 세지 않는다. 이벤트를 더하면 스토어 데이터 수집 고지와
개인정보처리방침도 같이 고친다.

**핵심 행동 이벤트**(2026-12-11, 1.7.0). 이름은 고정이다(바꾸면 추세가 끊긴다). Firestore에는 쓰지 않는다.

| 이벤트 | 언제 | 파라미터 |
| --- | --- | --- |
| `meal_view` | 식단 탭에 식단이 그려졌을 때(식당·날짜마다 실행당 1회) | `cafeteria`(`dorm`/`staff`), `meal_slot`(`breakfast`/`lunch`/`dinner`) |
| `bus_alarm_set` | 버스 알람 설정 완료 | `route` |
| `notice_open` | 공지 글 열기(공지 화면·홈 카드) | `board_group`(`main`·`dept` … — 제목 금지) |
| `housing_report_submit` | 시세·연락처 제보 성공 | `kind`(`price`/`phone`) |
| `sponsor_impression` | 스폰서 카드가 50% 이상 1초 넘게 보임(스폰서마다 실행당 1회) | `sponsor_id`(문서 번호), `placement` |
| `sponsor_click` | 스폰서 카드 탭 | `sponsor_id`, `placement` |

세션당 1회 판정·값 만들기는 `lib/analytics.dart`의 순수 함수(`firstTimeThisSession`·`mealViewKey`…)이고
`test/analytics_test.dart`가 값을 고정한다. 노출 감지는 `visibility_detector`.
⚠️ **사용자 할 일**: 이 이벤트들을 반영해 스토어 데이터 수집 고지(Play 데이터 보안·App Store 개인정보
라벨)와 개인정보처리방침을 고친다(아직 안 고쳤다). iOS에는 `GoogleService-Info.plist`가 없어서
(Dart 옵션으로만 초기화) 앱이 켜진 직후의 자동 이벤트 일부가 빠질 수 있다.

**Crashlytics**(2026-12-12, 1.7.0): 잡히지 않은 Dart 오류(`FlutterError.onError`·`PlatformDispatcher.onError`, 둘 다
non-fatal — 화면 오류는 앱이 죽은 게 아니다)와 네이티브 크래시를 보낸다(`_initCrashlytics`, main.dart). 개발 빌드는 안 보낸다.
백그라운드 작업(workmanager)은 넣지 않았다. Android는 Crashlytics Gradle 플러그인 3.x라 google-services 4.4.1 이상이 필요하다
(4.4.2로 올렸다). **iOS는 dSYM 업로드를 아직 안 넣어서** 네이티브 크래시의 스택이 기호 없이 보인다(Dart 스택은 그대로 읽힌다) —
필요하면 Codemagic에 dSYM 업로드 단계를 더한다. 스토어 고지에 "비정상 종료 기록·진단"을 더해야 한다(위 사용자 할 일과 같이).

## 1주년 카드·리뷰 요청 (2026-12-11, 1.7.0)

- **홈 1주년 카드**(`lib/anniversary.dart`): Firestore `app_settings/anniversary`를 앱 실행당 한 번 읽고 기기에 적어 둔다
  (`enabled`·`startAt`·`endAt`·`surveyUrl`·`stats`). 문서가 없거나 꺼져 있거나 기간 밖이면 아무것도 안 보인다.
  `surveyUrl`은 https만. `stats`는 아는 키(`dailyUsers`·`noticesCollected`·`housingReports`·`topMenu`)만 순서대로 보여 준다
  — 키를 더하면 `kAnniversaryStatLabels`에. 닫으면 그 기간(`startAt`)엔 다시 안 뜨고, 다음 기간엔 뜬다.
  공유는 카드 그림(screenshot + share_plus). 개인 사용 기록은 쓰지 않는다.
  그림 확인: `flutter test test/anniversary_preview.dart` → build/anniversary_preview.png.
  종료 팝업 설정(`exit_promo`) 읽기를 같은 날 지워서 실행당 읽기 수는 그대로다.
- **리뷰 요청**(`lib/review_prompt.dart`, `in_app_review`): 시스템 리뷰 창만, 평생 한 번. 1.7.0 이상·첫 실행 아님·
  식단을 본 날이 서로 다른 날로 3일 이상(`shouldAskForReview`). 식단 탭이 그려질 때 판정한다. 보상·유도 문구는
  넣지 않는다(양 스토어 정책). 기록은 기기에만 두고 설정 초기화에도 남는다.

## 학사 길잡이 (2026-12-12, 1.7.0)

홈 빠른 메뉴 **학사**(예전 캠퍼스런 자리) → `AcademicGuideScreen`(`lib/academic_guide_screen.dart`, 조각은
`lib/academic_widgets.dart`). **세 칸**: 내 학사 · 졸업요건 · 찾아보기. 학교 서버·Firestore 요청 없음.

- **세 칸으로 줄였다**(2026-12-20, 사용자 결정 — 다섯 칸에 남은 학점이 네 번, 남은 학기 설계·들은 과목 체크가 두 번씩
  나왔다). 남은 학점 큰 숫자·영역별 막대는 **졸업요건 칸 한 곳에만** 둔다(내 학사 카드는 한 줄 + 막대). 졸업요건 칸 =
  예전 학점 계산(`CalculatorView`) + 줄 셋(들은 과목 체크 `open-courses`·남은 학기 설계 `open-plan`·기준표·학과 규칙
  `open-requirements` → 예전 졸업요건 표 `RequirementsView`를 새 화면으로). 찾아보기 = `ExploreView`: 검색창 하나로 주제
  카드(`searchTopics`)와 조문(`searchArticles`)을 같이 찾고, 검색어가 없으면 물어보기 카드(`AcademicAskCard`)·알아 둘 것·
  규정 원문·선배 팁. 안내 문구는 한 줄로 줄이고 누르면 전문 창(`AcademicDisclaimerStrip`). 같은 줄을 여러 칸에 다시 놓지 않는다.

- **모양**: 앱 공용 부품(`KnueCard`·`KnueSectionHeader`·`KnueStatusChip`)과 설정 화면식 색 네모 아이콘 줄을 쓴다.
  영역(교양·교직·전공·복수전공·자유선택)의 아이콘·색은 `academicAreaIcon`·`academicAreaColor` 하나로 맞춘다.
  학적은 앱바 제목 아래(누르면 수정). 그림 확인: `flutter test test/academic_preview.dart` → build/academic_preview_*.png.
- **내 학사 칸**(`lib/academic_home.dart`, 순수 함수는 `lib/academic_assistant.dart`): 내 카드(학년은 입학년도로 어림한
  "추정"), 다음에 챙길 것(기기에 저장된 학사일정 `CalendarCache.load`만 읽는다 — 새 요청 없음 — 45일 안 3개 + 덜 채운
  점검 항목, 합쳐 3줄까지). 물어보기는 찾아보기 칸에 있다. **대화형 길잡이는 AI가 아니다** — `answerAssistant`가 낱말로 의도·주제를 고르고 요건표·주제 카드·
  내 입력으로 답하며, 없으면 규정 검색 상위 3개. 대화는 저장하지 않는다. 질문·낱말을 더하면 `_personalWords`·`_topicWords`.
- **학기별 과목**(내 학사 칸의 줄 → `AcademicSemesterScreen`, `lib/academic_semesters.dart`; 순수 함수는
  `lib/academic_courses.dart`의 `semesterPlan`): 1학년 1학기~4학년 2학기에 전공·복수전공·초등 심화·교직(제1·2대학 /
  제3·4대학)·교육실습을 놓는다. 학기는 교육과정의 **편성** 학기라 화면에 "실제 개설은 수강편람"을 적는다. 교양은 학기가
  없다. 국어교육과는 원문이 "1~2학년 / 3~4학년"으로만 묶어 두어 두 학년에 다 보인다. 같은 과목이 여러 학기에 편성되면
  "…에도" 칩. 대학이 없는 학과(반도체·바이오의약)는 교직·교육실습을 넣지 않는다. 지금 학기는 `estimateSemester`(휴학 모름).
- **들은 과목 체크·남은 학기 설계**(`lib/academic_plan.dart` 순수 함수, 화면 `lib/academic_plan_screen.dart`):
  학기별 과목 화면의 체크(`ProgressInput.taken`, 과목 번호·교육실습은 `practicum:{이름}`)가 그 과목의 요건 칸 학점으로
  더해진다(`courseRowKey` — 원문 구분 → 요건표 칸, `withTicked`). 손으로 적은 칸 값은 그대로 두고 체크 학점을 **더한다**.
  졸업요건 칸의 '남은 학기 설계' 줄 → 계획 화면: 다음 신청 학기(`nextRegistrationSemester` — 방학이면 곧 시작할 학기)부터 남은 학기
  수(학생이 적은 값, 없으면 4학년 2학기까지 — 넘으면 "추가 학기 N")만큼 안 들은 과목을 놓는다(`planRemaining`: 교육실습 →
  ★ → 기본 → 교직 → 나머지, 편성 학기와 같은 차례(1·2학기)에, 학기 합계는 신청 상한 이하). 과목 목록이 없는 칸(교양·
  자유선택)은 남는 자리에 학점만, 끝내 못 넣은 학점은 주황 안내. 체크 없이 학점만 적은 칸은 적은 만큼 앞 학기의 교육실습·★부터
  들은 것으로 보고 뺀다 — ★이 칸 기준보다 많은 학과가 있어 칸이 찼는지만으로는 가를 수 없다. 칸을 넘친 과목은 학점 계산과 똑같이
  같은 과정의 선택, 그다음 자유선택에서 뺀다(안 빼면 남은 학점보다 많이 짠다). 과목은 해마다 같은 차례에 열린다고 보는 **예시**라
  "실제 개설은 수강편람"을 적는다. 기술교육과 '융합' 과목은 요건 칸이 없어 체크해도 학점에 안 들어간다.
  성적표 사진 읽기(AI)는 수요가 있으면 나중에(사용자 결정).
- **학적 고르기**: 복수전공 후보는 `doubleMajorOptions`(복수전공 지침 제2·6조 — 주전공 빼고, 특수교육과 안의 다른 과정은
  빼고, 연계전공은 관련 학과 학생만). 초등교육과이고 복수전공이 없으면 **심화과정**(11개, `trackId`)을 고른다.

- **학교 공식 안내처럼 보이지 않게** 맨 위에 늘 안내 문구(`academicDisclaimer`)를 두고 학교 로고를 쓰지 않는다.
  예전의 파란 "수정 중" 띠는 이 문구에 합쳤다(2026-12-18 — 안내가 두 줄로 쌓여 있었다).
  "졸업 가능" 같은 판정 문구는 쓰지 않는다(테스트가 잡는다) — 판정은 포털 졸업 자가진단·학과 사무실 몫.
  원문이 모호하거나 문서끼리 다른 값은 `uncertain`(주황 "확인 필요" 칩, 누르면 사유).
- **자료 네 파일**(`assets/academic/`, 모두 `schema: 1`·`asOf`): `requirements.json`(2022~2026 입학년도별 요건표
  틀·학과·그해 규칙·교원자격 점검값), `topics.json`(주제 카드 9개, 문장마다 근거 조문·쪽), `regulations.json`(규정 9개
  조문 전문·표), `courses.json`(학과 과목표·초등 심화 11개·교직이론/소양·교육실습 시기, 과목 하나가 한 줄 — 약 1.2MB).
  2021 이전 입학년도는 없다("아직 자료가 없어요" + 메일).
- **편입생은 편입한 해의 3학년과 같은 교육과정을 따른다**(사용자가 알려 줌, 2027-01-02. 지침 제5조 "편입학년도 해당 학년의 교육과정"과도 맞는다) —
  `AcademicProfile.curriculumYear` = 입학년도 − `kTransferYears`(2). 학과 사무실에 확인하라는 안내(`kTransferNote`)는 남겨 둔다.
- **다시 만들기**: 원문 PDF(교육과정 안내 2022~2026, 학칙·규정)는 **저장소에 넣지 않는다**. PyMuPDF는 도구 전용이다.
  ```bash
  python -I tool/build_academic.py <PDF 폴더> --part regulations    # → regulations.json
  python -I tool/build_academic.py <PDF 폴더> --part requirements   # → requirements.json
  python -I tool/build_academic.py <PDF 폴더> --part courses        # → courses.json (약 2분)
  ```
  `courses`는 표 칸이 아니라 **글자 좌표**로 읽는다 — PDF가 과목명 끝 글자를 옆 칸 R.E.I.와, 학점을 소계와 한 단어로
  붙여 놓는 곳이 많아서다. 학점은 과목 번호 줄에서 찾아 가장 가까운 학기 칸에 붙이고(칸 경계에 걸친 것도),
  두 줄로 쓴 과목명은 위아래 과목 번호의 중간까지 읽는다. 학과마다 8과목 이상·심화 11개·심화마다 21학점 이상·
  교직이론 대학 묶음마다 9과목인지 보고 아니면 멈춘다. 교육실습 시기는 표 모양이 해마다 달라 빌더에 적어 두고
  원문에 그 글자가 있는지만 본다. 원문의 오타(2022 윤리 "사회사상사" 학점 "3-30")·같은 과목 두 번(2026 음악
  511-116)은 그대로 받거나 합친다.
  `-I`라 스크립트 폴더가 import 경로에 안 들어간다 — 빌더는 한 파일로 둔다. 결과는 결정적이다(두 번 돌려 같은 파일).
  사람이 고친 값(PDF가 글자를 붙여 뽑은 곳, 손으로 넣은 표, 각주 띄어쓰기, 학과 규칙 `uncertain`)은
  `tool/academic_src/fixes.json`. 빌더는 PDF의 소계·합계와 제11조 졸업학점으로 스스로 검산하고, 고침 하나라도 안 맞으면
  멈춘다. `topics.json`은 손으로 쓴 자료다 — 인용(`quote`)은 그 조문 본문에 글자 그대로 있어야 한다
  (`academic_regulations_test`). 무엇을 어떻게 확인했는지는 `docs/academic_audit.md`.
- **새 학년도 교육과정이 나오면**: 빌더의 `YEARS`에 해를 더하고(학과가 늘면 `DEPTS`도) 다시 만든다.
- **계산**(`computeGraduationProgress`, 순수 함수): 초과분은 전공 기본 → 같은 과정의 선택 → 자유선택 순으로 넘긴다.
  복수전공이면 그 학과 틀의 복수전공 열을 더하고 자유선택(초등이면 심화과정도)을 0으로. 학기당 상한은 직전 평점 3.1
  이상 24, 아니면 21. 입력은 기기에만(`academic_input`, 설정 초기화에도 남는다).
- **휴대폰으로 고치기(덮어쓰기)**: 고친 파일 전체를 GitHub 웹에서 `tool/feed_site/academic/`에 올린다
  (`asOf`는 에셋과 같거나 더 늦게). `index.json`의 해시는 collect-notices 워크플로가 `tool/academic_index.py`로
  다시 적으므로 손대지 않는다. 다음 수집 회차(30분) 뒤 Pages `…/knue.mate/academic/`에 올라가고, 기기는 학사 화면을
  열 때 하루 한 번 `index.json`만 보고 해시가 바뀐 파일만 받는다(`lib/academic_store.dart`). 형식이 틀리거나 `schema`가
  다르거나 에셋보다 `asOf`가 오래된 파일은 기기가 버린다. 고친 내용을 에셋에 넣어 배포한 뒤에는 덮어쓰기 파일을 지운다.
  주소는 `NoticeFeedSettings.base`의 `/feed` → `/academic`(`academicBaseFrom`).

## 식단 탭 광고 자리 (2026-11-12, 사용자 결정)

식단 탭은 가장 자주 보는 화면이라 **광고를 식단 카드 아래**에 둔다(0309885에서
위로 올렸던 것을 되돌림 — 맨 위 광고는 지저분해 보였다). 대신 처음 식단을
불러오면 한 번 살짝 내려 광고까지 보이게 한다(`_revealAdOnce`: 이미 보이면
안 움직이고, 사용자가 먼저 스크롤했으면 건드리지 않는다). 버스 탭 광고는
그대로(지나간 버스와 다음 버스 사이).

**네이티브 광고는 자리(placement×크기)마다 세션 동안 재사용한다**(2026-12-11, `NativeAdPool`).
탭이 dispose될 때 광고를 버리지 않고 맡겨 두고, 돌아오면 꺼내 쓴다 — 예전엔 탭을 오갈 때마다
새로 요청해 요청 6.5건당 노출 1건이었다. 55분(`kNativeAdMaxAge`)이 지나면 버리고 새로 받는다.
화면에 붙은 광고는 맡겨 둔 목록에 없으므로 같은 광고가 두 `AdWidget`에 붙지 않는다.

**광고는 `AdService.initialize()`가 끝난 뒤에만 청한다**(2027-01-02). 플러그인은 `MobileAds.instance`를 처음 쓰는 순간 그때까지
받은 광고를 모두 버린다. 홈은 첫 화면에서 바로 청하는데 광고 준비는 Firebase 뒤라서, 에뮬레이터에서는 켤 때마다(4번 중 4번) 홈 광고가
기본 카드나 빈칸(개발 빌드는 빨간 글)으로 남았다. 1.6.8에도 있던 일이고, 실제 폰에서 얼마나 자주였는지는 모른다.

광고 카드의 색은 네이티브가 칠한다(2027-01-02부터 밝은·어두운 값이 따로): Android `values`·`values-night`의 `knue_ad_*`, iOS
`NativeAdFactoryImpl`의 `adaptive`. 레이아웃에 색을 직접 적지 않는다(`native_id_consistency_test`가 잡는다). 기기 설정이 아니라 앱에서
고른 밝기를 `customOptions['dark']`로 넘긴다. 한 번 그린 카드는 색이 안 바뀌어서 밝기를 바꾸면 광고를 새로 받는다.

## 버스 — 노선 데이터·방향·도착 시간 (2026-11-12)

```bash
dart run tool/fetch_bus_route_stops.dart   # 노선 개정 시 → lib/bus_route_snapshot.dart
flutter test test/bus_preview.dart         # 버스 탭 화면 → build/bus_preview/*.png
```

버스 탭을 고치면 `bus_preview`로 그림을 보고 확인한다(실시간·빈 상태·시간표·
노선도 시트, 밝은/어두운 모드). 기기 없이 실제 위젯을 그린다 —
`BusAppScreen(previewBuses:, previewNearby:)`로 네트워크·Firebase를 건너뛴다.
글꼴은 Windows의 Noto Sans KR을 읽는다(없으면 Mac의 Apple SD Gothic Neo).
google_fonts 예외("NotoSansKR-ExtraBold was not found")로 **실패가 찍히지만 PNG는 정상 생성된다**.

**시간대로 짐작한 값을 실제처럼 보여 주지 않는다.** 혼잡도·교통 상황은 API에
없어서 시간대로 짐작했는데, 모든 카드에 같은 "보통(예상)"이 붙어 잡음이었다 —
카드·시트·요약에서 뺐다(2026-11-12). 실제 혼잡도 데이터가 생기면 다시 붙인다.

- **노선 스냅샷**: 운영 빌드엔 노선정보 키(`BUS_ROUTE_API_KEY`)가 없어서 앱이
  `lib/bus_route_snapshot.dart`(10개 노선 정류장의 순서·방향·좌표·번호)를 쓴다.
  `fetchRouteStops`가 API에 실패하면 스냅샷을 준다. 예전 손글씨 목록
  (`bus_route_data.dart`의 `routeStops`)은 실제와 달랐다(511 상행 끝이 조치원역,
  747이 오송역↔오송역, 정류장 1/3~1/4만) — 이제 노선도는 스냅샷으로 그린다.
  노선 표는 `bus_model.dart`의 `kBusRoutes` 하나다(도구 목록과 같아야 한다).
- **방향은 행선지로 보여 준다**(`busDirectionLabel`). "상행"의 뜻이 노선마다
  다르다 — 513 상행 = 교원대로 들어오는 차, 511 상행 = 오송역 가는 차. 버스 탭
  구역은 "청주 방면 / 오송·조치원 방면"(`busDirectionsFor`). 513·514는 두 방향
  다 청주 구역(종점에서 돌아 나간다), 518은 두 방향 다 오송 구역.
- **공용 문서에 방향을 적는다**(`direction`·`etaFromApi`). 예전엔 안 적어서 공용
  문서로 받는 기기에선 모든 차가 "상행"이었다. 방향이 없는 옛 문서(1.6.4 이하가
  쓴 것)는 정류장 순번으로 다시 정한다.
- **도착 시간**: 기준 정류장 네 곳(탑연삼거리 3308 오송 쪽·3309 청주 쪽, 교원대
  3334·2633)의 정류장 도착 정보를 받아 남은 정거장이 같은 차에 붙이고
  (`resolveVehicleEtas`), 뒤차는 그 노선의 실제 속도로 어림한다. 공용 문서를
  쓰는 기기만 부른다. API는 **종점으로 들어오거나 종점에서 나가는 차엔 예측을
  안 준다** — 513·514는 어림값("약 n분")으로 남는다.
- **513·514는 월탄1리를 지나면 위치가 끊긴다**(사용자 관찰). 공용 문서에 차가
  정류장에 처음 보인 시각(`atStopSince`)을 적어 두고, 월탄1리 뒤 사라진 차는
  **지난 뒤 3분**까지 "곧 도착", 그 뒤 2분은 "도착"으로 남긴다
  (`carryTerminalApproach`, 사용자 결정). 518(4031 → 종점)은 확인 안 했다.
- **정류장은 번호 대신 "~ 방면"(다음 정류장)**으로 보여 준다(`kStopHeadingLabels`,
  정류장 id 기준 — 번호는 세종 정류장과 겹친다). 사용자가 정한 이름: 3331 교원대
  후문, 3333 월탄1리, 4031 한국교원대, 3308 궁평3리, 3309 월곡초등학교 방면.
  3330(월탄1리 정류장 자체)은 사용자가 "월탄1리 방면"이라 했으나 다음 정류장
  규칙대로 "교원대 방면"으로 적었다. 교원대 종점(3334·2633)은 카드에서 "교원대".

## 버스 — 가까운 정류장 (2026-11-12)

버스 탭 [실시간 위치] 맨 위 카드(`lib/nearby_stop_card.dart`, 로직은
`lib/nearby_stop.dart`). 탭을 열면 위치 권한을 바로 묻고(거절하면 그 실행 동안
다시 묻지 않는다), 1km 안 가까운 정류장 4곳 중 하나의 도착 정보를 **노선 전부**
보여 준다. 앱의 10개 노선은 색으로 표시한다. 노선 카드(차량 위치로 어림)와는
다른 API다 — TAGO 정류소정보 `getCrdntPrxmtSttnList` + 도착정보
`getSttnAcctoArvlPrearngeInfoList`. 둘 다 기존 `BUS_API_KEY`로 된다.

- **도시 코드는 정류장마다 다르다.** 청주 터미널엔 세종(12) 정류장이 청주
  정류장과 같은 자리·같은 번호로 겹쳐 있고, 세종 정류장을 33010으로 물으면 빈
  결과가 온다. 같은 번호·40m 안은 하나로 합치고 각자의 코드로 물어 합친다.
- 같은 이름이 길 양쪽에 있다(한국교원대정문 2107·3333) — 번호로 구분해 보여 준다.
- 기기마다 부른다(공용 문서 없음). 화면이 보일 때만 30초마다, 같은 정류장은
  20초 안에 다시 안 받고, 100m 안 움직이면 근처 정류장을 다시 안 찾는다.
  공공데이터포털 서비스별 하루 트래픽 한도를 넘기면 이 카드만 멈춘다.
- iOS 위치 권한 문구(Info.plist)에 버스 정류장 찾기를 넣었다. 용도가 문구에
  없으면 심사에서 걸린다.

## 버스 — 막차·첫차 안내 (2026-12-16)

계산은 `lib/bus_last_bus.dart`(순수 함수), 화면은 `lib/features/bus/bus_day_cards.dart`. **시간표만 읽는다** — 새 요청 없음.

- **오늘 막차 카드**(실시간 탭 맨 위): 밤 9시(`kLastBusCardFromHour`)부터 탈 수 있는 막차가 남은 동안. 들어오는 쪽을 먼저 보인다.
  "고속버스터미널 22:33쯤"은 `boardingStops` 간격을 더한 어림이라 "쯤"을 붙인다.
- **시간표 탭**: 마지막 차에 `막차` 칩. 다음 차가 막차면 내일 첫차와 10분 전 알람 버튼, 그 밑에 다른 노선 막차.
- **오는 버스가 없을 때**(`busIdlePlan`): 낮엔 노선마다 다음 차, 끝났으면 내일 첫차(종을 누르면 내일 날짜로 알람), 자정 뒤엔 오늘 첫차.
  "오늘 버스는 모두 끝났어요"라고 쓰지 않는다 — 앱 시간표는 513·514·518·913뿐이라 탑연삼거리 노선은 모른다.
- 알람 키의 방향은 시간표 탭의 directionKey와 같아야 한다(`BusLine.directionKey`) — 다르면 종 표시가 어긋난다.
- 밤 화면 그림: `flutter test test/bus_preview.dart`(`previewNow`로 시각을 넣는다 — last_*·idle_*).
- 주간 식단이 빈 주(`MealWeekEmpty`)의 버튼은 **기기에 받아 둔 식단이 있을 때만** 나온다(`cachedWeekHasMenu`). 학교에 묻지 않는다.

## 버스 — 아무 정류장·노선 (2026-12-13)

버스 탭 맨 위 검색창(가짜 입력칸) → `BusStopSearchScreen`, 즐겨찾기 줄(`FavoriteStopsSection`), 가까운 정류장 카드
이름 탭 → `BusStopScreen`(정류장의 모든 노선·도착) → 줄 탭 → `BusRouteLiveScreen`(정류장 목록·차 위치).
파일: `lib/bus_any_stop.dart`(모델·순수 함수) · `nearby_stop.dart`(`NearbyStopService`) · `bus_stop_screen.dart` ·
`bus_route_live_screen.dart` · `bus_stop_search_screen.dart` · `bus_favorite_stops.dart`. 청주(33010)·세종(12) 둘 다 묻는다.

- TAGO: 정류소정보 `getSttnNoList`·`getSttnThrghRouteList`, 노선정보 `getRouteNoList`·`getRouteAcctoThrghSttnList`,
  도착정보, 버스위치 `getRouteAcctoBusLcList`.
- 호출 규칙: 도착·차 위치는 20초 간격(당겨서 새로 고침은 무시)·화면이 보일 때만. **검색은 제출(키보드 검색)에서만**,
  글자마다 부르지 않는다. 노선 정류장 목록·정류장 경유 노선은 `JsonCache` 7일. 일부 도시가 실패한 부분 결과는 캐시하지 않는다.
- **청주 정적 DB**(`assets/bus/cheongju_db.json`, `lib/bus_static_db.dart`): 청주 정류장 이름 검색·정류장 경유 노선·노선 번호 검색은
  호출 없이 여기서 읽는다(세종·정류장 번호 검색·방향 목록·도착·차 위치는 여전히 API). 만들기:
  `python3 tool/build_bus_db.py "<노선별 노드 현황 CSV>" "<버스정보시스템 CSV>" --out assets/bus/cheongju_db.json`(둘 다 CP949, 방향 없음).
  노선이 바뀌면 CSV를 받아 다시 만든다. 에셋이 없으면 전부 API로 간다.
  노선별 노드 CSV에는 **정류장이 아닌 도로 지점이 섞여 있다**(4,431곳 중 1,967곳 — 교차로·건물 표지). 정류장 ID는 12자, 도로 지점은
  13자라 글자 수로 거른다(2027-01-02 — 그 전엔 버스가 안 서는 곳이 검색에 나왔다). 거르면 공식 노선 10개의 정류장 순서와 똑같다
  (`bus_static_db_test`). 정류장 번호는 둘째 CSV에서 좌표가 같은 것으로 붙인다(2,464곳 중 2,459곳).
- 즐겨찾기 `bus_favorite_stops`(기기에만)는 `kSettingKeys`에 넣지 않는다 — 설정 초기화에도 남는다. 앞 3개만 도착 요약을 받고,
  실시간 탭이 보이는 동안 1분마다 다시 받는다(하루 호출 한도를 모두가 나눠 쓴다 — 더 자주 묻지 않는다).
- 정류장 이름 곁의 글자는 `stopSideLabel` 하나로 적는다: 사용자가 정한 이름, 청주 자료의 다음 정류장(`~ 방면`·`종점`), 번호 순이고
  이름과 방면이 모두 같으면 번호도 붙인다. 번호가 같은 노선은 `BusRouteRef.title`의 '단축'과 양 끝 정류장으로 가른다.
- 받은 도착 정보는 `liveArrivals`로 걸러서 보인다 — 지나간 차는 빼고, 5분이 넘으면 '모름'이다('오는 버스 없음'이 아니다).
- 시간표 탭에서 맞춘 알람은 보고 있는 시간표가 다음에 다니는 날에 울린다(`busAlarmDay`).
- 노선정보는 서비스가 따로라 키도 따로다: `NearbyStopService.routeApiKey`(`busRouteApiKey()` = `BUS_ROUTE_API_KEY`, 없으면 `BUS_API_KEY`).
- **0단계 결과**: 노선정보(BusRouteInfoInqireService)는 `BUS_API_KEY`로 403/30(2026-12-13 확인) — 노선정보가 승인된 계정의 키가
  `BUS_ROUTE_API_KEY`로 따로 있어야 한다. **없어도 청주 노선은 된다**(2027-01-02): `routeStops`가 못 받으면 스냅샷, 그다음 정적 DB의
  정류장 순서를 준다(정적 DB에는 방향이 없어 가는 길과 오는 길이 한 줄로 나온다). 키가 꼭 필요한 건 세종 노선뿐이다.
- 이 기능에서 건드리지 않는 파일: `bus_card.dart`·`bus_service.dart`·`bus_model.dart`·`bus_route_data.dart`·
  `bus_route_snapshot.dart`·`bus_timetable_data.dart`, 위젯·알람 코드.

## 남은 일

**캠퍼스런 입구 없음**(2026-12-12, 사용자 결정) — 홈 빠른 메뉴 자리를 학사에 넘겼고, `AppTab.run`은
하단 탭(`navigableTabs`)에서 이미 빠져 있어 지금은 들어갈 길이 없다. 쓰는 사람이 거의 없어 지우되,
**나중에 캠퍼스맵의 부가 기능으로 다시 붙인다**. 그때까지 `lib/campus_run_screen.dart`는 지우지 않는다.

**사용자 입력이 필요**
- 태성탑연로 386 **디저트39** — 위치를 모른다. 382(x=122)와 396-28(x=158) 사이,
  태성탑연로 북쪽 끝인 것까지만 좁혀 뒀다.
- 월탄3길 **26-4, 26-2** — 이름을 모른다.

**콘솔 작업이 필요**
- 보상형 광고 단위는 이제 아무도 안 쓴다(무지개 모드가 전면 광고로 바뀌었다).
  콘솔에서 정리해도 된다.
- **Firebase Storage가 활성화돼 있지 않다.** 행사 포스터·제휴 이미지 업로드가
  전부 실패한다. Blaze 요금제가 필요할 수 있다.
**알려진 한계**
- 체육관/제2체육관 경계는 두 이름표의 중간에 생겨 실제 칸막이 자리와 다르다
  (체육관 910㎡ / 제2체육관 2202㎡, 실제로는 본관이 더 크다).
- 앱 용량 41MB(2026-12-15 이전 실측). 밀도별 스플래시 로고 약 10MB를 투명 그림으로 바꾸고
  계절·특별한 날 애니메이션 3.2MB(그중 1주년 두 장이 0.9MB, 할로윈 두 장이 0.4MB)를 넣었다 — 새 용량은 아직 안 쟀다.

## 사람 손질 데이터

`tool/mapsrc/`의 이 파일들은 생성물이 아니라 **사람이 조사해 넣은 값**이다.

- `building_names.json` — 조사한 건물 이름(도로명주소 또는 VWorld id 기준)
- `manual_fixes.json` — 조각난 건물 통합·삭제. 좌표로 맞춘다
- `seeds.json` — 캡처의 건물 이름표 좌표. 붙은 동을 가르는 데 쓴다
- `meta_pos.json` — 건축물대장 이름의 좌표

`lib/housing_survey.dart`의 `kHousingSurvey`(월세)·`kHousingJeonse`(아파트 전세, 단지 모든 동에 표시)도 사람이 물어 모은 시세다
(2026-09). **지도에 뜨는 이름**(개발자 모드에서 고친 이름 포함)으로 건물에
붙으므로, 건물 이름을 바꾸면 여기도 같이 고친다 — `housing_survey_test`가
안 붙는 이름을 잡는다. 학생 제보와 함께 평균에 섞이고 Firestore엔 안 쓴다. 시세는 중앙값이 아니라 **평균**이다 — 방마다 값이 달라 겹치는 제보도 전부 두기로 했다(2026-09-27). 오타 하나가 평균을 끌고 가므로 제보 폼의 금액 상한(`housingAmountError`)을 풀지 않는다.

추출이 좋아지면 `manual_fixes.json` 항목이 죽는다. `build_index`가 "아직 쓰이는
merge 항목"을 찍으니 줄어들면 정리한다(한 번 22그룹 → 4그룹으로 줄였다).
