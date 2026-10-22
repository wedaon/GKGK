// AI 가 그린 "픽셀풍" 그림을 격자에 맞춰 옮긴 스프라이트를 손질한다 (사람이 마무리 손질하듯):
//   1) 비슷한 색을 묶어 팔레트를 줄인다 (기본 16색, 가장 많이 쓰인 색이 대표)
//   2) 몸 안의 빈 구멍(상하좌우 셋 이상이 막힌 빈칸)은 이웃 색으로 메운다
//   3) 혼자 떨어진 점(8방향 이웃이 하나 이하)은 지운다
//   4) 잡티: 상하좌우 이웃이 모두 한 색이고 그 색과 비슷한 점은 그 색으로 (눈·입처럼 대비가 큰 점은 남긴다)
// usage: node tools/sprite-clean.js <in.png> <out.png> [colors=16] [merge=36]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , input, out, colorsArg = 16, mergeArg = 36] = process.argv;
const im = decode(input), W = im.w, H = im.h, d = im.d, K = +colorsArg, MERGE = +mergeArg;
const idx = (x, y) => (y * W + x) * 4;
const on = (x, y) => x >= 0 && y >= 0 && x < W && y < H && d[idx(x, y) + 3] > 0;
const col = (x, y) => [d[idx(x, y)], d[idx(x, y) + 1], d[idx(x, y) + 2]];
const dist = (a, b) => Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) + Math.abs(a[2] - b[2]);
const put = (x, y, c, a = 255) => { const o = idx(x, y); d[o] = c[0]; d[o + 1] = c[1]; d[o + 2] = c[2]; d[o + 3] = a; };

// 1) 팔레트: 많이 쓰인 색부터, 이미 고른 색과 가까우면 합친다
const counts = new Map();
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (on(x, y)) { const k = col(x, y).join(); counts.set(k, (counts.get(k) || 0) + 1); }
const pal = [];
for (const [k] of [...counts].sort((a, b) => b[1] - a[1])) {
  const c = k.split(',').map(Number);
  if (!pal.some(p => dist(p, c) < MERGE)) pal.push(c);
}
pal.length = Math.min(pal.length, K);
const near = c => pal.reduce((b, p) => dist(p, c) < dist(b, c) ? p : b, pal[0]);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (on(x, y)) put(x, y, near(col(x, y)));

const mode = list => {
  const m = new Map(); let best = null, bc = 0;
  for (const c of list) { const k = c.join(), v = (m.get(k) || 0) + 1; m.set(k, v); if (v > bc) { bc = v; best = c; } }
  return [best, bc];
};
const N4 = [[1, 0], [-1, 0], [0, 1], [0, -1]];
let holes = 0, lone = 0, specks = 0;
for (let pass = 0; pass < 2; pass++) {
  // 2) 구멍 메우기
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (on(x, y)) continue;
    const ns = N4.filter(([dx, dy]) => on(x + dx, y + dy)).map(([dx, dy]) => col(x + dx, y + dy));
    if (ns.length >= 3) { put(x, y, mode(ns)[0]); holes++; }
  }
  // 3) 외톨이 점
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (!on(x, y)) continue;
    let n = 0;
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if ((dx || dy) && on(x + dx, y + dy)) n++;
    if (n <= 1) { d[idx(x, y) + 3] = 0; lone++; }
  }
  // 4) 잡티
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (!on(x, y)) continue;
    const ns = N4.filter(([dx, dy]) => on(x + dx, y + dy)).map(([dx, dy]) => col(x + dx, y + dy));
    if (ns.length < 4) continue;
    const [m, mc] = mode(ns), c = col(x, y);
    if (mc === 4 && dist(m, c) > 0 && dist(m, c) < 140) { put(x, y, m); specks++; }
  }
}
fs.writeFileSync(out, encode({ w: W, h: H, d }));
console.log(JSON.stringify({ palette: pal.length, holes, lone, specks }));
