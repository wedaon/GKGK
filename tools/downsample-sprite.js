// AI 가 그린 큰 "픽셀풍" 캐릭터 그림(초록 배경, 여러 포즈 가로로)을 원하는 키(점)의 진짜 작은 스프라이트로 줄인다.
// 외곽선은 두르지 않는다 (이나리식: 색 대비 + 달빛 테두리). 평균을 내면 뭉개지므로 칸마다 팔레트 색의 다수결로 고른다.
//   1) 초록 배경을 지우고, 비어 있는 세로줄로 포즈를 나눈다
//   2) 모든 포즈의 점으로 k-평균 팔레트 (K 색)
//   3) 배율: 첫 포즈(서 있기)의 키 / 목표 키 — 모든 포즈가 같은 배율 (크기가 들쭉날쭉하지 않게)
//   4) 칸마다 다수결 (어두운 색은 표를 더 줘서 가는 총열·머리카락이 사라지지 않게), 배경 표가 많으면 빈칸
//   5) 몸 안 구멍 메우기 · 외톨이 점 지우기 · 위·옆 가장자리 어두운 점에 달빛 테두리
//   6) 포즈마다 CELL×CELL 칸에 발(맨 아래 줄 가운데)을 맞춰 저장 + 한 줄 시트
// usage: node tools/downsample-sprite.js <그림.png> <출력 폴더> [키=26] [색=10] [칸=40]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const [, , input, outDir, targetArg = 26, kArg = 10, cellArg = 40] = process.argv;
const T = +targetArg, K = +kArg, CELL = +cellArg;
const RIM = [0x8c, 0x90, 0xd8];
const im = decode(input), W = im.w, H = im.h, d = im.d;
// 배경: 초록, 그리고 초록과 섞인 가장자리(올리브 — 초록이 빨강만큼 세고 파랑보다 훨씬 셈. 캐릭터에는 없는 색)
const isBg = i => { const r = d[i * 4], g = d[i * 4 + 1], b = d[i * 4 + 2]; return (g > r + 60 && g > b + 60) || (g > r - 12 && g > b + 45); };

// 1) 포즈 나누기
// 캡처 가장자리의 얇은 테두리 줄은 무시 (바깥 4px), 세로줄에 그림 점이 3개 이상이면 그림이 있는 줄
const M = 4;
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (x < M || y < M || x >= W - M || y >= H - M) { const i = (y * W + x) * 4; d[i] = 0; d[i + 1] = 255; d[i + 2] = 0; }
const colOn = new Uint8Array(W);
let ytop = H, ybot = 0;
for (let x = 0; x < W; x++) { let n = 0; for (let y = 0; y < H; y++) if (!isBg(y * W + x)) { n++; ytop = Math.min(ytop, y); ybot = Math.max(ybot, y); } colOn[x] = n >= 3 ? 1 : 0; }
const poses = [];
for (let x = 0, s = -1; x <= W; x++) {
  const f = x < W && colOn[x];
  if (f && s < 0) s = x;
  if (!f && s >= 0) { if (x - s > W * 0.03) poses.push({ x0: s, x1: x - 1 }); s = -1; }
}
for (const p of poses) {
  p.y0 = H; p.y1 = 0;
  for (let y = 0; y < H; y++) for (let x = p.x0; x <= p.x1; x++) if (!isBg(y * W + x)) { p.y0 = Math.min(p.y0, y); p.y1 = Math.max(p.y1, y); }
}

// 2) k-평균 팔레트
const samples = [];
for (const p of poses) for (let y = p.y0; y <= p.y1; y += 2) for (let x = p.x0; x <= p.x1; x += 2) {
  const i = y * W + x; if (!isBg(i)) samples.push([d[i * 4], d[i * 4 + 1], d[i * 4 + 2]]);
}
const dist2 = (a, b) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2;
let pal = [samples[0]];
while (pal.length < K) {  // k-means++ 비슷하게: 지금 팔레트에서 가장 먼 점을 하나씩 더한다
  let far = null, fd = -1;
  for (let i = 0; i < samples.length; i += 7) { const c = samples[i], m = Math.min(...pal.map(p => dist2(p, c))); if (m > fd) { fd = m; far = c; } }
  pal.push(far.slice());
}
for (let it = 0; it < 12; it++) {
  const acc = pal.map(() => [0, 0, 0, 0]);
  for (const c of samples) { let bi = 0, bd = Infinity; pal.forEach((p, k) => { const v = dist2(p, c); if (v < bd) { bd = v; bi = k; } }); const a = acc[bi]; a[0] += c[0]; a[1] += c[1]; a[2] += c[2]; a[3]++; }
  pal = pal.map((p, k) => acc[k][3] ? [acc[k][0] / acc[k][3], acc[k][1] / acc[k][3], acc[k][2] / acc[k][3]].map(Math.round) : p);
}
const lum = c => 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2];
const nearest = c => { let bi = 0, bd = Infinity; pal.forEach((p, k) => { const v = dist2(p, c); if (v < bd) { bd = v; bi = k; } }); return bi; };
const weight = pal.map(c => lum(c) < 70 ? 1.7 : 1.0);  // 어두운 색(머리카락·총열·그늘)은 표를 더

// 3) 배율 (첫 포즈 키 기준)
const B = (poses[0].y1 - poses[0].y0 + 1) / T;

// 4) 칸마다 다수결
const sprites = poses.map(p => {
  const gw = Math.ceil((p.x1 - p.x0 + 1) / B) + 1, gh = Math.ceil((p.y1 - p.y0 + 1) / B);
  const ox = p.x0 - ((gw * B) - (p.x1 - p.x0 + 1)) / 2, oy = p.y1 + 1 - gh * B;  // 발 맨 아래를 칸 경계에 맞춤
  const g = new Int16Array(gw * gh).fill(-1);
  for (let gy = 0; gy < gh; gy++) for (let gx = 0; gx < gw; gx++) {
    const votes = new Float64Array(K); let bg = 0, tot = 0;
    for (let y = Math.floor(oy + gy * B); y < oy + (gy + 1) * B; y++) for (let x = Math.floor(ox + gx * B); x < ox + (gx + 1) * B; x++) {
      if (x < 0 || y < 0 || x >= W || y >= H) continue;
      const i = y * W + x; tot++;
      if (isBg(i)) { bg++; continue; }
      const k = nearest([d[i * 4], d[i * 4 + 1], d[i * 4 + 2]]); votes[k] += weight[k];
    }
    let bk = -1, bv = 0; votes.forEach((v, k) => { if (v > bv) { bv = v; bk = k; } });
    if (bk >= 0 && bv >= bg * 0.6) g[gy * gw + gx] = bk;  // 가는 발·총열도 남게 배경보다 조금 적어도 칠한다
  }
  return { gw, gh, g };
});

// 5) 손질 + 달빛 테두리
const N4 = [[1, 0], [-1, 0], [0, 1], [0, -1]];
for (const s of sprites) {
  const at = (x, y) => x >= 0 && y >= 0 && x < s.gw && y < s.gh ? s.g[y * s.gw + x] : -1;
  for (let y = 0; y < s.gh; y++) for (let x = 0; x < s.gw; x++) {  // 구멍
    if (at(x, y) >= 0) continue;
    const ns = N4.map(([dx, dy]) => at(x + dx, y + dy)).filter(v => v >= 0);
    if (ns.length >= 3) { const m = {}; ns.forEach(v => m[v] = (m[v] || 0) + 1); s.g[y * s.gw + x] = +Object.keys(m).sort((a, b) => m[b] - m[a])[0]; }
  }
  for (let y = 0; y < s.gh; y++) for (let x = 0; x < s.gw; x++) {  // 외톨이
    if (at(x, y) < 0) continue;
    let n = 0; for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if ((dx || dy) && at(x + dx, y + dy) >= 0) n++;
    if (n === 0) s.g[y * s.gw + x] = -1;
  }
  s.rgba = new Uint8ClampedArray(s.gw * s.gh * 4);
  for (let y = 0; y < s.gh; y++) for (let x = 0; x < s.gw; x++) {
    const k = at(x, y); if (k < 0) continue;
    let c = pal[k];
    const open = at(x, y - 1) < 0 || at(x - 1, y) < 0 || at(x + 1, y) < 0;
    if (open && lum(c) < 70) c = c.map((v, j) => Math.round(v * 0.55 + RIM[j] * 0.45));
    s.rgba.set([c[0], c[1], c[2], 255], (y * s.gw + x) * 4);
  }
}

// 6) 칸에 넣기 (발 가운데 = 칸 가운데, 맨 아래 줄 = 칸 맨 아래)
fs.mkdirSync(outDir, { recursive: true });
const cells = sprites.map((s, n) => {
  let feetX = 0, cnt = 0, bottom = -1;
  for (let y = 0; y < s.gh; y++) for (let x = 0; x < s.gw; x++) if (s.rgba[(y * s.gw + x) * 4 + 3]) bottom = Math.max(bottom, y);
  for (let y = bottom - 1; y <= bottom; y++) for (let x = 0; x < s.gw; x++) if (s.rgba[(y * s.gw + x) * 4 + 3]) { feetX += x; cnt++; }
  feetX = Math.round(feetX / cnt);
  const c = new Uint8ClampedArray(CELL * CELL * 4);
  for (let y = 0; y <= bottom; y++) for (let x = 0; x < s.gw; x++) {
    const o = (y * s.gw + x) * 4; if (!s.rgba[o + 3]) continue;
    const tx = x - feetX + CELL / 2, ty = y - bottom + CELL - 1;
    if (tx >= 0 && ty >= 0 && tx < CELL && ty < CELL) c.set(s.rgba.subarray(o, o + 4), (ty * CELL + tx) * 4);
  }
  fs.writeFileSync(path.join(outDir, `pose${n + 1}.png`), encode({ w: CELL, h: CELL, d: c }));
  return c;
});
const strip = new Uint8ClampedArray(CELL * cells.length * CELL * 4);
cells.forEach((c, n) => { for (let y = 0; y < CELL; y++) strip.set(c.subarray(y * CELL * 4, (y + 1) * CELL * 4), (y * CELL * cells.length + n * CELL) * 4); });
fs.writeFileSync(path.join(outDir, 'strip.png'), encode({ w: CELL * cells.length, h: CELL, d: strip }));
console.log(JSON.stringify({ poses: poses.map(p => [p.x1 - p.x0 + 1, p.y1 - p.y0 + 1]), srcPxPerDot: +B.toFixed(2), sizes: sprites.map(s => [s.gw, s.gh]), palette: pal.map(c => '#' + c.map(v => v.toString(16).padStart(2, '0')).join('')) }));
