# 출시 체크리스트

위에서부터 순서대로. 근거는 `CLAUDE.md`(확인 절차·강제 업데이트·iOS 빌드 번호 절).

## 0. 날짜 고르기

- [ ] **시험 기간과 개강 첫 2주에는 내지 않는다.** 문제가 생기면 가장 많은 사람이 가장 바쁠 때 막힌다.
- [ ] 출시 뒤 최소 3일은 고칠 수 있는 날로 잡는다(노트북이 있는 날).
- [ ] **2027년 2월 1일에 공개할 버전은 앱 아이콘을 원래대로 돌린다**(1주년 아이콘은 1월 안에만).
      `git log --oneline -- test/app_icon_test.dart`로 찾은 커밋을 `git revert`한다(이 줄도 같이 사라진다).
      1월 27일쯤 심사에 내되 App Store는 수동 출시, Play는 관리형 게시로 두었다가 2월 1일에 공개한다.
      그 버전부터는 1주년 시작 화면을 볼 날이 없으니 `SplashSpecial.anniversary`와 그림 두 장(0.9MB)도 지워도 된다.

## 1. 확인 절차 3종

```bash
flutter analyze lib test     # error·warning 0
flutter test                 # 전부 통과
flutter build apk --debug    # 실제로 빌드되는지
```

- [ ] 셋 다 통과(실패가 있으면 이유를 적고 넘긴다 — 예: 네트워크가 없어 google_fonts가 깨지는 지도 테스트)
- [ ] 규칙을 고쳤으면 에뮬레이터 검사:
  `firebase emulators:exec --only firestore --project demo-knue "node --test tool/rules_test/firestore.test.mjs"`

- [ ] 출시 빌드 준비 확인. 버스 키가 비었거나 안 쓰는 AI 열쇠가 들었거나 새 지도 주소가 빠지면 여기서 멈춘다(세종 노선 열쇠가 없는 것은 알리기만 한다):
  `dart run tool/check_release.dart --map3d=https://knue-mate-map3d.pages.dev/map3d/2/` (아이폰은 끝에 `--ios`)
- [ ] 안드로이드 출시 빌드에 새 지도 주소를 넣는다. 빼면 오류 없이 새 지도만 꺼진다:
  `flutter build appbundle --release --dart-define=MAP3D_URL=https://knue-mate-map3d.pages.dev/map3d/2/`
- [ ] Codemagic 빌드 인자에도 같은 `--dart-define`이 있다. 빌드 전 단계에 위 확인 명령을 넣는다.
  Codemagic의 `MY_ENV`에 안 쓰는 AI 열쇠가 남아 있어 `.env`를 만들 때 뺀다(2027-01-02에 여기서 멈췄다). 빌드 전 단계 전체:
  `echo "$MY_ENV" | grep -v -e GEMINI_API_KEY -e VWORLD_API_KEY > .env` 다음 줄에 `(cd ios && pod repo update)`, 그 뒤에 확인 명령.
- [ ] **출시용 빌드**를 실제 폰에 깔아 확인한다(디버그 빌드로는 안 드러난다):
  - 지도 탭을 열면 새 3D 지도가 바로 나온다. 검색창 왼쪽 단추로 닫으면 기존 지도가, 3D 버튼을 누르면 다시 새 지도가 나온다
  - 버스 시간표에서 몇 분 뒤 차에 알람을 걸면 그 시각에 울린다(앱을 끈 채로)
  - 이전 버전 위에 덮어 깔았을 때 지난 알람이 한꺼번에 울리지 않는다

## 2. 버전 이름·빌드 번호

- [ ] `pubspec.yaml`의 버전 이름을 올린다. **App Store에서 승인된 버전 이름은 다시 못 쓴다**
      ("train version is closed"·"must contain a higher version"으로 거부).
- [ ] `+N`(Android 빌드 번호)을 하나 올린다. Play에 올라간 번호보다 커야 한다.
- [ ] iOS 빌드 번호는 **Codemagic이 정한다**(빌드 횟수 + 200). pubspec의 `+N`은 iOS에선 무시된다.
      같은 번호를 다시 올리면 409로 거부된다.
- [ ] `docs/CHANGELOG.md`에 이번 버전 줄을 정리한다.

## 2-1. 해가 바뀔 때

- [ ] `lib/korean_holidays.dart`에 다음 해 공휴일을 넣는다(월력요항은 보통 6월 말에 나온다).
- [ ] `lib/legal_tips.dart`의 최저임금, `lib/housing_model.dart`의 `kDormCosts`·`kDormCostTerm`(새 학기 공지 뒤).
- [ ] 새 입학년도 졸업요건(`tool/build_academic.py`), 다음 학년도 학사일정.
- [ ] Apple 개발자 멤버십과 iOS 배포 인증서 만료일(`docs/RUNBOOK.md`).

## 3. iPad 릴리스 빌드 확인

Apple은 iPhone 앱도 iPad에서 심사한다(2026-11 iPad 위젯 흰 화면 선례).

- [ ] TestFlight 빌드를 iPad에서 켠다: 첫 화면·하단 탭 전부·가로 회전
- [ ] 공유 시트(식단 공유·1주년 카드 공유)가 팝오버로 제자리에 뜬다
- [ ] 홈 위젯(식단·버스·공지·곧 떠나는 차)이 흰 화면이 아니다
- [ ] 위치 권한 문구(버스 가까운 정류장, 3D 캠퍼스맵 내 위치)·추적 권한(ATT) 창이 뜬다

## 4. 제출

- [ ] **양 스토어를 같은 주에** 제출한다(강제 업데이트·공지 시점을 맞추려고).
- [ ] 스토어 "이번 버전 새 기능" 문구(한국어, 4줄 이내).
- [ ] 개인정보·데이터 수집이 바뀌었으면 Play 데이터 보안·App Store 개인정보 라벨·개인정보처리방침을 먼저 고친다.
- [ ] `firestore.rules`가 바뀌었으면 에뮬레이터 검사를 통과한 뒤에만 반영한다.
- [ ] Play는 단계적 출시면 비율을 적어 둔다.

## 5. 출시 뒤

- [ ] 두 스토어에서 **실제로 새 버전을 받을 수 있는지** 휴대폰으로 확인한다(단계적 출시 100% 포함).
- [ ] 그 뒤에만 Firestore `app_settings/app_version`의 그 플랫폼 번호(`androidBuild`·`iosBuild`)를 올린다.
      심사 중·단계적 출시 중에 올리면 새 버전이 없는 사람이 업데이트 창에 갇힌다(`docs/RUNBOOK.md` §5).
- [ ] 학교 서버 요청 방식·주기·User-Agent가 바뀌었으면 정보전산원에 알린다(CLAUDE.md "학교 서버 부담").
