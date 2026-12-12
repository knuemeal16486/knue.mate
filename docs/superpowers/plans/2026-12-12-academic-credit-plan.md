# 남은 학기 학점 설계 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 들은 과목을 체크하면 전공·교직 학점이 채워지고, 남은 정규학기마다 학점 목표와 채울 과목 예시를 보여 준다.

**Architecture:** 새 순수 함수 파일 `lib/academic_plan.dart`(과목→졸업요건 칸 잇기, 체크 학점, 남은 학기 배치)와
계획 화면 `lib/academic_plan_screen.dart`. 기존 학기별 과목 화면에 체크, 학점 계산 칸에 체크 학점 반영·계획 카드,
내 학사 칸 줄에 다음 학기 추천 학점.

**Tech Stack:** Flutter/Dart, flutter_test. 새 의존성 없음.

**Spec:** docs/superpowers/specs/2026-12-12-academic-credit-plan-design.md

## Global Constraints

- 학교 서버·Firestore 요청 없음. 체크는 `academic_input`(ProgressInput)에 기기 저장.
- "졸업 가능" 문구 금지. 계획 화면에 "예시 계획 · 실제 개설은 수강편람" 문구와 안내 띠(`academicDisclaimer`).
- 로직은 순수 함수 + 테스트. 사용자 작업 하나 = 커밋 하나(이 계획 전체가 한 커밋).
- 확인: `flutter analyze lib test`(error·warning 0) · `flutter test` · `flutter build apk --debug`.

## Review Focus

- 4학년 2학기가 이미 시작된 학생(다음 신청 학기 = 추가 학기) — 계획이 비지 않고 "추가 학기" 한 칸.
- 모든 칸을 이미 채운 학생 — 추천 과목 0, "남은 학점 0" 표시, 오류 없음.
- 신청 상한 안에 다 못 넣는 경우 — 못 채운 칸이 `uncovered`로 남고 화면에 안내.
- 복수전공 + 초등 — 심화 과목 없음, 복수전공 과목은 `복수전공>전공`으로.
- 체크한 과목이 다른 학과로 프로필을 바꾼 뒤에도 남아 있음 — 그 학과 목록에 없는 번호는 세지 않는다.

---

### Task 1: 과목 → 칸 잇기와 체크 학점

**Files:** Create `lib/academic_plan.dart`, `test/academic_plan_test.dart`; Modify `lib/academic_progress.dart`
(ProgressInput에 `taken`), `lib/academic_store.dart`(저장·읽기), `lib/academic_widgets.dart`(`_copy`가 `taken` 유지).

**Interfaces — Produces:**
- `ProgressInput.taken: Set<String>`(기본 `{}`), JSON 키 `taken`(목록).
- `String? courseRowKey(String area, {required String templateId, required PlanKind kind, required Set<String> rowKeys})`
  — 칸 이름 규칙: 앞의 `전공과정`·`전공`·`교과교육및교과내용` 토막을 떼고 남은 앞 두 토막으로 `전공>…`을 만들어
  `rowKeys`에 있으면 그것, 없으면 앞 한 토막(`전공>교과교육`), 그래도 없으면 null. 특수: `특수교육전공>기본` →
  `전공>특수교육>전공기본`, `특수교육전공>선택|융합` → `전공>특수교육>그 밖`, `특수교육전공>중등특수기본` →
  `전공>중등표시과목교육>중등특수기본`. `기본선택` → `선택`. kind별: track → `전공>심화과정`, double →
  `복수전공>전공`, teaching → `교직>{area}`, practicum → `교직>교육실습>학교현장실습`.
- `class PlanCourse { String id; String name; int credits; bool star; bool basic; List<String> slots /*'2-1' 펼친 것*/; String? rowKey; PlanKind kind; }`
  (id = 과목 번호, 교육실습은 `practicum:{이름}`; P/F·학점 없음은 credits 0)
- `List<PlanCourse> courseUniverse(CourseYear y, {required ReqTemplate template, required String deptId, int? college, String? doubleDeptId, String? trackId})`
  — `semesterPlan`과 같은 포함 규칙(복수전공이면 심화 없음, 대학 없으면 교직·실습 없음, 참관실습은 초등만).
- `Map<String,int> tickedCredits(List<PlanCourse> universe, Set<String> taken)` — rowKey 없는 과목은 세지 않는다.
- `Set<String> coveredRows(List<PlanCourse> universe)` — 과목 목록이 있는 칸.
- `ProgressInput withTicked(ProgressInput i, Map<String,int> ticked, {int? defaultSemestersLeft})` — 칸마다
  `earned = ticked + i.earned`(i.earned는 "추가 인정"), `semestersLeft ?? defaultSemestersLeft`.

- [ ] Step 1: 테스트 `test/academic_plan_test.dart` — 실제 에셋으로:
  - `courseRowKey('교과내용>선택>한국사', templateId:'secondary', kind: major, rowKeys: <secondary 입력 칸>) == '전공>교과내용>선택'`
  - `'전공과정>교과교육>기본선택'` → `'전공>교과교육>선택'`; `'교과교육>-'`(education) → `'전공>교과교육'`;
    `'교과교육및교과내용>교과교육및실기'`(elementary) → `'전공>교과교육및실기'`; `'특수교육전공>융합'`(specialKinder) →
    `'전공>특수교육>그 밖'`; `'융합'` → null.
  - 2022~2026 모든 학과에서 주전공 과목의 90% 이상이 칸에 이어진다(이어지지 않는 학과·비율을 실패 메시지에).
  - `tickedCredits`: 2026 국어 `211-101`(3학점) 체크 → `{'전공>교과교육>기본': 3}`; 목록에 없는 번호는 무시.
  - `withTicked`: earned `{'전공>교과교육>기본': 2}` + ticked 3 → 5; `semestersLeft` null이면 default.
  - ProgressInput `taken` JSON 왕복(`progressInputToJson`/`progressInputFromJson`), 깨진 값이면 빈 집합.
- [ ] Step 2: `flutter test test/academic_plan_test.dart` → 함수 없음으로 실패.
- [ ] Step 3: 구현. Step 4: 통과 확인.

### Task 2: 다음 신청 학기와 남은 학기 배치

**Files:** Modify `lib/academic_plan.dart`, `test/academic_plan_test.dart`.

**Interfaces — Produces:**
- `String nextRegistrationSemester({required int admissionYear, required bool transfer, required DateTime now})` —
  `estimateSemester` 결과에서 2·7·8월이면 그대로(곧 시작할 학기), 아니면 그다음 학기. `'4-2'` 다음은 `'5-1'`(추가 학기).
- `String planSemesterLabel(String key)` — 5학년 이상이면 `'추가 학기'`, 아니면 `semesterLabel`.
- `class PlannedSemester { String key; List<PlanCourse> courses; Map<String,int> fillers; int get total; }`
- `class RemainingPlan { List<PlannedSemester> semesters; int totalRemaining; int perSemester; int cap; Map<String,int> uncovered; }`
- `RemainingPlan planRemaining({required List<PlanCourse> universe, required Set<String> taken, required GraduationProgress progress, required String start, required int cap})`
  — 학기 목록: `start`가 `kSemesterKeys` 안이면 거기서 `4-2`까지, 밖이면 `[start]` 하나. 배치 규칙(스펙 5):
  교육실습(제 학기가 목록에 있을 때) → ★ → 기본 칸 → 교직 칸 → 나머지 칸, 칸 부족분만큼, 같은 칸은 편성 학기 이른 순.
  과목은 학기 차례(끝 숫자)가 같은 학기에, 편성 학년 이상인 학기 우선, 없으면 같은 차례 아무 학기. 학기 합계가 `cap`을
  넘으면 다음 후보. 과목 목록이 없는 칸(`coveredRows` 밖)의 부족분은 학기마다 `min(cap, perSemester) - 합계` 자리에
  `fillers`로 나눈다. 끝까지 못 채운 부족분은 `uncovered`.
  `perSemester = ceil(totalRemaining / 학기 수)`.

- [ ] Step 1: 테스트:
  - `nextRegistrationSemester`: 2026입학 2026-04 → `'1-2'`, 2026-08 → `'1-2'`, 2026-12 → `'2-1'`, 2027-02 → `'2-1'`,
    2023입학 2026-10 → `'5-1'`; `planSemesterLabel('5-1') == '추가 학기'`.
  - 2026 국어, 아무것도 체크 안 함, start `'2-1'`, cap 21: 학기 6개; 모든 학기 `total <= 21`; ★ 과목(`211-101`
    국어교육론)이 어느 학기엔 들어 있음; `교육실습Ⅰ`이 `'3-2'`에; `fillers`에 `'자유선택'` 또는 `'교양>청람탐구'`가 있음.
  - 같은 조건에 국어 전공 과목 전부와 교직 전부 체크 + 교양·자유선택 숫자로 다 채움 → 추천 과목 0, `uncovered` 비었음.
  - start `'5-1'` → 학기 1개(`'5-1'`), cap 21 넘는 부족분은 `uncovered`에.
  - 2026 초등 + 복수전공 영어: 계획 과목 중 kind track 없음, 영어 과목은 rowKey `'복수전공>전공'`.
- [ ] Step 2: 실패 확인. Step 3: 구현. Step 4: 통과 확인.

### Task 3: 화면

**Files:** Create `lib/academic_plan_screen.dart`; Modify `lib/academic_semesters.dart`(체크),
`lib/academic_courses.dart`(`PlanEntry.id`), `lib/academic_widgets.dart`(CalculatorView: `ticked`·`covered`·계획 카드),
`lib/academic_guide_screen.dart`(배선), `lib/academic_home.dart`(`buildAssistantContext`가 체크 반영, 줄 부제),
`test/academic_guide_screen_test.dart`, `test/academic_preview.dart`.

**Interfaces — Consumes:** Task 1·2 전부. **Produces:**
- `PlanEntry.id`(과목 번호 또는 `practicum:{이름}`).
- `AcademicSemesterScreen(..., taken: Set<String>, onTakenChanged: ValueChanged<Set<String>>)` — 과목 줄 왼쪽 체크
  (키 `ValueKey('take:{id}')`), 학기 머리에 "들은 과목 n/m".
- `CalculatorView(..., ticked: Map<String,int>, covered: Set<String>, plan: RemainingPlan?, onOpenPlan: VoidCallback?)` —
  covered 칸의 입력 줄 부제 "체크 N학점 + 추가 인정", 맨 위 카드(키 `ValueKey('open-plan')`): 남은 학점·남은 학기 수·
  학기당 목표·다음 학기 예시 과목 3개.
- `AcademicPlanScreen(plan:, disclaimer:, ink:, mail:)` — 학기마다 카드(과목·학점·★·이유, 채울 칸 "교양 N학점",
  합계/상한), 위에 요약, `uncovered`가 있으면 주황 안내, 맨 아래 "예시 계획 · 실제 개설은 수강편람".
- 내 학사 줄 부제에 "다음 학기 추천 N학점".

- [ ] Step 1: 위젯 테스트 — 국어 프로필로: 학기별 과목 화면에서 `take:211-101` 누르면 학점 계산 칸의 남은 학점이
  3 줄어든다(135 → 132); 학점 계산 칸 `open-plan` 누르면 계획 화면에 `'예시 계획'` 문구와 `'교육실습Ⅰ'`; 두 화면 모두
  `'졸업 가능'` 없음.
- [ ] Step 2: 실패 확인. Step 3: 구현. Step 4: 통과. Step 5: `flutter test test/academic_preview.dart`에 계획 화면 샷
  (`plan`) 추가하고 그림 확인.

### Task 4: 문서·확인·커밋

- [ ] CLAUDE.md 학사 길잡이 절(체크·계획 규칙·칸 잇기), docs/CHANGELOG.md 한 줄.
- [ ] `flutter analyze lib test` · `flutter test`(기존 google_fonts 지도 5개 외 실패 없음) · `flutter build apk --debug`.
- [ ] 커밋 하나: `feat(academic): 들은 과목 체크와 남은 학기 학점 설계`.
