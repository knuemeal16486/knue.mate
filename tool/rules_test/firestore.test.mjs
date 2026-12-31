// Firestore 보안 규칙 검사. 실제 프로젝트에는 접속하지 않는다(demo-* + 에뮬레이터).
//   firebase emulators:exec --only firestore --project demo-knue "node --test tool/rules_test/firestore.test.mjs"
import test from 'node:test';
import assert from 'node:assert/strict';

const host = process.env.FIRESTORE_EMULATOR_HOST;
assert.ok(host, '에뮬레이터 안에서 실행해야 한다(위 명령)');
const root = 'projects/demo-knue/databases/(default)/documents';
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const token = (uid) =>
  `${b64({ alg: 'none', typ: 'JWT' })}.${b64({ sub: uid, user_id: uid, iat: 0, aud: 'demo-knue', iss: 'https://securetoken.google.com/demo-knue', firebase: { sign_in_provider: 'anonymous' } })}.`;
const value = (v) =>
  v === null ? { nullValue: null }
  : v instanceof Date ? { timestampValue: v.toISOString() }
  : Array.isArray(v) ? { arrayValue: { values: v.map(value) } }
  : typeof v === 'number' ? (Number.isInteger(v) ? { integerValue: `${v}` } : { doubleValue: v })
  : typeof v === 'boolean' ? { booleanValue: v }
  : typeof v === 'string' ? { stringValue: v }
  : { mapValue: { fields: fields(v) } };
const fields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, value(v)]));

// auth: uid 문자열, 'owner'(규칙 무시), null(로그인 안 함). time: 서버 시각으로 채울 필드.
async function commit(auth, writes) {
  const headers = { 'content-type': 'application/json' };
  if (auth) headers.authorization = `Bearer ${auth === 'owner' ? 'owner' : token(auth)}`;
  const r = await fetch(`http://${host}/v1/${root}:commit`, { method: 'POST', headers, body: JSON.stringify({ writes }) });
  const body = await r.text();
  if (r.ok) return true;
  assert.equal(r.status, 403, body);
  return false;
}
const set = (auth, path, data, time) =>
  commit(auth, [{
    update: { name: `${root}/${path}`, fields: fields(data) },
    ...(time && { updateTransforms: [{ fieldPath: time, setToServerValue: 'REQUEST_TIME' }] }),
  }]);
const del = (auth, path) => commit(auth, [{ delete: `${root}/${path}` }]);
const ok = async (p) => assert.equal(await p, true, '허용돼야 한다');
const no = async (p) => assert.equal(await p, false, '거부돼야 한다');

test.before(async () => {
  await set('owner', 'app_config/admin', { password: 'secret' });
  await ok(set('boss', 'admin_grants/boss', { token: 'secret' }, 'grantedAt'));
});

test('관리자 권한', async () => {
  await no(set('a', 'admin_grants/a', { token: 'wrong' }));
  await no(set('a', 'admin_grants/b', { token: 'secret' }));
  await no(set('a', 'admin_grants/boss', { token: 'secret' }));
  for (const c of ['club_events', 'sponsors', 'app_settings', 'notices', 'knue_buildings', 'bus_stops', 'bus_timetables', 'housing_building_overrides', 'housing_landmarks']) {
    await no(set('a', `${c}/x`, { name: 'x' }));
    await ok(set('boss', `${c}/x`, { name: 'x' }));
  }
  await no(set('boss', 'app_config/admin', { password: 'x' }));
});

test('별점', async () => {
  const r = (uid, more = {}) => ({ fingerPrint: uid, date: '2026-11-29', source: 'a', mealType: 'lunch', rating: 4.5, ...more });
  const id = (uid) => `meal_ratings/2026-11-29_a_lunch_${uid}`;
  await no(set(null, id('u1'), r('u1'), 'createdAt'));
  await ok(set('u1', id('u1'), r('u1', { servingStyle: 'self' }), 'createdAt'));
  await no(set('u1', id('u1'), r('u1', { rating: 1 }), 'createdAt')); // 다시 투표
  await no(set('u1', id('u2'), r('u2'), 'createdAt')); // 남의 자리
  await no(set('u3', id('u3'), r('other'), 'createdAt'));
  await no(set('u4', id('u4'), r('u4', { rating: 100 }), 'createdAt'));
  await ok(set('u5', 'meal_ratings/randomOldAppId', r('1730000000000'), 'createdAt')); // 구버전
  await no(del('u1', id('u1')));
});

test('자취방 제보', async () => {
  const r = (more = {}) => ({ buildingId: 't1', deposit: 100, monthlyRent: 30, features: [], ...more });
  await ok(set('a', 'housing_reports/r1', r({ maintenanceFee: 5, oneRoomId: 'o', roomType: 'oneRoom', review: '좋음', drawbacks: ['소음'], includedUtilities: ['수도'] }), 'reportedAt'));
  await ok(set('a', 'housing_reports/r2', r({ deposit: 0, monthlyRent: 0, contactPhone: '010-0000-0000' }), 'reportedAt'));
  await ok(set('a', 'housing_reports/r2b', r({ contactPhone: '010-0000-0000 (사장님), 043-000-0000' }), 'reportedAt'));
  await no(set('a', 'housing_reports/r2c', r({ contactPhone: '010-0000-0000 https://ad.example' }), 'reportedAt'));
  await no(set('a', 'housing_reports/r2d', r({ contactPhone: '광고 문구' }), 'reportedAt'));
  await no(set('a', 'housing_reports/r3', r({ monthlyRent: 99999 }), 'reportedAt'));
  await no(set('a', 'housing_reports/r4', r({ extra: 1 }), 'reportedAt'));
  await no(set('a', 'housing_reports/r5', r({ reportedAt: new Date('2099-01-01T00:00:00Z') }))); // 기기가 정한 시각
  await no(del('a', 'housing_reports/r1'));
  await ok(del('boss', 'housing_reports/r1'));
});

test('식단 캐시', async () => {
  const m = { date: '2026-11-29', source: 'a', meals: { lunch: ['밥'] }, cacheVersion: 2 };
  await ok(set('a', 'daily_meals/2026-11-29_a', m, 'lastUpdated'));
  await no(set('a', 'daily_meals/junk', m, 'lastUpdated'));
  await no(set('a', 'daily_meals/2026-11-29_a', { ...m, lastUpdated: new Date(2090, 0) }));
  await no(set(null, 'daily_meals/2026-11-29_a', m, 'lastUpdated'));
});

test('버스 위치', async () => {
  const s = { summaries: [{ id: 513 }] };
  await ok(set('a', 'realtime/bus_locations', s, 'lastUpdated'));
  await no(set('b', 'realtime/bus_locations', s, 'lastUpdated')); // 15초 안
  await no(set('a', 'realtime/other', s, 'lastUpdated'));
  await set('owner', 'realtime/bus_locations', { ...s, lastUpdated: new Date(Date.now() - 60000) });
  await ok(set('a', 'realtime/bus_locations', s, 'lastUpdated'));
});

test('학사일정·칼로리 캐시', async () => {
  await ok(set('a', 'academic_calendar/2026', { refreshingUntil: new Date() }));
  await ok(set('a', 'academic_calendar/2026', { academicYear: 2026, events: [] }, 'fetchedAt'));
  await no(set('b', 'academic_calendar/2026', { academicYear: 2026, events: [{ title: '가짜' }] }, 'fetchedAt')); // 1시간 안
  await no(set('b', 'academic_calendar/2026', { academicYear: 2026, events: [{ title: '가짜' }] })); // 받은 시각 없이 일정만
  await no(set('b', 'academic_calendar/2025', { academicYear: 2026, events: [] }, 'fetchedAt')); // 학년도가 다름
  await set('owner', 'academic_calendar/2026', { academicYear: 2026, events: [{ title: '개강' }], fetchedAt: new Date(Date.now() - 86400000) });
  await no(set('b', 'academic_calendar/2026', { academicYear: 2026, events: [] }, 'fetchedAt')); // 있던 일정을 비움
  await ok(set('b', 'academic_calendar/2026', { academicYear: 2026, events: [{ title: '개강' }, { title: '종강' }] }, 'fetchedAt'));
  await no(set('a', 'academic_calendar/junk', { academicYear: 2026, events: [] }, 'fetchedAt'));
  await ok(set('a', 'calorie_cache/밥', { calories: '650~750kcal', menu: '밥' }, 'createdAt'));
  await no(set('a', 'calorie_cache/밥', { calories: '광고 문구', menu: '밥' }, 'createdAt'));
});

test('익명 로그인이 든 구버전(1.6.7 이하)의 쓰기', async () => {
  await ok(set('old', 'meal_ratings/Ab12Cd34Ef56Gh78Ij90', { fingerPrint: '1764400000000', date: '2026-11-29', source: 'b', mealType: 'dinner', rating: 4, servingStyle: 'self' }, 'createdAt'));
  await ok(set('old', 'housing_reports/old1', { buildingId: 'b1', deposit: 300, monthlyRent: 35, maintenanceFee: 5, oneRoomId: 'r1', roomType: 'onePointFive', features: ['에어컨'] }, 'reportedAt'));
  await ok(set('old', 'daily_meals/2026-11-30_b', { date: '2026-11-30', source: 'b', meals: { lunch: ['밥'] }, cacheVersion: 2 }, 'lastUpdated'));
  await ok(set('old', 'academic_calendar/2027', { academicYear: 2027, events: [] }, 'fetchedAt'));
  await ok(set('old', 'calorie_cache/국', { calories: '600~700kcal', menu: '국' }, 'createdAt'));
  // 1.6.7 이하는 켤 때 건물 목록을 올린다. 거부돼도 앱은 계속 동작한다.
  await no(set('old', 'knue_buildings/x', { name: 'x' }, 'lastUpdated'));
});

test('선배 팁·비교과 정보', async () => {
  const tip = (more = {}) => ({ title: '후기', body: '내용', dept: '물리교육과', createdAt: 0, ...more });
  const prog = (more = {}) => ({ category: '해외교육연수', title: '연수', body: '내용', createdAt: 0, ...more });
  await ok(set('a', 'senior_tips/t1', tip({ admissionYear: 2023, college: 2, gpa: '3.8', outcome: '합격' }), 'createdAt'));
  await no(set(null, 'senior_tips/t2', tip(), 'createdAt')); // 로그인 안 함
  await no(set('a', 'senior_tips/t3', tip({ body: '' }), 'createdAt'));
  await no(set('a', 'senior_tips/t4', tip({ extra: 1 }), 'createdAt'));
  await no(set('a', 'senior_tips/t5', tip({ college: 5 }), 'createdAt'));
  await no(set('a', 'senior_tips/t6', tip({ admissionYear: 1999 }), 'createdAt'));
  await no(set('a', 'senior_tips/t7', tip(), null)); // createdAt을 기기가 정함
  await no(set('a', 'senior_tips/t8', tip({ createdAt: new Date('2099-01-01T00:00:00Z') })));
  await no(del('a', 'senior_tips/t1'));
  await no(set('a', 'senior_tips/t1', tip({ title: '고침' }), 'createdAt')); // 학생은 고치지 못한다
  await ok(del('boss', 'senior_tips/t1'));

  await ok(set('a', 'extra_programs/p1', prog({ period: '2026', link: 'https://www.knue.ac.kr/x' }), 'createdAt'));
  await no(set('a', 'extra_programs/p2', prog({ category: '기타2' }), 'createdAt'));
  await no(set('a', 'extra_programs/p3', prog({ link: 'http://insecure.example' }), 'createdAt'));
  await no(set('a', 'extra_programs/p4', prog({ link: 'https://x.example'.padEnd(301, 'a') }), 'createdAt'));
  await no(set(null, 'extra_programs/p5', prog(), 'createdAt'));
  await no(del('a', 'extra_programs/p1'));
  await ok(del('boss', 'extra_programs/p1'));
});

test('정하지 않은 경로는 거부', async () => {
  await no(set('a', 'anything/x', { a: 1 }));
  await no(set('a', 'realtime/bus_locations/sub/x', { a: 1 }));
});
