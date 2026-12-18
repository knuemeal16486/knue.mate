# 건물 층별 보기 (1단계) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 지도에서 교내 건물을 고르면 층 선택 줄이 뜨고, 층을 누르면 건물이 유리가 되며 그 층(지하 포함)이 청록 쟁반으로 보이고 아래 카드에 그 층 호실이 뜬다. 강의실 검색 결과는 그 건물·층이 골라진 채로 연다.

**Architecture:** 층 목록(`buildingLevels`)과 층 도형(`buildFloorFocus`)은 순수 함수다. `HousingMapPainter`는 받은 도형(`FloorFocusPaint`)을 그리기만 한다 — 바닥 층은 그 건물을 건너뛰고, 이름표 층이 맨 위에 유리 + 층을 그린다. `HousingScreen`은 고른 층을 상태로 갖고 도형을 한 번 만들어 두 painter에 넘긴다.

**Tech Stack:** Flutter/Dart, 새 의존성 없음.

**Spec:** `docs/superpowers/specs/2026-12-18-classroom-floor-focus-design.md`

## Global Constraints

- 네트워크·Firestore·학교 서버 요청을 늘리지 않는다.
- 층을 못 읽은 자료는 층 줄에 넣지 않는다. 틀린 층을 칠하지 않는다.
- 층을 고르지 않았을 때 지도 그림·다시 그리는 횟수는 지금과 같다(`floorFocus == null`이면 painter는 예전 그대로).
- 건물 배치 캐시(`IsoLayoutCache`)의 키와 건물 목록을 바꾸지 않는다.
- 건물을 눌렀을 때의 기존 동작(peek 카드·건물 안내)을 없애지 않는다.
- 색: 청록 `0xFF00897B`, 층 판은 명도 +0.22, 유령 라이트 `0xFF78909C` / 다크 `0xFFB0BEC5`, 유령 면 12%.
- 색 칠한 상자 바로 안에 `ListTile`을 두지 않는다(CLAUDE.md).
- 끝낼 때 `flutter analyze lib test` → `flutter test` → `flutter build apk --debug`.
- 방 배치 그리기, 건물 구역 나누기, 3D 둘러보기 화면, 확대로 층 줄 띄우기, 내 시간표는 만들지 않는다.

## Review Focus

1. **층 글자가 낯선 건물** — `옥상`, `M2`, 빈 글자처럼 못 읽는 층이 섞여도 죽지 않고 그 줄만 빠진다. 전부 못 읽으면 층 줄이 안 뜬다. → Task 1.
2. **지도를 돌렸을 때** — 45°·180° 회전에서도 앞벽 판정이 맞아 쟁반 안이 보인다(뒤벽이 앞에 그려지지 않는다). → Task 2.
3. **층을 고른 채 다른 건물을 누름 / 같은 건물의 다른 조각을 누름** — 다른 건물이면 층이 풀리고, 같은 건물의 다른 조각이면 층이 유지된다. 풀린 뒤 유리가 남지 않는다. → Task 4.
4. **지도에 없는 건물로 온 강의실 요청** — 죽지 않고 좌표로 옮긴 뒤 스낵바를 띄운다. → Task 4.
5. **층이 많은 건물(다정관 13칸)·호실이 많은 층(150곳)** — 층 줄과 카드가 화면을 넘지 않고 안에서 스크롤한다. → Task 4.

---

### Task 1: 건물의 층 목록 (순수 함수)

**Files:**
- Create: `lib/features/map/building_levels.dart`
- Test: `test/building_levels_test.dart`

**Interfaces:**
- Consumes: `BuildingData`·`FloorData`(`lib/building_data.dart`).
- Produces:

```dart
class LevelSection { final String? name; final List<String> rooms; }
class Level {
  final int number;                 // 지상 1.., 지하 -1..
  final List<LevelSection> sections;
  String get label;                 // '3층', '지하 1층'
  String get short;                 // '3', 'B1'
  bool get isEmpty;                 // 호실이 하나도 없음
}
class BuildingLevels {
  final int above, below;
  final List<Level> levels;         // 위 → 아래: above..1, -1..-below
  Level? byNumber(int number);
}
/// 층 값 하나를 층 번호로. 못 읽으면 null. 지하(`B1`, `R (B1)`, 음수)는 음수.
int? parseLevelNumber(dynamic floor);
/// 층 글자에서 층 표기를 뺀 구역 이름. '12F (남자)' → '남자', '본관 2F' → '본관', '3F' → null.
String? levelSectionName(dynamic floor);
BuildingLevels? buildingLevels(BuildingData info);
Level? levelOf(BuildingLevels levels, dynamic floor);
```

- [ ] **Step 1: 실패하는 테스트** — `test/building_levels_test.dart`

`BuildingData`를 만드는 도우미 `_b(name, [(층 값, [호실…]), …])`를 두고 아래를 검사한다.

- `parseLevelNumber`: `'3F'`→3, `3`→3, `'B1'`→-1, `'R (B1)'`→-1, `-2`→-2, `'12F (남자)'`→12, `'본관 2F'`→2, `'후관 3F'`→3, `'옥상'`→null, `''`→null, `0`→null.
- `levelSectionName`: `'12F (남자)'`→`'남자'`, `'본관 2F'`→`'본관'`, `'R (B1)'`→`'R'`, `'3F'`→null, `3`→null.
- 인문과학관(`4F,3F,2F,1F`): above 4, below 0, `levels.map(short)` = `['4','3','2','1']`.
- 다정관식(`7F (남자)`, `7F (여자)`, `B1`): 7층의 `sections`가 `남자`·`여자` 두 개, below 1, 맨 아래가 `B1`, 중간 1~6층은 `isEmpty`.
- 못 읽는 줄(`옥상`)은 빠지고 나머지는 남는다. 전부 못 읽으면 `buildingLevels`가 null.
- `label`: 3 → `'3층'`, -1 → `'지하 1층'`.
- `levelOf(levels, '후관 3F')` → number 3, `levelOf(levels, '옥상')` → null.
- **실제 에셋**(`assets/buildings/knue_buildings.json`을 `dart:io`로 읽는다) 16동의 (above, below):
  다정관 (12,1) · 다감관 (11,0) · 대학본부 (6,0) · 종합교육관 (7,0) · 제2학생회관 (2,0) · 인문과학관 (4,0) · 호연관 (4,0) · 미래도서관 (6,1) ·
  제1학생회관 (3,0) · 미술관 (3,0) · 자연과학관 (4,0) · 융합과학관 (5,0) · 체육관 (3,0) · 교육연구관 (6,0) · 교양학관 (4,0) · 음악관 (3,0).
  에셋의 호실 글자는 앱과 같이 `'$room $name'.trim()`으로 만든다.

- [ ] **Step 2: 실패 확인** — `flutter test test/building_levels_test.dart` → 컴파일 실패.
- [ ] **Step 3: 구현** — 지하 판정(`B` + 숫자, 대소문자 무시)을 지상(`숫자` + `F`)보다 먼저 본다. Flutter import 없이 `building_data.dart`만 쓴다.
- [ ] **Step 4: 통과 확인** — 같은 명령 → All tests passed.
- [ ] **Step 5: 커밋** — `feat(map): 건물 안내 자료를 층 목록으로 읽기`

---

### Task 2: 층 도형 (순수 함수)

**Files:**
- Create: `lib/features/map/floor_focus.dart`
- Test: `test/floor_focus_test.dart`

**Interfaces:**
- Consumes: `BaseBuilding`·`IsoProjection`(`project`, `heightOf`, `rotation`, `topDown`)·`buildingBaseZ`(`lib/housing_iso.dart`).
- Produces:

```dart
class FloorFocusShape {
  final bool flat;                 // 평면 시점: plate(바닥 윤곽)만 쓴다
  final double z0, z1;             // 그 층의 바닥·천장 높이(세계 z)
  final int frontWalls;            // 보는 쪽을 향한 벽 수
  final Path ghostBack;            // 뒤벽(지상 전체 높이)
  final Path ghostFront;           // 앞벽에서 그 층 띠를 뺀 부분
  final Path edges;                // 앞벽 테두리
  final Path roof;
  final Path plate;                // 그 층 바닥 윤곽 — 2단계가 방을 얹을 자리
  final Path ceiling;              // 그 층 천장 윤곽
  final Path bandBack, bandFront;  // 그 층 높이의 뒤벽·앞벽 띠
  final Path floorLines;           // 앞벽의 층 경계선(지상 1..above-1)
  final Path underPlate, underFront;          // 땅속 상자(below == 0이면 빈 Path)
  final List<(Offset, Offset)> underDashes;   // 점선으로 그을 선분
  final Offset labelAnchor;        // 지붕 중심(화면 좌표)
}
FloorFocusShape buildFloorFocus(
  BaseBuilding b, IsoProjection p, {required int level, required int above, required int below});

/// painter에 넘기는 묶음. 화면이 한 번 만들어 두 painter에 같은 객체를 준다.
class FloorFocusPaint {
  final Set<String> ids;           // 평소 차례에서 건너뛸 건물 id
  final List<FloorFocusShape> shapes;
  final String label;              // '인문과학관 3층'
}
```

`level`은 `[-below, above]`로 자르고 0이면 1로 본다. 한 층 높이 `fh = p.heightOf(b) / above`. 지상 k층 z0 = `baseZ + fh × (k - 1)`, 지하 k층(level = -k) z0 = `baseZ - fh × k`, z1 = z0 + fh.
앞벽: 윤곽의 부호 있는 넓이로 바깥 법선 `n`을 정하고, `p.rotation`으로 돌린 `n`의 `x + y > 0`이면 앞벽(시안 `test/_spike_floor_focus.dart`의 `_drawFocus`와 같은 식).

- [ ] **Step 1: 실패하는 테스트** — `test/floor_focus_test.dart`

10×10m 네모 건물(`floors: 4`)과 `IsoProjection(scale: 2, rotation: r)`로:
- 지상 3층(above 4): `z0 == baseZ + h × 2/4`, `z1 == baseZ + h × 3/4`(`h = p.heightOf(b)`, 오차 1e-9).
- 지하 1층(level -1, below 1): `z1 == baseZ`, `z0 == baseZ - h/4`. `underDashes`가 비어 있지 않다. below 0이면 비어 있다.
- 회전 0°·45°(`math.pi / 4`)·180°에서 `frontWalls`가 1 이상 3 이하(네모는 2, 45°에서는 1~3 허용이 아니라 **정확히 2 또는 1** — 0°·180°는 2).
- `plate.getBounds()`의 중심 y가 층이 높을수록 작다(화면에서 위로 간다): 1층 > 3층.
- level 99 → 4층으로, level -5(below 0) → 1층으로 잘린다(z0로 확인).
- `IsoProjection(topDown: true)`: `flat == true`, `plate`의 경계가 비어 있지 않다.
- 윤곽이 시계·반시계 어느 쪽으로 감겨도 `frontWalls`가 같다(같은 네모를 뒤집어 넣는다).

- [ ] **Step 2: 실패 확인** — `flutter test test/floor_focus_test.dart` → 컴파일 실패.
- [ ] **Step 3: 구현**
- [ ] **Step 4: 통과 확인**
- [ ] **Step 5: 커밋** — `feat(map): 층 보기 도형 계산`

---

### Task 3: painter가 층 보기를 그린다

**Files:**
- Modify: `lib/housing_iso.dart` — `HousingMapPainter`(필드·생성자, `_paintBase`의 건물 차례, `_paintOverlay`, `_paintLandmarkBadges`, `shouldRepaint`)
- Create: `test/floor_focus_preview.dart`(그림 확인 도구, `_test`로 안 끝남)
- Test: `test/floor_focus_paint_test.dart`

**Interfaces:**
- Consumes: Task 2의 `FloorFocusPaint`·`FloorFocusShape`.
- Produces: `HousingMapPainter(floorFocus: FloorFocusPaint?)`.

그리는 규칙(스펙 "3. 그리기" 순서 그대로):
- `_paintBase`: `floorFocus.ids`에 든 건물은 `_paintBuilding`을 건너뛴다.
- `_paintOverlay` 맨 앞에 `_paintFloorFocus`: 선 굵기·점선·이름표는 `1 / viewScale`을 곱해 화면에서 같은 크기로 보이게 한다.
  땅속 상자(판 10%·앞벽 8%·점선 70%, 5 긋고 4 띄움) → 뒤 유령 12% → 층 판(밝은 청록) → 뒤 띠(청록) → 앞 띠(청록 30%) → 판·천장 테두리(청록 2px) → 앞 유령 12% + 테두리 75% 1px → 지붕 12% + 테두리 → 층 선 55% 0.8px → 이름표 알약(청록 바탕 + 흰 글씨, 글씨는 기존 `_badgePainter(label, true)`).
  `flat`이면 `plate`를 청록 45%로 칠하고 테두리 2px + 이름표.
- `_paintLandmarkBadges`: `floorFocus.ids`에 든 건물의 평소 이름표는 그리지 않는다.
- `shouldRepaint`: 바닥 층은 `ids`가 달라졌을 때(`setEquals`), 그 밖의 층은 `floorFocus` 객체가 달라졌을 때.

- [ ] **Step 1: 실패하는 테스트** — `test/floor_focus_paint_test.dart`
  - `floorFocus`가 같은 객체면 `shouldRepaint` false, 다른 객체면 overlay는 true.
  - base 층: ids가 같고 객체만 다르면 false, ids가 다르면 true.
  - `PictureRecorder`에 base 층을 `floorFocus` 유무로 두 번 그려 PNG 바이트가 **다르다**(건물이 빠졌다), overlay 층도 유무로 다르다. (`tester.runAsync`로 래스터화 — `test/map_preview.dart` 방식.)
- [ ] **Step 2: 실패 확인**
- [ ] **Step 3: 구현**
- [ ] **Step 4: 통과 확인**
- [ ] **Step 5: 그림 확인 도구** — `test/floor_focus_preview.dart`: 앱 에셋(`CampusBase.load`)으로 인문과학관 3층 · 다정관 7층 · 다정관 지하 1층 · 음악관 2층 · 인문과학관 3층 45° 회전을 라이트·다크로 `build/floor_focus_*.png`에 쓴다. 돌려서 **직접 열어 보고** 시안 C·시안 2와 맞는지 확인한다.
- [ ] **Step 6: 커밋** — `feat(map): 지도가 건물 층 보기를 그린다`

---

### Task 4: 화면 — 층 줄·층 카드·요청

**Files:**
- Create: `lib/features/map/floor_levels_ui.dart`(`FloorRail`, `FloorLevelCard`)
- Modify: `lib/housing_screen.dart` — `HousingFocusRequest`, 상태, `_onFocusRequest`, painter 두 곳, 지도 위 Stack(층 줄·카드), `hudBottom`
- Test: `test/floor_levels_ui_test.dart`, `test/housing_floor_focus_test.dart`

**Interfaces:**
- Consumes: Task 1 `buildingLevels`·`levelOf`·`Level`, Task 2 `buildFloorFocus`·`FloorFocusPaint`, Task 3 `HousingMapPainter(floorFocus:)`, 기존 `matchCampusInfo`·`_campusInfoById`·`_focusBuilding`·`_showDetail`.
- Produces:
  - `HousingFocusRequest.room(String buildingName, dynamic floor, String? room, int seq, {double? lat, double? lon})` — 필드 `floor`·`room` 추가(기존 생성자에선 null).
  - `FloorRail({required BuildingLevels levels, required int? selected, required ValueChanged<int> onTap, required bool isDark})` — 폭 44, 칸 높이 38, 글자 `Level.short`. 내용이 넘치면 안에서 스크롤. 골라진 칸은 청록 바탕 + 흰 글씨. 칸마다 `Semantics(button, selected, label: Level.label)`.
  - `FloorLevelCard({required String buildingName, required Level level, String? highlightRoom, required VoidCallback onClose, required VoidCallback onOpenBuilding, required bool isDark, required double maxHeight})` — 제목 `'$buildingName ${level.label}'` + 닫기(X, tooltip `층 보기 닫기`). 구역 이름이 있으면 구역 제목 아래 호실. `highlightRoom`과 같은 호실 줄은 청록 12% 바탕 + 굵게, 처음 그려질 때 그 줄이 보이게 스크롤(`Scrollable.ensureVisible`). 호실이 없으면 `이 층의 호실 정보가 아직 없어요`. 맨 아래 `건물 안내 보기`.

화면 상태(`_HousingScreenState`):
- `String? _levelInfoName`(층이 골라진 건물의 안내 자료 이름), `int? _levelNumber`, `String? _levelRoom`.
- 지금 고른 건물(`_peekBuilding`)의 안내 자료·층 목록·같은 자료에 이어진 조각 id는 getter로 구한다(`_campusInfoById` 한 번). 결과는 `(peek id, identical(_overrides), kBuildingsRevision.value)`로 메모한다.
- **유효한 층** = `_levelInfoName`이 지금 건물의 안내 자료 이름과 같을 때의 `_levelNumber`, 아니면 null. → 다른 건물을 고르면 저절로 풀리고, 같은 건물의 다른 조각이면 유지된다. peek을 바꾸는 기존 코드는 건드리지 않는다.
- `FloorFocusPaint`는 `(identical(_buildings), 안내 자료 이름, 층 번호)`가 바뀔 때만 다시 만든다(매 build마다 새 객체를 주면 바닥 층이 매번 다시 그려진다). 이름표 글자는 `'${info.name} ${level.label}'`.
- 층 줄: 지도 모드(`!_isListView`)이고 층 목록이 있을 때 `Positioned(left: 14, top: 120, bottom: …)` 안 `Align(centerLeft)`. 아래 여백은 층 카드가 떠 있으면 카드 높이 + 28, 아니면 `hudBottom`.
- 층 카드: 유효한 층이 있으면 peek 카드 **대신** 같은 자리에(`bottom: 16, left: 12, right: 12`), `maxHeight = min(300, 화면 높이 × 0.38)`. 이때 `hudBottom = max(hudBottom, maxHeight + 28)`.
- 칸 누르기: 다른 층 → 그 층, 같은 층 → 풀림. `_levelRoom`은 칸을 누르면 null. 카드 X → 층만 풀림. `건물 안내 보기` → 기존 `_showDetail(peek)`.
- `_onFocusRequest`: 요청에 `floor`가 있으면 건물을 **안내 자료 이름으로** 찾는다(`_campusInfoById`에서 값의 `name`이 같은 첫 건물, 없으면 `_findBuildingByName`). 찾으면 기존 이름 요청처럼 고르고 옮긴 뒤, `levelOf`로 읽힌 층이 있으면 세 상태를 둔다. 못 찾았고 `lat`·`lon`이 있으면 기존 좌표 요청처럼 옮기고 스낵바 `지도에서 건물을 찾지 못했어요`.

- [ ] **Step 1: 실패하는 테스트**
  - `test/floor_levels_ui_test.dart`: (a) `FloorRail` — 칸 글자가 위에서부터 `3,2,1,B1`, 칸을 누르면 `onTap(번호)`, 13칸을 높이 200 상자에 넣어도 예외 없음. (b) `FloorLevelCard` — 제목 `인문과학관 3층`, 구역 이름 `남자`·`여자`가 보임, 빈 층 글, `highlightRoom`이 150번째 줄이어도 그려지고(`maxHeight: 300`, 폭 360) 예외 없음, X → `onClose`.
  - `test/housing_floor_focus_test.dart`(`test/campus_map_merge_test.dart`의 '캠퍼스 모드 지도' 준비 방식을 따른다 — 건물 주입·`kBuildings`·폰트 설정):
    1. `.room('인문과학관', '3F', '305 세미나실', 1)` 요청 → `FloorRail`이 뜨고, `find.text('인문과학관 3층')`이 뜨고, overlay painter의 `floorFocus`가 null이 아니며 `ids`에 그 건물 id가 있다.
    2. X를 누르면 카드가 사라지고 painter의 `floorFocus`가 null, `FloorRail`은 남는다.
    3. 층이 골라진 채 `.building('다른 건물', 2)` 요청 → `floorFocus`가 null(풀림).
    4. 지도에 없는 건물 이름 + 좌표로 `.room` 요청 → 예외 없이 스낵바 `지도에서 건물을 찾지 못했어요`.
    5. **실제 에셋**: `CampusBase.load()`의 건물과 에셋 16동으로 `matchCampusInfo`를 돌려 16동 전부가 이어진다(안 이어진 이름을 실패 글에 찍는다).
- [ ] **Step 2: 실패 확인**
- [ ] **Step 3: `floor_levels_ui.dart` 구현 → UI 테스트 통과**
- [ ] **Step 4: `housing_screen.dart` 연결 → 화면 테스트 통과**
- [ ] **Step 5: 커밋** — `feat(map): 건물을 고르면 층 줄, 층을 누르면 그 층 보기`

---

### Task 5: 강의실 검색 연결·문서·마무리

**Files:**
- Modify: `lib/campus_map_screen.dart` — 강의실 검색 결과 줄의 `onTap`(지금 `_animatedMove` + `_showBuildingDetail`, 1582줄 부근)
- Modify: `CLAUDE.md` — "## 시설 "지금 열렸나"" 절 앞에 새 절
- Remove: `test/_spike_floor_focus.dart`(커밋된 적 없는 시안 — 지우지 않고 스크래치 폴더로 옮긴다)

**Interfaces:**
- Consumes: Task 4의 `HousingFocusRequest.room`.

- [ ] **Step 1: 실패하는 테스트** — `test/classroom_room_request_test.dart`: 순수 함수 `HousingFocusRequest classroomFocusRequest(BuildingData building, Map<String, dynamic> result, int seq)`(`lib/campus_map_screen.dart`)가 `buildingName`·`floor`·`room`·`lat`·`lon`을 그대로 옮긴다.
- [ ] **Step 2: 실패 확인**
- [ ] **Step 3: 구현** — `onTap`은 `_tabController.animateTo(0)` 뒤 `_housingFocus.value = classroomFocusRequest(selectedBuilding, r, ++_focusSeq)`. `_showBuildingDetail` 호출은 뺀다.
- [ ] **Step 4: CLAUDE.md** — 층 줄·층 보기·지하층 그리는 법, 자료(`buildingLevels`)의 층 글자 규칙, 못 읽는 층은 빠진다는 것, 구역(음악관·기숙사)은 카드 글자로만 나뉜다는 것, 2단계(방 배치)는 사진을 받아 따로 한다는 것, 그림 확인 명령(`flutter test test/floor_focus_preview.dart`), 음악관 후관 층·미래도서관 `R (B1)`은 사용자 확인이 필요하다는 것.
- [ ] **Step 5: 시안 파일 치우기, 확인 절차 전부** — `flutter analyze lib test && flutter test && flutter build apk --debug` → error·warning 0, 전부 통과, 빌드 성공.
- [ ] **Step 6: 커밋** — `feat(map): 강의실 검색 결과가 지도에서 그 층을 연다`
