// 다시 뜬 교내 건물 외곽선(build/retrace/live_rings.json)을 Firestore 개발자 수정에 넣는다.
//
//   node tool/retrace_push_rings.js           # 바뀔 내용만 본다
//   node tool/retrace_push_rings.js --write   # 실제로 쓴다 (운영 데이터 — 사용자 승인 뒤에만)
//   node tool/retrace_push_rings.js build/retrace/north_move.json [--write]   # 북쪽 구역 이사 계획
//
// `housing_building_overrides/{id}`의 customRing만 고치고(다른 필드는 그대로, 문서가 없으면 실패)
// `app_settings/housing_data`의 version을 1 올린다. 전부 한 번의 commit이라 일부만 들어가지 않는다.
// 계획 파일(fix_north_frame_firestore.py)을 주면 거기 적힌 문서·필드(추가 건물의 ring 포함)를
// 고치고 housing_data에 northFrame도 적는다.
// 인증은 firebase CLI 로그인(프로젝트 소유자)을 그대로 쓴다 — `firebase login`이 돼 있어야 한다.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const PROJECT = 'knue-mate';
const DOCS = `projects/${PROJECT}/databases/(default)/documents`;

async function main() {
  const planFile = process.argv.slice(2).find((a) => !a.startsWith('--'));
  let moves, northFrame;
  if (planFile) {
    const plan = JSON.parse(fs.readFileSync(planFile, 'utf8'));
    northFrame = plan.northFrame;
    moves = plan.moves.map((m) => ({ ...m, ring: m.ring.map(([x, y]) => ({ x, y })) }));
  } else {
    const live = JSON.parse(fs.readFileSync('build/retrace/live_rings.json', 'utf8'));
    moves = Object.entries(live).map(([id, v]) => ({
      doc: `housing_building_overrides/${id}`,
      field: 'customRing',
      name: v.name,
      ring: v.ring,
    }));
  }
  const writes = moves.map((m) => {
    if (!Array.isArray(m.ring) || m.ring.length < 3) throw new Error(`${m.doc}: 점이 3개 미만`);
    return {
      update: {
        name: `${DOCS}/${m.doc}`,
        fields: {
          [m.field]: {
            arrayValue: {
              values: m.ring.map((p) => ({
                mapValue: { fields: { x: { doubleValue: p.x }, y: { doubleValue: p.y } } },
              })),
            },
          },
        },
      },
      updateMask: { fieldPaths: [m.field] },
      // zone이 없는 문서는 앱이 버린다 — 새 문서를 만들지 않고, 없으면 전체가 실패한다.
      currentDocument: { exists: true },
    };
  });
  const settings = `${DOCS}/app_settings/housing_data`;
  const bump = [
    { fieldPath: 'version', increment: { integerValue: '1' } },
    { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
  ];
  writes.push(
    northFrame
      ? {
          update: { name: settings, fields: { northFrame: { integerValue: String(northFrame) } } },
          updateMask: { fieldPaths: ['northFrame'] },
          updateTransforms: bump,
        }
      : { transform: { document: settings, fieldTransforms: bump } },
  );
  for (const m of moves) console.log(`  ${m.name}  (${m.doc} · ${m.field})  점 ${m.ring.length}개`);
  console.log(`외곽선 ${moves.length}개 + 판 번호 +1${northFrame ? ` + northFrame ${northFrame}` : ''}`);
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
  // live_rings.json은 에셋과 같은 틀이다. Firestore가 아직 옛 틀(북쪽 구역 이사 전)이면 섞인다.
  const frameOf = (v) => Number(v || 1);
  const remote = await client.get(`${DOCS}/app_settings/housing_data`);
  const remoteFrame = frameOf(remote.body.fields.northFrame && remote.body.fields.northFrame.integerValue);
  const assetFrame = frameOf(JSON.parse(fs.readFileSync('assets/housing/campus_traced.json', 'utf8')).northFrame);
  if (planFile ? remoteFrame === northFrame : remoteFrame !== assetFrame) {
    throw new Error(`북쪽 구역 틀이 안 맞는다(Firestore ${remoteFrame}, 에셋 ${assetFrame}) — fix_north_frame_firestore.py 머리말`);
  }
  const res = await client.post(`${DOCS}:commit`, { writes });
  console.log(`썼다: ${res.body.writeResults.length}건, ${res.body.commitTime}`);
}

main().catch((e) => {
  console.error('실패:', e.message || e, e.context && JSON.stringify(e.context.body));
  process.exit(1);
});
