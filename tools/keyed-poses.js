// 초록 배경 위 여러 포즈 그림(AI 시안)을 게임용 부드러운 스프라이트로: 초록을 투명하게(가장자리는 반투명 + 초록 번짐 제거),
// 비어 있는 세로줄로 포즈를 나누고, 모든 포즈를 같은 배율로 면적 평균 축소해 CELL×CELL 칸에 발을 맞춰 넣는다.
// 게임에서는 smooth_filter(선형 + 밉맵)로 작게 그린다 — 지금 주인공(HD 그림)과 같은 방식.
// 총구: 포즈마다 총이 있는 쪽(가장 오른쪽)의 어두운 점 = 총구 끝 → 칸 좌표로 출력
// usage: node tools/keyed-poses.js <시안.png> <출력 폴더> <이름1,이름2,...> [첫 포즈 키(px)=96] [칸=128]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const [, , input, outDir, namesArg, heightArg = 96, cellArg = 128] = process.argv;
const names = namesArg.split(','), TH = +heightArg, CELL = +cellArg;
const im = decode(input), W = im.w, H = im.h, src = im.d;
// 1) 초록 빼기: 초록 정도(g - max(r,b))로 알파, 가장자리 초록 번짐은 g 를 max(r,b) 로 눌러 없앤다
const rgba = new Float32Array(W * H * 4);
const M = 4;  // 캡처 테두리 줄 무시
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const i = (y * W + x) * 4, r = src[i], g = src[i + 1], b = src[i + 2];
  const green = g - Math.max(r, b);
  let a = green > 25 ? Math.max(0, Math.min(1, 1 - (green - 25) / 90)) : 1;
  if (x < M || y < M || x >= W - M || y >= H - M) a = 0;
  const gg = green > 0 ? Math.max(r, b) : g;
  rgba[i] = r * a; rgba[i + 1] = gg * a; rgba[i + 2] = b * a; rgba[i + 3] = a;  // 미리 곱한 알파
}
// 2) 포즈 나누기: 붙어 있는 덩어리(4방향)마다 번호를 매기고, 큰 덩어리 = 포즈 (왼쪽부터), 작은 조각은 가장 가까운 포즈에 붙인다.
//    (총끝이 옆 포즈의 꼬리와 같은 세로줄에 겹쳐도 서로 닿지만 않으면 나뉜다)
const label = new Int32Array(W * H).fill(-1), comps = [];
for (let s = 0; s < W * H; s++) {
  if (label[s] >= 0 || rgba[s * 4 + 3] <= 0.5) continue;
  const c = { id: comps.length, n: 0, x0: W, x1: 0, y0: H, y1: 0, sx: 0 }, stack = [s];
  label[s] = c.id;
  while (stack.length) {
    const p = stack.pop(), x = p % W, y = (p / W) | 0;
    c.n++; c.sx += x; c.x0 = Math.min(c.x0, x); c.x1 = Math.max(c.x1, x); c.y0 = Math.min(c.y0, y); c.y1 = Math.max(c.y1, y);
    for (const q of [p - 1, p + 1, p - W, p + W]) {
      if (q < 0 || q >= W * H || (q % W === 0 && p % W === W - 1) || (p % W === 0 && q % W === W - 1)) continue;
      if (label[q] < 0 && rgba[q * 4 + 3] > 0.5) { label[q] = c.id; stack.push(q); }
    }
  }
  comps.push(c);
}
const big = comps.filter(c => c.n > 2000).sort((a, b) => a.sx / a.n - b.sx / b.n);
if (big.length !== names.length) { console.error('큰 덩어리', big.length, '≠ 이름 수', names.length); process.exit(1); }
const owner = new Map(big.map((c, k) => [c.id, k]));
for (const c of comps) {
  if (owner.has(c.id)) continue;
  let bk = 0, bd = Infinity;  // 상자 사이 거리가 가장 가까운 포즈
  big.forEach((b, k) => { const dx = Math.max(0, b.x0 - c.x1, c.x0 - b.x1), dy = Math.max(0, b.y0 - c.y1, c.y0 - b.y1), dd = dx * dx + dy * dy; if (dd < bd) { bd = dd; bk = k; } });
  owner.set(c.id, bk);
}
const poses = big.map(() => ({ x0: W, x1: 0, y0: H, y1: 0 }));
for (let s = 0; s < W * H; s++) {
  if (label[s] < 0) continue;
  const p = poses[owner.get(label[s])], x = s % W, y = (s / W) | 0;
  p.x0 = Math.min(p.x0, x); p.x1 = Math.max(p.x1, x); p.y0 = Math.min(p.y0, y); p.y1 = Math.max(p.y1, y);
}
// 반투명 가장자리(알파 0.5 이하)는 가장 가까운 덩어리의 포즈로 — 아래 축소에서 그 포즈 것만 담는다
const poseOf = (x, y) => {
  for (let r = 0; r <= 2; r++) for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
    const xx = x + dx, yy = y + dy; if (xx < 0 || yy < 0 || xx >= W || yy >= H) continue;
    const l = label[yy * W + xx]; if (l >= 0) return owner.get(l);
  }
  return -1;
};
// 3) 배율: 첫 포즈 키 → TH px
const f = TH / (poses[0].y1 - poses[0].y0 + 1);
fs.mkdirSync(outDir, { recursive: true });
const muzzles = {};
poses.forEach((p, n) => {
  const pw = Math.ceil((p.x1 - p.x0 + 1) * f), ph = Math.ceil((p.y1 - p.y0 + 1) * f);
  const small = new Float32Array(pw * ph * 4), wsum = new Float32Array(pw * ph);
  // 면적 평균 축소 (원본 점을 작은 칸에 나눠 담기)
  for (let y = p.y0; y <= p.y1; y++) for (let x = p.x0; x <= p.x1; x++) {
    if (rgba[(y * W + x) * 4 + 3] > 0 && poseOf(x, y) !== n) continue;  // 옆 포즈의 조각은 담지 않는다
    const tx = Math.min(pw - 1, Math.floor((x - p.x0) * f)), ty = Math.min(ph - 1, Math.floor((y - p.y0) * f)), t = ty * pw + tx, i = (y * W + x) * 4;
    small[t * 4] += rgba[i]; small[t * 4 + 1] += rgba[i + 1]; small[t * 4 + 2] += rgba[i + 2]; small[t * 4 + 3] += rgba[i + 3]; wsum[t]++;
  }
  // 발: 맨 아래 줄들의 불투명 가운데
  let feet = 0, cnt = 0;
  for (let ty = ph - 3; ty < ph; ty++) for (let tx = 0; tx < pw; tx++) { const t = ty * pw + tx; if (wsum[t] && small[t * 4 + 3] / wsum[t] > 0.5) { feet += tx; cnt++; } }
  feet = Math.round(feet / Math.max(1, cnt));
  const out = new Uint8ClampedArray(CELL * CELL * 4);
  let tip = null;
  for (let ty = 0; ty < ph; ty++) for (let tx = 0; tx < pw; tx++) {
    const t = ty * pw + tx; if (!wsum[t]) continue;
    const a = small[t * 4 + 3] / wsum[t]; if (a <= 0.02) continue;
    const cx = tx - feet + CELL / 2, cy = ty - ph + CELL;
    if (cx < 0 || cy < 0 || cx >= CELL || cy >= CELL) continue;
    const r = small[t * 4] / small[t * 4 + 3], g = small[t * 4 + 1] / small[t * 4 + 3], b = small[t * 4 + 2] / small[t * 4 + 3];
    out.set([r, g, b, a * 255], (cy * CELL + cx) * 4);
    // 총구 후보: 어둡고 불투명한 점 가운데 가장 오른쪽 (같으면 위쪽)
    if (a > 0.6 && 0.3 * r + 0.59 * g + 0.11 * b < 70 && (!tip || cx > tip[0])) tip = [cx, cy];
  }
  fs.writeFileSync(path.join(outDir, names[n] + '.png'), encode({ w: CELL, h: CELL, d: out }));
  muzzles[names[n]] = tip;
});
console.log(JSON.stringify({ scale: +f.toFixed(4), poses: poses.map(p => [p.x1 - p.x0 + 1, p.y1 - p.y0 + 1]), muzzleCell: muzzles }));
