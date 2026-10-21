// 적 픽셀 스프라이트 생성기 — 넋을 노리는 저승길의 것들 5종.
// 각 적은 오른쪽을 보고 그리며, 애니메이션마다 가로 스트립 PNG 를 만든다 (정사각형 칸, 발은 맨 아랫줄).
//   idle(대기) / walk(이동) / attack(앞 6칸 = 예비 동작 0.4초, 7~8칸 = 공격, 나머지 = 후딜) / death(사망)
// 층: back(몸 뒤, 외곽선 없음: 불꽃·날개 빛) → fig(몸, 자동 외곽선 + 달빛 테두리) → fx(맨 앞, 외곽선 없음: 눈빛·불티)
// usage: node tools/enemy-px.js <게임 폴더> [미리보기.png]
'use strict';
const fs = require('fs');
const path = require('path');
const { Canvas, rgba, mix, finish, shader } = require('./pxkit.js');
const { encode } = require('./png.js');

const TAU = Math.PI * 2;
const FRAMES = { idle: 6, walk: 6, attack: 12, death: 6 };
const lerp = (a, b, t) => a + (b - a) * t;
const clamp01 = t => Math.max(0, Math.min(1, t));
// 예비 동작(0~5) → 공격(6,7) → 후딜(8~11) 진행도
const windup = i => clamp01(i / 5);
const recover = i => clamp01((i - 7) / 4);

// ───────────────────────────── 5. 업화 해골 ─────────────────────────────
const BONE = { W: '#fffaf0', H: '#e2d9c6', B: '#b3a68f', S: '#7c6f5e', D: '#4a4036', X: '#14070f', T: '#efe7d2', c: '#5a4e42' };
const SKULL = [
  '....BBBBBB....',
  '..BBHHHHHHBB..',
  '.BHHHWWHHHHHB.',
  'BHHHHWHHHcHHHB',
  'BHHHHHHHHHcHHB',
  'BHHXXXXHHXXXXB',
  'SBXXXXXXHXXXXB',
  'SBXXXXXXHXXXXS',
  '.SBXXXXHHHXXBS',
  '.SBBHHHXXHHBS.',
  '..SBHHXHXHHBS.',
  '..SDTDTDTDTDS.',
];
const JAW = [
  '..SDTDTDTDTS..',
  '...SBBBBBBS...',
  '....SSSSSS....',
];
const FLAME = ['#4a0a3a', '#8a1050', '#c81c62', '#ff4f82', '#ffa0c0', '#fff0f4'];

// ── 불꽃 (값 노이즈를 문턱값으로 잘라 바깥 → 속 색 띠를 만든다. 세로로 주기적이라 애니메이션이 이어진다)
function hash2(ix, iy) {
  let h = Math.imul(ix, 374761393) + Math.imul(iy, 668265263);
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967295;
}
function vnoise(x, y, period) {
  const ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy;
  const s = t => t * t * (3 - 2 * t), w = k => ((k % period) + period) % period;
  const a = hash2(ix, w(iy)), b = hash2(ix + 1, w(iy)), c = hash2(ix, w(iy + 1)), d = hash2(ix + 1, w(iy + 1));
  return lerp(lerp(a, b, s(fx)), lerp(c, d, s(fx)), s(fy));
}
const FIRE_CUTS = [0.02, 0.15, 0.31, 0.49, 0.67, 0.83];

// 불길 하나: 중심 (ox, oy) 의 반지름 R 둥근 밑동에서 방향 (dx, dy) 로 길이 len 만큼 가늘어지며 뻗는다.
// t: 0~1 애니메이션 진행 (1 이면 처음과 같은 모양), ramp: 바깥 → 속 6색
function fireField(cv, ox, oy, dx, dy, R, len, t, ramp, seed = 0, gain = 1) {
  const l = Math.hypot(dx, dy), ux = dx / l, uy = dy / l, px = -uy, py = ux;
  const Py = 6;
  for (let y = 0; y < cv.h; y++) for (let x = 0; x < cv.w; x++) {
    const vx = x + 0.5 - ox, vy = y + 0.5 - oy, a = vx * ux + vy * uy, c = vx * px + vy * py;
    let base;
    if (a < 0) base = 1 - Math.hypot(vx, vy) / R;
    else {
      const k = a / len;
      if (k >= 1) continue;
      const w = R * Math.pow(1 - k, 0.85);
      base = (1 - Math.abs(c) / w) * (1 - 0.35 * k);
    }
    if (base <= -0.3) continue;
    // 흐르는 방향으로 무늬가 흘러가도록: 노이즈를 (가로, 흐름축 + t·주기) 로 읽는다
    const nz = vnoise(c * 0.42 + seed * 7.3, -a * 0.32 + t * Py + seed * 3.1, Py);
    const v = (base + (nz - 0.5) * 0.7) * gain;
    let idx = -1;
    for (let q = 0; q < FIRE_CUTS.length; q++) if (v > FIRE_CUTS[q]) idx = q;
    if (idx >= 0) {
      const cur = cv.get(x, y);
      const lvl = cur[3] > 0 ? ramp.findIndex(r => { const rr = rgba(r); return rr[0] === cur[0] && rr[1] === cur[1] && rr[2] === cur[2]; }) : -1;
      if (idx > lvl) cv.set(x, y, ramp[idx]);
    }
  }
}

function drawSkull(L, anim, i, n) {
  const t = i / n, ph = t * TAU;
  let cx = 17, cy = 15, bob = Math.round(Math.sin(ph)), jaw = 0, rage = 0, lean = 0;
  if (anim === 'idle') jaw = (i === 2 || i === 4) ? 1 : 0;
  if (anim === 'walk') { jaw = i % 3 === 1 ? 1 : 0; lean = 1; }
  if (anim === 'attack') {
    const w = windup(i), r = recover(i);
    rage = i <= 7 ? w : 1 - r;
    if (i <= 5) { cx -= Math.round(w * 2); jaw = Math.round(w * 2); bob = (i % 2) ? -1 : 0; }
    else if (i <= 7) { cx += 4 + (i - 6) * 2; jaw = 3; bob = 0; lean = 2; }
    else { cx += Math.round(lerp(5, 0, r)); jaw = Math.round(lerp(2, 0, r)); }
  }
  const dying = anim === 'death';
  const fade = dying ? Math.max(0, 1 - i / 2.6) : 1;
  const top = cy - 6 + bob;
  const tt = anim === 'attack' ? (i % 6) / 6 : t;  // 공격 12칸은 6칸 주기로 일렁임
  if (dying && i >= 3) {  // 불이 꺼지고, 금 간 해골이 바닥에 떨어져 구른다
    const roll = i - 3, fy = 31 - 13 + (roll === 0 ? -3 : 0);
    L.fig.sprite(cx - 7 + roll * 2, fy, SKULL, BONE);
    L.fig.sprite(cx - 7 + roll * 2, fy + 12, JAW.slice(0, 2), BONE);
    L.fig.line(cx - 1 + roll * 2, fy + 1, cx + 2 + roll * 2, fy + 7, BONE.D);
    for (let k = 0; k < 3; k++) {  // 피어오르는 연기 몇 줌
      const sy = fy - 3 - roll * 3 - k * 4, sx = cx - 3 + k * 3 + roll;
      if (sy > 1) L.back.ellipse(sx, sy, 2.2 - k * 0.4, 1.8 - k * 0.3, rgba('#5a4a6a', 170 - k * 45));
    }
    return;
  }
  if (fade > 0.05) {
    const power = (1 + rage * 0.6) * fade;
    // 갈기: 머리 뒤에서 위·뒤로 / 꼬리: 뒤 아래로 흘러내림
    fireField(L.back, cx - 1, top + 7, -0.5 - lean * 0.35, -1, 10 * power, (18 + rage * 5) * power, tt, FLAME, 1, 1.15);
    fireField(L.back, cx - 2, top + 9, -1, 0.5, 7.5 * power, 14 * power, tt, FLAME, 2, 1.05);
    fireField(L.back, cx + 3, top + 4, 0.25, -1, 5 * power, 9 * power, tt, FLAME, 3, 0.9);
  }
  L.fig.sprite(cx - 7, top, SKULL, BONE);
  L.fig.sprite(cx - 7, top + 12 + jaw, JAW, BONE);
  if (jaw > 0) L.fig.rect(cx - 4, top + 12, 8, jaw, '#3a0a1c');  // 벌린 입 속
  if (dying && i >= 1) L.fig.line(cx - 1, top + 1, cx + 2, top + 6, BONE.D);  // 금
  if (!dying || i < 2) {  // 눈구멍 속 불빛
    const eye = rage > 0.5 ? FLAME[5] : '#ff3a6a';
    L.fx.rect(cx - 4, top + 6, 2, 2, eye);
    L.fx.rect(cx + 3, top + 6, 2, 2, eye);
    if (rage > 0.3) { L.fx.set(cx - 4, top + 5, FLAME[4]); L.fx.set(cx + 4, top + 5, FLAME[4]); }
  }
  if (anim === 'attack' && (i === 6 || i === 7)) {  // 물어뜯는 순간 앞으로 튀는 불티
    for (let k = 0; k < 7; k++) L.fx.set(cx + 8 + k * 2, top + 10 + ((k * 7 + i) % 5) - 2, FLAME[3 + (k % 3)]);
  }
}

// ───────────────────────────── 1. 초롱 요괴 (가짜 등불) ─────────────────────────────
// 찢어진 종이 초롱에 외눈과 갈라진 입, 늘어진 혀. 넋을 불빛으로 꾀어 혀로 낚아챈다. 통통 튀며 다닌다.
const PAPER = ['#a8642e', '#c8843e', '#e2a85a', '#f2c878', '#fbe2a4', '#fff4d0'];
const PAPER_RED = ['#8a2a28', '#b0402e', '#d0603a', '#e88a4a', '#f8b070', '#ffd8a8'];
const LWOOD = ['#1e1018', '#3a2028', '#5a3438'];
const TONGUE = ['#7a1430', '#b8243e', '#e0485a', '#f87c88'];
const FIRE = ['#5a1a10', '#a03a14', '#e06a1c', '#ff9a30', '#ffd070', '#fff4c8'];

function drawLantern(L, anim, i, n) {
  const t = i / n, ph = t * TAU;
  let cx = 15, bottom = 28, squash = 0, shakeX = 0, open = 1, rage = 0, tongue = 'hang', tongueLen = 6, blink = false;
  if (anim === 'idle') { bottom -= [0, 1, 1, 0, 0, 0][i]; blink = i === 4; }
  if (anim === 'walk') {
    const hop = [0, 2, 5, 6, 4, 1][i];
    bottom -= hop; squash = i === 0 ? 1 : (i === 3 ? -1 : 0);
    tongue = hop >= 4 ? 'trail' : 'hang';
  }
  if (anim === 'attack') {
    const w = windup(i), r = recover(i);
    if (i <= 5) { rage = w; open = 1 + Math.round(w * 4); shakeX = i % 2 ? 1 : -1; squash = i >= 3 ? 1 : 0; tongueLen = 6 + Math.round(w * 2); }
    else if (i <= 7) { rage = 1; open = 5; tongue = 'lash'; tongueLen = i === 6 ? 13 : 15; }
    else { rage = 1 - r; open = Math.round(lerp(4, 1, r)); tongue = r < 0.5 ? 'curl' : 'hang'; tongueLen = Math.round(lerp(10, 6, r)); }
  }
  if (anim === 'death') return drawLanternDeath(L, i, n);
  cx += shakeX;
  const ramp = rage > 0.5 ? PAPER_RED : PAPER;
  const h = 15 - squash * 2, w = 7 + squash;
  const top = bottom - h;
  // 손잡이 고리
  L.fig.rect(cx - 1, top - 4, 3, 1, LWOOD[1]);
  L.fig.rect(cx - 2, top - 3, 1, 2, LWOOD[1]);
  L.fig.rect(cx + 2, top - 3, 1, 2, LWOOD[1]);
  // 종이 몸통: 가운데가 밝게 비치는 원통, 살대마다 어두운 줄
  const midY = (top + bottom) / 2;
  for (let y = top; y <= bottom; y++) {
    const ny = (y - midY) / (h / 2 + 0.6);
    const half = Math.round(w * Math.sqrt(Math.max(0.15, 1 - ny * ny)) + 0.4);
    const rib = (y - top) % 3 === 1;
    for (let x = cx - half; x <= cx + half; x++) {
      const nx = (x - cx) / (half + 0.5);
      let k = Math.round((1 - Math.abs(nx)) * 3.2 + (1 - Math.abs(ny)) * 1.6 - 0.6 + (nx < 0 ? 0 : 0.4));
      if (rib) k -= 2;
      L.fig.set(x, y, ramp[Math.max(0, Math.min(ramp.length - 1, k))]);
    }
  }
  // 위·아래 나무 테
  L.fig.rect(cx - 5, top - 1, 11, 2, LWOOD[1]);
  L.fig.rect(cx - 4, top - 1, 9, 1, LWOOD[2]);
  L.fig.rect(cx - 5, bottom, 11, 2, LWOOD[1]);
  L.fig.rect(cx - 4, bottom + 1, 9, 1, LWOOD[0]);
  // 찢어진 구멍 (위 왼쪽): 안의 불빛이 보인다
  L.fig.rect(cx - 5, top + 2, 2, 2, '#2a0c10');
  L.fx.set(cx - 5, top + 3, rage > 0.5 ? '#ff6a3a' : '#ffd070');
  L.fig.set(cx - 3, top + 4, '#2a0c10');
  // 외눈
  const ey = top + 3;
  if (blink) { L.fig.rect(cx, ey + 2, 5, 1, '#2a0c10'); L.fig.set(cx - 1, ey + 1, '#2a0c10'); L.fig.set(cx + 5, ey + 1, '#2a0c10'); }
  else {
    L.fig.ellipse(cx + 2, ey + 2, 3.4, 2.6, '#2a0c10');
    L.fig.ellipse(cx + 2, ey + 2, 2.6, 1.8, rage > 0.5 ? '#ffe0d0' : '#fff8e8');
    L.fig.rect(cx + 3, ey + 1, 2, 3, rage > 0.5 ? '#c01020' : '#1a0a10');
    L.fig.set(cx + 3, ey + 1, '#ffffff');
    if (rage > 0.5) { L.fig.set(cx, ey + 2, '#e04050'); L.fig.set(cx + 1, ey + 3, '#e04050'); }
  }
  // 입: 몸통을 가로지르는 찢어진 틈
  const my = top + 9 - (squash > 0 ? 1 : 0);
  L.fig.rect(cx - w + 1, my, w * 2 - 1, open + 1, '#2a0c10');
  if (open > 1) {
    L.fig.rect(cx - w + 2, my + 1, w * 2 - 3, open - 1, '#5a0a18');
    for (let k = 0; k < 4; k++) { L.fig.set(cx - w + 3 + k * 3, my + 1, '#fff0d8'); L.fig.set(cx - w + 4 + k * 3, my + open - 1, '#fff0d8'); }
  }
  // 혀
  const tx = cx + 2, ty = my + open;
  if (tongue === 'hang' || tongue === 'trail') {
    const sway = Math.round(Math.sin(ph) * 1);
    for (let k = 0; k < tongueLen; k++) {
      const x = tx + (tongue === 'trail' ? -Math.round(k * 0.6) : Math.round(sway * k / tongueLen)), y = ty + (tongue === 'trail' ? Math.round(k * 0.4) : k);
      L.fig.rect(x, y, 2, 1, TONGUE[k === 0 ? 1 : 2]);
      L.fig.set(x + 1, y, TONGUE[3]);
    }
    const ex = tx + (tongue === 'trail' ? -Math.round(tongueLen * 0.6) : sway), eyy = ty + (tongue === 'trail' ? Math.round(tongueLen * 0.4) : tongueLen);
    L.fig.rect(ex - 1, eyy, 3, 2, TONGUE[1]);
  } else if (tongue === 'lash') {
    for (let k = 0; k < tongueLen; k++) L.fig.rect(tx + k, ty - 1 - Math.round(Math.sin(k / tongueLen * Math.PI) * 1.5), 1, 2, k % 4 === 0 ? TONGUE[1] : TONGUE[2]);
    L.fig.rect(tx + tongueLen, ty - 3, 2, 4, TONGUE[1]);
    L.fig.set(tx + tongueLen + 1, ty - 3, TONGUE[3]);
    for (let k = 0; k < 3; k++) L.fx.set(tx + tongueLen + 3 + k, ty - 2 + (k % 2) * 2, '#ffd8e0');  // 휘두르는 바람
  } else if (tongue === 'curl') {
    for (let k = 0; k < tongueLen; k++) L.fig.rect(tx + k, ty + Math.round(k * k / tongueLen * 0.5), 1, 2, TONGUE[2]);
    L.fig.rect(tx + tongueLen - 1, ty + Math.round(tongueLen * 0.5), 2, 2, TONGUE[1]);
  }
}

function drawLanternDeath(L, i, n) {
  const cx = 15, bottom = 28;
  if (i <= 1) {  // 맞은 순간: 하얗게 번쩍 → 구겨짐
    const h = i === 0 ? 15 : 12, w = i === 0 ? 7 : 8, top = bottom - h;
    L.fig.ellipse(cx, (top + bottom) / 2, w, h / 2, i === 0 ? '#fffaf0' : PAPER[2]);
    L.fig.rect(cx - 5, top - 1, 11, 2, LWOOD[1]);
    L.fig.rect(cx - 5, bottom, 11, 2, LWOOD[1]);
    L.fig.line(cx - 2, top + 3, cx + 2, top + 7, '#2a0c10');
    L.fig.line(cx + 2, top + 3, cx - 2, top + 7, '#2a0c10');
    if (i === 1) { L.fig.rect(cx - 6, top + 6, 3, 3, '#2a0c10'); L.fig.rect(cx + 3, top + 2, 2, 4, '#2a0c10'); }
    return;
  }
  // 불이 붙어 타들어 가고 살대만 남았다가 재가 된다
  const burn = (i - 2) / (n - 3);
  const h = Math.round(lerp(12, 3, burn)), top = bottom - h;
  if (i < n - 1) {
    for (let r = 0; r <= h; r += 3) L.fig.rect(cx - 6, top + r, 13, 1, LWOOD[1]);  // 드러난 대나무 살
    L.fig.rect(cx - 5, bottom, 11, 2, LWOOD[1]);
    fireField(L.fx, cx, bottom - 1, 0, -1, 7 * (1 - burn * 0.6), 15 * (1 - burn * 0.5), i / 4, FIRE, 5, 1.1);
  } else {
    L.fig.rect(cx - 6, bottom + 1, 13, 2, '#3a3038');  // 재 무더기
    L.fig.rect(cx - 4, bottom, 9, 1, '#4a3e46');
    L.fx.set(cx - 2, bottom, '#ff7a30');
    L.fx.set(cx + 3, bottom + 1, '#ffb050');
  }
}

// ───────────────────────────── 2. 아귀 (굶주린 귀신) ─────────────────────────────
// 앙상한 팔다리에 부풀어 오른 배, 크게 찢어진 입. 등을 굽히고 네 발로 기어 다니며 넋을 삼킨다.
const GSKIN = ['#26302e', '#3a4642', '#566256', '#768470', '#9aa88e', '#bcc6a8'];
const GHAIR = '#121018';
const GCLOTH = ['#3a2a2a', '#5a4038'];

// 가는 팔다리 한 마디 (두께 2 → 1)
function limb(cv, pts, color, thick = 2) {
  for (let k = 0; k + 1 < pts.length; k++) cv.line(pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1], color, k === 0 ? thick : Math.max(1, thick - 1));
}

function gakiPose(cv, fx, p) {
  const G = 31, by = p.by;
  const H = [11 + p.dx, 23 + by];                                  // 엉덩이
  const S = [17 + p.dx + p.sx, 14 + by + p.sy];                      // 어깨
  const M = [(H[0] + S[0]) / 2 - 2, (H[1] + S[1]) / 2 - 3];          // 굽은 등 꼭대기
  // 먼 다리·먼 팔 (어둡게)
  limb(cv, [H, [H[0] + 3 + p.kneeFar, H[1] + 2], [H[0] + 1 + p.footFar, G]], GSKIN[1]);
  cv.rect(H[0] + p.footFar, G, 3, 1, GSKIN[1]);
  limb(cv, [[S[0] - 1, S[1] + 1], p.elbowFar, p.handFar], GSKIN[1]);
  cv.line(p.handFar[0], p.handFar[1], p.handFar[0] + 2, p.handFar[1], GSKIN[1]);
  // 몸통: 굽은 등 → 어깨 → 가슴 (갈비) → 처진 배 → 엉덩이
  cv.poly([[H[0] - 2, H[1] + 1], [M[0] - 1, M[1] + 1], [M[0] + 2, M[1] - 1], [S[0], S[1] - 1], [S[0] + 2, S[1] + 2], [S[0], S[1] + 6], [H[0] + 4, H[1] + 2]],
    (x, y) => shader(GSKIN, 0.05)((x - (H[0] + S[0]) / 2) / 6, (y - (H[1] + S[1]) / 2) / 6));
  cv.ellipse(H[0] + 4 + p.dx * 0, H[1] - 1 + p.belly * 0.5, 4.5 + p.belly * 0.5, 4 + p.belly * 0.5, shader(['#56624e', '#76846a', '#98a684', '#b6c29a', '#cdd4ae'], 0.2));
  for (let k = 0; k < 3; k++) cv.line(S[0] - 4 + k * 2, S[1] + 2 + k, S[0] - 3 + k * 2, S[1] + 4 + k, GSKIN[1]);  // 갈비
  for (let k = 0; k < 4; k++) cv.set(Math.round(lerp(H[0], S[0], k / 4 + 0.1)) - 1, Math.round(lerp(M[1], S[1], k / 4)) - 1, GSKIN[k % 2 ? 4 : 2]);  // 등뼈
  // 누더기 허리천
  cv.poly([[H[0] - 2, H[1]], [H[0] + 3, H[1] + 1], [H[0] + 2, H[1] + 4], [H[0], H[1] + 3], [H[0] - 2, H[1] + 4]], GCLOTH[1]);
  cv.set(H[0] + 1, H[1] + 2, GCLOTH[0]);
  // 가까운 다리
  limb(cv, [[H[0] + 1, H[1] + 1], [H[0] + 5 + p.kneeNear, H[1] + 2], [H[0] + 3 + p.footNear, G]], GSKIN[3]);
  cv.rect(H[0] + 2 + p.footNear, G, 3, 1, GSKIN[3]);
  // 가는 목과 대머리, 찢어진 큰 입
  const hx = S[0] + 5 + p.hx, hy = S[1] - 3 + p.hy;
  cv.line(S[0] + 1, S[1], hx - 2, hy + 2, GSKIN[2], 2);
  cv.ellipse(hx, hy, 3.6, 3.4, shader(GSKIN, 0.25));
  cv.rect(hx + 1, hy - 1, 2, 2, '#14100e');  // 퀭한 눈구멍
  const m = p.mouth;
  cv.poly([[hx - 1, hy + 2], [hx + 6, hy + 1], [hx + 6, hy + 2 + m], [hx, hy + 3 + m]], '#1a0810');  // 입 속
  cv.poly([[hx - 1, hy + 3 + m], [hx + 6, hy + 2 + m], [hx + 5, hy + 4 + m], [hx, hy + 5 + m]], GSKIN[3]);  // 아래턱
  for (let k = 0; k < 3; k++) { cv.set(hx + 1 + k * 2, hy + 2, '#efe8d0'); if (m > 1) cv.set(hx + 2 + k * 2, hy + 2 + m, '#efe8d0'); }
  for (let k = 0; k < 3; k++) cv.line(hx - 3 + k, hy - 2, hx - 4 + k, hy + 2 + k * 2, GHAIR);  // 성긴 머리카락
  fx.set(hx + 2, hy, p.rage ? '#ffffff' : '#f6f0a0');
  // 가까운 팔: 긴 손가락
  limb(cv, [[S[0] + 1, S[1] + 1], p.elbowNear, p.handNear], GSKIN[3]);
  const hn = p.handNear;
  cv.line(hn[0], hn[1], hn[0] + 2, hn[1] + (p.claw ? -1 : 0), GSKIN[4]);
  cv.line(hn[0], hn[1], hn[0] + 2, hn[1] + 1, GSKIN[4]);
}

function drawGaki(L, anim, i, n) {
  const ph = i / n * TAU;
  const p = { dx: 0, by: 0, sx: 0, sy: 0, hx: 0, hy: 0, mouth: 1, belly: 0, rage: false, claw: false,
    kneeFar: 0, footFar: 0, kneeNear: 0, footNear: 0,
    elbowFar: [19, 21], handFar: [20, 31], elbowNear: [21, 21], handNear: [23, 31] };
  if (anim === 'idle') { p.belly = i % 3 === 0 ? 1 : 0; p.by = i === 2 || i === 3 ? 1 : 0; p.mouth = i === 4 ? 3 : 1; p.hy = i === 4 ? -1 : 0; }
  if (anim === 'walk') {
    const s = Math.sin(ph), c = Math.cos(ph);
    p.by = Math.abs(s) > 0.6 ? -1 : 0;
    p.footFar = Math.round(s * 2); p.footNear = Math.round(-s * 2); p.kneeFar = Math.round(s); p.kneeNear = Math.round(-s);
    p.handFar = [20 + Math.round(-s * 3), 31]; p.elbowFar = [19 + Math.round(-s), 21 - Math.round(Math.max(0, c))];
    p.handNear = [23 + Math.round(s * 3), 31]; p.elbowNear = [21 + Math.round(s), 21 - Math.round(Math.max(0, -c))];
  }
  if (anim === 'attack') {
    const w = windup(i), r = recover(i);
    if (i <= 5) {  // 몸을 일으켜 두 팔을 치켜들고 입을 찢어지게 벌린다
      p.rage = w > 0.5; p.dx = -Math.round(w * 2); p.sx = -Math.round(w * 3); p.sy = -Math.round(w * 4); p.mouth = 1 + Math.round(w * 4); p.hy = -Math.round(w);
      p.elbowFar = [17 - Math.round(w * 3), 17 - Math.round(w * 6)]; p.handFar = [19 - Math.round(w * 2), 12 - Math.round(w * 7)];
      p.elbowNear = [20 - Math.round(w * 2), 17 - Math.round(w * 6)]; p.handNear = [22 - Math.round(w), 13 - Math.round(w * 7)]; p.claw = true;
    } else if (i <= 7) {  // 덮치며 할퀴고 문다
      p.rage = true; p.dx = 3; p.sx = 2; p.sy = 2; p.mouth = i === 6 ? 5 : 2; p.hx = 1;
      p.elbowFar = [25, 18]; p.handFar = [29, 22]; p.elbowNear = [26, 19]; p.handNear = [30, 25]; p.claw = true;
    } else {
      p.dx = Math.round(lerp(2, 0, r)); p.sx = Math.round(lerp(1, 0, r)); p.mouth = 1 + Math.round((1 - r) * 2);
      p.elbowFar = [Math.round(lerp(22, 19, r)), 21]; p.handFar = [Math.round(lerp(25, 20, r)), 31];
      p.elbowNear = [Math.round(lerp(24, 21, r)), 21]; p.handNear = [Math.round(lerp(27, 23, r)), 31];
    }
  }
  if (anim === 'death') return drawGakiDeath(L, i, n);
  gakiPose(L.fig, L.fx, p);
  if (anim === 'attack' && i === 6) for (let k = 0; k < 4; k++) L.fx.line(27 + k, 17 + k * 2, 30 + k, 19 + k * 2, '#e8ffe0');  // 할퀸 자국
}

function drawGakiDeath(L, i, n) {
  const p = { dx: 0, by: 0, sx: 0, sy: 0, hx: 0, hy: 0, mouth: 3, belly: 0, rage: i === 0, claw: false,
    kneeFar: 0, footFar: 0, kneeNear: 0, footNear: 0,
    elbowFar: [19, 23], handFar: [21, 31], elbowNear: [21, 23], handNear: [24, 31] };
  if (i === 0) { p.sx = -2; p.sy = -1; p.hx = -1; p.hy = -2; }
  else { p.by = Math.min(4, i * 2); p.sy = Math.min(5, i * 2); p.hy = 2; p.mouth = 2; }
  const tmp = new Canvas(L.fig.w, L.fig.h), tmpfx = new Canvas(L.fig.w, L.fig.h);
  gakiPose(tmp, tmpfx, p);
  if (i <= 1) { L.fig.draw(tmp); if (i === 0) L.fx.draw(tmpfx); return; }
  dissolve(L, tmp, (i - 1) / (n - 2), ['#8a8a90', '#6a6e70', '#a8a8a0'], [-0.4, -0.8]);
}

// 사라지는 몸: src 그림을 무늬(hash)대로 progress 만큼 지우고, 지운 자리에서 불티/깃털을 위로 날린다
function dissolve(L, src, progress, colors, drift = [-0.3, -1]) {
  for (let y = 0; y < src.h; y++) for (let x = 0; x < src.w; x++) {
    const c = src.get(x, y);
    if (c[3] === 0) continue;
    const order = hash2(x, y) * 0.7 + (1 - y / src.h) * 0.3;  // 위쪽부터 조금 먼저
    if (order > progress) { L.fig.set(x, y, c); continue; }
    if (hash2(x * 7, y * 3) < 0.18) {
      const lift = (progress - order) * 14;
      L.fx.set(x + Math.round(drift[0] * lift), y + Math.round(drift[1] * lift), colors[(x + y) % colors.length]);
    }
  }
}

// ───────────────────────────── 3. 우두 옥졸 (소머리 저승사자) ─────────────────────────────
// 저승 옥졸. 붉은 근육질 몸에 소머리, 범 가죽 허리띠, 징 박힌 쇠몽둥이. 넋을 끌고 가는 밧줄을 찼다. 크고 느리다.
const OSKIN = ['#26080f', '#44121f', '#661c2e', '#8c2a3c', '#b4424e', '#d46a6a'];
const OFUR = ['#1a0e0e', '#2e1a16', '#48281e', '#64382a', '#80503a'];
const OMUZZ = ['#5a3a30', '#7e5644', '#a07660', '#c49a7c'];
const HORN = ['#6e604c', '#a8987a', '#d8cba8', '#f2e8cc'];
const TIGER = ['#8a5410', '#c88a1c', '#eab040', '#fad870'];
const STRIPE = '#1a0e06';
const IRON = ['#14141e', '#262634', '#3a3c50', '#565a74', '#9aa2c0'];
const GOLD = ['#7a5a18', '#c89a34', '#f0d070'];
const ROPEC = ['#5a4a36', '#8a7656', '#b8a47e'];

// 쇠몽둥이: 손잡이 g 에서 각도 a 로 길이 len. 손잡이는 가늘고 머리 쪽은 굵으며 징이 박혀 있다.
function kanabo(cv, gx, gy, a, len) {
  const ux = Math.cos(a), uy = Math.sin(a);
  for (let s = -2; s <= len; s += 0.5) {
    const k = s / len, r = s < 4 ? 1 : lerp(1.6, 2.6, Math.min(1, (s - 4) / 6));
    const x = gx + ux * s, y = gy + uy * s;
    cv.ellipse(x, y, r, r, shader(IRON, 0.1));
  }
  for (let s = 7; s < len; s += 3) for (const side of [-1, 0, 1]) {
    const x = gx + ux * s - uy * side * 2.4, y = gy + uy * s + ux * side * 2.4;
    cv.set(Math.round(x), Math.round(y), side === 0 ? IRON[3] : IRON[4]);
  }
  cv.ellipse(gx + ux * len, gy + uy * len, 2, 2, IRON[2]);
  for (let s = 0; s < 3; s++) cv.set(Math.round(gx + ux * s), Math.round(gy + uy * s), GOLD[1]);  // 손잡이 감은 쇠테
}

function drawOxPose(cv, fx, p) {
  const ground = 47, cx = p.cx, by = p.by;
  const hipY = 32 + by;
  // 먼 팔 (뒤): 늘어뜨린 손에 넋을 묶는 밧줄 사리
  limb(cv, [[cx - 6, 18 + by], [cx - 9, 24 + by], [cx - 9 + p.farArm, 30 + by]], OSKIN[1], 4);
  cv.ellipse(cx - 9 + p.farArm, 33 + by, 3, 3.5, null);
  for (let k = 0; k < 3; k++) cv.ellipse(cx - 9 + p.farArm, 33 + by + k, 3 - k * 0.5, 1.2, ROPEC[k]);
  // 다리: 먼 다리, 가까운 다리 (굵은 허벅지 → 정강이 → 넓은 발)
  const leg = (hx, fxp, kneeOut, col) => {
    const kx = (hx + fxp) / 2 + kneeOut, ky = hipY + 7;
    cv.line(hx, hipY, kx, ky, col, 5);
    cv.line(kx, ky, fxp, ground - 1, col, 4);
    cv.rect(fxp - 2, ground - 1, 6, 2, col);
    cv.set(fxp + 3, ground, OSKIN[0]);
  };
  leg(cx - 4, cx - 6 + p.farStep, -1, OSKIN[1]);
  leg(cx + 3, cx + 5 + p.nearStep, 1, OSKIN[3]);
  // 몸통: 넓은 어깨 → 허리, 가슴·배 근육
  cv.poly([[cx - 10, 16 + by], [cx + 10, 16 + by], [cx + 7, 30 + by], [cx - 7, 30 + by]], (x, y) => shader(OSKIN, 0.1)((x - cx) / 11, (y - 22 - by) / 10));
  cv.ellipse(cx - 3, 20 + by + p.breath, 4, 3, shader(OSKIN, 0.35));
  cv.ellipse(cx + 4, 20 + by + p.breath, 4, 3, shader(OSKIN, 0.35));
  for (let k = 0; k < 3; k++) cv.rect(cx - 2, 24 + by + k * 2, 5, 1, OSKIN[1]);
  cv.ellipse(cx - 8, 18 + by, 2.2, 2.4, shader(OSKIN, 0.2));  // 어깨
  cv.ellipse(cx + 8, 18 + by, 2.2, 2.4, shader(OSKIN, 0.3));
  // 범 가죽 허리띠
  cv.poly([[cx - 8, 29 + by], [cx + 8, 29 + by], [cx + 9, 35 + by], [cx + 5, 37 + by], [cx + 1, 35 + by], [cx - 3, 37 + by], [cx - 9, 35 + by]],
    (x, y) => TIGER[Math.max(0, Math.min(3, 3 - Math.floor((y - 29 - by) / 2.5) + ((x - cx) > 3 ? 0 : -1)))]);
  for (let k = -2; k <= 2; k++) cv.line(cx + k * 4 - 1, 30 + by, cx + k * 4 + 1, 34 + by, STRIPE);
  cv.rect(cx - 8, 29 + by, 17, 1, GOLD[0]);
  // 머리: 소머리 (어두운 털, 앞으로 나온 주둥이, 금 코뚜레, 노란 눈빛, 휜 뿔)
  const hx = cx + 1 + p.headX, hy = 9 + by + p.headY;
  cv.rect(cx - 2, 13 + by, 7, 5, OFUR[2]);  // 굵은 목
  cv.poly([[hx - 3, hy], [hx - 10, hy - 3], [hx - 10, hy - 1], [hx - 4, hy + 2]], OFUR[2]);  // 큰 귀
  cv.line(hx - 8, hy - 1, hx - 5, hy, '#a85a5a');
  cv.ellipse(hx - 1, hy, 4.6, 4.2, OFUR[2]);  // 이마·머리 (평평한 털색)
  cv.ellipse(hx - 1, hy + 2, 4, 2.2, OFUR[1]);  // 아래쪽 그늘
  cv.line(hx - 4, hy - 3, hx + 1, hy - 4, OFUR[4]);  // 정수리 빛
  cv.poly([[hx + 1, hy - 3], [hx + 8, hy], [hx + 10, hy + 4], [hx + 8, hy + 7], [hx + 2, hy + 7], [hx, hy + 3]], OMUZZ[2]);  // 긴 주둥이
  cv.poly([[hx + 1, hy + 4], [hx + 9, hy + 5], [hx + 8, hy + 7], [hx + 2, hy + 7]], OMUZZ[1]);  // 주둥이 아랫면
  cv.line(hx + 2, hy - 2, hx + 8, hy + 1, OMUZZ[3]);  // 이마에서 코로 흐르는 흰 줄
  cv.line(hx + 9, hy + 2, hx + 10, hy + 4, OMUZZ[3]);
  cv.rect(hx + 3, hy + 6, 6, 1, OFUR[0]);  // 입선
  cv.rect(hx + 9, hy + 3, 1, 2, '#120808');  // 콧구멍
  cv.rect(hx, hy - 2, 4, 3, OFUR[0]);  // 눈구멍
  const horn = (x0, y0, dir, len, ramp0) => {
    let x = x0, y = y0;
    for (let k = 0; k < len; k++) {
      const tt = k / len, w = tt < 0.45 ? 2 : 1;
      cv.rect(Math.round(x), Math.round(y), w, w, HORN[Math.min(3, ramp0 + Math.floor(tt * 2.6))]);
      x += dir * (1.1 - tt); y -= 0.45 + tt * 0.55;
    }
  };
  horn(hx - 4, hy - 3, -1, 7, 0);   // 먼 뿔 (뒤로)
  horn(hx, hy - 4, 1, 8, 1);         // 가까운 뿔 (앞 위로)
  cv.line(hx - 1, hy - 3, hx + 4, hy - 2, OFUR[0]);  // 찌푸린 눈썹 (코 쪽으로 처짐)
  fx.rect(hx + 1, hy - 1, 2, 1, p.rage ? '#fff6c0' : '#ffd040');
  fx.set(hx + 3, hy - 1, '#ff9a20');
  // 가까운 팔과 쇠몽둥이
  const sh = [cx + 8, 18 + by];
  const hand = p.hand;
  if (p.clubBehind) kanabo(cv, hand[0], hand[1], p.clubA, 19);
  limb(cv, [sh, [(sh[0] + hand[0]) / 2 + p.elbowX, (sh[1] + hand[1]) / 2 + p.elbowY], hand], OSKIN[3], 4);
  cv.rect(sh[0] - 1, sh[1] + 2, 4, 2, GOLD[1]);  // 팔찌
  if (!p.clubBehind && p.club) kanabo(cv, hand[0], hand[1], p.clubA, 19);
  cv.ellipse(hand[0], hand[1], 2.5, 2.5, shader(OSKIN, 0.3));  // 주먹
  // 코뚜레 (주둥이 끝)
  cv.set(hx + 10, hy + 5, GOLD[2]); cv.set(hx + 10, hy + 6, GOLD[1]); cv.set(hx + 9, hy + 7, GOLD[1]); cv.set(hx + 8, hy + 6, GOLD[0]);
}

function drawOx(L, anim, i, n) {
  const ph = i / n * TAU;
  const p = { cx: 21, by: 0, breath: 0, farArm: 0, farStep: 0, nearStep: 0, headX: 0, headY: 0,
    hand: [31, 29], elbowX: 2, elbowY: 0, clubA: 1.25, club: true, clubBehind: false, rage: false };
  if (anim === 'idle') { p.breath = i < 3 ? 0 : -1; p.by = i === 3 || i === 4 ? 1 : 0; }
  if (anim === 'walk') {
    const s = Math.sin(ph);
    p.farStep = Math.round(s * 3); p.nearStep = Math.round(-s * 3);
    p.by = Math.abs(s) > 0.7 ? 0 : 1; p.farArm = Math.round(-s * 2);
    p.hand = [30 + Math.round(s), 28 + p.by]; p.clubA = 1.3 + s * 0.08;
  }
  if (anim === 'attack') {
    const w = windup(i), r = recover(i);
    if (i <= 5) {  // 몽둥이를 머리 위 뒤로 치켜든다
      p.rage = w > 0.5; p.by = -Math.round(w); p.headX = -Math.round(w);
      p.hand = [Math.round(lerp(31, 26, w)), Math.round(lerp(29, 9, w))]; p.elbowX = Math.round(lerp(2, 4, w)); p.elbowY = 0;
      p.clubA = lerp(1.25, -2.6, w); p.clubBehind = w > 0.4;
    } else if (i <= 7) {  // 내려찍기
      p.rage = true; p.by = 1; p.headX = 1;
      p.hand = i === 6 ? [33, 22] : [35, 28]; p.elbowX = 1; p.clubA = i === 6 ? 0.2 : 0.75;
    } else {
      p.by = Math.round(lerp(1, 0, r)); p.hand = [Math.round(lerp(35, 31, r)), Math.round(lerp(28, 29, r))]; p.clubA = lerp(0.75, 1.25, r);
    }
  }
  if (anim === 'death') {
    if (i === 0) { p.headX = -1; p.by = -1; p.rage = true; }
    else { p.by = 2; p.headY = 1; p.club = false; p.hand = [29, 32]; p.elbowY = 2; }
    const tmp = new Canvas(L.fig.w, L.fig.h), tmpfx = new Canvas(L.fig.w, L.fig.h);
    drawOxPose(tmp, tmpfx, p);
    if (i >= 1) kanabo(L.fig, 26, 46, 0.05, 18);  // 떨어뜨린 몽둥이
    if (i <= 1) { L.fig.draw(tmp); if (i === 0) L.fx.draw(tmpfx); return; }
    dissolve(L, tmp, (i - 1) / (n - 2), ['#ff6a3a', '#ffb050', '#c8304a']);
    return;
  }
  drawOxPose(L.fig, L.fx, p);
  if (anim === 'attack' && i === 7) {  // 땅을 내려친 충격
    for (let k = 0; k < 7; k++) { L.fx.set(36 + k, 46 - (k % 3), '#e8dcc0'); L.fx.set(34 - k % 3, 45 - k, '#c8b896'); }
  }
}

// ───────────────────────────── 4. 까마귀 텐구 ─────────────────────────────
// 산 수행자 옷(방울 술 달린 조끼)을 입은 까마귀 머리 요괴. 날개로 떠다니며 고리 달린 지팡이로 후려친다.
const FEATH = ['#07070e', '#10101c', '#1a1c2e', '#28304c', '#3e5080'];
const BEAK = ['#6a300c', '#b0601a', '#e08e2a', '#f8c45a'];
const VEST = ['#141436', '#202458', '#30367a', '#444c9a'];
const WHITE = ['#6a7098', '#a8aed0', '#dfe4f6'];
const PUFF = ['#8a2414', '#d2501e', '#ff8a3c', '#ffc890'];
const STAFF = ['#24160f', '#43291c', '#634230'];
const TALON = ['#7a5a14', '#d0a02c'];

function wing(cv, sx, sy, a, size, ramp) {
  // 어깨 (sx, sy) 에서 각도 a 로 펼친 날개: 앞쪽 날개깃(밝은 테) 뒤로 칼깃 6장이 겹쳐 톱니 모양 끝을 만든다
  const wx = sx + Math.cos(a) * size * 0.42, wy = sy + Math.sin(a) * size * 0.42;
  const pts = [[sx, sy - 1], [wx, wy]];
  const fan = 6;
  for (let k = 0; k < fan; k++) {
    const fa = a + 0.35 - k * 0.3, len = size * (0.72 - Math.abs(k - 1.5) * 0.06);
    pts.push([wx + Math.cos(fa) * len, wy + Math.sin(fa) * len]);
    const na = fa - 0.15, nl = len * 0.72;
    pts.push([wx + Math.cos(na) * nl, wy + Math.sin(na) * nl]);
  }
  pts.push([sx + 2, sy + 3]);
  cv.poly(pts, ramp[1]);
  for (let k = 0; k < fan; k++) {  // 깃대
    const fa = a + 0.35 - k * 0.3, len = size * (0.68 - Math.abs(k - 1.5) * 0.06);
    cv.line(wx, wy, wx + Math.cos(fa) * len * 0.9, wy + Math.sin(fa) * len * 0.9, ramp[k === 0 ? 4 : 2]);
  }
  cv.line(sx, sy - 1, wx, wy, ramp[3], 2);  // 날개 앞 테
  cv.ellipse((sx + wx) / 2, (sy + wy) / 2 + 1, 2.5, 2, ramp[2]);
}

function drawTenguPose(cv, fx, p) {
  const cx = p.cx, by = p.by;
  // 날개 두 장 (몸 뒤): 먼 날개는 어둡고 조금 위로
  wing(cv, cx - 3, 16 + by, p.wingA - 0.25, 15, FEATH.map(c => mix(c, '#000000', 0.25)));
  wing(cv, cx - 2, 17 + by, p.wingA, 16, FEATH);
  // 바지(하카마)와 매달린 발톱
  cv.poly([[cx - 5, 27 + by], [cx + 5, 27 + by], [cx + 6, 33 + by], [cx - 6, 33 + by]], (x, y) => WHITE[y - by > 30 ? 0 : 1]);
  for (const fxp of [cx - 3, cx + 2]) {
    cv.line(fxp, 33 + by, fxp + 1, 36 + by, TALON[1]);
    cv.set(fxp + 2, 36 + by, TALON[0]); cv.set(fxp, 36 + by, TALON[0]);
  }
  // 몸통: 흰 속옷 위 남색 조끼, 가슴의 주황 방울 술 두 개
  cv.poly([[cx - 6, 15 + by], [cx + 5, 15 + by], [cx + 6, 28 + by], [cx - 6, 28 + by]], (x, y) => shader(VEST, 0.1)((x - cx) / 7, (y - 21 - by) / 8));
  cv.poly([[cx - 1, 15 + by], [cx + 3, 15 + by], [cx + 1, 21 + by]], WHITE[2]);  // 옷깃
  cv.line(cx + 3, 16 + by, cx + 5, 26 + by, WHITE[2]);  // 방울 술을 꿴 흰 끈
  for (const yy of [19, 24]) {  // 조끼 앞으로 튀어나온 둥근 방울 술
    cv.ellipse(cx + 6, yy + by, 2.4, 2.2, '#e8742c');
    cv.rect(cx + 5, yy - 2 + by, 2, 1, '#ffb070');
    cv.set(cx + 4, yy - 1 + by, '#ffb070');
    cv.set(cx + 7, yy + 1 + by, '#b84a1c');
  }
  cv.rect(cx - 6, 26 + by, 12, 2, VEST[0]);  // 허리끈
  // 머리: 까마귀 (윤기 도는 검은 깃, 굵고 굽은 부리, 붉은 눈, 이마의 작은 검은 두건)
  const hx = cx + 1 + p.headX, hy = 9 + by + p.headY;
  cv.ellipse(hx, hy, 5, 5, shader(FEATH, 0.25));
  cv.ellipse(hx - 4, hy + 4, 3, 2.5, FEATH[2]);  // 뒷목 깃
  cv.poly([[hx + 3, hy - 1], [hx + 12, hy + 1], [hx + 11, hy + 2], [hx + 3, hy + 3]], BEAK[2]);
  cv.poly([[hx + 3, hy + 2], [hx + 11, hy + 2], [hx + 9, hy + 4], [hx + 3, hy + 4]], BEAK[1]);
  cv.line(hx + 4, hy - 1, hx + 10, hy + 1, BEAK[3]);
  cv.set(hx + 12, hy + 2, BEAK[0]);
  cv.rect(hx - 2, hy - 7, 5, 3, FEATH[0]);  // 두건(도킨)
  cv.set(hx - 1, hy - 8, FEATH[1]); cv.set(hx + 1, hy - 8, FEATH[1]);
  fx.set(hx + 2, hy - 1, p.rage ? '#ffffff' : '#ff3040');
  fx.set(hx + 3, hy - 1, '#c01828');
  // 앞팔과 고리 지팡이(석장)
  const g = p.grip;
  limb(cv, [[cx + 3, 17 + by], [(cx + 3 + g[0]) / 2, (17 + by + g[1]) / 2 + 2], g], WHITE[1], 3);
  const a = p.staffA, ux = Math.cos(a), uy = Math.sin(a), up = 16, down = 12;
  cv.line(g[0] - ux * down, g[1] - uy * down, g[0] + ux * up, g[1] + uy * up, STAFF[1], 2);
  cv.line(g[0] - ux * down, g[1] - uy * down, g[0] + ux * up, g[1] + uy * up, STAFF[2]);
  const tx = g[0] + ux * (up + 3), ty = g[1] + uy * (up + 3);
  for (let k = 0; k < 16; k++) { const q = k / 16 * TAU; cv.set(Math.round(tx + Math.cos(q) * 3), Math.round(ty + Math.sin(q) * 3), RING[1]); }
  for (const side of [-1, 1]) cv.ellipse(tx + side * 3 + p.jingle, ty + 2, 1, 1.2, RING[2]);
  cv.ellipse(g[0], g[1], 1.6, 1.6, FEATH[1]);  // 깃털 손
}

const RING = ['#7a5a18', '#c89a34', '#f0d070'];

function drawTengu(L, anim, i, n) {
  const ph = i / n * TAU;
  const p = { cx: 18, by: 0, wingA: -2.4, headX: 0, headY: 0, grip: [25, 21], staffA: -1.57, jingle: 0, rage: false };
  if (anim === 'idle' || anim === 'walk') {
    const fast = anim === 'walk' ? 1 : 0;
    p.wingA = -2.5 + Math.sin(ph) * (0.75 + fast * 0.3);
    p.by = Math.round(-Math.sin(ph) * 1.5) + 1;
    p.jingle = Math.round(Math.sin(ph * 2));
    if (fast) { p.headX = 1; p.staffA = -1.4; }
  }
  if (anim === 'attack') {
    const w = windup(i), r = recover(i);
    if (i <= 5) {  // 날개를 활짝 치켜들고 지팡이를 뒤로
      p.rage = w > 0.5; p.wingA = lerp(-2.4, -1.9, w) + (i % 2) * 0.1; p.by = -Math.round(w * 2);
      p.grip = [Math.round(lerp(25, 21, w)), Math.round(lerp(21, 13, w))]; p.staffA = lerp(-1.57, -2.5, w); p.headX = -Math.round(w);
    } else if (i <= 7) {  // 앞으로 후려침
      p.rage = true; p.wingA = -3.0; p.by = 0; p.headX = 2;
      p.grip = [29, 20]; p.staffA = i === 6 ? -0.35 : 0.1;
    } else {
      p.wingA = lerp(-3.0, -2.4, r); p.grip = [Math.round(lerp(29, 25, r)), 21]; p.staffA = lerp(0.1, -1.57, r);
    }
  }
  if (anim === 'death') {
    p.wingA = -1.8 + i * 0.25; p.by = i * 2; p.headY = i > 0 ? 1 : 0; p.staffA = -1.2 + i * 0.3; p.rage = i === 0;
    const tmp = new Canvas(L.fig.w, L.fig.h), tmpfx = new Canvas(L.fig.w, L.fig.h);
    drawTenguPose(tmp, tmpfx, p);
    if (i <= 1) { L.fig.draw(tmp); L.fx.draw(tmpfx); return; }
    dissolve(L, tmp, (i - 1) / (n - 2), ['#1a1c2e', '#3e5080', '#10101c'], [0.4, -0.6]);  // 깃털로 흩어짐
    return;
  }
  drawTenguPose(L.fig, L.fx, p);
  if (anim === 'attack' && i === 6) for (let k = 0; k < 9; k++) L.fx.set(28 + k, 14 + Math.round(Math.sin(k * 0.5) * 3), '#d8e8ff');  // 휘두른 궤적
}

// ───────────────────────────── 등록 ─────────────────────────────
const KINDS = {
  lantern: { cell: 32, draw: drawLantern, name: '초롱 요괴' },
  gaki: { cell: 32, draw: drawGaki, name: '아귀' },
  oxhead: { cell: 48, draw: drawOx, name: '우두 옥졸' },
  tengu: { cell: 40, draw: drawTengu, name: '까마귀 텐구' },
  skull: { cell: 32, draw: drawSkull, name: '업화 해골', rim: '#ff9ac0' },
};

function render(kind, anim, i) {
  const k = KINDS[kind], n = FRAMES[anim];
  const L = { back: new Canvas(k.cell, k.cell), fig: new Canvas(k.cell, k.cell), fx: new Canvas(k.cell, k.cell) };
  k.draw(L, anim, i, n);
  const out = new Canvas(k.cell, k.cell);
  out.draw(L.back);
  out.draw(finish(L.fig, { rim: k.rim }));
  out.draw(L.fx);
  return out;
}

function strip(kind, anim) {
  const k = KINDS[kind], n = FRAMES[anim], cv = new Canvas(k.cell * n, k.cell);
  for (let i = 0; i < n; i++) cv.draw(render(kind, anim, i), i * k.cell, 0);
  return cv;
}

function main() {
  const game = process.argv[2], preview = process.argv[3];
  const only = (process.env.KINDS || Object.keys(KINDS).join(',')).split(',');
  const sheets = [];
  for (const kind of only) {
    const dir = path.join(game, 'assets', 'sprites', 'enemies', kind);
    fs.mkdirSync(dir, { recursive: true });
    for (const anim of Object.keys(FRAMES)) {
      const cv = strip(kind, anim);
      fs.writeFileSync(path.join(dir, anim + '.png'), encode(cv));
      sheets.push({ kind, anim, cv });
    }
    console.log(kind, KINDS[kind].cell + 'px', Object.entries(FRAMES).map(([a, n]) => a + ' ' + n).join(', '));
  }
  if (preview) {
    // 미리보기: 게임 밤하늘 색 바탕, 4배, 애니메이션 한 줄씩
    const S = 4, gap = 6, maxW = Math.max(...sheets.map(s => s.cv.w)) * S + gap * 2;
    const H = sheets.reduce((h, s) => h + s.cv.h * S + gap, gap);
    const pv = new Canvas(maxW, H);
    pv.rect(0, 0, maxW, H, '#0d1230');
    let y = gap;
    for (const s of sheets) {
      const k = KINDS[s.kind];
      for (let f = 0; f < s.cv.w / k.cell; f++) pv.rect(gap + f * k.cell * S, y + (k.cell - 1) * S, k.cell * S - 2, S, '#3b4179');
      for (let yy = 0; yy < s.cv.h; yy++) for (let xx = 0; xx < s.cv.w; xx++) {
        const c = s.cv.get(xx, yy);
        if (c[3] > 0) pv.rect(gap + xx * S, y + yy * S, S, S, c);
      }
      y += s.cv.h * S + gap;
    }
    fs.writeFileSync(preview, encode(pv));
  }
}

module.exports = { KINDS, FRAMES, render };
if (require.main === module) main();
