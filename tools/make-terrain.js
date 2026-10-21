// 우리만의 지형 타일 그림 (외부 팩 없이 코드로 처음부터 그림 → 저작권 걱정 없음).
// 귀여운 여우 신사의 밤 사후세계 바위:
//   찹쌀떡처럼 동글동글한 남색 돌(왼쪽 위에 달빛 한 점), 드러난 면을 따라 라벤더빛 밝은 돌 테두리와 짙은 외곽선,
//   윗면엔 구름처럼 몽글몽글한 눈 덩어리와 분홍·노랑 반짝이, 아랫면엔 작은 홈에 매달린 동그란 혼불 구슬,
//   바깥 모서리는 둥글게. 넓은 바위벽이 덜 단조롭게 가운데 변형 조각도 그린다.
// 게임의 자동 타일(ascii_level.gd _draw_autotile) 배치 그대로 6×4 조각판:
//   (0~2, 1~3) 기본 3×3 (윗왼·위·윗오른 / 왼·속·오른 / 아랫왼·아래·아랫오른)
//   (0~2, 0) 위아래가 빈 가로 한 줄 (왼끝·가운데·오른끝), (3, 0) 홀로 있는 한 칸
//   (3, 1~3) 양옆이 빈 세로 한 줄 (윗끝·가운데·아랫끝)
//   (4,0) 남동 · (5,0) 남서 · (4,1) 북동 · (5,1) 북서 안쪽 모서리 (그 귀퉁이 1/4 만 덧그림)
//   (4,2) 큰 돌 · (5,2) 박힌 혼불 구슬 · (4,3) 여우 발자국 · (5,3) 반짝임 — 가운데 조각 변형 (_center_variant)
//         변형은 가운데만 바꾸고 가장자리 줄은 기본 가운데 조각과 똑같아 이음새가 없다.
// usage: node tools/make-terrain.js <출력 폴더> [미리보기.png]
'use strict';
const fs = require('fs');
const path = require('path');
const { encode } = require('./png.js');

const T = 16;  // 조각 한 칸 (게임에서 32px 로 그려짐)
const hex = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16), 255];
const CLEAR = [0, 0, 0, 0];

// ── 팔레트 ──
const ROCK = {
  // 속살 (어둡게 → 캐릭터·적이 앞에서 또렷)
  seam: hex('#080619'), stoneS: hex('#0c0a26'), stone: hex('#100e30'), stoneL: hex('#15133a'), stoneH: hex('#1f1c4e'),
  // 드러난 면 테두리 돌
  edgeSeam: hex('#1a1848'), edgeS: hex('#2a2c66'), edge: hex('#3e4a92'), edgeL: hex('#5f78c0'), edgeH: hex('#a3b9f0'), lav: hex('#a497e0'),
  outline: hex('#06041a'),
  // 구름 눈
  snowS: hex('#9eaee6'), snow: hex('#d6e4ff'), snowH: hex('#ffffff'), pink: hex('#ffa8d4'), gold: hex('#ffe680'),
  // 혼불 구슬
  orbD: hex('#1b5e8a'), orb: hex('#34b6e2'), orbL: hex('#90ecff'), orbH: hex('#f4feff'), stem: hex('#24527a'),
  // 여우 발자국 (은은히 빛나게 새김)
  paw: hex('#22457c'), pawH: hex('#2e66a0'),
};
const BACK = {
  seam: hex('#0d0b27'), stoneS: hex('#110f30'), stone: hex('#141236'), stoneL: hex('#18163e'), stoneH: hex('#1e1c4a'),
  edgeSeam: hex('#16143d'), edgeS: hex('#1d1c4c'), edge: hex('#242359'), edgeL: hex('#2b2b65'), edgeH: hex('#343670'), lav: hex('#343670'),
  outline: null,
  // 뒷벽 변형(큰 돌·혼불 구슬)은 은은하게
  orbD: hex('#16264e'), orb: hex('#1d3a66'), orbL: hex('#285080'), orbH: hex('#386a92'),
};

// ── 이어지는(16칸마다 반복) 동글동글 돌 무늬: 원환면 보로노이, 돌 귀퉁이는 둥글게 깎는다 ──
const SEEDS = [[1.5, 1.8], [4.6, 8.0], [7.2, 13.4], [10.4, 3.6], [13.3, 10.2]];
const torus = d => { d = ((d % T) + T) % T; return d > T / 2 ? d - T : d; };
function stoneAt(x, y) {
  let best = 1e9, second = 1e9, id = 0, vx = 0, vy = 0;
  SEEDS.forEach(([sx, sy], k) => {
    const dx = torus(x + 0.5 - sx), dy = torus(y + 0.5 - sy), d = Math.hypot(dx, dy);
    if (d < best) { second = best; best = d; id = k; vx = dx; vy = dy; } else if (d < second) second = d;
  });
  return { id, gap: second - best, r: best, vx, vy };
}
// 찹쌀떡 음영: 왼쪽 위에 달빛 한 점, 오른쪽 아래 가장자리는 그늘
function mochi(st) {
  if (st.gap < 0.95 || st.r > 4.6) return 'seam';
  if (Math.hypot(st.vx + 1.4, st.vy + 1.5) < 1.05) return 'shine';
  if (st.vx * 0.6 + st.vy * 0.8 > 1.6 && st.gap < 2.6) return 'shade';
  if (Math.hypot(st.vx + 1.0, st.vy + 1.1) < 2.4) return 'lit';
  return 'body';
}
// 이어지는 울퉁불퉁 (가장자리 모양): 16칸 주기
const bump = (t, seed) => Math.sin((t + seed) * Math.PI * 2 / T) * 0.9 + Math.sin((t * 2 + seed * 3) * Math.PI * 2 / T) * 0.6;

function stoneColor(pal, st, band) {
  const m = mochi(st);
  if (band === null) return { seam: pal.seam, shine: pal.stoneH, lit: pal.stoneL, shade: pal.stoneS, body: pal.stone }[m];
  // 테두리 띠: band 0(바깥) → 1(안쪽)
  if (m === 'seam') return band < 0.7 ? pal.edgeSeam : pal.seam;
  const deep = band + (st.id % 3) * 0.08;
  if (m === 'shine') return deep < 0.55 ? pal.edgeH : pal.lav;
  if (m === 'shade') return deep < 0.5 ? pal.edge : pal.edgeS;
  if (m === 'lit') return deep < 0.45 ? pal.edgeL : deep < 0.8 ? pal.edge : pal.edgeS;
  return deep < 0.4 ? pal.edge : pal.edgeS;
}

// 조각 하나: open {n,s,w,e} 드러난 면, inner 안쪽 모서리 점, deco 장식(아랫면 구슬 자리), variant 가운데 변형
function piece(pal, open, inner, deco, variant) {
  const orbs = (deco && pal.snow && open.s && deco.orbs) || [];
  // 1) 모양: 비울 칸과 드러난 면까지 거리
  const solid = new Array(T * T).fill(true), dist = new Array(T * T).fill(99);
  for (let y = 0; y < T; y++) for (let x = 0; x < T; x++) {
    const i = y * T + x;
    const dn = open.n ? y : 99, ds = open.s ? T - 1 - y : 99, dw = open.w ? x : 99, de = open.e ? T - 1 - x : 99;
    let edgeDist = Math.min(dn, ds, dw, de);
    const R = 4.0;  // 둥근 바깥 모서리
    for (const [a, b, cx, cy] of [[open.n, open.w, R, R], [open.n, open.e, T - R, R], [open.s, open.w, R, T - R], [open.s, open.e, T - R, T - R]]) {
      if (!a || !b) continue;
      const qx = x + 0.5, qy = y + 0.5;
      if ((cx < T / 2 ? qx < cx : qx > cx) && (cy < T / 2 ? qy < cy : qy > cy)) {
        const d = Math.hypot(qx - cx, qy - cy);
        if (d > R) solid[i] = false;
        edgeDist = Math.min(edgeDist, Math.max(0, R - d));
      }
    }
    // 옆·아래 가장자리를 살짝 울퉁불퉁하게 (16칸 주기라 옆 조각과 이어짐)
    if (open.s && y === T - 1 && bump(x, 5) < -1.15) solid[i] = false;
    if (open.w && x === 0 && bump(y, 3) < -1.1) solid[i] = false;
    if (open.e && x === T - 1 && bump(y, 7) < -1.1) solid[i] = false;
    if (inner) {
      const d = Math.hypot(x + 0.5 - inner[0], y + 0.5 - inner[1]);
      if (d < 1.4) solid[i] = false;
      edgeDist = Math.min(edgeDist, Math.max(0, d - 1.4));
    }
    // 구슬이 매달릴 작은 홈 (위가 둥근 아치, 아래로 열림)
    for (const [ox, r] of orbs) {
      const cy = T - 0.5 - r, hx = Math.abs(x + 0.5 - ox), hy = y + 0.5 - (cy - 0.6);
      const d = hy > 0 ? hx : Math.hypot(hx, hy);
      if (d < r + 1.0) solid[i] = false;
      edgeDist = Math.min(edgeDist, Math.max(0, d - r - 1.0));
    }
    dist[i] = edgeDist;
  }
  // 2) 색
  const px = new Array(T * T);
  for (let y = 0; y < T; y++) for (let x = 0; x < T; x++) {
    const i = y * T + x;
    if (!solid[i]) { px[i] = CLEAR; continue; }
    const st = stoneAt(x, y);
    const bandW = 5.4 + 1.0 * Math.sin(st.id * 2.1 + 0.7);  // 돌마다 띠 깊이가 달라 경계가 돌 모양으로
    px[i] = stoneColor(pal, st, dist[i] < bandW ? dist[i] / bandW : null);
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
  // 반짝 구슬 색: 가장자리 짙게, 왼쪽 위에 하이라이트
  const orbColor = (u, v, d) => d > 0.8 ? pal.orbD : (-u * 0.7 - v * 0.7) > 0.4 ? pal.orbH : (-u * 0.7 - v * 0.7) > -0.15 ? pal.orbL : pal.orb;

  // 3) 바깥 외곽선: 빈 칸과 맞닿은 끝을 짙게 (스티커처럼 또렷, 윗면은 눈이 덮는다)
  if (pal.outline) {
    const edge = [];
    for (let y = 0; y < T; y++) for (let x = 0; x < T; x++) {
      if (!at(x, y)[3]) continue;
      const hole = (dx, dy) => { const nx = x + dx, ny = y + dy; return nx >= 0 && ny >= 0 && nx < T && ny < T && !at(nx, ny)[3]; };
      const out = hole(-1, 0) || hole(1, 0) || hole(0, 1) || (hole(0, -1) && !open.n)
        || (open.w && x === 0) || (open.e && x === T - 1) || (open.s && y === T - 1);
      if (out) edge.push([x, y]);
    }
    for (const [x, y] of edge) px[y * T + x] = pal.outline;
  }

  // 4) 가운데 변형 (가장자리 줄은 건드리지 않음: 3~12 칸 안에서만)
  if (variant) {
    const c = T / 2;
    if (variant === 'big') {         // 큰 찹쌀떡 돌 (주변 돌보다 한 톤 밝게, 왼쪽 위에 달빛)
      disc(c, c, 4.6, (u, v, d) => {
        if (d > 0.84) return pal.seam;
        if (Math.hypot(u + 0.4, v + 0.42) < 0.2) return pal.edgeS;
        if (u * 0.6 + v * 0.8 > 0.4) return pal.stone;
        return Math.hypot(u + 0.25, v + 0.28) < 0.5 ? pal.stoneH : pal.stoneL;
      });
    } else if (variant === 'orb') {  // 바위에 박혀 잠든 혼불 구슬 (매달린 구슬보다 어둡게) + 둘레가 은은히 밝음
      disc(c, c, 4.2, (u, v, d) => d > 0.82 ? pal.seam : d > 0.64 ? pal.stoneH : pal.stoneL);
      disc(c, c, 2.5, (u, v, d) => d > 0.78 ? pal.orbD : (-u * 0.7 - v * 0.7) > 0.35 ? pal.orbL : pal.orb);
    } else if (variant === 'paw' && pal.paw) {  // 여우 발자국: 발가락 넷 + 발바닥 (픽셀을 직접 찍음)
      const PAW = [
        '..##..##..',
        '..##..##..',
        '##......##',
        '##......##',
        '..........',
        '...+##....',
        '..+#####..',
        '..######..',
        '...####...',
      ];
      PAW.forEach((row, y) => [...row].forEach((ch, x) => { if (ch !== '.') put(3 + x, 3 + y, ch === '+' ? pal.pawH : pal.paw); }));
    } else if (variant === 'star' && pal.snow) {  // 반짝임 (작은 별 + 분홍·노랑 점, 은은하게)
      for (const [dx, dy, col] of [[0, 0, pal.orbL], [1, 0, pal.orb], [-1, 0, pal.orb], [0, 1, pal.orb], [0, -1, pal.orb],
        [2, 0, pal.orbD], [-2, 0, pal.orbD], [0, 2, pal.orbD], [0, -2, pal.orbD]]) put(c + dx, c - 1 + dy, col);
      put(c + 4, c + 3, pal.pink); put(c - 4, c + 4, pal.gold);
    }
  }

  // 5) 윗면: 구름처럼 몽글몽글한 눈 — 가운데 띠(2~4줄) 위아래로 덩어리마다 둥글게 부풀린다 (16칸 주기 → 옆 조각과 이어짐)
  if (deco && pal.snow && open.n) {
    const PUFFS = [[4.0, 3.9], [11.9, 3.9]];  // [가운데 x, 반지름]
    for (let x = 0; x < T; x++) {
      let top = 2, bot = 4, u = 1;
      for (const [lx, r] of PUFFS) for (const off of [-T, 0, T]) {
        const dx = (x + 0.5 - lx - off) / r;
        if (Math.abs(dx) >= 1) continue;
        const k = Math.sqrt(1 - dx * dx);
        top = Math.min(top, 2 - Math.round(2.2 * k));
        bot = Math.max(bot, 4 + Math.round(1.8 * k));
        if (Math.abs(dx) < Math.abs(u)) u = dx;  // 가장 가까운 덩어리 안 자리 (−1 왼끝 … 1 오른끝)
      }
      top = Math.max(0, top);
      for (let y = 0; y < top; y++) px[y * T + x] = CLEAR;  // 덩어리 사이 위쪽은 하늘
      const crease = Math.abs(u) > 0.86;
      for (let y = top; y <= bot; y++) {
        let col = pal.snow;
        if (y === top) col = u > 0.55 ? pal.snow : pal.snowH;                // 윗면 빛
        else if (y === top + 1 && u < -0.15 && u > -0.75) col = pal.snowH;    // 왼쪽 위 볼록한 빛
        if (y === bot || (crease && y > top) || (u > 0.5 && y >= bot - 1)) col = pal.snowS;  // 아래·오른쪽 그늘, 덩어리 사이 주름
        put(x, y, col);
      }
      if (bot + 1 < T && at(x, bot + 1)[3]) px[(bot + 1) * T + x] = pal.edgeSeam;  // 눈 아래 그늘 한 줄 (눈이 떠 보이게)
    }
    // 반짝이 (분홍·노랑)
    put(3, 2, pal.pink); put(10, 3, pal.gold);
  }

  // 6) 아랫면: 홈에 매달린 동그란 혼불 구슬 + 꼭지
  for (const [ox, r] of orbs) {
    const cy = T - 0.5 - r;
    for (let y = Math.floor(cy - r - 1.6); y < cy - r + 0.2; y++) {
      const x = Math.floor(ox);
      if (y >= 0) px[y * T + x] = pal.stem;
    }
    disc(ox, cy, r, orbColor, true);
  }
  return px;
}

// 조각판
const L = { 0: { w: 1 }, 1: {}, 2: { e: 1 } };
// 아랫면 구슬 자리 [가운데 x, 반지름]: 가운데 조각마다 큰 구슬 하나 (발판 끝은 비워 등불처럼 띄엄띄엄)
const ORBS = { '1,0': [[8.0, 2.5]], '3,0': [[8.0, 2.4]], '1,3': [[8.0, 2.5]], '3,3': [[8.0, 2.4]] };
function layout(pal, withDeco) {
  const sheet = new Map();
  const D = key => withDeco ? { orbs: ORBS[key] } : null;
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

// ── 미리보기: 게임과 같은 자동 타일 규칙(가운데 변형 포함)으로 작은 맵을 그려 확인 ──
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
  // 게임의 _hash · _center_variant 와 같은 식 (GDScript 정수는 64비트라 BigInt 로)
  const hash = (c, r) => Number((((BigInt(c) * 73856093n) ^ (BigInt(r) * 19349663n)) % 1000n + 1000n) % 1000n) / 1000;
  const variant = (c, r) => { const h = hash(c * 3 + 11, r * 7 + 5); return h < 0.84 ? [1, 2] : h < 0.94 ? [4, 2] : h < 0.965 ? [5, 2] : h < 0.985 ? [4, 3] : [5, 3]; };
  const S = 3, Hm = map.length, Wm = map[0].length, W = Wm * T * S, H = Hm * T * S, d = new Uint8ClampedArray(W * H * 4);
  for (let i = 0; i < W * H; i++) { d[i * 4] = 24; d[i * 4 + 1] = 21; d[i * 4 + 2] = 58; d[i * 4 + 3] = 255; }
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
fs.writeFileSync(path.join(outDir, 'spirit_rock_16.png'), encode(rock));
fs.writeFileSync(path.join(outDir, 'spirit_rock_back_16.png'), encode(back));
if (previewFile) preview(previewFile, rock, back);
console.log('지형·뒷벽 타일 →', outDir);
