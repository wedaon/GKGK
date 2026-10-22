// 이나리식 지형 타일 (새 주인공과 같은 픽셀 크기: 조각 22점 = 월드 32px, 그림 1점 ≈ 월드 1.45px).
// 귀여운 몽글 눈·찹쌀떡 돌(make-terrain.js) 대신, 짙고 차분한 돌덩이와 결, 윗면엔 얇은 서리 + 달빛 테두리 한 줄,
// 서리 사이로 돋은 이끼 풀, 돌 틈의 혼불 반짝임. 둥근 바깥 모서리와 가운데 변형 조각(큰 돌·혼불 구슬·여우 발자국·반짝임)은 남긴다.
// 조각판 배치는 make-terrain.js 와 같다 (ascii_level.gd _draw_autotile 이 그림 가로 / 6 을 조각 크기로 쓴다).
// usage: node tools/make-terrain-inari.js <출력 폴더> [미리보기.png]
'use strict';
const fs = require('fs');
const path = require('path');
const { encode } = require('./png.js');

const T = 22;
const hex = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16), 255];
const CLEAR = [0, 0, 0, 0];
const ROCK = {
  seam: hex('#07061a'), stoneD: hex('#0b0a1f'), stone: hex('#0f0e28'), stoneL: hex('#141331'), stoneH: hex('#1b1a3f'),
  bandS: hex('#18183a'), band: hex('#20214c'), bandL: hex('#2a2d5e'), bandH: hex('#3a407c'),
  rim: hex('#7a84ca'), outline: hex('#050414'),
  frostS: hex('#8e9ad6'), frost: hex('#cbd4f5'), frostH: hex('#f1f4ff'),
  mossD: hex('#163739'), moss: hex('#22585a'), mossL: hex('#3a8a80'),
  glint: hex('#7fe6ff'), glintH: hex('#d8fbff'),
  orbD: hex('#1b5e8a'), orb: hex('#34b6e2'), orbL: hex('#90ecff'), orbH: hex('#f4feff'), stem: hex('#1d2f50'),
  paw: hex('#1d3264'), pawH: hex('#2a4a8c'),
};
const BACK = {
  seam: hex('#0b0a22'), stoneD: hex('#0f0e29'), stone: hex('#12112f'), stoneL: hex('#151435'), stoneH: hex('#19183c'),
  bandS: hex('#151436'), band: hex('#19193f'), bandL: hex('#1e1f48'), bandH: hex('#24265a'),
  rim: hex('#2e3270'), outline: null,
  orbD: hex('#16264e'), orb: hex('#1d3a66'), orbL: hex('#285080'), orbH: hex('#386a92'),
};

// 석축: 22칸 주기로 세 줄(높이 8·7·7), 줄마다 너비가 다른 돌을 엇갈려 쌓는다. 돌 사이 1점 틈, 돌 모서리 점은 틈 색(살짝 둥근 돌)
const COURSES = [{ y: 0, h: 8, joints: [0, 9] }, { y: 8, h: 7, joints: [4, 15] }, { y: 15, h: 7, joints: [1, 7, 16] }];
const wrap = v => ((v % T) + T) % T;
function stoneAt(x, y) {
  x = wrap(x); y = wrap(y);
  const ci = COURSES.findIndex(c => y >= c.y && y < c.y + c.h), c = COURSES[ci];
  // 이 줄에서 x 가 속한 돌: 이음매 j 다음부터 다음 이음매 전까지
  let k = c.joints.length - 1;
  for (let j = 0; j < c.joints.length; j++) if (x >= c.joints[j]) k = j;
  const x0 = c.joints[k], x1 = k + 1 < c.joints.length ? c.joints[k + 1] : c.joints[0] + T;
  const lx = x >= x0 ? x - x0 : x + T - x0, w = x1 - x0, ly = y - c.y;
  return { id: ci * 4 + k, lx, ly, w, h: c.h };
}
const isSeam = (x, y) => {
  const s = stoneAt(x, y);
  if (s.lx === 0 || s.ly === s.h - 1) return true;                                   // 왼쪽 이음매 · 아래 줄 틈
  return (s.lx === 1 || s.lx === s.w - 1) && (s.ly === 0 || s.ly === s.h - 2);        // 모서리 점 = 둥근 돌
};
const sameStone = (x, y, id) => !isSeam(x, y) && stoneAt(x, y).id === id;
// 고정된 0~1 값 (돌 결 잡티 자리)
const hash = (x, y, k = 0) => { let h = (wrap(x) * 374761 + wrap(y) * 668265 + k * 982451) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
// 22칸 주기 울퉁불퉁
const bump = (t, seed) => Math.sin((t + seed) * Math.PI * 2 / T) * 0.9 + Math.sin((t * 2 + seed * 3) * Math.PI * 2 / T) * 0.6;

function piece(pal, open, inner, deco, variant) {
  // 1) 모양
  const solid = new Array(T * T).fill(true), dist = new Array(T * T).fill(99);
  const R = 4.2;
  for (let y = 0; y < T; y++) for (let x = 0; x < T; x++) {
    const i = y * T + x;
    let e = Math.min(open.n ? y : 99, open.s ? T - 1 - y : 99, open.w ? x : 99, open.e ? T - 1 - x : 99);
    for (const [a, b, cx, cy] of [[open.n, open.w, R, R], [open.n, open.e, T - R, R], [open.s, open.w, R, T - R], [open.s, open.e, T - R, T - R]]) {
      if (!a || !b) continue;
      const qx = x + 0.5, qy = y + 0.5;
      if ((cx < T / 2 ? qx < cx : qx > cx) && (cy < T / 2 ? qy < cy : qy > cy)) {
        const d = Math.hypot(qx - cx, qy - cy);
        if (d > R) solid[i] = false;
        e = Math.min(e, Math.max(0, R - d));
      }
    }
    if (open.s && y === T - 1 && bump(x, 5) < -1.0) solid[i] = false;          // 아랫면 들쭉날쭉
    if (open.s && y === T - 2 && bump(x, 5) < -1.35) solid[i] = false;
    if (open.w && x === 0 && bump(y, 3) < -1.15) solid[i] = false;
    if (open.e && x === T - 1 && bump(y, 7) < -1.15) solid[i] = false;
    if (inner) {
      const d = Math.hypot(x + 0.5 - inner[0], y + 0.5 - inner[1]);
      if (d < 1.5) solid[i] = false;
      e = Math.min(e, Math.max(0, d - 1.5));
    }
    dist[i] = e;
  }
  // 2) 돌 색: 돌마다 윗줄은 밝게(결), 아랫줄은 그늘, 드러난 면 근처는 밝은 띠
  const px = new Array(T * T);
  for (let y = 0; y < T; y++) for (let x = 0; x < T; x++) {
    const i = y * T + x;
    if (!solid[i]) { px[i] = CLEAR; continue; }
    const st = stoneAt(x, y), bandW = 4.4 + 1.0 * Math.sin(st.id * 2.3 + 0.9), inBand = dist[i] < bandW;
    if (isSeam(x, y)) { px[i] = inBand && dist[i] < bandW * 0.6 ? pal.bandS : pal.seam; continue; }
    const topEdge = !sameStone(x, y - 1, st.id), botEdge = !sameStone(x, y + 1, st.id), leftEdge = !sameStone(x - 1, y, st.id);
    const tone = hash(st.id, 3, 1) < 0.5;  // 돌마다 바탕 한 톤 차이
    let c;
    if (inBand) c = topEdge ? pal.bandH : botEdge ? pal.bandS : (leftEdge || dist[i] < bandW * 0.35) ? pal.bandL : pal.band;
    else c = topEdge ? pal.stoneH : botEdge ? pal.stoneD : leftEdge ? pal.stoneL : (tone ? pal.stoneL : pal.stone);
    // 돌 결: 드문드문 한 톤 어두운 점, 몇몇 돌엔 비스듬한 금
    if (!topEdge && !botEdge && hash(x, y, st.id) < 0.045) c = inBand ? pal.bandS : pal.stoneD;
    if (hash(st.id, 9, 2) < 0.3 && st.ly >= 2 && st.ly <= st.h - 3 && st.lx === Math.round(st.w * 0.6) - (st.ly - 2)) c = inBand ? pal.bandS : pal.seam;
    px[i] = c;
  }
  const at = (x, y) => (x >= 0 && y >= 0 && x < T && y < T) ? px[y * T + x] : CLEAR;
  const put = (x, y, c) => { x = Math.round(x); y = Math.round(y); if (x >= 0 && y >= 0 && x < T && y < T && px[y * T + x][3]) px[y * T + x] = c; };
  const disc = (cx, cy, r, colorAt, force) => {
    for (let y = Math.floor(cy - r - 1); y <= cy + r + 1; y++) for (let x = Math.floor(cx - r - 1); x <= cx + r + 1; x++) {
      const dx = x + 0.5 - cx, dy = y + 0.5 - cy, d = Math.hypot(dx, dy);
      if (d > r || x < 0 || y < 0 || x >= T || y >= T) continue;
      if (force) px[y * T + x] = colorAt(dx / r, dy / r, d / r); else put(x, y, colorAt(dx / r, dy / r, d / r));
    }
  };
  const orbColor = (u, v, d) => d > 0.8 ? pal.orbD : (-u * 0.7 - v * 0.7) > 0.4 ? pal.orbH : (-u * 0.7 - v * 0.7) > -0.15 ? pal.orbL : pal.orb;
  // 3) 외곽선(옆·아래) + 왼쪽 면 달빛 테두리
  if (pal.outline) {
    const edge = [], rim = [];
    for (let y = 0; y < T; y++) for (let x = 0; x < T; x++) {
      if (!at(x, y)[3]) continue;
      const hole = (dx, dy) => { const nx = x + dx, ny = y + dy; return nx >= 0 && ny >= 0 && nx < T && ny < T && !at(nx, ny)[3]; };
      if (hole(-1, 0) || hole(1, 0) || hole(0, 1) || (hole(0, -1) && !open.n) || (open.w && x === 0) || (open.e && x === T - 1) || (open.s && y === T - 1)) edge.push([x, y]);
      else if ((open.w && (x === 1 || hole(-2, 0))) && y < T * 0.7) rim.push([x, y]);  // 왼쪽 면: 바깥선 안쪽 한 줄을 달빛으로 (아래로 갈수록 끊김)
    }
    for (const [x, y] of edge) px[y * T + x] = pal.outline;
    for (const [x, y] of rim) if (hash(x, y, 7) < 0.85 - y / T) px[y * T + x] = pal.rim;
  }
  // 4) 가운데 변형 (가장자리 3줄은 그대로 → 이음새 없음)
  if (variant) {
    const c = T / 2;
    if (variant === 'big') {  // 큼직한 머릿돌 (두 줄 높이, 둥근 모서리, 윗줄 달빛·아랫줄 그늘)
      const x0 = 5, x1 = 16, y0 = 5, y1 = 16;
      for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
        const corner = (x === x0 || x === x1) && (y === y0 || y === y1);
        const border = x === x0 || x === x1 || y === y0 || y === y1;
        put(x, y, corner || border ? pal.seam : y === y0 + 1 ? pal.stoneH : y === y1 - 1 ? pal.stoneD : x === x0 + 1 ? pal.stoneL : pal.stone);
      }
      put(x0 + 3, y0 + 4, pal.stoneD); put(x1 - 3, y1 - 4, pal.stoneD);  // 돌 결 두 점
    } else if (variant === 'orb') {
      disc(c, c, 5.4, (u, v, d) => d > 0.84 ? pal.seam : d > 0.66 ? pal.stoneH : pal.stoneL);
      disc(c, c, 3.0, (u, v, d) => d > 0.78 ? pal.orbD : (-u * 0.7 - v * 0.7) > 0.35 ? pal.orbL : pal.orb);
    } else if (variant === 'paw' && pal.paw) {
      const PAW = ['..##...##..', '..##...##..', '##.......##', '##.......##', '...........', '....+##....', '...+####...', '...######..', '....####...'];
      PAW.forEach((row, y) => [...row].forEach((ch, x) => { if (ch !== '.') put(5 + x, 6 + y, ch === '+' ? pal.pawH : pal.paw); }));
    } else if (variant === 'star' && pal.glint) {
      for (const [dx, dy, col] of [[0, 0, pal.glintH], [1, 0, pal.glint], [-1, 0, pal.glint], [0, 1, pal.glint], [0, -1, pal.glint], [2, 0, pal.orbD], [-2, 0, pal.orbD], [0, 2, pal.orbD], [0, -2, pal.orbD]]) put(c + dx, c - 1 + dy, col);
    }
  }
  // 5) 윗면: 얇은 서리 (1~2줄, 가끔 3줄 덩이) + 맨 윗줄 달빛, 그 아래 그늘 한 줄, 서리 사이로 이끼 풀
  if (deco && pal.frost && open.n) {
    for (let x = 0; x < T; x++) {
      if (!at(x, 0)[3] && !at(x, 1)[3]) continue;
      const b = bump(x, 2), depth = b > 0.9 ? 3 : b > -0.3 ? 2 : 1;
      for (let y = 0; y < depth; y++) put(x, y, y === 0 ? (b > 0.2 ? pal.frostH : pal.frost) : y === depth - 1 ? pal.frostS : pal.frost);
      if (at(x, depth)[3]) put(x, depth, pal.seam);  // 서리 아래 그늘
    }
    for (const mx of deco.moss || []) {  // 이끼 풀: 아래는 짙고 끝은 밝은 1점 잎 2~3개
      for (const [dx, h] of [[0, 3], [1, 2], [-1, 2]]) {
        for (let y = 0; y < h; y++) put(mx + dx, y, y === 0 ? pal.mossL : y === h - 1 ? pal.mossD : pal.moss);
      }
    }
    for (const [gx, gy] of deco.glints || []) put(gx, gy, pal.glint);  // 돌 틈 혼불 반짝임
  }
  // 6) 아랫면: 가는 뿌리 끝에 매달린 작은 혼불 구슬 (가운데 조각만)
  if (deco && pal.orb && open.s) {
    for (const [ox, len] of deco.roots || []) {
      for (let y = T - 1 - len; y < T - 3; y++) put(ox, y, pal.stem);
    }
    for (const [ox, r] of deco.orbs || []) {
      const cy = T - 0.5 - r;
      for (let y = Math.ceil(cy); y < T; y++) for (let x = Math.floor(ox - r - 1.2); x <= ox + r + 1.2; x++) {  // 구슬 둘레를 둥글게 비움
        const d = Math.hypot(x + 0.5 - ox, y + 0.5 - cy);
        if (d > r && d < r + 1.1 && x >= 0 && x < T) px[y * T + x] = CLEAR;
      }
      put(ox - 0.5, cy - r - 0.6, pal.stem);
      disc(ox, cy, r, orbColor, true);
    }
  }
  return px;
}

const L = { 0: { w: 1 }, 1: {}, 2: { e: 1 } };
// 조각별 장식: 이끼 풀 x, 반짝임 [x,y], 아랫면 구슬 [x,반지름], 뿌리 [x,길이]
const DECO = {
  '0,0': { moss: [15], glints: [[9, 5]] }, '1,0': { moss: [6, 17], orbs: [[11, 2.2]] }, '2,0': { moss: [5], glints: [[13, 6]] }, '3,0': { moss: [12], orbs: [[11, 2.0]] },
  '0,1': { moss: [14], glints: [[8, 6]] }, '1,1': { moss: [5, 16], glints: [[12, 6]] }, '2,1': { moss: [8] }, '3,1': { moss: [11] },
  '0,3': { roots: [[14, 5]] }, '1,3': { orbs: [[11, 2.2]], roots: [[4, 4], [18, 6]] }, '2,3': { roots: [[7, 5]] }, '3,3': { orbs: [[11, 2.0]] },
};
function layout(pal, withDeco) {
  const sheet = new Map();
  const D = key => withDeco ? (DECO[key] || {}) : null;
  for (let col = 0; col < 3; col++) {
    sheet.set(`${col},0`, piece(pal, { n: 1, s: 1, ...L[col] }, null, D(`${col},0`)));
    sheet.set(`${col},1`, piece(pal, { n: 1, ...L[col] }, null, D(`${col},1`)));
    sheet.set(`${col},2`, piece(pal, { ...L[col] }, null, D(`${col},2`)));
    sheet.set(`${col},3`, piece(pal, { s: 1, ...L[col] }, null, D(`${col},3`)));
  }
  sheet.set('3,0', piece(pal, { n: 1, s: 1, w: 1, e: 1 }, null, D('3,0')));
  sheet.set('3,1', piece(pal, { n: 1, w: 1, e: 1 }, null, D('3,1')));
  sheet.set('3,2', piece(pal, { w: 1, e: 1 }, null, D('3,2')));
  sheet.set('3,3', piece(pal, { s: 1, w: 1, e: 1 }, null, D('3,3')));
  sheet.set('4,0', piece(pal, {}, [T, T], null));
  sheet.set('5,0', piece(pal, {}, [0, T], null));
  sheet.set('4,1', piece(pal, {}, [T, 0], null));
  sheet.set('5,1', piece(pal, {}, [0, 0], null));
  sheet.set('4,2', piece(pal, {}, null, null, 'big'));
  sheet.set('5,2', piece(pal, {}, null, null, 'orb'));
  sheet.set('4,3', piece(pal, {}, null, null, 'paw'));
  sheet.set('5,3', piece(pal, {}, null, null, 'star'));
  const W = T * 6, H = T * 4, d = new Uint8ClampedArray(W * H * 4);
  for (const [key, p] of sheet) {
    const [cx, cy] = key.split(',').map(Number);
    p.forEach((c, i) => d.set(c, (((cy * T) + Math.floor(i / T)) * W + cx * T + (i % T)) * 4));
  }
  return { w: W, h: H, d };
}

// 미리보기: 게임과 같은 자동 이음·변형 규칙으로 작은 맵 (3배)
function preview(file, rock, back) {
  const map = [
    '............................',
    '..####.......#.......%%%%...',
    '..####......###......%%%%...',
    '..........#######....%%%%...',
    '.....##...#######...........',
    '.....##...###..##...####....',
    '##########...#.######..#####',
    '##########...###############',
    '############################',
    '############################',
  ];
  const hash1000 = (c, r) => Number((((BigInt(c) * 73856093n) ^ (BigInt(r) * 19349663n)) % 1000n + 1000n) % 1000n) / 1000;
  const variant = (c, r) => { const h = hash1000(c * 3 + 11, r * 7 + 5); return h < 0.84 ? [1, 2] : h < 0.94 ? [4, 2] : h < 0.965 ? [5, 2] : h < 0.985 ? [4, 3] : [5, 3]; };
  const S = 3, Hm = map.length, Wm = map[0].length, W = Wm * T * S, H = Hm * T * S, d = new Uint8ClampedArray(W * H * 4);
  for (let i = 0; i < W * H; i++) { d[i * 4] = 40; d[i * 4 + 1] = 32; d[i * 4 + 2] = 90; d[i * 4 + 3] = 255; }
  const solid = (c, r, ch) => r >= 0 && r < Hm && c >= 0 && c < Wm && (map[r][c] === '#' || (ch && map[r][c] === ch));
  const blit = (sheet, p, qx, qy, qw, qh, ox, oy) => {
    for (let y = 0; y < qh * S; y++) for (let x = 0; x < qw * S; x++) {
      const sx = p[0] * T + qx + Math.floor(x / S), sy = p[1] * T + qy + Math.floor(y / S), o = (sy * sheet.w + sx) * 4;
      if (!sheet.d[o + 3]) continue;
      const t = ((oy + y) * W + ox + x) * 4; d[t] = sheet.d[o]; d[t + 1] = sheet.d[o + 1]; d[t + 2] = sheet.d[o + 2];
    }
  };
  for (const [sheet, ch, filledCh] of [[back, '%', '%'], [rock, '#', null]]) {
    for (let r = 0; r < Hm; r++) for (let c = 0; c < Wm; c++) {
      if (map[r][c] !== ch) continue;
      const f = (cc, rr) => solid(cc, rr, filledCh);
      const n = !f(c, r - 1), s = !f(c, r + 1), w = !f(c - 1, r), e = !f(c + 1, r);
      let p;
      if (n && s) p = w && e ? [3, 0] : [w ? 0 : e ? 2 : 1, 0];
      else if (w && e) p = [3, n ? 1 : s ? 3 : 2];
      else p = [w ? 0 : e ? 2 : 1, n ? 1 : s ? 3 : 2];
      const quarters = [[1, 1, 4, 0], [-1, 1, 5, 0], [1, -1, 4, 1], [-1, -1, 5, 1]].filter(([dx, dy]) => f(c + dx, r) && f(c, r + dy) && !f(c + dx, r + dy));
      if (p[0] === 1 && p[1] === 2 && !quarters.length) p = variant(c, r);
      blit(sheet, p, 0, 0, T, T, c * T * S, r * T * S);
      for (const [dx, dy, qx0, qy0] of quarters) {
        const qx = dx > 0 ? T / 2 : 0, qy = dy > 0 ? T / 2 : 0;
        blit(sheet, [qx0, qy0], qx, qy, T / 2, T / 2, c * T * S + qx * S, r * T * S + qy * S);
      }
    }
  }
  fs.writeFileSync(file, encode({ w: W, h: H, d }));
}

const [, , outDir, previewFile] = process.argv;
fs.mkdirSync(outDir, { recursive: true });
const rock = layout(ROCK, true), back = layout(BACK, false);
fs.writeFileSync(path.join(outDir, `spirit_rock_${T}.png`), encode(rock));
fs.writeFileSync(path.join(outDir, `spirit_rock_back_${T}.png`), encode(back));
if (previewFile) preview(previewFile, rock, back);
console.log('이나리식 지형·뒷벽 타일 →', outDir);
