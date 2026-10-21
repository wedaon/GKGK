// AI 그림 도구(Gemini 등)에 줄 "자세 가이드": 옷·소품 덩어리를 단색으로 칠한 마네킹.
// AI 는 그림체는 잘 입히지만 첨부 그림의 구도를 바꾸지 못하고(정면으로 서 버림), 우리는 관절 위치를 정확히 잡을 수 있다.
// 그래서 자세·비율·팔다리 위치만 이 그림으로 정하고, 색·명암·디테일은 AI 에게 맡긴다.
// 단색이라 AI 가 이 그림의 품질을 베끼지 않고 "자세 지시"로만 읽는다.
// usage: node tools/pose-guide.js <출력 폴더>
'use strict';
const fs = require('fs');
const path = require('path');
const { Canvas } = require('./pxkit.js');
const { encode } = require('./png.js');
const P = require('./player-sc-px.js');

// 재질별 단색 (명암 단계를 모두 한 색으로)
const FLAT = new Map();
const flat = (list, c) => list.forEach(x => FLAT.set(x.toLowerCase(), c));
flat(P.HAIR, '#1c1828'); flat(P.SKIN, '#f2c4a4'); flat(P.WHITE, '#f4f4f4'); flat(['#8890aa'], '#f4f4f4');
flat(P.RED, '#c8302a'); flat(P.FOX, '#f08a2a'); flat(P.STRAW, '#d8b070'); flat(P.GUN, '#2c2e36');
flat([P.SOLE], '#6a3a20'); flat([P.EYE], '#d02030'); flat([P.OUT], '#1c1828'); flat(['#3a1a12'], '#3a1a12');
const hex = c => '#' + [0, 1, 2].map(i => c[i].toString(16).padStart(2, '0')).join('');

// 칸을 회전축 기준으로 돌려 찍기 (최근접)
function rotated(src, pivot, deg, dx = 0, dy = 0) {
  const out = new Canvas(src.w, src.h), a = deg * Math.PI / 180, ca = Math.cos(a), sa = Math.sin(a);
  for (let y = 0; y < src.h; y++) for (let x = 0; x < src.w; x++) {
    const rx = x - pivot[0] - dx, ry = y - pivot[1] - dy;
    const sx = Math.round(pivot[0] + rx * ca + ry * sa), sy = Math.round(pivot[1] - rx * sa + ry * ca);
    const c = src.get(sx, sy);
    if (c[3] > 0) out.set(x, y, c);
  }
  return out;
}

// 자세 하나: 하체 매개변수, 상체 기울기(도, + = 앞으로 숙임), 총 각도(도, + = 아래)
function pose(p) {
  const lo = P.lower({ ph: 0, sway: 0, ...p.legs });
  const up = new Canvas(P.C, P.C); P.upper(up, { look: p.look || 0 });
  const gun = new Canvas(P.C, P.C); P.rifle(gun, null, { a: (p.gunDeg || 0) * Math.PI / 180 });
  const bob = p.legs.bob || 0, hip = [P.HIP[0], P.HIP[1]];
  // 상체는 허리를 축으로 숙이고, 총은 어깨가 옮겨 간 만큼만 따라간다 (총 각도는 그대로)
  const lean = p.lean || 0, a = lean * Math.PI / 180;
  const sx = P.SH[0] - hip[0], sy = P.SH[1] - hip[1];
  const shoulder = [hip[0] + sx * Math.cos(a) - sy * Math.sin(a), hip[1] + sx * Math.sin(a) + sy * Math.cos(a)];
  const c = new Canvas(P.C, P.C);
  c.draw(lo);
  c.draw(rotated(up, hip, lean), 0, bob);
  c.draw(gun, Math.round(shoulder[0] - P.SH[0]), Math.round(shoulder[1] - P.SH[1]) + bob);
  // 단색으로 바꾸고 검은 외곽선
  const f = new Canvas(P.C, P.C);
  for (let y = 0; y < P.C; y++) for (let x = 0; x < P.C; x++) {
    const v = c.get(x, y); if (!v[3]) continue;
    f.set(x, y, FLAT.get(hex(v)) || hex(v));
  }
  const out = new Canvas(P.C, P.C);
  for (let y = 0; y < P.C; y++) for (let x = 0; x < P.C; x++) {
    if (f.alpha(x, y)) out.set(x, y, f.get(x, y));
    else if (f.alpha(x - 1, y) || f.alpha(x + 1, y) || f.alpha(x, y - 1) || f.alpha(x, y + 1)) out.set(x, y, '#000000');
  }
  return out;
}

// 크게 키워 회색 바탕에 (가이드임이 보이게)
function save(file, frame, S = 8) {
  let x0 = 1e9, y0 = 1e9, x1 = -1, y1 = -1;
  for (let y = 0; y < P.C; y++) for (let x = 0; x < P.C; x++) if (frame.alpha(x, y)) { x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); }
  const pad = 4, w = x1 - x0 + 1 + pad * 2, h = y1 - y0 + 1 + pad * 2, img = new Canvas(w * S, h * S);
  img.rect(0, 0, w * S, h * S, '#d6d6d6');
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) { const v = frame.get(x, y); if (v[3]) img.rect((x - x0 + pad) * S, (y - y0 + pad) * S, S, S, v); }
  fs.writeFileSync(file, encode(img));
  return [x1 - x0 + 1, y1 - y0 + 1];
}

const POSES = {
  // 낮게 앞으로 숙인 저격 자세: 앞발 내딛고 무릎 굽힘, 뒷발 뒤로 뻗음, 상체 12° 숙임, 총은 수평
  key_aim: { legs: { bob: 2, near: [8, 0], far: [-9, 1] }, lean: 12, gunDeg: 0 },
  // 달리기 6장 (총은 수평, 상체 10° 숙임)
  run_1: { legs: { bob: 0, near: [7, 0], far: [-7, 4] }, lean: 10 },
  run_2: { legs: { bob: -1, near: [1, 0], far: [-3, 7] }, lean: 10 },
  run_3: { legs: { bob: -2, near: [-5, 3], far: [5, 5] }, lean: 10 },
  run_4: { legs: { bob: 0, near: [-7, 4], far: [7, 0] }, lean: 10 },
  run_5: { legs: { bob: -1, near: [-3, 7], far: [1, 0] }, lean: 10 },
  run_6: { legs: { bob: -2, near: [5, 5], far: [-5, 3] }, lean: 10 },
  jump: { legs: { bob: -2, near: [4, 9], far: [-3, 6] }, lean: 4 },
  fall: { legs: { bob: 0, near: [3, 2], far: [-4, 3] }, lean: -4, gunDeg: 10 },
  aim_up: { legs: { bob: 1, near: [6, 0], far: [-7, 0] }, lean: -6, gunDeg: -35 },
  aim_down: { legs: { bob: 2, near: [8, 0], far: [-8, 1] }, lean: 16, gunDeg: 35 },
};

const outDir = process.argv[2] || '.';
fs.mkdirSync(outDir, { recursive: true });
for (const name in POSES) {
  const size = save(path.join(outDir, `pose_${name}.png`), pose(POSES[name]));
  console.log(name, '크기', size.join('x'));
}
module.exports = { pose, save };
