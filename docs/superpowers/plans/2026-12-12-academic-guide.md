# 학사 길잡이 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 입학년도·학과별 졸업요건 안내, 영역별 숫자 입력 학점 계산, 규정 조문 열람·검색을 한 화면(학사 길잡이)으로 낸다.

**Architecture:** 자료 세 파일(requirements·topics·regulations JSON)을 앱 에셋으로 싣고, 공지 수집 사이트(GitHub Pages)의 `academic/`에 같은 이름의 덮어쓰기를 둔다. 계산·검색·검증은 순수 함수, 화면은 그 결과만 그린다. 학교 서버·Firestore 요청은 없다.

**Tech Stack:** Flutter/Dart, shared_preferences, http, url_launcher(모두 기존 의존성). 자료 생성 도구는 Python + PyMuPDF(도구 전용, 앱 의존성 아님).

**Spec:** `docs/superpowers/specs/2026-12-12-academic-guide-design.md`

## Global Constraints

- 학교 서버(knue.ac.kr)·Firestore에 새 요청 없음. 원격은 GitHub Pages `…/academic/`만, 학사 화면을 열 때 하루 한 번.
- 새 앱 의존성 없음.
- 화면 위에 늘 보이는 문구(그대로): `학교 공식 안내가 아닙니다. 기준: {asOf 문서}. 최종 확인은 학과 사무실·학사관리과에서 하세요.`
- 로고·"공식" 표기 금지. "졸업 가능" 판정 문구 금지 — 결과는 "남은 것"·"확인할 것"만.
- 숫자·규칙마다 근거(문서명 + 조문 또는 쪽). 원문이 모호하면 `uncertain: true` + 사유를 화면에 "확인 필요"로.
- 입학년도 2022~2026만. 그 밖은 "아직 자료가 없어요" + 제보 메일.
- 학생 입력값은 기기에만. `kSettingKeys`에 넣지 않는다.
- 제보 메일: `mailto:knuemeal16486@gmail.com`, 제목 `[학사 길잡이] {화면} {입학년도} {학과}`(공백은 `%20`, `contactRequestMailUri`와 같은 방식).
- 확인 절차: `flutter analyze lib test`(error·warning 0) → `flutter test`(기존 google_fonts 5개 실패 외 통과) → `flutter build apk --debug`.
- 한 작업 = 한 커밋(feat/fix/docs/…), 커밋 끝에 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **덮어쓰기 파일이 깨졌거나 예전 것** — 화면은 에셋(또는 이전 캐시)으로 정상 표시돼야 한다. → Task 5 테스트 `rejects broken / schema-mismatch / older asOf`.
2. **입력 칸을 비우거나 0·음수·기준보다 큰 수** — 비운 칸은 0, 음수는 0, 초과분은 자유선택으로 넘어가고 남은 학점이 음수로 안 보인다. → Task 4 테스트 `clamps and carries overflow`.
3. **남은 학기 0 또는 비움** — 학기당 학점 줄을 숨기고 0으로 나누지 않는다. → Task 4 테스트 `no per-semester when semestersLeft is 0 or null`.
4. **프로필의 학과가 그 입학년도 자료에 없음**(예: 2025 신설 학과를 2022로 고름, 덮어쓰기로 학과 id 바뀜) — 학과를 다시 고르게 하고 죽지 않는다. → Task 5 테스트 `profile dept missing from year resets dept`.
5. **검색어에 공백·대소문자·조문 번호만**("제55조", "수강 신청") — 공백 무시 부분 일치로 찾는다. → Task 2 테스트 `search ignores spaces and matches article number`.

---

### Task 1: 자료 모델과 파싱·검증

**Files:**
- Create: `lib/academic_data.dart`
- Test: `test/academic_data_test.dart`

**Interfaces:**
- Produces:
  - `const int kAcademicSchema = 1;`
  - `class Cite { final String doc; final String? article; final int? page; final String label; }` — `label` 예: `학칙 제55조`, `2026 교육과정 33쪽`.
  - `class ReqRow { final List<String> path; final int? credits; final String printed; final String? note; final bool input; }` — `credits` null이면 P/F 등 숫자 아님(체크 항목으로 감). `input`: 계산 입력 칸이 되는 맨 아래 영역.
  - `class DoubleColumn { final String id; final String label; final Map<String, int> credits; final Map<String, String> printed; final bool uncertain; }` — 키는 `path.join('>')`.
  - `class ReqTemplate { final String id; final String title; final int page; final List<ReqRow> rows; final List<DoubleColumn> doubleColumns; final List<String> footnotes; }` — id: `kindergarten|elementary|secondary|education|specialKinder|specialElem|specialSecondary`.
  - `class Dept { final String id; final String name; final String template; final int? college; final List<Rule> rules; final bool selectable; }`
  - `class Rule { final String text; final Cite cite; final String? quote; final bool uncertain; final String? uncertainWhy; }`
  - `class YearChecks { final int firstAid; final int aptitude; final int genderEquality; final int serviceHours; final double gpaTotal; final double gpaTeaching; final double gpaMajor; final int majorScore; final int teachingScore; }`
  - `class YearData { final int year; final int graduationCredits; final String source; final List<Rule> rules; final Map<String, ReqTemplate> templates; final List<Dept> departments; final YearChecks checks; }`
  - `class Requirements { final String asOf; final Map<int, YearData> years; }`
  - `class Topic { final String id; final String title; final String intro; final List<Rule> rules; }` / `class Topics { final String asOf; final List<Topic> topics; }`
  - `class RegArticle { final String id; final String no; final String title; final List<String> paras; final List<String> notes; }`
  - `class RegTable { final String id; final String title; final String? afterArticle; final List<String> columns; final List<List<String>> rows; }`
  - `class RegDoc { final String id; final String title; final String amended; final String source; final List<RegArticle> articles; final List<RegTable> tables; }` / `class Regulations { final String asOf; final List<RegDoc> docs; }`
  - `class AcademicBundle { final Requirements requirements; final Topics topics; final Regulations regulations; }`
  - `Requirements parseRequirements(Map<String, dynamic> j)`, `Topics parseTopics(...)`, `Regulations parseRegulations(...)` — 모두 `schema != kAcademicSchema`나 필수 키 없음이면 `FormatException`.
  - `Object parseAcademicFile(String name, String raw)` — name은 `requirements.json|topics.json|regulations.json`, 디코드+해당 parse, 실패 시 `FormatException`.
  - `Future<AcademicBundle> loadAcademicAssets(AssetBundle bundle)` — `assets/academic/*.json`.

- [ ] **Step 1: 실패하는 테스트 작성** — `test/academic_data_test.dart`에 작은 JSON 세 개(인라인 문자열)로:
  - `parses minimal requirements` — 2026 한 해, `secondary` 틀 행 2개, 학과 1개 → `years[2026]!.graduationCredits == 135`, `templates['secondary']!.rows.first.path == ['교양','청람인성']`.
  - `rejects schema mismatch` — `schema: 2` → `throwsFormatException`.
  - `rejects missing key` — `years` 없음 → `throwsFormatException`.
  - `parseAcademicFile routes by name` — `'topics.json'` → `isA<Topics>()`, 모르는 이름 → `throwsFormatException`.
- [ ] **Step 2: 실행해 실패 확인** — `flutter test test/academic_data_test.dart` → 컴파일 실패(파일 없음).
- [ ] **Step 3: 구현** — 위 클래스·함수. 필드 이름은 JSON 키와 같게(`path`, `credits`, `printed`, `doubleColumns` …). 타입이 틀리면 `FormatException`(cast 실패를 잡아 감싼다).
- [ ] **Step 4: 통과 확인** — 같은 명령 → PASS.
- [ ] **Step 5: 커밋** — `feat(academic): 학사 자료 모델과 파싱`.

### Task 2: 자료 만들기 — 규정·주제 + 검색

**Files:**
- Create: `tool/build_academic.py`(원문 PDF 폴더를 인자로, `--part regulations|requirements`), `tool/academic_src/fixes.json`(사람 손질: 표, 띄어쓰기 교정, uncertain 사유), `assets/academic/regulations.json`, `assets/academic/topics.json`
- Modify: `pubspec.yaml`(assets에 `assets/academic/` 세 파일), `lib/academic_data.dart`(검색 함수 추가)
- Test: `test/academic_regulations_test.dart`

**Interfaces:**
- Consumes: Task 1 모델.
- Produces:
  - `class ArticleHit { final RegDoc doc; final RegArticle article; final String snippet; }`
  - `List<ArticleHit> searchArticles(Regulations regs, String query)` — 공백 제거·소문자 비교, 조문 번호(`제55조`)·제목·본문 부분 일치, 제목 일치가 먼저, 최대 50건. 빈 검색어 → 빈 목록.
  - `RegArticle? findArticle(Regulations regs, String docId, String articleId)`

자료 범위(2026학년도 참고자료 + 학칙 전문 제882호): 문서 id `charter`(학칙), `academic`(학사관리 규정), `transfer_credit`(타대학 학점인정), `double_major`(복수전공 지침, 별첨 선발 기준표 포함), `transfer_student`(편입학자 학점인정), `practicum`(교육실습 운영 지침), `seasonal`(계절수업 운영 지침), `deferral`(졸업유예 지침), `micro_major`(소단위 전공과정 지침). 설치령·강좌 개설 세부 기준은 넣지 않는다. 손으로 넣는 표: 학칙 제63조 성적등급, 학사관리 제52조 환산표·분포표, 제70조 휴학 기간, 계절수업 수강료(학점당 48,000/46,000원), 복수전공 학과별 선발 기준, 교육실습 이수 구분. 쪽 머리 글자(`설/치/령` 등)·쪽 번호 줄 제거, 문장 이어 붙이기, `<개정 …>`는 `notes`로.

주제(`topics.json`, id 고정): `double_major`, `seasonal`, `teacher_cert`, `thesis_deferral`, `leave_return`, `grades`, `registration_cap`, `tuition_refund`, `practicum`. 각 규칙은 조사 결과(scratchpad `recon_results.json`의 regs.topics)를 원문과 대조해 쓴다. 문서끼리 다른 것은 `uncertain`(계절수업 취소 기한 세 가지, 폐강 기준 두 가지, 교육실습 지침 개정일, 동점자 기준 삭제 여부, 화학교육 "(2026 선발)" 행).

- [ ] **Step 1: 실패하는 테스트 작성** — `test/academic_regulations_test.dart`(에셋을 `rootBundle`로 읽음, `TestWidgetsFlutterBinding.ensureInitialized()`):
  - `every topic cite points to an existing article` — 모든 topic rule의 `cite.article`이 있으면 `findArticle(...) != null`.
  - `all nine docs present` — 위 id 9개.
  - `charter 55 is 수강 신청 학점` — `findArticle(regs,'charter','55')!.title == '수강 신청 학점'`.
  - `search ignores spaces and matches article number` — `searchArticles(regs,'수강 신청')`과 `'수강신청'`의 첫 결과가 같고, `'제55조'` 결과에 charter 55가 있다.
  - `no page-header noise` — 모든 문단에 `RegExp(r'^\S$', multiLine: true)`(한 글자 줄)과 `- \d+ -`이 없다.
- [ ] **Step 2: 실패 확인** — `flutter test test/academic_regulations_test.dart` → FAIL(에셋 없음).
- [ ] **Step 3: 도구 작성·실행** — `python3 -m venv` 환경(scratchpad, PyMuPDF)에서 `python -I tool/build_academic.py <PDF 폴더> --part regulations` → `assets/academic/regulations.json`. 조문 자르기 정규식 `^제\d+조(의\d+)?\(`. `fixes.json` 적용. 주제는 손으로 `assets/academic/topics.json`에 쓴다.
- [ ] **Step 4: 검색 함수 구현** — `lib/academic_data.dart`에 위 시그니처.
- [ ] **Step 5: 원문 대조** — 주제 규칙마다 원문 쪽을 열어 확인하고 `docs/academic_audit.md`에 표(주제·규칙·근거·쪽·확인함)로 남긴다.
- [ ] **Step 6: 통과 확인** — 같은 명령 → PASS.
- [ ] **Step 7: 커밋** — `feat(academic): 규정 조문·주제 자료와 검색`(커밋 본문에 PyMuPDF는 도구 전용이라고 적는다).

### Task 3: 자료 만들기 — 졸업요건 5개년

**Files:**
- Modify: `tool/build_academic.py`(`--part requirements`), `tool/academic_src/fixes.json`, `docs/academic_audit.md`
- Create: `assets/academic/requirements.json`
- Test: `test/academic_requirements_test.dart`

**Interfaces:**
- Consumes: Task 1 모델.
- Produces: `assets/academic/requirements.json` — 2022·2023·2024·2025·2026 다섯 해, 해마다 `templates`(그해 [별표1]에 있는 틀만), `departments`(목차 7. 전공과정의 학과 전부, 반도체·바이오는 `selectable: false`. 특수교육과는 트랙별 세 항목 `special_kinder`·`special_elem`·`special_secondary` — 이름 `특수교육과(유아특수)` 등, 각 트랙 틀로 연결), `checks`, `rules`(지침 제11~17조·부칙 요약).

값 고정(원문 확인됨): 졸업학점 2022·2023·2024 = 140, 2025·2026 = 135(2024 이하 입학자는 부칙 ②의 "135 적용할 수 있다"를 `uncertain` rule로). 2022 교양 25/교직 24/중등 자유선택 25… 는 원문 [별표1]에서 그대로 옮긴다. `checks`: firstAid 2, aptitude 2, genderEquality 4, serviceHours 60, gpaTotal 2.1, gpaTeaching 2.5, gpaMajor 2.1, majorScore 75, teachingScore 80(학사관리 규정 제69조의5, 학칙 제63조②). 통합과학 47/57 불일치, 초등 심화 트랙 선택 방법, 복수전공 괄호 칸은 `uncertain`.

- [ ] **Step 1: 실패하는 테스트 작성** — `test/academic_requirements_test.dart`:
  - `five years present` — `years.keys` == {2022..2026}.
  - `graduation credits` — 2022·2023·2024 → 140, 2025·2026 → 135.
  - `template main rows sum to graduation credits` — 해마다 틀마다 `credits != null`인 맨 아래 행(`input == true`) 합 == `graduationCredits`. (어긋나면 원문 확인 후 fixes에 사유와 함께 고친다.)
  - `every selectable dept maps to an existing template` — `templates.containsKey(dept.template)`.
  - `2026 secondary rows` — 교양 23, 교직 26, 전공 57, 자유선택 29(경로 합으로 확인).
- [ ] **Step 2: 실패 확인** — `flutter test test/academic_requirements_test.dart` → FAIL.
- [ ] **Step 3: 생성** — `python -I tool/build_academic.py <PDF 폴더> --part requirements`. 별표1은 `page.find_tables()`로 읽고, 안 되는 칸은 `fixes.json`. 학과별 전공 규칙(과목표 아래 ※ 문장)은 원문 그대로 `rules`에.
- [ ] **Step 4: 원문 대조** — 해마다 틀마다 숫자를 원문 쪽과 대조, `docs/academic_audit.md`에 추가.
- [ ] **Step 5: 통과 확인** → PASS.
- [ ] **Step 6: 커밋** — `feat(academic): 2022~2026 졸업요건 자료`.

### Task 4: 학점 계산 (순수 함수)

**Files:**
- Create: `lib/academic_progress.dart`
- Test: `test/academic_progress_test.dart`

**Interfaces:**
- Consumes: `ReqTemplate`, `DoubleColumn`, `YearChecks` (Task 1).
- Produces:
  - `class AreaProgress { final String key; final List<String> path; final int required; final int earned; final int remaining; }`
  - `class CheckItem { final String id; final String label; final String target; final bool? done; final bool uncertain; }`
  - `class GraduationProgress { final List<AreaProgress> areas; final int totalRequired; final int totalEarned; final int totalRemaining; final int? perSemester; final int cap; final bool overCap; final List<CheckItem> checks; final List<String> notes; }`
  - `class ProgressInput { final Map<String, int> earned; final Map<String, num> checkValues; final Set<String> checkedRules; final int? semestersLeft; final double? lastGpa; }` — `checkValues` 키: `firstAid`, `aptitude`, `genderEquality`, `serviceHours`, `gpaTotal`, `gpaTeaching`, `gpaMajor`, `majorScore`, `teachingScore`.
  - `GraduationProgress computeGraduationProgress({required ReqTemplate template, required int graduationCredits, required YearChecks checks, required ProgressInput input, DoubleColumn? doubleColumn})`
  - `DoubleColumn? pickDoubleColumn(ReqTemplate target, String mainTemplateId)` — 주전공이 특수 트랙이고 target에 그 트랙 열이 있으면 그 열(대개 `uncertain`), 아니면 `general` 열.

규칙:
- 입력 음수·없음 → 0. 영역 `remaining = max(0, required − earned)`, 초과분 합은 `자유선택` 영역의 earned에 더한다(지침 제16조). 전공 기본 초과분은 같은 과정의 선택 영역으로 먼저(제14조③).
- `doubleColumn`이 있으면: 그 열의 각 칸을 `복수전공>…` 영역으로 더하고, `자유선택` required를 0으로(제15조③). 주전공 `elementary`면 `전공>심화과정` required도 0. 열이 `uncertain`이면 notes에 "복수전공 학점은 학과 사무실에 확인하세요".
- `totalRequired = max(graduationCredits, Σ area.required)`, `totalEarned = Σ min(earned, required)` + 자유선택으로 넘어간 초과분(자유선택 required까지), `totalRemaining = max(0, totalRequired − totalEarned)`.
- `cap = (lastGpa ?? 0) >= 3.1 ? 24 : 21`. `semestersLeft`가 null·0이면 `perSemester = null`, 아니면 `ceil(totalRemaining / semestersLeft)`, `overCap = perSemester > cap`(over면 notes에 계절학기 학기당 6학점 안내).
- checks: 응급처치·적성·성인지·교육봉사 시간·평점 3개·교원자격 점수 2개를 `YearChecks` 기준으로, 값이 없으면 `done: null`. P/F 행(`credits == null`)과 학과 rule은 `checkedRules`로 `done`.

- [ ] **Step 1: 실패하는 테스트 작성** — 인라인 2026 중등 틀(교양 3행 3/6/14, 교직 3행 12/8/6, 전공 4행 3/6/18/30, 자유선택 29, 사도교육 P/F):
  - `empty input` — `totalRequired == 135`, `totalRemaining == 135`.
  - `clamps and carries overflow` — 교양>청람탐구 earned 20(기준 14) → 그 영역 remaining 0, 자유선택 earned 6; 음수 −5 입력 → 0.
  - `basic overflow goes to elective first` — 교과내용>기본 earned 24(기준 18) → 교과내용>선택 earned += 6.
  - `double major adds column and drops free elective` — general 열 전공 50 → totalRequired == 23+26+57+50 == 156, 자유선택 required 0.
  - `elementary double major drops deepening` — 초등 틀 + 열 → `전공>심화과정` required 0.
  - `per-semester and cap` — remaining 90, semestersLeft 4 → perSemester 23, cap 21, overCap true; lastGpa 3.2 → cap 24, overCap false.
  - `no per-semester when semestersLeft is 0 or null` — perSemester null.
  - `checks use year values` — firstAid 1 입력 → done false, target `2회`.
- [ ] **Step 2: 실패 확인** — `flutter test test/academic_progress_test.dart` → FAIL.
- [ ] **Step 3: 구현** — 위 시그니처·규칙.
- [ ] **Step 4: 통과 확인** → PASS.
- [ ] **Step 5: 커밋** — `feat(academic): 졸업까지 남은 학점 계산`.

### Task 5: 프로필·입력 저장과 원격 덮어쓰기

**Files:**
- Create: `lib/academic_store.dart`
- Modify: `.github/workflows/collect-notices.yml`(사이트 만들 때 `cp -r tool/feed_site/academic site/academic`), `tool/feed_site/academic/index.json`(`{"schema":1,"files":{}}`)
- Test: `test/academic_store_test.dart`

**Interfaces:**
- Consumes: Task 1(`parseAcademicFile`, `AcademicBundle`, `loadAcademicAssets`), Task 4(`ProgressInput`), `NoticeFeedSettings.base`.
- Produces:
  - `class AcademicProfile { final int admissionYear; final String deptId; final bool transfer; final String? doubleDeptId; Map<String,dynamic> toJson(); factory AcademicProfile.fromJson(Map<String,dynamic>); }`
  - prefs 키 상수: `kAcademicProfileKey = 'academic_profile'`, `kAcademicInputKey = 'academic_input'`, `kAcademicRemoteCheckedKey = 'academic_remote_checked'`, `kAcademicRemoteHashesKey = 'academic_remote_hashes'`, 파일 캐시 `'academic_remote_' + name`.
  - `AcademicProfile? validProfile(AcademicProfile? p, Requirements r)` — 연도 없음 → null, 학과가 그해에 없거나 `selectable == false` → 같은 연도에 `deptId: ''`(학과 다시 고르기), `doubleDeptId`가 없으면 null로.
  - `String academicBaseFrom(String feedBase)` — 끝의 `/feed` → `/academic`, 아니면 `$feedBase/academic`. 끝 `/` 제거.
  - `bool shouldCheckRemote(DateTime? lastChecked, DateTime now)` — null이거나 24시간 지남.
  - `String? newerOverride({required String assetAsOf, required String remoteAsOf})` — remote가 같거나 더 최신(ISO 날짜 문자열 비교)일 때만 remote 쪽 반환.
  - `class AcademicRepository { static final ValueNotifier<AcademicBundle?> bundle; static Future<void> load(AssetBundle assets); static Future<void> syncRemote({http.Client? client, DateTime? now}); static Future<AcademicProfile?> readProfile(); static Future<void> saveProfile(AcademicProfile); static Future<ProgressInput> readInput(); static Future<void> saveInput(ProgressInput); }`
  - `ProgressInput`에 `toJson()`/`fromJson()`을 이 파일의 확장 함수로(`progressInputToJson`, `progressInputFromJson`).

동작: `load`는 에셋 → 캐시된 덮어쓰기(검증 통과 + `newerOverride`)로 `bundle`을 채운다. `syncRemote`는 `shouldCheckRemote`가 참일 때만 `index.json`을 받고, 해시가 바뀐 파일만 받아 `parseAcademicFile`로 검증 → 통과하면 캐시·해시 저장 후 `bundle` 갱신. 어떤 실패든 로그만 남기고 기존 bundle 유지. 타임아웃 10초. 에러로 체크 시각을 갱신하지 않는다(다음 열기 때 재시도).

- [ ] **Step 1: 실패하는 테스트 작성** — `SharedPreferences.setMockInitialValues`, `http/testing.dart`의 `MockClient`:
  - `profile round trip`.
  - `profile dept missing from year resets dept` — 2022에 없는 학과 → `deptId == ''`, 없는 연도 → null.
  - `academicBaseFrom` — `'https://x.github.io/knue.mate/feed'` → `'https://x.github.io/knue.mate/academic'`, `'https://y/z/'` → `'https://y/z/academic'`.
  - `shouldCheckRemote` — 23시간 → false, 25시간 → true, null → true.
  - `rejects broken / schema-mismatch / older asOf` — MockClient가 index(해시 바뀜) + 깨진 JSON / `schema:2` / 에셋보다 오래된 asOf를 줄 때 `bundle`은 에셋 그대로, 정상 파일일 때만 바뀐다.
  - `does not refetch within a day` — 두 번째 `syncRemote`에서 요청 0건.
  - `academic keys are not settings` — `PreferencesService.kSettingKeys`에 `academic_` 접두 키 없음.
- [ ] **Step 2: 실패 확인** — `flutter test test/academic_store_test.dart` → FAIL.
- [ ] **Step 3: 구현.**
- [ ] **Step 4: 통과 확인** → PASS.
- [ ] **Step 5: 커밋** — `feat(academic): 프로필 저장과 수집 사이트 덮어쓰기`.

### Task 6: 화면

**Files:**
- Create: `lib/academic_guide_screen.dart`(진입·프로필·섹션 목록), `lib/academic_widgets.dart`(요건표, 계산 화면, 주제 카드, 규정 목록·조문·검색)
- Modify: `lib/home_screen.dart:1273-1284`(캠퍼스런 빠른 메뉴 → 학사: 아이콘 `Icons.school_rounded`, label `학사`, caption `졸업·규정`, tint `KnueTokens.categoryColor('학사', isDark)`, 화면 `AcademicGuideScreen()`)
- Test: `test/academic_guide_screen_test.dart`, `test/academic_preview.dart`(→ `build/academic_preview*.png`, 밝게/어둡게)

**Interfaces:**
- Consumes: Task 1~5 전부(`AcademicRepository`, `computeGraduationProgress`, `pickDoubleColumn`, `searchArticles`, `findArticle`, `validProfile`).
- Produces: `class AcademicGuideScreen extends StatefulWidget { const AcademicGuideScreen({super.key, this.previewBundle}); final AcademicBundle? previewBundle; }` — `previewBundle`이 있으면 에셋·원격을 건너뛴다(테스트·미리보기용, 버스 탭 `previewBuses`와 같은 방식).

화면 내용:
- 맨 위 고정 안내 문구(Global Constraints 그대로)와 기준 문서.
- 프로필 칩 `{입학년도}학번 · {학과}`(+ `복수전공 {학과}`), 누르면 고르기 시트. 프로필 없으면 처음에 시트. 연도 칩 2021 이전 → "아직 자료가 없어요" + 제보 메일.
- 섹션 4개: 졸업요건(틀 표 + 학과 rules + 그해 rules), 내 학점 계산(입력 칸: `input` 행 + 남은 학기 + 직전 평점 + checks 값 + 체크 항목, 결과: 영역별 막대, 남은 총학점, 학기당 학점·상한 경고, notes, "졸업 판정은 포털 졸업 자가진단과 학과 사무실에서" 한 줄), 알아 둘 것(topics 카드, rule의 근거 누르면 조문 화면), 규정 찾아보기(문서 목록 + 검색창, 조문 화면은 문단·회색 notes·표).
- `uncertain` → 주황 "확인 필요" 칩, 누르면 사유.
- 프로필에 `transfer`가 켜져 있으면 알아 둘 것 맨 위에 편입생 카드(편입학자 학점인정 지침: 최대 70학점 인정, 수업연한 2년 — `transfer_student` 문서 조문 근거). 계산은 같다.
- 화면마다 아래 "내용이 틀렸어요" → 제보 메일(Global Constraints 형식).
- 색 상자 안 ListTile은 `Material(type: MaterialType.transparency)`로 감싼다(CLAUDE.md).
- 입력은 바뀔 때마다 `saveInput`(디바운스 500ms). 화면을 열 때 `AcademicRepository.syncRemote()`를 기다리지 않고 부른다.

- [ ] **Step 1: 실패하는 위젯 테스트 작성** — `previewBundle`에 Task 1 테스트의 작은 자료:
  - `shows disclaimer` — 안내 문구 텍스트가 있다.
  - `asks profile first` — 프로필 없음 → 고르기 시트의 `입학년도` 텍스트.
  - `calculator updates remaining` — 2026 중등 프로필로 교양>청람탐구 칸에 `14` 입력 → `남은 학점` 줄이 `121학점`.
  - `topic cite opens article` — 주제 카드의 `학칙 제55조` 탭 → 조문 제목 `수강 신청 학점`.
  - `search finds article` — 검색창 `수강신청` → 결과에 `제55조`.
  - `no 졸업 가능 wording` — 위젯 트리 어디에도 `졸업 가능` 없음.
- [ ] **Step 2: 실패 확인** — `flutter test test/academic_guide_screen_test.dart` → FAIL.
- [ ] **Step 3: 구현.**
- [ ] **Step 4: 통과 확인** → PASS. 미리보기 `flutter test test/academic_preview.dart`로 PNG를 보고 밝게/어둡게 글자 잘림·겹침이 없는지 확인.
- [ ] **Step 5: 홈 빠른 메뉴 교체** 후 `flutter analyze lib test`, `flutter test`, `flutter build apk --debug`.
- [ ] **Step 6: 커밋** — `feat(academic): 학사 길잡이 화면과 홈 진입`.

### Task 7: 문서

**Files:**
- Modify: `CLAUDE.md`(새 절 "학사 길잡이": 자료 세 파일과 다시 만드는 법 `python -I tool/build_academic.py <PDF 폴더> --part …`, 사람 손질 `tool/academic_src/fixes.json`, 덮어쓰기 = GitHub 웹에서 `tool/feed_site/academic/`의 파일과 `index.json` 해시를 고치면 다음 수집 회차(30분)에 반영, 원문 PDF는 저장소에 넣지 않음, 2021 이전 없음, 새 학년도 자료가 나오면 해 추가), `docs/RUNBOOK.md`(§ 학사 자료 오류 제보가 오면: 휴대폰으로 고치는 순서), `docs/CHANGELOG.md`(1.7.0 항목)
- Test: 없음(문서).

- [ ] **Step 1: 문서 작성.**
- [ ] **Step 2: 덮어쓰기 경로를 실제로 확인** — `tool/feed_site/academic/index.json`에 테스트 파일 하나를 올리는 대신, 워크플로 `cp` 줄이 있는지와 앱의 `academicBaseFrom(kNoticeFeedBase)`가 `https://knuemeal16486.github.io/knue.mate/academic`인지 테스트로 이미 확인됨을 적는다. 첫 배포 뒤 `curl -sI …/academic/index.json`이 200인지 RUNBOOK 체크 항목으로.
- [ ] **Step 3: 커밋** — `docs: 학사 길잡이 운영 방법`.
