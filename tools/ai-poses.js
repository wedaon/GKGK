// SpriteCook 이 뽑은 3×3 자세 시트(흰 배경, 1024px 원본)를 게임 크기 픽셀 스프라이트로 정리한다.
//  1) 가장자리에서 흰 배경을 채워 지운다 (옷의 흰색은 외곽선으로 막혀 남는다)
//  2) 덩어리(연결 요소)로 인물 9개를 나누고, 작은 조각(총구 불꽃 등)은 가까운 인물에 붙인다
//  3) 모든 인물을 같은 배율로 줄인다 (면적 평균, 수평 조준 자세의 키 = target)
//  4) SpriteCook 이 직접 정리한 같은 캐릭터 픽셀 그림(fox_character_sc.png)의 색으로 맞추고, 바깥 외곽선을 다시 두른다
// usage: node tools/ai-poses.js <원본.png> <색 기준.png> <출력 시트.png> [키 px, 기본 48] [칸 px, 기본 64]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');

const [, , srcFile, palFile, outFile, targetArg, cellArg] = process.argv;
const target = +targetArg || 48, CELL = +cellArg || 64;
const im = decode(srcFile), W = im.w, H = im.h;
const px = (x, y) => (y * W + x) * 4;

// 1) 배경 지우기: 가장자리에서 밝고 채도 낮은 픽셀을 따라 채운다
const bg = new Uint8Array(W * H);
const isLight = i => { const r = im.d[i * 4], g = im.d[i * 4 + 1], b = im.d[i * 4 + 2]; return Math.min(r, g, b) > 214 && Math.max(r, g, b) - Math.min(r, g, b) < 26; };
const stack = [];
for (let x = 0; x < W; x++) { stack.push(x, (H - 1) * W + x); }
for (let y = 0; y < H; y++) { stack.push(y * W, y * W + W - 1); }
while (stack.length) {
  const i = stack.pop();
  if (bg[i] || !isLight(i)) continue;
  bg[i] = 1;
  const x = i % W, y = (i / W) | 0;
  if (x > 0) stack.push(i - 1); if (x < W - 1) stack.push(i + 1);
  if (y > 0) stack.push(i - W); if (y < H - 1) stack.push(i + W);
}
// 배경과 맞닿은 옅은 테두리(JPEG 번짐) 한 겹 더 지우기
const fg = new Uint8Array(W * H);
for (let i = 0; i < W * H; i++) fg[i] = bg[i] ? 0 : 1;
for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
  const i = y * W + x;
  if (!fg[i]) continue;
  const near = bg[i - 1] || bg[i + 1] || bg[i - W] || bg[i + W];
  const r = im.d[i * 4], g = im.d[i * 4 + 1], b = im.d[i * 4 + 2];
  if (near && Math.min(r, g, b) > 185) fg[i] = 0;
}

// 2) 연결 요소
const label = new Int32Array(W * H).fill(-1), comps = [];
for (let i = 0; i < W * H; i++) {
  if (!fg[i] || label[i] >= 0) continue;
  const c = { id: comps.length, n: 0, x0: 1e9, y0: 1e9, x1: -1, y1: -1, sx: 0, sy: 0 };
  const st = [i]; label[i] = c.id;
  while (st.length) {
    const j = st.pop(), x = j % W, y = (j / W) | 0;
    c.n++; c.sx += x; c.sy += y;
    c.x0 = Math.min(c.x0, x); c.x1 = Math.max(c.x1, x); c.y0 = Math.min(c.y0, y); c.y1 = Math.max(c.y1, y);
    for (const k of [j - 1, j + 1, j - W, j + W]) {
      if (k < 0 || k >= W * H || !fg[k] || label[k] >= 0) continue;
      if (Math.abs((k % W) - x) > 1) continue;
      label[k] = c.id; st.push(k);
    }
  }
  comps.push(c);
}
const big = comps.filter(c => c.n > 3000).sort((a, b) => (Math.floor(a.sy / a.n / (H / 3)) - Math.floor(b.sy / b.n / (H / 3))) || (a.sx / a.n - b.sx / b.n));
const owner = new Int32Array(comps.length).fill(-1);
big.forEach((c, k) => owner[c.id] = k);
for (const c of comps) {
  if (owner[c.id] >= 0 || c.n < 6) continue;
  const cx = c.sx / c.n, cy = c.sy / c.n;
  let bi = -1, bd = 1e9;
  big.forEach((b, k) => {
    const dx = Math.max(b.x0 - cx, 0, cx - b.x1), dy = Math.max(b.y0 - cy, 0, cy - b.y1), d = Math.hypot(dx, dy);
    if (d < bd) { bd = d; bi = k; }
  });
  if (bd < 60) { owner[c.id] = bi; const b = big[bi]; b.x0 = Math.min(b.x0, c.x0); b.x1 = Math.max(b.x1, c.x1); b.y0 = Math.min(b.y0, c.y0); b.y1 = Math.max(b.y1, c.y1); }
}
console.log('인물', big.length, big.map(b => `${b.x0},${b.y0}~${b.x1},${b.y1}`).join(' | '));

// 3) 배율: 첫 인물(수평 조준)의 키
const scale = target / (big[0].y1 - big[0].y0 + 1);
console.log('배율', scale.toFixed(4), '(원본 키', big[0].y1 - big[0].y0 + 1, ')');

// 4) 색 기준: SpriteCook 픽셀 그림에서 많이 쓴 색 (비슷한 색은 합침)
const pal = (() => {
  const p = decode(palFile), m = new Map();
  for (let i = 0; i < p.w * p.h; i++) {
    if (p.d[i * 4 + 3] < 200) continue;
    const k = (p.d[i * 4] << 16) | (p.d[i * 4 + 1] << 8) | p.d[i * 4 + 2];
    m.set(k, (m.get(k) || 0) + 1);
  }
  const list = [...m].filter(e => e[1] >= 3).sort((a, b) => b[1] - a[1]).map(e => [e[0] >> 16, (e[0] >> 8) & 255, e[0] & 255]);
  const out = [];
  for (const c of list) if (!out.some(o => dist(o, c) < 6)) out.push(c);
  return out;
})();
function dist(a, b) { const dr = a[0] - b[0], dg = a[1] - b[1], db = a[2] - b[2]; return Math.sqrt(2 * dr * dr + 4 * dg * dg + 3 * db * db) / 3; }
console.log('색 수', pal.length);
const nearest = c => { let best = pal[0], bd = 1e9; for (const p of pal) { const d = dist(p, c); if (d < bd) { bd = d; best = p; } } return best; };

// 인물마다 줄이기: 출력 칸에 발(맨 아래)을 바닥 줄에, 가로는 몸통(아래 절반) 가운데를 칸 가운데에
const FOOT = CELL - 4;
const sheet = new Uint8ClampedArray(CELL * big.length * CELL * 4);
const OUTLINE = [10, 6, 10];
big.forEach((b, k) => {
  // 몸 기준 x: 아래쪽 40% 줄의 불투명 가운데 (총·꼬리에 끌리지 않게)
  let sx = 0, sn = 0;
  for (let y = Math.round(b.y1 - (b.y1 - b.y0) * 0.4); y <= b.y1; y++) for (let x = b.x0; x <= b.x1; x++) { const l = label[y * W + x]; if (l >= 0 && owner[l] === k) { sx += x; sn++; } }
  const ax = sx / sn;
  const cell = new Uint8ClampedArray(CELL * CELL * 4);
  for (let cy = 0; cy < CELL; cy++) for (let cx = 0; cx < CELL; cx++) {
    const xa = ax + (cx - CELL / 2) / scale, xb = xa + 1 / scale, ya = b.y1 + 1 + (cy - FOOT - 1) / scale, yb = ya + 1 / scale;
    let r = 0, g = 0, bl = 0, a = 0, n = 0;
    for (let y = Math.floor(ya); y < Math.ceil(yb); y++) for (let x = Math.floor(xa); x < Math.ceil(xb); x++) {
      n++;
      if (x < 0 || y < 0 || x >= W || y >= H) continue;
      const l = label[y * W + x];
      if (l < 0 || owner[l] !== k) continue;
      const o = px(x, y); r += im.d[o]; g += im.d[o + 1]; bl += im.d[o + 2]; a++;
    }
    if (!n || a / n < 0.45) continue;
    const c = nearest([r / a, g / a, bl / a]), t = (cy * CELL + cx) * 4;
    cell[t] = c[0]; cell[t + 1] = c[1]; cell[t + 2] = c[2]; cell[t + 3] = 255;
  }
  // 외톨이 점 지우기 + 바깥 외곽선
  const solid = (x, y) => x >= 0 && y >= 0 && x < CELL && y < CELL && cell[(y * CELL + x) * 4 + 3] > 0;
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    if (!solid(x, y)) continue;
    let nb = 0; for (const [i, j] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) if (solid(x + i, y + j)) nb++;
    if (nb === 0) cell[(y * CELL + x) * 4 + 3] = 0;
  }
  const out = new Uint8ClampedArray(cell);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    if (solid(x, y)) continue;
    if (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1)) {
      const t = (y * CELL + x) * 4; out[t] = OUTLINE[0]; out[t + 1] = OUTLINE[1]; out[t + 2] = OUTLINE[2]; out[t + 3] = 255;
    }
  }
  for (let y = 0; y < CELL; y++) sheet.set(out.subarray(y * CELL * 4, (y + 1) * CELL * 4), (y * CELL * big.length + k * CELL) * 4);
});
fs.writeFileSync(outFile, encode({ w: CELL * big.length, h: CELL, d: sheet }));
console.log(outFile, CELL * big.length + 'x' + CELL);
