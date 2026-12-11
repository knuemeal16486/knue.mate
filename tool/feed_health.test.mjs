import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkFeed } from './feed_health.mjs';

const now = Date.parse('2026-12-11T12:00:00Z');
const ago = (h) => new Date(now - h * 3600000).toISOString();
const index = (...boards) => ({ version: 1, generatedAt: ago(0), boards });
const main = (category, fetchedAt) => ({ group: 'MAIN', category, fetchedAt, ok: true });

test('신선하면 통과', () => {
  const r = checkFeed(index(main('학사공지', ago(0.5)), main('장학금', ago(1))), now);
  assert.equal(r.ok, true);
});

test('대표 게시판 하나라도 3시간을 넘으면 실패, 첫 줄에 시간과 런북', () => {
  const r = checkFeed(index(main('학사공지', ago(0.5)), main('장학금', ago(5.2))), now);
  assert.equal(r.ok, false);
  assert.equal(r.message, '공지 수집이 5시간째 멈춤 — RUNBOOK §1');
});

test('학과 게시판이 묵은 건 보지 않는다(대표 게시판만)', () => {
  const r = checkFeed(
    index(main('학사공지', ago(0.5)), { group: 'DEPT', category: '교육학과', fetchedAt: ago(30) }),
    now,
  );
  assert.equal(r.ok, true);
});

test('정확히 3시간은 아직 통과', () => {
  assert.equal(checkFeed(index(main('학사공지', ago(3))), now).ok, true);
});

test('수집 기록이 없는 대표 게시판은 실패', () => {
  const r = checkFeed(index(main('학사공지', null)), now);
  assert.equal(r.ok, false);
  assert.match(r.message, /학사공지/);
});

test('파일을 못 읽거나 형식이 다르면 실패', () => {
  assert.equal(checkFeed(null, now).ok, false);
  assert.equal(checkFeed({ version: 2, boards: [] }, now).ok, false);
  assert.equal(checkFeed(index(), now).ok, false);
});
