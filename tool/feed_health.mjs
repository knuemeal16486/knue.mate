// 공지 수집 파일이 묵었는지 본다(.github/workflows/feed-health.yml이 매시 부른다).
//
// GitHub Pages의 index.json **하나만** 받는다. 학교 서버에는 절대 요청하지 않는다.
// 학교 대표 게시판(MAIN 그룹 — 기본 알림 게시판 4개 대학소식·학사공지·청람소양·
// 장학금이 다 여기 있다) 중 가장 오래된 마지막 수집이 3시간을 넘으면 실패한다.
// 3시간은 앱이 "공지 갱신이 늦어지고 있어요"를 띄우는 기준(kNoticeFeedStaleAfter)과 같다.
//
//   node tool/feed_health.mjs            # 실제 주소 확인
//   node --test tool/feed_health.test.mjs

import { pathToFileURL } from 'node:url';

export const FEED_INDEX_URL =
  'https://knuemeal16486.github.io/knue.mate/feed/index.json';
export const STALE_AFTER_MS = 3 * 60 * 60 * 1000;
export const WATCHED_GROUP = 'MAIN';

/// 판정. 순수 함수 — 테스트 대상. 결과의 message 첫 줄은 휴대폰 알림에서 바로 읽힌다.
export function checkFeed(index, now) {
  if (!index || index.version !== 1 || !Array.isArray(index.boards)) {
    return { ok: false, message: '공지 수집 파일을 읽을 수 없음 — RUNBOOK §1' };
  }
  const watched = index.boards.filter((b) => b && b.group === WATCHED_GROUP);
  if (watched.length === 0) {
    return { ok: false, message: `공지 수집 파일에 ${WATCHED_GROUP} 게시판이 없음 — RUNBOOK §1` };
  }
  let oldest = null;
  const never = [];
  for (const b of watched) {
    const at = typeof b.fetchedAt === 'string' ? Date.parse(b.fetchedAt) : NaN;
    if (Number.isNaN(at)) never.push(b.category);
    else if (oldest === null || at < oldest) oldest = at;
  }
  if (never.length > 0) {
    return { ok: false, message: `공지 수집 기록이 없는 게시판: ${never.join(', ')} — RUNBOOK §1` };
  }
  const ageMs = now - oldest;
  const hours = Math.floor(ageMs / 3600000);
  if (ageMs > STALE_AFTER_MS) {
    return { ok: false, message: `공지 수집이 ${hours}시간째 멈춤 — RUNBOOK §1` };
  }
  const minutes = Math.round(ageMs / 60000);
  return { ok: true, message: `공지 수집 정상 — 대표 게시판 ${watched.length}개, 가장 오래된 수집 ${minutes}분 전` };
}

async function main() {
  let index = null;
  try {
    const res = await fetch(FEED_INDEX_URL, { cache: 'no-store' });
    if (res.ok) index = await res.json();
  } catch {
    // 받지 못하면 index가 null로 남아 "읽을 수 없음"으로 실패한다.
  }
  const { ok, message } = checkFeed(index, Date.now());
  console.log(message);
  if (process.env.GITHUB_STEP_SUMMARY) {
    const { appendFileSync } = await import('node:fs');
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${message}\n`);
  }
  if (!ok) {
    // 실패 메일·Actions 화면에 첫 줄로 뜬다.
    console.log(`::error title=${message}::${message}`);
    process.exit(1);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main();
}
