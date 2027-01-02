# KNUE Mate 비상 런북

휴대폰만 있을 때 보는 문서다. 모든 조치는 휴대폰 브라우저(Firebase 콘솔, GitHub,
cron-job.org)로 끝난다. 각 절은 **증상 → 확인할 곳 → 조치 → 되돌리기 → 사용자 영향** 순서.
자세한 배경은 저장소의 `CLAUDE.md`.

Firestore 문서는 Firebase 콘솔 → Firestore Database → 데이터에서 고친다
(휴대폰에선 브라우저 메뉴의 "데스크톱 사이트"를 켜면 편하다).

---

## §1. 공지 수집 멈춤

**증상** — "공지 수집이 N시간째 멈춤 — RUNBOOK §1" 메일(공지 수집 감시 워크플로),
cron-job.org 실패 메일, 앱에 "공지 갱신이 늦어지고 있어요".

**확인할 곳**
1. GitHub 앱 → 저장소 → Actions → "공지 수집". 최근 실행이 있나, 빨간가.
2. 실행이 **아예 없으면** 타이머 문제 → cron-job.org → 작업 기록. 401/403이면 토큰 만료.
3. 실행이 **빨가면** 실행 화면의 오류 줄을 본다. 학교 서버 한두 곳의 시간 초과는 다음 회차에 저절로 메워진다.

**조치 A — 토큰 만료(가장 흔함)**
1. github.com → 설정 → Developer settings → Fine-grained tokens → 새로 만들기.
   - 저장소: `knue.mate` **하나만**. 권한: Actions **읽기·쓰기**만. 만료: 1년.
2. cron-job.org → 해당 작업 → 고급 → 헤더 `Authorization: Bearer <새 토큰>`으로 바꾼다
   (`X-GitHub-Api-Version: 2026-03-10`은 그대로 둔다).
3. "지금 실행"을 누르고 GitHub Actions에 새 실행이 생기는지 본다(응답 200).
4. 옛 토큰은 GitHub에서 지운다. 아래 만료일 표를 고친다.

**조치 B — 수집기가 오래 못 고쳐질 때만: 비상 직접 모드**
- Firestore `app_settings/notice_feed`에 `direct`(불리언) = `true`.
- 앱을 새로 켤 때부터 기기가 **보고 있는 게시판만** 학교에서 직접 받는다(게시판마다 30분 간격).
  학교 부담이 다시 생기므로 며칠 넘게 쓰지 않는다.

**되돌리기** — `direct`를 `false`로 바꾸거나 필드를 지운다(다음 실행부터).

**사용자 영향** — 멈춰도 앱은 마지막으로 받은 공지를 보여 주고 지연 안내만 띄운다.
기기가 학교로 몰려가지 않는다(학교 요청 사항).

**60일 규칙** — 공개 저장소는 60일 동안 커밋이 없으면 GitHub **예약 실행**이 꺼진다.
꺼지는 건 예약 실행뿐이다. 수집과 **공지 수집 감시** 둘 다 cron-job.org가 부르므로 계속 돈다
(감시는 2026-12-12부터 — 그 전엔 예약 실행만이라 하루 한두 번만 돌았다). 빈 커밋 자동화는 하지 않는다
(GitHub 약관 위반 선례).

**cron-job.org 작업 두 개**(같은 토큰을 쓴다 — 토큰을 바꾸면 **둘 다** 헤더를 고친다)

| 작업 | 시각 | 주소(POST) |
| --- | --- | --- |
| 공지 수집 | 매시 7·37분 | `https://api.github.com/repos/knuemeal16486/knue.mate/actions/workflows/collect-notices.yml/dispatches` |
| 공지 수집 감시 | 매시 23분 | `https://api.github.com/repos/knuemeal16486/knue.mate/actions/workflows/feed-health.yml/dispatches` |

둘 다 본문 `{"ref":"main"}`, 헤더 `Authorization: Bearer <토큰>`·`Accept: application/vnd.github+json`·
`X-GitHub-Api-Version: 2026-03-10`. 성공 응답은 200. cron-job.org가 통째로 멈추면 둘 다 멈추므로,
GitHub 예약 실행을 예비로 남겨 둔다(늦게라도 돈다).

---

## §2. Firestore 하루 한도 초과

**증상** — 저장(별점·제보·관리자 수정)이 끝나지 않고 계속 돈다(쓰기 한도).
식단·버스·자취방이 안 뜨거나 옛날 값만 나온다(읽기 한도).

**확인할 곳** — Firebase 콘솔 → Firestore → 사용량. 무료 한도는 하루 읽기 5만, 쓰기 2만.
평소 읽기는 하루 3만 안팎이다.

**미리 오는 경보**(2026-12-11 설정) — Cloud Monitoring 알림 정책 "Firestore 읽기 24시간 4만 건"
(프로젝트 knue-mate). 최근 24시간 읽기 합이 4만을 넘으면 knuemeal16486@gmail.com으로 메일이 온다.
5분마다 본다. 쓰기는 경보가 없다.

**조치**
- 무료 요금제(Spark)면 **한국 시각 오후 4~5시에 풀린다**. 기다리는 게 기본이다.
- 급하면 콘솔 → 사용량 및 결제 → Blaze로 바꾼다(무료 할당량은 그대로, 넘는 만큼만 과금).
  바꾸기 전에 예산 알림(월 1만 원)이 있는지 확인한다.

**되돌리기** — Blaze에서 Spark로 다시 내릴 수 있다(결제 설정).

**사용자 영향** — 식단은 기기 캐시 → 학교 API로 넘어가서 대개 보인다. 버스 실시간 위치는
공용 문서를 못 읽어 비거나 늦다(시간표는 앱에 들어 있어 보인다). 제보·별점 저장이 안 된다.

---

## §3. 식단 API 형식 변경·장애

**증상** — 식단 탭이 비거나 오류 카드가 뜬다. 학생 문의가 온다.

**확인할 곳** — 휴대폰 브라우저로
`https://www.knue.ac.kr/rssDietInfoList.do?siteSe=one&stdde=YYYYMMDD`(기숙사(사도교육원) 식당은 `one`, 교직원 식당은 `cafe`)를
열어 XML에 메뉴가 있나 본다. 앱은 응답의 날짜 범위·식당 이름이 요청과 다르면 버린다.

**조치** — 휴대폰으로 고칠 스위치는 없다. 형식이 바뀌었으면 귀국 후 `lib/meal_api.dart` 수정 + 새 버전.
학교 쪽 장애면 기다린다.

**사용자 영향** — 이미 받은 날짜는 기기 캐시·공용 캐시(`daily_meals`)에서 계속 보인다
(한 번 받으면 그 주 7일치가 채워진다). 새 주부터 비게 된다. 최악은 메뉴가 빈 카드나 오류 카드이고 앱이 죽지는 않는다.
홈 위젯도 그 주 데이터가 끝나면 빈다.

---

## §4. 버스 API 키 만료·하루 트래픽 한도

키는 공공데이터포털(data.go.kr)의 `BUS_API_KEY` 하나다. **키는 앱 안에 들어 있어서 바꾸려면 새 버전을 내야 한다.**
그래서 만료 전에 **같은 키로 "활용 연장"**을 신청한다(마이페이지 → 개발계정). 키가 바뀌지 않는다.

| 증상 | 원인 | 조치 |
| --- | --- | --- |
| 버스 탭 [실시간 위치] 맨 위 "가까운 정류장" 카드**만** 오류 | 정류소·도착정보 서비스의 하루 한도 | 자정에 풀린다. 기다린다 |
| 노선 카드의 차량 위치도 전부 비고, 가까운 정류장도 오류 | 키 만료·정지(모든 서비스) | data.go.kr 마이페이지에서 키 상태 확인 → 활용 연장. 이미 만료면 새 키 + 새 버전(귀국 후) |
| 일부 노선만 빔 | 그 노선 조회 실패 | 앱이 이전 값을 3분까지 잇는다. 대개 저절로 풀린다 |
| 정류장 화면은 되는데 **세종 버스의 노선 화면만** "버스 조회 키에 문제가 있어요"(청주 노선은 앱에 든 자료로 나온다) | `BUS_ROUTE_API_KEY`가 `.env`(Codemagic 포함)에 없거나 미승인 — 노선정보 서비스는 `BUS_API_KEY`로 안 열리고, 버스노선정보 활용 승인을 받은 계정의 키가 따로 필요하다 | 그 계정의 키를 `BUS_ROUTE_API_KEY`로 `.env`·Codemagic에 넣고 새 버전을 낸다(키는 앱 안에 있다) |

**사용자 영향** — 시간표·알람·홈 위젯은 앱에 든 시간표로 돌아서 영향이 없다. 실시간 위치만 빈다.

---

## §5. 강제 업데이트 스위치

**어디** — Firestore `app_settings/app_version`의 `androidBuild`·`iosBuild`(정수).
앱의 **빌드 번호**가 이보다 낮으면 닫을 수 없는 업데이트 창이 뜬다.

**규칙** — 새 버전을 **스토어에서 실제로 받을 수 있게 된 뒤에**, 그 플랫폼 번호만 올린다.
심사 중·단계적 출시 중에 올리면 스토어에 새 버전이 아직 없는 사람이 창에 갇힌다.
- Android 빌드 번호 = pubspec `+N`(1.6.8은 114).
- iOS 빌드 번호 = Codemagic이 정한 번호(App Store Connect → TestFlight에 보이는 번호, 1.6.7은 276).

**되돌리기** — 번호를 낮추거나 필드를 지운다. 문서가 없으면 아무 창도 안 뜬다.

**사용자 영향** — 번호가 높은 동안 옛 버전 사용자는 앱을 못 쓴다. 잘못 올리면 즉시 낮춘다.

---

## §6. 스토어 심사 반려

**선례** — iPad에서 위젯이 흰 화면(2026-11, `22bf8a5`에서 고침). Apple은 iPhone 앱도 iPad에서 돌려 본다.

**확인할 곳** — App Store Connect 앱 → 앱 심사 메시지(Resolution Center). Play Console → 정책 상태.

**조치**
- 코드 수정이 필요하면 귀국 후 처리한다. 출국 중엔 **이전 버전이 그대로 판매 중**이니 급하지 않다.
- 오해로 반려되면(재현 안 됨, 설명 부족) 아래 답장을 고쳐 보낸다.

```
Hello, thank you for the review.
We could not reproduce the issue on [device / iPadOS version].
Steps we tried: [1. … 2. …]. The app is a campus information app for
Korea National University of Education students; no login is required.
Could you share the exact device and steps? We will fix it promptly.
```

**사용자 영향** — 없음(새 버전만 늦어진다). 강제 업데이트 번호는 올리지 않는다(§5).

---

## §7. App Check 강제 후 정상 사용자가 막힐 때

**증상** — App Check를 강제(Enforce)한 뒤 식단·버스·자취방이 안 뜬다는 문의. 옛 버전(1.6.7 이하)은 토큰이 없다.

**확인할 곳** — Firebase 콘솔 → App Check → API → Cloud Firestore → 확인된 요청 비율.

**조치** — 같은 화면에서 Cloud Firestore(필요하면 Storage도) → **강제 해제(Unenforce)**. 몇 분 안에 풀린다.

**되돌리기** — 확인된 요청 비율이 충분히 오른 뒤 다시 강제한다.

**사용자 영향** — 강제 중엔 토큰 없는 기기의 Firestore 요청이 전부 거부된다(식단 공용 캐시·버스 공용 문서·자취방 시세).

---

## §8. 학사 길잡이 자료가 틀렸다는 제보

**증상** — 메일 제목 `[학사 길잡이] {화면} {입학년도} {학과}`. 졸업요건 학점·규정 조문·주제 카드 문장이 원문과 다르다.

**확인할 곳** — 원문(교육과정 안내 PDF의 그 쪽, 학교 홈페이지 규정집). 앱 화면의 "근거: … 쪽"이 원문 위치다.

**조치** — 휴대폰 브라우저로 GitHub 저장소:
1. `assets/academic/`에서 틀린 파일(`requirements.json`·`topics.json`·`regulations.json`)을 연다 → Raw → 전체 복사.
2. `tool/feed_site/academic/`에서 **Add file → Create new file**, 이름은 같은 파일 이름, 내용을 붙여 넣고 틀린 곳을 고친다.
   맨 위 `"asOf"`를 오늘 날짜(`2027-01-05` 형식)로 바꾼다. 자신 없는 값이면 그 항목에 `"uncertain": true`.
3. Commit(main). `index.json`은 건드리지 않는다(워크플로가 해시를 적는다).
4. 다음 수집 회차(30분 안) 뒤 `https://knuemeal16486.github.io/knue.mate/academic/index.json`에 그 파일 이름이 보이면 끝.
   기기는 학사 화면을 열 때 하루 한 번 확인하므로 사용자에게는 최대 하루 늦게 간다.

JSON이 깨지면 기기가 그 파일을 버리고 이전 자료를 쓴다(앱이 망가지지 않는다). 다음 앱 배포 때 고친 내용을 `assets/academic/`에
넣고 덮어쓰기 파일은 지운다.

**되돌리기** — `tool/feed_site/academic/`의 그 파일을 지운다. 이미 받은 기기는 그 파일을 계속 쓴다 — 되돌리려면 지우는 대신
원래 내용에 `asOf`만 오늘로 올려 다시 올린다.

**사용자 영향** — 자료 하나만 바뀐다. 학교 서버·Firestore 요청은 없다.

**첫 배포 뒤 한 번** — `curl -sI https://knuemeal16486.github.io/knue.mate/academic/index.json`이 200인지 본다
(워크플로의 `cp -r tool/feed_site/academic site/academic` 줄이 Pages에 올리는지).

---

## 만료일 표

값(토큰·키 자체)은 **절대 적지 않는다.** 날짜만 적는다.

| 항목 | 어디서 확인 | 만료일 | 갱신하면 할 일 |
| --- | --- | --- | --- |
| GitHub fine-grained 토큰(cron-job.org가 씀, 이름 `cron-job-collect-notices`) | github.com 설정 → Fine-grained tokens | 만료 없음(2026-12-11 확인, 지우면 끊김) | cron-job.org 헤더 교체(§1) |
| Apple Developer Program | developer.apple.com → 멤버십 | 2027-01-09(자동 갱신 아님, 캘린더 12/19·1/2 알림) | 자동 갱신 결제 확인 |
| iOS 배포 인증서·프로비저닝 프로파일 | developer.apple.com → Certificates / Codemagic 코드 서명 | 2027-02-24(캘린더 1/25 알림) | Codemagic 서명 다시 받기 |
| App Store Connect API 키(Codemagic 업로드) | App Store Connect → 사용자 및 액세스 → 키 | 만료 없음(지우면 끊김) | — |
| 공공데이터포털 `BUS_API_KEY` 활용기간 | data.go.kr 마이페이지 → 활용신청 현황 | TAGO 버스도착정보 2027-12-21 · 버스노선정보 2028-09-19(2026-12-12 확인, 캘린더 30일 전 알림) | **같은 키로 활용 연장**(§4) |
| 학교 메일·도메인 등 기타 | | | |
