// 초록 배경 위 넋 그림(Gemini 시안: 할머니 넋 · 아이 넋 · 떠도는 넋 · 넋 불빛 여러 색)을 게임용 부드러운 스프라이트로.
// 초록을 투명하게(가장자리 반투명 + 초록 번짐 제거) → 붙어 있는 덩어리로 나누고(왼쪽부터 할머니·아이·떠도는 넋, 나머지는 넋 불빛 —
// 색으로 이름을 붙인다) → 그림마다 정해진 키로 면적 평균 축소한다. 멀리 떨어진 작은 조각(시안 귀퉁이 표시 등)은 버린다.
// 아이 넋은 바람개비 머리를 지운 그림(child_hand.png)도 만든다 — 게임이 그 자리에 도는 바람개비를 그린다.
// 그림 1점 = 월드 0.5px (여우비와 같은 배율, 게임에서 scale 0.5 + 부드러운 필터).
// usage: node tools/soul-sprites.js <시안.png> <출력 폴더> [미리보기.png]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const [, , input, outDir, previewPath] = process.argv;
// 그림마다 키 (그림 점). 여우비 서기 그림 키가 96점.
const HEIGHT = { grandma: 80, child: 62, wanderer: 92, light: 30 };
const im = decode(input), W = im.w, H = im.h, src = im.d;

// 1) 초록 빼기 (keyed-poses.js 와 같은 규칙): 미리 곱한 알파
const rgba = new Float32Array(W * H * 4);
const M = 4;
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const i = (y * W + x) * 4, r = src[i], g = src[i + 1], b = src[i + 2];
  const green = g - Math.max(r, b);
  let a = green > 25 ? Math.max(0, Math.min(1, 1 - (green - 25) / 90)) : 1;
  if (x < M || y < M || x >= W - M || y >= H - M) a = 0;
  const gg = green > 0 ? Math.max(r, b) : g;
  rgba[i] = r * a; rgba[i + 1] = gg * a; rgba[i + 2] = b * a; rgba[i + 3] = a;
}

// 2) 덩어리 (4방향)
const label = new Int32Array(W * H).fill(-1), comps = [];
for (let s = 0; s < W * H; s++) {
  if (label[s] >= 0 || rgba[s * 4 + 3] <= 0.5) continue;
  const c = { id: comps.length, n: 0, x0: W, x1: 0, y0: H, y1: 0, sx: 0, r: 0, g: 0, b: 0 }, stack = [s];
  label[s] = c.id;
  while (stack.length) {
    const p = stack.pop(), x = p % W, y = (p / W) | 0, i = p * 4;
    c.n++; c.sx += x; c.x0 = Math.min(c.x0, x); c.x1 = Math.max(c.x1, x); c.y0 = Math.min(c.y0, y); c.y1 = Math.max(c.y1, y);
    c.r += rgba[i] / rgba[i + 3]; c.g += rgba[i + 1] / rgba[i + 3]; c.b += rgba[i + 2] / rgba[i + 3];
    for (const q of [p - 1, p + 1, p - W, p + W]) {
      if (q < 0 || q >= W * H || (q % W === 0 && p % W === W - 1) || (p % W === 0 && q % W === W - 1)) continue;
      if (label[q] < 0 && rgba[q * 4 + 3] > 0.5) { label[q] = c.id; stack.push(q); }
    }
  }
  comps.push(c);
}
const big = comps.filter(c => c.n > 8000).sort((a, b) => a.sx / a.n - b.sx / b.n);
if (big.length < 4) { console.error('큰 덩어리가', big.length, '개뿐'); process.exit(1); }
// 넋 불빛 색 이름
function lightName(c) {
  const r = c.r / c.n, g = c.g / c.n, b = c.b / c.n;
  if (b > r && b > g - 10) return 'light_cyan';
  if (g > b + 40 && g > r - 40) return 'light_yellow';
  if (b > g + 15) return 'light_pink';
  return 'light_peach';
}
const names = big.map((c, k) => k < 3 ? ['grandma', 'child', 'wanderer'][k] : lightName(c));
const owner = new Map(big.map((c, k) => [c.id, k]));
for (const c of comps) {  // 작은 조각: 가까운(40점 안) 큰 덩어리에 붙이고, 아니면 버린다
  if (owner.has(c.id)) continue;
  let bk = -1, bd = 40 * 40;
  big.forEach((b, k) => { const dx = Math.max(0, b.x0 - c.x1, c.x0 - b.x1), dy = Math.max(0, b.y0 - c.y1, c.y0 - b.y1), dd = dx * dx + dy * dy; if (dd < bd) { bd = dd; bk = k; } });
  owner.set(c.id, bk);
}
const boxes = big.map(() => ({ x0: W, x1: 0, y0: H, y1: 0 }));
for (let s = 0; s < W * H; s++) {
  if (label[s] < 0 || owner.get(label[s]) < 0) continue;
  const p = boxes[owner.get(label[s])], x = s % W, y = (s / W) | 0;
  p.x0 = Math.min(p.x0, x); p.x1 = Math.max(p.x1, x); p.y0 = Math.min(p.y0, y); p.y1 = Math.max(p.y1, y);
}
const poseOf = (x, y) => {
  for (let r = 0; r <= 2; r++) for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
    const xx = x + dx, yy = y + dy; if (xx < 0 || yy < 0 || xx >= W || yy >= H) continue;
    const l = label[yy * W + xx]; if (l >= 0) return owner.get(l);
  }
  return -1;
};

// 3) 축소해서 내보내기
fs.mkdirSync(outDir, { recursive: true });
const meta = {};
const sprites = [];
function shrink(n, outName, skip) {
  const p = boxes[n], kind = names[n].startsWith('light') ? 'light' : names[n];
  const f = HEIGHT[kind] / (p.y1 - p.y0 + 1);
  const pw = Math.ceil((p.x1 - p.x0 + 1) * f) + 2, ph = Math.ceil((p.y1 - p.y0 + 1) * f) + 2;
  const small = new Float32Array(pw * ph * 4), wsum = new Float32Array(pw * ph);
  for (let y = p.y0; y <= p.y1; y++) for (let x = p.x0; x <= p.x1; x++) {
    const i = (y * W + x) * 4;
    if (rgba[i + 3] > 0 && poseOf(x, y) !== n) continue;
    if (skip && skip(x, y)) continue;
    const tx = 1 + Math.min(pw - 3, Math.floor((x - p.x0) * f)), ty = 1 + Math.min(ph - 3, Math.floor((y - p.y0) * f)), t = ty * pw + tx;
    small[t * 4] += rgba[i]; small[t * 4 + 1] += rgba[i + 1]; small[t * 4 + 2] += rgba[i + 2]; small[t * 4 + 3] += rgba[i + 3]; wsum[t]++;
  }
  const out = new Uint8ClampedArray(pw * ph * 4);
  for (let t = 0; t < pw * ph; t++) {
    if (!wsum[t]) continue;
    const a = small[t * 4 + 3] / wsum[t]; if (a <= 0.02) continue;
    out.set([small[t * 4] / small[t * 4 + 3], small[t * 4 + 1] / small[t * 4 + 3], small[t * 4 + 2] / small[t * 4 + 3], a * 255], t * 4);
  }
  fs.writeFileSync(path.join(outDir, outName + '.png'), encode({ w: pw, h: ph, d: out }));
  sprites.push({ w: pw, h: ph, d: out });
  // 기준점: 넋 사람은 꼬리 끝(아래 가운데), 넋 불빛은 동그란 몸 가운데
  let anchor = [pw / 2, ph - 1];
  if (kind === 'light') {
    let maxw = 0;
    for (let ty = Math.floor(ph / 2); ty < ph; ty++) { let c = 0; for (let tx = 0; tx < pw; tx++) if (out[(ty * pw + tx) * 4 + 3] > 128) c++; maxw = Math.max(maxw, c); }
    anchor = [pw / 2, ph - 1 - maxw / 2];
  }
  meta[outName] = { size: [pw, ph], anchor: anchor.map(v => +v.toFixed(1)), scale: +f.toFixed(4) };
  return { f, p, pw, ph };
}
names.forEach((name, n) => {
  const r = shrink(n, name);
  if (name === 'child') {
    // 바람개비 머리: 덩어리 오른쪽 위의 알록달록한 점들 (흰 옷·검은 머리·피부가 아닌 진한 색) → 지운 그림을 따로
    const p = r.p, colorful = (x, y) => {
      const i = (y * W + x) * 4, a = rgba[i + 3]; if (a <= 0) return false;
      const R = rgba[i] / a, G = rgba[i + 1] / a, B = rgba[i + 2] / a, mx = Math.max(R, G, B), mn = Math.min(R, G, B);
      return mx - mn > 70;
    };
    let hx0 = W, hx1 = 0, hy0 = H, hy1 = 0;
    for (let y = p.y0; y <= p.y0 + (p.y1 - p.y0) * 0.55; y++) for (let x = Math.round(p.x0 + (p.x1 - p.x0) * 0.62); x <= p.x1; x++) {
      if (colorful(x, y)) { hx0 = Math.min(hx0, x); hx1 = Math.max(hx1, x); hy0 = Math.min(hy0, y); hy1 = Math.max(hy1, y); }
    }
    const pad = 4;
    const inHead = (x, y) => x >= hx0 - pad && x <= hx1 + pad && y >= hy0 - pad && y <= hy1 + pad;
    shrink(n, 'child_hand', inHead);
    meta.child.pinwheel = [+(1 + ((hx0 + hx1) / 2 - p.x0) * r.f).toFixed(1), +(1 + ((hy0 + hy1) / 2 - p.y0) * r.f).toFixed(1), +((hx1 - hx0) * r.f / 2).toFixed(1)];
  }
});
fs.writeFileSync(path.join(outDir, 'souls.json'), JSON.stringify(meta, null, 1));
console.log(JSON.stringify(meta));

// 4) 미리보기: 짙은 밤색 바탕에 4배로 나란히
if (previewPath) {
  const Z = 4, gap = 8, PW = sprites.reduce((s, sp) => s + sp.w + gap, gap) * Z, PH = (Math.max(...sprites.map(sp => sp.h)) + gap * 2) * Z;
  const d = new Uint8ClampedArray(PW * PH * 4);
  for (let i = 0; i < PW * PH; i++) d.set([35, 27, 64, 255], i * 4);
  let ox = gap;
  for (const sp of sprites) {
    const oy = PH / Z - gap - sp.h;
    for (let y = 0; y < sp.h; y++) for (let x = 0; x < sp.w; x++) {
      const s = (y * sp.w + x) * 4, a = sp.d[s + 3] / 255; if (!a) continue;
      for (let zy = 0; zy < Z; zy++) for (let zx = 0; zx < Z; zx++) {
        const t = (((oy + y) * Z + zy) * PW + (ox + x) * Z + zx) * 4;
        for (let k = 0; k < 3; k++) d[t + k] = d[t + k] * (1 - a) + sp.d[s + k] * a;
      }
    }
    ox += sp.w + gap;
  }
  fs.writeFileSync(previewPath, encode({ w: PW, h: PH, d }));
}
