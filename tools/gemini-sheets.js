// Gemini 가 뽑은 동작 시트(초록 배경, 2줄×3칸, 1376×768)를 게임용 온몸 스트립으로 정리한다.
//  - 초록 배경을 지우고 가장자리 초록 기운을 뺀다
//  - 덩어리(연결 요소)로 인물을 나누고 무게중심으로 칸을 정한다 (작은 조각: 총구 불꽃은 붙이고, 구석의 Gemini 표시는 버린다)
//  - 모든 시트를 같은 배율로 줄인다: 수평 조준 그림의 키 = TARGET px
//  - 가로는 몸통(키의 35~55% 줄) 가운데를 칸 가운데에, 세로는 발(맨 아래)을 FOOT 줄에 (점프 그림은 머리 위를 서 있는 그림과 같은 높이에)
//  - 각 그림의 총구(총열 방향으로 가장 먼 어두운 점)를 재서 게임의 총구 위치로 쓴다
// usage: node tools/gemini-sheets.js <시트 폴더> <출력 스프라이트 폴더>
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const CELL = 256, FOOT = 244, TARGET = 168;

// 시트별 손질: 이웃 그림 위에 겹쳐 그려진 부분(총열 끝 등)을 원래 그림에 돌려준다.
// 선분(from→to) 둘레 half px 안에서, 꼬리 색(아주 흰색·주황)이 아닌 점은 cell 번째 그림의 것으로 본다.
const FIXES = {
  'aim_sheet.png': [{ from: [812, 595], to: [908, 688], half: 9, cell: 4 }],
};

function load(file) {
  const im = decode(file), W = im.w, H = im.h, N = W * H;
  const isBg = i => { const r = im.d[i * 4], g = im.d[i * 4 + 1], b = im.d[i * 4 + 2]; return g > 120 && g > r + 45 && g > b + 45; };
  const fg = new Uint8Array(N);
  for (let i = 0; i < N; i++) fg[i] = isBg(i) ? 0 : 1;
  // 초록 기운 빼기 (배경과 맞닿은 테두리 색)
  for (let i = 0; i < N; i++) {
    if (!fg[i]) continue;
    const r = im.d[i * 4], b = im.d[i * 4 + 2], m = Math.max(r, b);
    if (im.d[i * 4 + 1] > m + 18) im.d[i * 4 + 1] = m + 18;
  }
  // 연결 요소: 이웃 그림과 총 끝이 살짝 닿아 한 덩어리가 되지 않도록, 먼저 2px 깎아 낸 모양으로 나누고
  // 깎인 테두리는 가장 가까운 덩어리에 돌려준다
  const R = 4, core = new Uint8Array(N);
  for (let y = R; y < H - R; y++) for (let x = R; x < W - R; x++) {
    let ok = 1;
    for (let j = -R; j <= R && ok; j++) for (let i = -R; i <= R; i++) if (!fg[(y + j) * W + x + i]) { ok = 0; break; }
    core[y * W + x] = ok;
  }
  const label = new Int32Array(N).fill(-1), comps = [];
  for (let i = 0; i < N; i++) {
    if (!core[i] || label[i] >= 0) continue;
    const c = { id: comps.length, n: 0, sx: 0, sy: 0, x0: 1e9, y0: 1e9, x1: -1, y1: -1 }, st = [i];
    label[i] = c.id;
    while (st.length) {
      const j = st.pop(), x = j % W, y = (j / W) | 0;
      c.n++; c.sx += x; c.sy += y; c.x0 = Math.min(c.x0, x); c.x1 = Math.max(c.x1, x); c.y0 = Math.min(c.y0, y); c.y1 = Math.max(c.y1, y);
      for (const k of [j - 1, j + 1, j - W, j + W]) {
        if (k < 0 || k >= N || !core[k] || label[k] >= 0 || Math.abs((k % W) - x) > 1) continue;
        label[k] = c.id; st.push(k);
      }
    }
    comps.push(c);
  }
  // 깎인 테두리·가는 선(총열 끝 등)을 가까운 덩어리로 넓혀 붙이기 (너비 우선)
  let front = [];
  for (let i = 0; i < N; i++) if (label[i] >= 0) front.push(i);
  while (front.length) {
    const next = [];
    for (const j of front) {
      const x = j % W;
      for (const k of [j - 1, j + 1, j - W, j + W]) {
        if (k < 0 || k >= N || !fg[k] || label[k] >= 0 || Math.abs((k % W) - x) > 1) continue;
        label[k] = label[j]; next.push(k);
        const c = comps[label[j]], kx = k % W, ky = (k / W) | 0;
        c.n++; c.sx += kx; c.sy += ky; c.x0 = Math.min(c.x0, kx); c.x1 = Math.max(c.x1, kx); c.y0 = Math.min(c.y0, ky); c.y1 = Math.max(c.y1, ky);
      }
    }
    front = next;
  }
  // 깎으면 사라지는 작은 조각(불꽃 등)은 따로 덩어리로
  for (let i = 0; i < N; i++) {
    if (!fg[i] || label[i] >= 0) continue;
    const c = { id: comps.length, n: 0, sx: 0, sy: 0, x0: 1e9, y0: 1e9, x1: -1, y1: -1 }, st = [i];
    label[i] = c.id;
    while (st.length) {
      const j = st.pop(), x = j % W, y = (j / W) | 0;
      c.n++; c.sx += x; c.sy += y; c.x0 = Math.min(c.x0, x); c.x1 = Math.max(c.x1, x); c.y0 = Math.min(c.y0, y); c.y1 = Math.max(c.y1, y);
      for (const k of [j - 1, j + 1, j - W, j + W]) {
        if (k < 0 || k >= N || !fg[k] || label[k] >= 0 || Math.abs((k % W) - x) > 1) continue;
        label[k] = c.id; st.push(k);
      }
    }
    comps.push(c);
  }
  // 칸 배정: 큰 덩어리는 무게중심으로, 작은 조각은 가장 가까운 큰 덩어리에 (멀면 버림 → Gemini 표시 등)
  const cellOf = c => Math.min(1, Math.floor(c.sy / c.n / (H / 2))) * 3 + Math.min(2, Math.floor(c.sx / c.n / (W / 3)));
  let big = comps.filter(c => c.n > 4000);
  // 그래도 두 그림이 한 덩어리면(다른 덩어리의 1.6배 이상), 세로 픽셀 수가 가장 적은 열에서 가로로 나눈다
  const med = big.map(c => c.n).sort((p, q) => p - q)[Math.floor(big.length / 2)];
  for (const c of [...big]) {
    if (c.n < med * 1.6) continue;
    const hist = new Float64Array(W);
    for (let y = c.y0; y <= c.y1; y++) for (let x = c.x0; x <= c.x1; x++) if (label[y * W + x] === c.id) hist[x]++;
    let cut = -1, lo = 1e9;
    for (let x = Math.round(c.x0 + (c.x1 - c.x0) * 0.3); x <= c.x0 + (c.x1 - c.x0) * 0.7; x++) if (hist[x] < lo) { lo = hist[x]; cut = x; }
    const d = { id: comps.length, n: 0, sx: 0, sy: 0, x0: 1e9, y0: 1e9, x1: -1, y1: -1 };
    // 색을 따라 나누기: 자른 열에서 먼 양쪽을 씨앗으로, 색이 크게 바뀌는 곳(총 ↔ 꼬리 경계)을 넘기 어렵게 하여 퍼뜨린다
    const side = new Int8Array(N), cost = new Float64Array(N).fill(Infinity), buckets = [];
    const push = (i, cst, sd) => { if (cst >= cost[i]) return; cost[i] = cst; side[i] = sd; (buckets[cst] = buckets[cst] || []).push(i); };
    for (let i = 0; i < N; i++) {
      if (label[i] !== c.id) continue;
      const x = i % W;
      if (x < cut - 60) push(i, 0, 1); else if (x > cut + 120) push(i, 0, 2);
    }
    for (let b = 0; b < buckets.length; b++) {
      const list = buckets[b]; if (!list) continue;
      for (const i of list) {
        if (cost[i] !== b) continue;
        const x = i % W;
        for (const k of [i - 1, i + 1, i - W, i + W]) {
          if (k < 0 || k >= N || label[k] !== c.id || Math.abs((k % W) - x) > 1) continue;
          const diff = Math.abs(im.d[i * 4] - im.d[k * 4]) + Math.abs(im.d[i * 4 + 1] - im.d[k * 4 + 1]) + Math.abs(im.d[i * 4 + 2] - im.d[k * 4 + 2]);
          push(k, b + 1 + Math.round(diff / 12), side[i]);
        }
      }
      buckets[b] = null;
    }
    Object.assign(c, { n: 0, sx: 0, sy: 0, x0: 1e9, y0: 1e9, x1: -1, y1: -1 });
    for (let i = 0; i < N; i++) {
      if (label[i] !== c.id) continue;
      const x = i % W, y = (i / W) | 0, t = side[i] === 2 ? d : c;
      if (t === d) label[i] = d.id;
      t.n++; t.sx += x; t.sy += y; t.x0 = Math.min(t.x0, x); t.x1 = Math.max(t.x1, x); t.y0 = Math.min(t.y0, y); t.y1 = Math.max(t.y1, y);
    }
    comps.push(d); big.push(d);
    if (process.env.DEBUG) console.log('나눔', c.id, '열', cut);
  }
  if (process.env.DEBUG) console.log(file, big.map(c => `${c.n}@${Math.round(c.sx / c.n)},${Math.round(c.sy / c.n)} [${c.x0}-${c.x1}]`).join(" | "));
  const owner = new Int32Array(comps.length).fill(-1), cells = [[], [], [], [], [], []];
  for (const c of big) { owner[c.id] = cellOf(c); cells[owner[c.id]].push(c); }
  for (const c of comps) {
    if (owner[c.id] >= 0 || c.n < 4) continue;
    let best = -1, bd = 1e9;
    for (const b of big) {
      const cx = c.sx / c.n, cy = c.sy / c.n, d = Math.hypot(Math.max(b.x0 - cx, 0, cx - b.x1), Math.max(b.y0 - cy, 0, cy - b.y1));
      if (d < bd) { bd = d; best = owner[b.id]; }
    }
    if (bd < 14) { owner[c.id] = best; cells[best].push(c); }
  }
  const override = new Int8Array(N).fill(-1);
  for (const fx of FIXES[path.basename(file)] || []) {
    const [ax, ay] = fx.from, [bx, by] = fx.to, L = Math.hypot(bx - ax, by - ay), ux = (bx - ax) / L, uy = (by - ay) / L;
    for (let y = Math.min(ay, by) - fx.half; y <= Math.max(ay, by) + fx.half; y++) for (let x = Math.min(ax, bx) - fx.half; x <= Math.max(ax, bx) + fx.half; x++) {
      const i = y * W + x; if (!fg[i]) continue;
      const t = (x - ax) * ux + (y - ay) * uy, dist = Math.abs((x - ax) * uy - (y - ay) * ux);
      if (t < 0 || t > L + 2 || dist > fx.half) continue;
      const r = im.d[i * 4], g = im.d[i * 4 + 1], b = im.d[i * 4 + 2];
      if (Math.min(r, g, b) > 215 || (r > 170 && r > g + 50 && b < 110)) continue;
      override[i] = fx.cell;
    }
  }
  const frames = cells.map((list, k) => {
    const box = list.reduce((a, c) => ({ x0: Math.min(a.x0, c.x0), y0: Math.min(a.y0, c.y0), x1: Math.max(a.x1, c.x1), y1: Math.max(a.y1, c.y1) }), { x0: 1e9, y0: 1e9, x1: -1, y1: -1 });
    const mine = i => override[i] >= 0 ? override[i] === k : label[i] >= 0 && owner[label[i]] === k;
    // 몸통 가로 중심: 키의 35~55% 줄
    let sx = 0, sn = 0;
    for (let y = Math.round(box.y0 + (box.y1 - box.y0) * 0.35); y <= box.y0 + (box.y1 - box.y0) * 0.55; y++)
      for (let x = box.x0; x <= box.x1; x++) if (mine(y * W + x)) { sx += x; sn++; }
    return { ...box, ax: sx / sn, mine, n: list.length };
  });
  return { im, W, H, frames };
}

// 한 그림을 칸에 줄여 찍기 (면적 평균). top: 머리 위를 맞출 줄 (없으면 발을 FOOT 에)
function render(sheet, f, scale, top) {
  const { im, W, H } = sheet, out = new Uint8ClampedArray(CELL * CELL * 4);
  const baseY = top === undefined ? f.y1 + 1 - FOOT / scale : f.y0 - top / scale;
  for (let cy = 0; cy < CELL; cy++) for (let cx = 0; cx < CELL; cx++) {
    const xa = f.ax + (cx - CELL / 2) / scale, xb = xa + 1 / scale, ya = baseY + cy / scale, yb = ya + 1 / scale;
    let r = 0, g = 0, b = 0, a = 0, n = 0;
    for (let y = Math.floor(ya); y < Math.ceil(yb); y++) for (let x = Math.floor(xa); x < Math.ceil(xb); x++) {
      const wx = Math.min(x + 1, xb) - Math.max(x, xa), wy = Math.min(y + 1, yb) - Math.max(y, ya);
      if (wx <= 0 || wy <= 0) continue;
      const w = wx * wy; n += w;
      if (x < 0 || y < 0 || x >= W || y >= H || !f.mine(y * W + x)) continue;
      const o = (y * W + x) * 4; r += im.d[o] * w; g += im.d[o + 1] * w; b += im.d[o + 2] * w; a += w;
    }
    if (!a) continue;
    const t = (cy * CELL + cx) * 4;
    out[t] = r / a; out[t + 1] = g / a; out[t + 2] = b / a; out[t + 3] = Math.round(255 * Math.min(1, a / n));
  }
  return out;
}

// 총구: 총열 방향(deg, 위가 +)으로 가장 먼 어두운 점 (칸 좌표)
function muzzle(cell, deg) {
  const ux = Math.cos(deg * Math.PI / 180), uy = -Math.sin(deg * Math.PI / 180);
  let best = null, bd = -1e9;
  for (let y = 0; y < CELL; y++) for (let x = CELL / 2; x < CELL; x++) {
    const t = (y * CELL + x) * 4;
    if (cell[t + 3] < 128) continue;
    if (cell[t] + cell[t + 1] + cell[t + 2] > 330) continue;  // 총은 어두운 색 (불꽃·흰 소매 제외)
    const d = x * ux + y * uy;
    if (d > bd) { bd = d; best = [x, y]; }
  }
  return best;
}

module.exports = { load };
if (require.main !== module) return;

const [, , srcDir, outDir] = process.argv;
const run = load(path.join(srcDir, 'run_sheet.png'));
const aim = load(path.join(srcDir, 'aim_sheet.png'));
const jump = load(path.join(srcDir, 'jump_hurt_sheet.png'));
const level = aim.frames[2];
const scale = TARGET / (level.y1 - level.y0 + 1);
const standTop = FOOT - (level.y1 - level.y0 + 1) * scale;
console.log('배율', scale.toFixed(4), '수평 조준 원본 키', level.y1 - level.y0 + 1, '조각 수', [run, aim, jump].map(s => s.frames.map(f => f.n).join('')).join(' / '));

const strips = {
  aim_u2: [[aim, 0]], aim_u1: [[aim, 1]], aim: [[aim, 2]], aim_d1: [[aim, 3]], aim_d2: [[aim, 4]],
  shoot: [[aim, 5], [aim, 2]],
  run: [0, 1, 2, 3, 4, 5].map(i => [run, i]),
  jump: [[jump, 0, 'top'], [jump, 1, 'top'], [jump, 2, 'top']],
  fall: [[jump, 2, 'top']],
  hurt: [[jump, 5]],
};
const MUZZLE_DEG = { aim_u2: 45, aim_u1: 22, aim: 0, aim_d1: -22, aim_d2: -45, shoot: 0, run: 0, jump: 0, fall: 0, hurt: 20 };
fs.mkdirSync(outDir, { recursive: true });
const muzzles = {};
for (const name in strips) {
  const cells = strips[name].map(([s, i, mode]) => render(s, s.frames[i], scale, mode === 'top' ? standTop : undefined));
  const W = CELL * cells.length, d = new Uint8ClampedArray(W * CELL * 4);
  cells.forEach((c, k) => { for (let y = 0; y < CELL; y++) d.set(c.subarray(y * CELL * 4, (y + 1) * CELL * 4), (y * W + k * CELL) * 4); });
  fs.writeFileSync(path.join(outDir, name + '.png'), encode({ w: W, h: CELL, d }));
  muzzles[name] = muzzle(cells[name === 'shoot' ? 1 : 0], MUZZLE_DEG[name]);
}
console.log('총구(칸 px)', JSON.stringify(muzzles));
fs.writeFileSync(path.join(srcDir, 'muzzles.json'), JSON.stringify({ cell: CELL, foot: FOOT, muzzles }, null, 1));
