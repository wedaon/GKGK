// Gemini 동작 시트(세밀한 그림)를 INARI 처럼 "굵은 픽셀" 스프라이트로 줄인다 — 맵 타일과 같은 픽셀 크기(그림 1점 = 월드 2px).
// 평균을 내면 뭉개지므로, 칸마다 팔레트 색의 "다수결"로 한 색을 고른다. 가는 총열·외곽선이 사라지지 않게 어두운 색은 표를 더 준다.
// 줄인 뒤 pxkit 의 외곽선 + 달빛 테두리(적 그림과 같은 처리)를 두른다.
// usage: node tools/pixelate-sheets.js <시트 폴더> <출력 폴더> [키(점), 기본 28]
'use strict';
const fs = require('fs');
const path = require('path');
const { encode } = require('./png.js');
const { Canvas, finish } = require('./pxkit.js');
const { load } = require('./gemini-sheets.js');

const [, , srcDir, outDir, targetArg] = process.argv;
const T = +targetArg || 28, CELL = 64, FOOT = 60;  // 발 아래 가장자리 = FOOT 줄 (외곽선 한 줄은 그 아래)

const run = load(path.join(srcDir, 'run_sheet.png'));
const aim = load(path.join(srcDir, 'aim_sheet.png'));
const jump = load(path.join(srcDir, 'jump_hurt_sheet.png'));
// 몸 비율: 허리(하카마 매듭) 위는 U 점, 아래(다리·하카마)는 L 점. INARI 처럼 다리를 짧게 하고 머리·몸통에 점을 더 준다.
// 가로는 윗몸과 같은 배율이라 다리는 세로로만 줄어든다 (짧고 다부진 하카마)
const L = +process.env.LEGS || Math.round(T * 0.3), U = T - L;
const isRed = (r, g, b) => r > 110 && r > g * 1.8 && r > b * 1.6 && g < 90;
function waist(s, f) {  // 허리: 키의 40~80% 사이에서 빨간 점(하카마)이 줄의 20% 넘게 6줄 이어지는 첫 줄
  const H = f.y1 - f.y0 + 1, frac = [];
  for (let y = f.y0; y <= f.y1; y++) {
    let red = 0, op = 0;
    for (let x = f.x0; x <= f.x1; x++) { const i = y * s.W + x; if (!f.mine(i)) continue; op++; if (isRed(s.im.d[i * 4], s.im.d[i * 4 + 1], s.im.d[i * 4 + 2])) red++; }
    frac.push(op ? red / op : 0);
  }
  for (let i = Math.round(H * 0.4); i < H * 0.8; i++) if (frac.slice(i, i + 6).every(v => v > 0.2)) return f.y0 + i;
  return f.y0 + Math.round(H * 0.62);
}
for (const s of [run, aim, jump]) for (const f of s.frames) f.yw = waist(s, f);
const level = aim.frames[2];
const srcH = level.y1 - level.y0 + 1;
const BU = (level.yw - level.y0) / U, BL = (level.y1 + 1 - level.yw) / L, B = BU;  // 윗몸·다리의 원본 px / 점
const standTop = FOOT - T;

// 팔레트: 모든 그림에서 고른 점으로 k-평균 (K 색)
function palette(K) {
  const pts = [];
  for (const s of [run, aim, jump]) for (const f of s.frames) {
    for (let y = f.y0; y <= f.y1; y += 3) for (let x = f.x0; x <= f.x1; x += 3) {
      const i = y * s.W + x;
      if (f.mine(i)) pts.push([s.im.d[i * 4], s.im.d[i * 4 + 1], s.im.d[i * 4 + 2]]);
    }
  }
  let cs = [];
  for (let k = 0; k < K; k++) cs.push(pts[Math.floor((k + 0.5) / K * pts.length)].slice());
  // 밝기 순으로 고르게 시작하면 흰·검정·빨강이 고루 잡힌다
  pts.sort((a, b) => (a[0] + a[1] + a[2]) - (b[0] + b[1] + b[2]));
  cs = cs.map((_, k) => pts[Math.floor((k + 0.5) / K * pts.length)].slice());
  for (let it = 0; it < 12; it++) {
    const sum = cs.map(() => [0, 0, 0, 0]);
    for (const p of pts) { const k = nearest(cs, p); sum[k][0] += p[0]; sum[k][1] += p[1]; sum[k][2] += p[2]; sum[k][3]++; }
    cs = cs.map((c, k) => sum[k][3] ? [sum[k][0] / sum[k][3], sum[k][1] / sum[k][3], sum[k][2] / sum[k][3]] : c);
  }
  return cs.map(c => c.map(Math.round).concat(255));  // pxkit 색은 [r,g,b,a]
}
function nearest(cs, p) {
  let bk = 0, bd = 1e18;
  for (let k = 0; k < cs.length; k++) {
    const dr = cs[k][0] - p[0], dg = cs[k][1] - p[1], db = cs[k][2] - p[2], d = 2 * dr * dr + 4 * dg * dg + 3 * db * db;
    if (d < bd) { bd = d; bk = k; }
  }
  return bk;
}
const PAL = palette(+process.env.PAL_K || 20);
const lum = c => 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2];
const WEIGHT = PAL.map(c => lum(c) < 70 ? 2.4 : lum(c) > 215 ? 1.3 : 1);
console.log('팔레트', PAL.length, '색, 원본', srcH, 'px → 키', T, '점 (윗몸', U, '점 1점=', BU.toFixed(1), 'px / 다리', L, '점 1점=', BL.toFixed(1), 'px)');

// 원본 점마다 팔레트 번호 (시트별로 한 번)
for (const s of [run, aim, jump]) {
  s.pi = new Int8Array(s.W * s.H).fill(-1);
  for (const f of s.frames) for (let y = f.y0; y <= f.y1; y++) for (let x = f.x0; x <= f.x1; x++) {
    const i = y * s.W + x;
    if (f.mine(i)) s.pi[i] = nearest(PAL, [s.im.d[i * 4], s.im.d[i * 4 + 1], s.im.d[i * 4 + 2]]);
  }
}

function pixelate(s, f, top) {
  const fig = new Canvas(CELL, CELL);
  // 가로: 몸통 가운데를 칸 가운데에. 세로: 발 아래 가장자리를 FOOT 에 (점프는 머리 위를 서 있는 그림과 같은 줄에),
  // 허리 줄 tw 를 기준으로 위는 BU, 아래는 BL 간격으로 원본을 읽는다
  const tw = top === undefined ? FOOT - (f.y1 + 1 - f.yw) / BL : top + (f.yw - f.y0) / BU;
  const rowY = cy => cy >= tw ? f.yw + (cy - tw) * BL : f.yw - (tw - cy) * BU;
  const baseX = f.ax - CELL / 2 * B;
  const votes = new Float64Array(PAL.length);
  for (let cy = 0; cy < CELL; cy++) for (let cx = 0; cx < CELL; cx++) {
    const xa = baseX + cx * B, ya = rowY(cy), yb = rowY(cy + 1);
    votes.fill(0);
    let n = 0, opaque = 0;
    for (let y = Math.floor(ya); y < Math.ceil(yb); y++) for (let x = Math.floor(xa); x < Math.ceil(xa + B); x++) {
      n++;
      if (x < 0 || y < 0 || x >= s.W || y >= s.H) continue;
      const k = s.pi[y * s.W + x];
      if (k < 0 || !f.mine(y * s.W + x)) continue;
      opaque++; votes[k] += WEIGHT[k];
    }
    if (!n || opaque / n < 0.42) continue;
    let bk = 0; for (let k = 1; k < votes.length; k++) if (votes[k] > votes[bk]) bk = k;
    fig.set(cx, cy, PAL[bk]);
  }
  // 얼룩 고르기: 네 이웃이 모두 불투명한데 자기 색이 이웃에 하나도 없고, 이웃 셋 이상이 같은 색이면 그 색으로 (하카마 주름 얼룩 등).
  // 아주 어두운 점(눈·머리카락·총)은 한 점짜리도 뜻이 있으므로 그대로 둔다.
  const key = v => (v[0] << 16) | (v[1] << 8) | v[2];
  for (let pass = 0; pass < 2; pass++) {
    const snap = new Canvas(CELL, CELL); snap.draw(fig);
    for (let y = 1; y < CELL - 1; y++) for (let x = 1; x < CELL - 1; x++) {
      const v = snap.get(x, y);
      if (!v[3] || 0.3 * v[0] + 0.59 * v[1] + 0.11 * v[2] < 35) continue;
      const nb = [snap.get(x - 1, y), snap.get(x + 1, y), snap.get(x, y - 1), snap.get(x, y + 1)];
      if (nb.some(c => !c[3]) || nb.some(c => key(c) === key(v))) continue;
      const count = new Map();
      for (const c of nb) count.set(key(c), (count.get(key(c)) || 0) + 1);
      const [best, n] = [...count].sort((a, b) => b[1] - a[1])[0];
      if (n >= 3) fig.set(x, y, [best >> 16, (best >> 8) & 255, best & 255, 255]);
    }
  }
  // 외톨이 점 지우기
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    if (!fig.alpha(x, y)) continue;
    if (!fig.alpha(x - 1, y) && !fig.alpha(x + 1, y) && !fig.alpha(x, y - 1) && !fig.alpha(x, y + 1)) fig.clear(x, y);
  }
  return finish(fig, { outline: '#0b0814', rim: '#a8d4f0', rimAmount: +process.env.RIM || 0.28 });
}

// 총구: 어깨에서 총열 방향으로 그은 선 둘레(±2.5점)에서 가장 먼 불투명 점 (칸 좌표).
// 어깨는 수평 조준 그림에서 총열 줄 높이 · 몸통 가운데 조금 앞 (muzzleRow 를 먼저 수평 그림으로 잰다)
let shoulder = null;
function muzzle(c, deg) {
  const ux = Math.cos(deg * Math.PI / 180), uy = -Math.sin(deg * Math.PI / 180);
  if (!shoulder) {  // 수평 그림: 오른쪽 끝 어두운 점의 줄 = 총열 높이
    let bx = -1, by = 0;
    for (let y = 0; y < FOOT - 8; y++) for (let x = CELL / 2; x < CELL; x++) { const v = c.get(x, y); if (v[3] > 128 && v[0] + v[1] + v[2] < 300 && x > bx) { bx = x; by = y; } }
    shoulder = [CELL / 2 + 2, by];
  }
  // 총 색만 본다: 푸르스름한 회색(빨강이 가장 약함), 너무 어둡지도 밝지도 않음 → 외곽선·하카마·손은 빠진다
  const gun = v => v[3] > 128 && v[2] >= v[0] && v[1] >= v[0] && (0.3 * v[0] + 0.59 * v[1] + 0.11 * v[2]) > 30 && (0.3 * v[0] + 0.59 * v[1] + 0.11 * v[2]) < 150;
  let best = null, bd = -1e9;
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    if (!gun(c.get(x, y))) continue;
    const rx = x - shoulder[0], ry = y - shoulder[1], along = rx * ux + ry * uy, off = Math.abs(rx * uy - ry * ux);
    if (along > 4 && off <= 2.5 && along > bd) { bd = along; best = [x, y]; }
  }
  return best;
}

const strips = {
  aim: [[aim, 2]], aim_u2: [[aim, 0]], aim_u1: [[aim, 1]], aim_d1: [[aim, 3]], aim_d2: [[aim, 4]],
  shoot: [[aim, 5], [aim, 2]],
  run: [0, 1, 2, 3, 4, 5].map(i => [run, i]),
  jump: [[jump, 0, 'top'], [jump, 1, 'top'], [jump, 2, 'top']],
  fall: [[jump, 2, 'top']],
  hurt: [[jump, 5]],
};
const MUZZLE_DEG = { aim_u2: 45, aim_u1: 22, aim: 0, aim_d1: -22, aim_d2: -45, shoot: 0, run: 0, jump: 0, fall: 0, hurt: 20 };
fs.mkdirSync(outDir, { recursive: true });
const muzzles = {}, all = [];
for (const name in strips) {
  const cells = strips[name].map(([s, i, mode]) => pixelate(s, s.frames[i], mode === 'top' ? standTop : undefined));
  all.push(...cells);
  const W = CELL * cells.length, out = new Canvas(W, CELL);
  cells.forEach((c, k) => out.draw(c, k * CELL, 0));
  fs.writeFileSync(path.join(outDir, name + '.png'), encode(out));
  muzzles[name] = muzzle(cells[name === 'shoot' ? 1 : 0], MUZZLE_DEG[name]);
}
// 게임 수치: Visual.scale = 2 (그림 1점 = 월드 2px), 발 아래 가장자리(외곽선 포함 FOOT+1)가 충돌체 바닥(+15)에
const S = 2, offY = 15 / S - (FOOT + 1 - CELL / 2);
const world = m => !m ? null : [+((m[0] - CELL / 2) * S).toFixed(1), +((m[1] - CELL / 2 + offY) * S).toFixed(1)];
console.log('sprite_offset', [0, offY], ' frame', CELL, ' scale', S);
console.log('총구', JSON.stringify(Object.fromEntries(Object.entries(muzzles).map(([k, m]) => [k, world(m)]))));
// 미리보기 (6배, 남색 바탕)
const P = 6, cols = 8, rows = Math.ceil(all.length / cols), pv = new Canvas(cols * CELL * P, rows * CELL * P);
pv.rect(0, 0, pv.w, pv.h, '#0d1230');
all.forEach((c, j) => {
  const ox = (j % cols) * CELL * P, oy = Math.floor(j / cols) * CELL * P;
  pv.rect(ox, oy + (FOOT + 1) * P, CELL * P, 1, '#3b4179');
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) { const v = c.get(x, y); if (v[3]) pv.rect(ox + x * P, oy + y * P, P, P, v); }
});
fs.writeFileSync(path.join(srcDir, 'pixel_preview.png'), encode(pv));
