// 다시 뜬 교내 건물 외곽선(build/retrace/live_rings.json)을 Firestore 개발자 수정에 넣는다.
//
//   node tool/retrace_push_rings.js           # 바뀔 내용만 본다
//   node tool/retrace_push_rings.js --write   # 실제로 쓴다 (운영 데이터 — 사용자 승인 뒤에만)
//
// `housing_building_overrides/{id}`의 customRing만 고치고(다른 필드는 그대로, 문서가 없으면 실패)
// `app_settings/housing_data`의 version을 1 올린다. 전부 한 번의 commit이라 일부만 들어가지 않는다.
// 인증은 firebase CLI 로그인(프로젝트 소유자)을 그대로 쓴다 — `firebase login`이 돼 있어야 한다.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const PROJECT = 'knue-mate';
const DOCS = `projects/${PROJECT}/databases/(default)/documents`;

async function main() {
  const live = JSON.parse(fs.readFileSync('build/retrace/live_rings.json', 'utf8'));
  const writes = Object.entries(live).map(([id, v]) => {
    if (!Array.isArray(v.ring) || v.ring.length < 3) throw new Error(`${id}: 점이 3개 미만`);
    return {
      update: {
        name: `${DOCS}/housing_building_overrides/${id}`,
        fields: {
          customRing: {
            arrayValue: {
              values: v.ring.map((p) => ({
                mapValue: { fields: { x: { doubleValue: p.x }, y: { doubleValue: p.y } } },
              })),
            },
          },
        },
      },
      updateMask: { fieldPaths: ['customRing'] },
      // zone이 없는 문서는 앱이 버린다 — 새 문서를 만들지 않고, 없으면 전체가 실패한다.
      currentDocument: { exists: true },
    };
  });
  writes.push({
    transform: {
      document: `${DOCS}/app_settings/housing_data`,
      fieldTransforms: [
        { fieldPath: 'version', increment: { integerValue: '1' } },
        { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
      ],
    },
  });
  for (const [id, v] of Object.entries(live)) console.log(`  ${v.name}  (${id})  점 ${v.ring.length}개`);
  console.log(`외곽선 ${writes.length - 1}동 + 판 번호 +1`);
  if (!process.argv.includes('--write')) {
    console.log('보기만 했다. 쓰려면 --write');
    return;
  }

  const lib = path.join(execFileSync('npm', ['root', '-g']).toString().trim(), 'firebase-tools', 'lib');
  const { requireAuth } = require(path.join(lib, 'requireAuth'));
  const { Client } = require(path.join(lib, 'apiv2'));
  // CLI 명령 밖에서는 로그인 계정을 직접 올려 줘야 한다.
  const auth = require(path.join(lib, 'auth'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('firebase login이 안 돼 있다');
  const options = { project: PROJECT };
  auth.setActiveAccount(options, account);
  await requireAuth(options);
  const client = new Client({ urlPrefix: 'https://firestore.googleapis.com', apiVersion: 'v1' });
  const res = await client.post(`${DOCS}:commit`, { writes });
  console.log(`썼다: ${res.body.writeResults.length}건, ${res.body.commitTime}`);
}

main().catch((e) => {
  console.error('실패:', e.message || e, e.context && JSON.stringify(e.context.body));
  process.exit(1);
});
