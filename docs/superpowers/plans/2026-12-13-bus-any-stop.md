# 버스 — 아무 정류장·아무 노선 실시간 조회 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 청주·세종 정류장·노선을 검색해 정류장 도착 정보와 노선 실시간 차 위치를 목록으로 보여 주고, 즐겨찾기 정류장을 버스 탭 맨 위에 고정한다.

**Architecture:** 순수 함수·모델은 새 파일 `lib/bus_any_stop.dart`, TAGO 호출은 기존 `NearbyStopService`(lib/nearby_stop.dart)에 메서드를 더한다. 화면은 새 파일 셋(검색·정류장·노선)과 즐겨찾기 위젯 하나. 버스 탭에는 `_nearbyCard` 한 곳만 바꿔 검색창·즐겨찾기를 얹는다. 기존 10개 노선 카드·`_RouteDetailSheet`·`BusService`는 건드리지 않는다.

**Tech Stack:** Flutter/Dart, `http`, `shared_preferences`, 기존 `JsonCache`(lib/offline_cache.dart), TAGO OpenAPI.

**Spec:** `docs/superpowers/specs/2026-12-13-bus-any-stop-design.md`

**상태 (2026-12-13 갱신):** Task 1~4 코드는 `main`에 커밋돼 있다(3b8a562 · a5543f5 · e9babd1 · 756bf9e · 21fd193). Task 0(키 확인) 결과는 기록에 없다 — 확인 필요. 정적 DB 방향 전환은 **Task 5**다. 전환 전까지 Task 2의 호출 함수는 그대로 둔다.

## Global Constraints

- 도시 코드: 청주 `33010`(`kCheongjuCityCode`), 세종 `12`. 새 상수 `kSejongCityCode = 12`, `kBusSearchCities = [33010, 12]`.
- 도착 정보 재요청 최소 간격 20초(`kNearbyArrivalMinGap` 재사용). 차 위치도 20초(`kRouteVehicleMinGap = Duration(seconds: 20)`). 당겨서 새로 고침은 간격 무시.
- 노선 정류장 목록·정류장 경유 노선은 `JsonCache` 7일(`kBusLookupCacheAge = Duration(days: 7)`).
- 검색은 검색 버튼(키보드 제출)에서만 호출. 글자 입력마다 호출 금지.
- 화면이 안 보이거나 앱이 백그라운드면 주기 갱신 정지(`NearbyStopCard`의 `WidgetsBindingObserver`·`TickerMode`/`Visibility` 방식 그대로).
- Firestore·학교 서버 요청 없음. 새 Analytics 이벤트 없음.
- 도착 예정은 API 값만. 차는 API `nodeord`가 일치하는 정류장에만 그린다(정류장 사이 짐작 금지, 안 맞으면 버림).
- 수정 금지 파일: `lib/bus_card.dart`, `lib/bus_service.dart`, `lib/bus_model.dart`, `lib/bus_route_data.dart`, `lib/bus_route_snapshot.dart`, `lib/bus_timetable_data.dart`, 위젯·알람 코드.
- 즐겨찾기 키 `bus_favorite_stops`는 `kSettingKeys`에 넣지 않는다(설정 초기화에도 남는다).
- 오류 문구(정확히):
  - 한도(TAGO resultCode `22` 또는 메시지에 `LIMITED_NUMBER`): `오늘 버스 조회 한도에 걸렸어요. 자정에 풀려요.`
  - 키(resultCode `30`·`31`·`32` 또는 메시지에 `SERVICE_KEY`): `버스 조회 키에 문제가 있어요. 앱 업데이트를 기다려 주세요.`
  - 그 밖: `버스 정보를 못 받았어요. 잠시 뒤 다시 시도해 주세요.`
  - 검색 결과 없음: `청주·세종 정류장과 버스만 찾을 수 있어요.`
  - 노선 도착 없음 줄: `도착 정보 없음`
- 확인 순서(CLAUDE.md): `flutter analyze lib test`(error·warning 0) → `flutter test`(전부 통과) → `flutter build apk --debug`.

## Review Focus

1. **세종·청주 겹친 정류장**(같은 번호, 40m 안): 검색 결과에 한 줄로 나오고 도착 정보는 두 도시 다 물어 합쳐야 한다 — Task 1 `mergeSameStops` 테스트.
2. **한도 초과가 HTTP 200 + resultCode 22로 오는 경우**: "버스 0대"/"결과 없음"으로 읽지 말고 한도 문구를 보여야 한다 — Task 1 `busLookupErrorText` 테스트, Task 2 `searchStops`가 예외를 던지는 테스트.
3. **차량 nodeord가 이 방향 정류장 어디와도 안 맞음**(다른 방향 차·API 불일치): 그 차는 그리지 않는다 — Task 1 `vehiclesByStopIndex` 테스트.
4. **item이 하나일 때 Map으로 옴**(TAGO 버릇): `tagoItems`가 이미 처리하지만, 새 파서마다 한 건짜리 응답 테스트를 하나씩 둔다 — Task 1.
5. **즐겨찾기 저장값이 깨졌거나 옛 형식**: 앱이 죽지 말고 빈 목록 — Task 4 `FavoriteStops.load` 테스트.

---

### Task 0: 운영 키로 TAGO 기능 확인 (사용자 손 필요)

**Files:**
- Create: `tool/check_bus_api.dart`
- Modify: `docs/RUNBOOK.md`(§4 표 아래에 결과 한 줄)

**Interfaces:**
- Produces: 없음(게이트). 실패하면 Task 1 이후를 시작하지 않는다.

- [ ] **Step 1: `tool/check_bus_api.dart` 작성** — 저장소 루트 `.env`의 `BUS_API_KEY`(없으면 `BUS_ROUTE_API_KEY`도)를 읽어 아래 7건을 부르고, 각 줄에 `기능 이름 · HTTP 코드 · resultCode · 항목 수`만 찍는다. **키 값은 절대 출력하지 않는다.**
  - `BusSttnInfoInqireService/getSttnNoList` cityCode=33010 nodeNm=`오송역`, cityCode=12 nodeNm=`세종터미널`
  - `BusSttnInfoInqireService/getSttnThrghRouteList` (위 첫 결과의 nodeid)
  - `BusRouteInfoInqireService/getRouteNoList` cityCode=33010 routeNo=`511`
  - `BusRouteInfoInqireService/getRouteAcctoThrghSttnList` cityCode=33010 routeId=`CJB270007500`, cityCode=12 (세종 getRouteNoList 첫 결과)
  - `BusLcInfoInqireService/getRouteAcctoBusLcList` cityCode=33010 routeId=`CJB270007500`
- [ ] **Step 2: 사용자에게 로컬 `.env`에 `BUS_API_KEY=...`를 넣어 달라고 요청**(`.gitignore` 47행에 있음).
- [ ] **Step 3: 실행** — `dart run tool/check_bus_api.dart`. 통과 = 7줄 모두 HTTP 200·resultCode `00`. 한 줄이라도 `30`(등록 안 된 키)이면 멈추고 사용자에게 data.go.kr에서 그 서비스 활용 신청을 요청한다.
- [ ] **Step 4: RUNBOOK §4에 결과 기록** — `2026-12-?? 확인: 정류소·노선·위치·도착 4개 서비스 모두 BUS_API_KEY로 됨` 형식.
- [ ] **Step 5: Commit** — `git add tool/check_bus_api.dart docs/RUNBOOK.md && git commit -m "tool: 버스 API 기능 확인 스크립트"`

### Task 1: 모델·순수 함수

**Files:**
- Create: `lib/bus_any_stop.dart`
- Modify: `lib/nearby_stop.dart` — `_kSameStopMeters` → 공개 `kSameStopMeters`, `NearbyStop`에 `BusStopRef get ref` 추가
- Test: `test/bus_any_stop_test.dart`

**Interfaces:**
- Consumes: `tagoItems`, `StopSource`, `StopArrival`, `distanceMeters`, `kCheongjuCityCode`(nearby_stop.dart), `RouteStop.fromJson`, `BusLocation.fromJson`(bus_model.dart)
- Produces:
  - `const int kSejongCityCode = 12; const List<int> kBusSearchCities = [33010, 12];`
  - `class BusStopRef { String nodeId; String name; String? nodeNo; List<StopSource> sources; double? latitude; double? longitude; Map<String,dynamic> toJson(); static BusStopRef? fromJson(Object? j); }` — `cityCode`는 `sources.first.cityCode`, 동등성은 `nodeId`.
  - `class BusRouteRef { String routeId; String routeNo; int cityCode; String? routeType; String? startName; String? endName; }`
  - `List<BusStopRef> parseStopSearch(Map<String,dynamic> json, int cityCode)`
  - `List<BusStopRef> mergeSameStops(List<BusStopRef> stops)` — 같은 `nodeNo`·`kSameStopMeters`(40m) 안이면 하나로, 청주 것을 대표로, `sources` 합침. 입력 순서 유지.
  - `List<BusStopRef> rankStopSearch(List<BusStopRef> stops, String query)` — 이름이 query와 정확히 같은 것 → 이름이 query로 시작 → 나머지, 각 묶음 안은 이름순.
  - `List<BusRouteRef> parseRouteList(Map<String,dynamic> json, int cityCode)` — getRouteNoList·getSttnThrghRouteList 공용(`routeid`,`routeno`,`routetp`,`startnodenm`,`endnodenm`).
  - `class RouteDirection { String label; List<RouteStop> stops; }`
  - `List<RouteDirection> splitRouteDirections(List<RouteStop> stops)`
  - `Map<int, List<BusLocation>> vehiclesByStopIndex(List<RouteStop> dirStops, List<BusLocation> vehicles)`
  - `class StopBoardRow { String routeNo; String? routeId; BusRouteRef? route; StopArrival? arrival; }`
  - `List<StopBoardRow> stopBoardRows(List<BusRouteRef> routes, List<StopArrival> arrivals)`
  - `String busLookupErrorText(Object error)`

- [ ] **Step 1: 실패하는 테스트 작성** (`test/bus_any_stop_test.dart`) — 응답 JSON은 TAGO 모양(`{'response':{'header':{'resultCode':'00'},'body':{'items':{'item':[...]}}}}`)으로 손으로 만든다.
  - `parseStopSearch 한 건(Map) 응답` → 길이 1, `sources == [(cityCode: 12, nodeId: 'SJB1')]`
  - `mergeSameStops 청주·세종 같은 번호 20m` → 길이 1, `nodeId`는 청주 것, `sources.length == 2`
  - `mergeSameStops 같은 이름 다른 번호(길 건너)` → 길이 2
  - `rankStopSearch` → query `오송역`: `['오송역', '오송역앞', '구오송역']` 순서
  - `splitRouteDirections 왕복` → updowncd 0 정류장 A,B,C / 1 정류장 C,B,A → 2개, label `['C 방면', 'A 방면']`, 각 stops는 nodeOrd 순
  - `splitRouteDirections 순환`(updowncd 전부 0, 첫=끝 이름) → 1개, label `'순환'`
  - `splitRouteDirections 한 방향, 첫≠끝` → 1개, label `'<끝> 방면'`
  - `vehiclesByStopIndex` → nodeOrd 5 차는 nodeOrd 5 정류장 인덱스에, 이 방향에 없는 nodeOrd 99 차는 결과에 없음
  - `stopBoardRows` → 노선 511·747·B1, 도착 747(60초)·511(300초)·511(900초) → 행 순서 `747, 511, 511, B1`, B1의 `arrival == null`; 경유 목록에 없는 노선의 도착도 행으로 남음
  - `stopBoardRows routeId 우선 매칭` → 같은 번호 다른 routeId 두 노선이 각자 자기 도착과 묶임
  - `busLookupErrorText` → `TagoApiException('22 LIMITED_NUMBER_OF_SERVICE_REQUESTS_EXCEEDS_ERROR')` → 한도 문구, `TagoApiException('30 SERVICE_KEY_IS_NOT_REGISTERED_ERROR')` → 키 문구, `TimeoutException('x')` → 그 밖 문구 (Global Constraints의 정확한 문구)
  - `BusStopRef toJson/fromJson 왕복` 동일, `fromJson('깨진값')`·`fromJson({'nodeId': 1})` → null
- [ ] **Step 2: 실패 확인** — `flutter test test/bus_any_stop_test.dart` → 컴파일 오류(파일 없음)
- [ ] **Step 3: 구현** — 위 Interfaces 그대로. `splitRouteDirections`: `upDownCd ?? 0`으로 묶고 각 묶음 nodeOrd 정렬; 묶음이 하나이고 첫 이름 == 끝 이름이면 `'순환'`, 아니면 `'${끝 이름} 방면'`. `stopBoardRows`: 도착 있는 행(도착 시간순) 뒤에 도착 없는 노선(번호를 숫자 우선 자연 정렬). `busLookupErrorText`: `TagoApiException.message`의 앞 토큰/포함 문자열로 판정.
- [ ] **Step 4: 통과 확인** — `flutter test test/bus_any_stop_test.dart test/nearby_stop_test.dart` → 모두 PASS
- [ ] **Step 5: Commit** — `git commit -m "feat(bus): 정류장·노선 검색 모델과 순수 함수"`

### Task 2: TAGO 호출 (NearbyStopService 확장)

**Files:**
- Modify: `lib/nearby_stop.dart` (`NearbyStopService`)
- Modify: `lib/nearby_stop_card.dart` (`arrivals(stop)` → `arrivals(stop.ref)`)
- Test: `test/bus_any_stop_service_test.dart` (`package:http/testing.dart`의 `MockClient`)

**Interfaces:**
- Consumes: Task 1 전부
- Produces (모두 `NearbyStopService`의 메서드):
  - `Future<(DateTime, List<StopArrival>)> arrivals(BusStopRef stop, {bool force = false})` — 기존 메서드의 인자 타입만 바꿈(캐시 키 `stop.nodeId` 그대로)
  - `Future<List<BusStopRef>> searchStops(String query)` — `kBusSearchCities` 각각 `getSttnNoList`(숫자만이면 `nodeNo`, 아니면 `nodeNm`, `numOfRows=50`) → 합쳐 `mergeSameStops` → `rankStopSearch`. 한 도시가 실패하고 다른 도시가 성공하면 성공한 것만; 둘 다 실패하면 첫 예외를 던진다.
  - `Future<List<BusRouteRef>> searchRoutes(String routeNo)` — query가 숫자·하이픈·영문 1~6자일 때만 호출, 아니면 `[]`. 두 도시 `getRouteNoList`, routeNo가 query와 정확히 같거나 query로 시작하는 것만.
  - `Future<List<BusRouteRef>> stopRoutes(BusStopRef stop)` — sources마다 `getSttnThrghRouteList`, 합쳐 routeId로 중복 제거. `JsonCache` 키 `bus_stop_routes_${nodeId}`, `kBusLookupCacheAge`.
  - `Future<List<RouteStop>> routeStops(BusRouteRef route)` — `getRouteAcctoThrghSttnList`(`numOfRows=300`). 키 `bus_route_stops_${cityCode}_${routeId}`, 7일.
  - `Future<(DateTime, List<BusLocation>)> routeVehicles(BusRouteRef route, {bool force = false})` — `getRouteAcctoBusLcList`, 메모리 캐시 `kRouteVehicleMinGap`.

- [ ] **Step 1: 실패하는 테스트** — `MockClient`가 경로·쿼리별로 고정 JSON을 돌려준다. `SharedPreferences.setMockInitialValues({})`.
  - `searchStops('오송역')` → 두 도시 요청 2건, 결과가 병합·정렬됨
  - `searchStops('12345')` → 쿼리에 `nodeNo=12345`, `nodeNm` 없음
  - `searchStops` 한 도시 resultCode 22, 다른 도시 정상 → 정상 도시 결과 반환
  - `searchStops` 두 도시 모두 resultCode 22 → `TagoApiException` 던짐
  - `searchRoutes('오송역')` → 요청 0건, `[]`
  - `stopRoutes` 두 번 호출 → 요청은 처음 한 번(sources 수만큼)
  - `routeVehicles` 20초 안 두 번 → 요청 1건; `force: true` → 2건
  - `routeStops` 응답의 `cityCode` 쿼리 = route.cityCode
- [ ] **Step 2: 실패 확인** — `flutter test test/bus_any_stop_service_test.dart` → FAIL
- [ ] **Step 3: 구현** — 기존 `_get` 재사용. 새 메서드도 `_get`이 던지는 `TagoApiException`을 그대로 올린다(삼키지 않는다).
- [ ] **Step 4: 통과 확인** — `flutter test test/bus_any_stop_service_test.dart test/nearby_stop_test.dart` → PASS
- [ ] **Step 5: Commit** — `git commit -m "feat(bus): 정류장·노선 검색 API 호출"`

### Task 3: 정류장 화면·노선 화면

**Files:**
- Create: `lib/bus_stop_screen.dart` — `BusStopScreen`
- Create: `lib/bus_route_live_screen.dart` — `BusRouteLiveScreen`
- Modify: `test/bus_preview.dart` — 두 화면 PNG(밝은·어두운) 추가
- Test: `test/bus_any_stop_screen_test.dart`

**Interfaces:**
- Consumes: Task 1·2. (★ 버튼은 Task 4에서 붙인다.)
- Produces:
  - `BusStopScreen({required BusStopRef stop, NearbyStopService? service, (List<BusRouteRef>, List<StopArrival>)? preview})`
  - `BusRouteLiveScreen({required BusRouteRef route, String? focusNodeId, NearbyStopService? service, (List<RouteStop>, List<BusLocation>)? preview})`
  - `preview`가 있으면 네트워크 없이 그 값으로 그린다(`BusAppScreen(previewNearby:)`와 같은 방식).

- [ ] **Step 1: 실패하는 위젯 테스트**
  - `BusStopScreen preview` → `stopBoardRows` 순서대로 노선 번호가 보이고, 도착 없는 노선 줄에 `도착 정보 없음`
  - 앱 10개 노선(`kAppBusRoutes`)의 배지 색이 `Theme.of(context).colorScheme.primary`(카드와 같은 규칙), 그 밖은 caption 색
  - 줄 탭 → `BusRouteLiveScreen`이 push되고 `focusNodeId == stop.nodeId`
  - `BusRouteLiveScreen preview` 왕복 → 방향 토글 두 개(label = `splitRouteDirections` 결과), `focusNodeId` 정류장이 든 방향이 처음 선택됨, 그 정류장 줄에 강조 표시(`Key('focus-stop')`)
  - 차 nodeOrd가 맞는 정류장 줄에 차량 번호 텍스트가 보임, 안 맞는 차량 번호는 안 보임
  - 서비스가 `TagoApiException('22 ...')`을 던지면 한도 문구가 보임(`service`에 가짜 서비스 주입)
- [ ] **Step 2: 실패 확인** — `flutter test test/bus_any_stop_screen_test.dart` → FAIL
- [ ] **Step 3: 구현**
  - 정류장 화면: 앱바(이름, 아래 줄 `정류장 번호 {nodeNo} · {청주|세종}`), `RefreshIndicator`(force), 20초 주기 + `formatArrivalIn`/`n정거장 전`/`저상` 행(nearby_stop_card `_arrivalRow`와 같은 모양 — 그 위젯을 공개 함수로 옮겨 같이 쓴다), 맨 아래 `도착 예정 시간 · {n초 전} 갱신`. 경유 노선과 도착 정보는 따로 실패할 수 있다 — 경유 노선 실패 시 도착만으로 행을 만든다.
  - 노선 화면: 방향 토글(`SegmentedButton`), 세로 선 + 정류장 점 목록(`ListView.builder`), 정류장 이름 아래 `nodeNo`, 차는 그 정류장 줄 오른쪽에 🚌 아이콘 + 차량 번호, 처음 그릴 때 `focusNodeId` 줄로 스크롤, 20초 차 위치 갱신·당겨서 새로 고침·`n초 전 갱신`.
  - 두 화면 모두 `WidgetsBindingObserver`로 백그라운드면 타이머 정지, `dispose`에서 타이머 취소.
  - 노선 정류장 목록이 비어 있으면 `노선 정보를 못 받았어요.` + 다시 시도 버튼.
- [ ] **Step 4: 통과 확인** — `flutter test test/bus_any_stop_screen_test.dart` → PASS; `flutter test test/bus_preview.dart` → `build/bus_preview/stop_*.png`, `route_live_*.png` 생성, 열어서 눈으로 확인
- [ ] **Step 5: Commit** — `git commit -m "feat(bus): 정류장 화면과 아무 노선 실시간 화면"`

### Task 4: 즐겨찾기·검색 화면·버스 탭 연결

**Files:**
- Create: `lib/bus_favorite_stops.dart` — `FavoriteStops`(저장) + `FavoriteStopsSection`(위젯)
- Create: `lib/bus_stop_search_screen.dart` — `BusStopSearchScreen`
- Modify: `lib/bus_stop_screen.dart` — 앱바 ★ 버튼
- Modify: `lib/bus_screen.dart:516-517` — `_nearbyCard`가 `Column[검색창, FavoriteStopsSection, NearbyStopCard]`를 돌려준다(쓰는 세 곳 528·682·990은 그대로)
- Modify: `lib/nearby_stop_card.dart` — 선택된 정류장 이름 탭 → `BusStopScreen(stop: stop.ref)`
- Modify: `CLAUDE.md` — "버스 — 가까운 정류장" 절 뒤에 "버스 — 아무 정류장·노선" 절(호출 규칙·캐시·0단계 결과·수정 금지 파일)
- Test: `test/bus_favorite_stops_test.dart`, `test/bus_any_stop_screen_test.dart`에 검색 테스트 추가

**Interfaces:**
- Consumes: Task 1~3
- Produces:
  - `class FavoriteStops { static const key = 'bus_favorite_stops'; static Future<List<BusStopRef>> load(); static Future<bool> toggle(BusStopRef stop); /* 추가되면 true */ static Future<bool> contains(String nodeId); }` — 추가는 맨 뒤, 최대 개수 제한 없음
  - `FavoriteStopsSection({required bool isDark, NearbyStopService? service})` — 즐겨찾기 줄마다 이름·번호·`›`; 앞 3개(`kFavoriteSummaryCount = 3`)만 도착 요약(빠른 순 노선 2개, `511 3분 · 747 11분`)을 받는다. 즐겨찾기가 없으면 아무것도 안 그린다(`SizedBox.shrink`).
  - `BusStopSearchScreen({NearbyStopService? service})` — `TextField(textInputAction: search, onSubmitted:)`, 결과는 노선(있으면 위) → 정류장 순.

- [ ] **Step 1: 실패하는 테스트**
  - `FavoriteStops.toggle` 두 번 → 추가 후 제거, `load()` 비어 있음
  - `FavoriteStops.load` — prefs 값이 `'not json'` 또는 `'[{"x":1}]'`이면 `[]`, 예외 없음
  - `PreferencesService.resetSettings()` 뒤에도 `bus_favorite_stops` 남음
  - 검색 화면: 글자 입력만으로는 서비스 호출 0건, 제출하면 1회(searchStops)·숫자면 searchRoutes도 1회; 결과 없음 → `청주·세종 정류장과 버스만 찾을 수 있어요.`
  - 정류장 결과 탭 → `BusStopScreen` push, 노선 결과 탭 → `BusRouteLiveScreen` push(`focusNodeId == null`)
  - `BusStopScreen` ★ 탭 → `FavoriteStops.contains` true
- [ ] **Step 2: 실패 확인** — `flutter test test/bus_favorite_stops_test.dart test/bus_any_stop_screen_test.dart` → FAIL
- [ ] **Step 3: 구현** — 버스 탭 검색창은 실제 입력칸이 아니라 누르면 `BusStopSearchScreen`을 여는 가짜 입력칸(`정류장·버스 번호 검색`). 정류장 화면에서 돌아오면 `FavoriteStopsSection`이 다시 읽는다(`Navigator.push(...).then(reload)`).
- [ ] **Step 4: 전체 확인**
  - `flutter analyze lib test` → error·warning 0
  - `flutter test` → 전부 PASS
  - `git diff --stat main -- lib/bus_card.dart lib/bus_service.dart lib/bus_model.dart lib/bus_route_data.dart lib/bus_route_snapshot.dart lib/bus_timetable_data.dart` → 출력 없음
  - `flutter test test/bus_preview.dart` → 버스 탭 PNG에 검색창·즐겨찾기 줄 확인
  - `flutter build apk --debug` → 성공
- [ ] **Step 5: Commit** — `git commit -m "feat(bus): 정류장 검색·즐겨찾기를 버스 탭에 연결"`

### Task 5: 청주 정적 DB로 검색·경유 노선 옮기기 (2026-12-13 추가)

**Files:**
- Create: `tool/build_bus_db.py` — 이미 만듦(노드 CSV → JSON, 결정적)
- Create: `assets/bus/cheongju_db.json` — 도구로 생성(커밋 전 사용자 확인)
- Create: `lib/bus_static_db.dart` — 모델·조회 순수 함수 (`BusStaticDb`)
- Modify: `lib/nearby_stop.dart` — `searchStops`·`stopRoutes`·`searchRoutes`에서 청주(33010)는 DB를 먼저 쓴다. 세종(12)과 정류장 번호 검색은 그대로 API.
- Modify: `pubspec.yaml` — `assets/bus/` 추가
- Test: `test/bus_static_db_test.dart`

**Interfaces:**
- Consumes: `tool/build_bus_db.py` 출력 형식(`schema 1`: `routes[{id,no,label,seq}]`, `stops[{id,name,lat,lon,routes}]`)
- Produces:
  - `class BusStaticDb { static Future<BusStaticDb> load(); List<BusStopRef> searchStops(String query); List<BusRouteRef> routesOfStop(String nodeId); List<BusRouteRef> searchRoutes(String routeNo); List<RouteStop> routeSeq(String routeId); }`
  - `searchStops`는 이름 정확히 일치·앞 글자 일치 순(`rankStopSearch` 재사용). 숫자만이면 빈 목록(번호 검색은 API).
  - `routeSeq`는 순번 목록을 `RouteStop`으로 바꾼다(방향 없음 — `upDownCd: null`). 화면은 방향 목록이 없으면 이 순번을 "순환·전체" 한 목록으로 보여 준다.

**Global Constraints (추가):**
- DB 정류장 ID는 TAGO `CJB…`와 같다 → 도착 API에 그대로 넘긴다.
- DB에 없는 정류장(세종·옛 노선)은 기존 API 경로로 넘긴다.
- DB를 못 읽으면(에셋 누락) 기존 API 경로로 그냥 간다 — 기능이 사라지면 안 된다.
- 방향 목록(`getRouteAcctoThrghSttnList`)은 DB로 대체하지 않는다.

- [ ] **Step 1: 실패하는 테스트** — 작은 JSON 문자열(정류장 3, 노선 2)로 `BusStaticDb.fromJson` 테스트.
  - `searchStops('오송역')` → 정확히 일치가 먼저
  - `searchStops('12')` → `[]` (숫자만이면 API)
  - `routesOfStop` → 노선 번호와 routeId 목록
  - `searchRoutes('51')` → 511 포함, `'B3'` → 단축 노선 label 유지
  - `fromJson` 스키마가 `schema != 1`이면 예외
- [ ] **Step 2: 실패 확인** — `flutter test test/bus_static_db_test.dart` → FAIL
- [ ] **Step 3: 구현** — 생성 JSON을 `assets/bus/cheongju_db.json`에 두고 `rootBundle`로 읽는다. `NearbyStopService`에서 청주 호출만 바꾼다.
- [ ] **Step 4: 통과 확인** — `flutter test test/bus_static_db_test.dart test/bus_any_stop_service_test.dart test/nearby_stop_test.dart` → PASS. 서비스 테스트 중 청주 호출 기대값(요청 2건 → 1건)은 새 기대값으로 고친다.
- [ ] **Step 5: 전체 확인** — `flutter analyze lib test`, `flutter test`, `flutter build apk --debug`. 기존 10개 노선 관련 파일 diff 없음.
- [ ] **Step 6: Commit** — `git commit -m "feat(bus): 청주 정적 DB로 정류장 검색·경유 노선 조회"`

**사용자 확인 필요:** (1) `assets/bus/cheongju_db.json`(약 600KB)을 앱에 넣어도 되는지, (2) 세종 노선·정류장 CSV를 받을 수 있는지.
