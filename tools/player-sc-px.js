// 여우 무녀 저격수 픽셀 캐릭터 — SpriteCook 시안(assets-src/spritecook/fox_character_sc.png)의 디자인을 게임 크기로 다시 그린다.
// 삿갓 + 뚫고 나온 여우 귀, 뒤통수의 여우 가면, 허리까지 오는 검은 머리, 넓은 소매의 흰 저고리(붉은 단),
// 붉은 하카마(허리 매듭), 흰 버선 + 조리, 끝이 흰 큰 여우 꼬리, 조준경 달린 검은 저격총.
//
// 게임 규격(지금 캐릭터와 같은 세 층):
//   하체  <out>/<이름>.png          다리·하카마·꼬리     idle 6, run 6, jump 2, fall 2
//   상체  <out>/upper/<이름>.png    몸통·머리·삿갓·가면  aim(_high/_low) 1, shoot(_high/_low) 3, hurt 1 (hurt 는 팔·총 포함)
//   총    <out>/upper/gun/<이름>.png 두 팔·소매·총       aim(_high/_low) 1, shoot(_high/_low) 3
// 그림 칸은 64px(그림 1px = 월드 1px), 파일은 6배로 키운 384px 칸 (Visual.scale = 1/6, 부드러운 필터로 돌려도 매끈하게).
//
// usage: node tools/player-sc-px.js <스프라이트 폴더(game/assets/sprites/player)> [미리보기.png]
'use strict';
const fs = require('fs');
const path = require('path');
const { Canvas, finish, shader } = require('./pxkit.js');
const { encode } = require('./png.js');

const C = 64, UP = 6, TAU = Math.PI * 2;
const BX = 27;            // 몸 가운데 x (총이 앞으로 길어 칸 왼쪽에 둔다 → sprite_offset.x 로 되돌림)
const HIP = [27, 36];     // 상체 회전축 (허리)
const SH = [28, 28];      // 총 회전축 (어깨)
const ANKLE = 55;         // 발목 줄, 버선 55~56, 조리 바닥 57

const OUT = '#140c16';
const WHITE = ['#6e7898', '#bbc3d8', '#ffffff'];
const RED = ['#560a16', '#8a101d', '#ce2b24', '#f0604c'];
const FOX = ['#8a3a0e', '#d0661a', '#f8902a', '#ffcc80'];
const STRAW = ['#6e4a28', '#b08050', '#e0b878', '#f6dcaa'];
const HAIR = ['#07060c', '#16131e', '#363044'];
const SKIN = ['#c08068', '#f4c8ac', '#ffe6d4'];
const GUN = ['#0a0a10', '#202229', '#3a3e4a', '#7a8294'];
const SOLE = '#6a3a20';
const EYE = '#d02030';

// ── 도우미 ──
function bar(fig, a, b, w, col) {   // a→b 굵은 막대 (폭 w)
  if (w <= 1) { fig.line(a[0], a[1], b[0], b[1], col); return; }
  const dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1, nx = -dy / l * w / 2, ny = dx / l * w / 2;
  fig.poly([[a[0] + nx, a[1] + ny], [b[0] + nx, b[1] + ny], [b[0] - nx, b[1] - ny], [a[0] - nx, a[1] - ny]], col);
}
function taper(fig, a, b, w0, w1, col) {
  const dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1, ux = -dy / l, uy = dx / l;
  fig.poly([[a[0] + ux * w0 / 2, a[1] + uy * w0 / 2], [b[0] + ux * w1 / 2, b[1] + uy * w1 / 2],
    [b[0] - ux * w1 / 2, b[1] - uy * w1 / 2], [a[0] - ux * w0 / 2, a[1] - uy * w0 / 2]], col);
}
// 두 마디 다리: 무릎은 앞(+x)으로 굽는다
function knee(h, f, L1, L2) {
  const dx = f[0] - h[0], dy = f[1] - h[1], d = Math.min(Math.hypot(dx, dy), L1 + L2 - 0.01);
  const a = Math.atan2(dy, dx), k = Math.acos(Math.max(-1, Math.min(1, (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d))));
  return [h[0] + Math.cos(a - k) * L1, h[1] + Math.sin(a - k) * L1];
}

// ── 하체: 꼬리 → 먼 다리 → 가까운 다리 ──
function tail(fig, p) {
  const bx = BX - 5, by = HIP[1] + 2 + p.bob;
  const furA = shader([FOX[0], FOX[1], FOX[2], FOX[3]], 0.05);
  const furB = shader(['#8890aa', WHITE[1], WHITE[2]], 0.15);
  for (let k = 0; k <= 16; k++) {
    const t = k / 16, sw = Math.sin(p.ph + t * 2.4) * p.sway * t;
    const x = bx - t * 5 - t * t * 9 + sw, y = by + t * 12 - t * t * 5 + sw * 0.3;
    const r = 1.8 + Math.sin(Math.min(1, t * 1.1) * Math.PI) * 3.2;
    fig.ellipse(x, y, r, r * 0.9, t > 0.8 ? furB : furA);
  }
}
function leg(fig, hip, foot, near) {
  const k = knee(hip, foot, 10.5, 10.5);
  const body = near ? RED[2] : RED[1], fold = near ? RED[1] : RED[0];
  taper(fig, hip, k, 10, 10, body);
  taper(fig, k, [foot[0], foot[1] - 2], 10, 8, body);
  fig.ellipse(k[0], k[1], 4.6, 4, body);
  fig.ellipse(foot[0] + 0.5, foot[1] - 2.5, 4, 2.4, body);                  // 발목에서 오므린 자락
  fig.line(hip[0] + 1, hip[1] + 2, k[0], k[1], fold);                      // 주름
  fig.line(k[0], k[1] + 1, foot[0] - 1, foot[1] - 2, fold);
  if (near) fig.line(hip[0] - 2, hip[1] + 1, k[0] - 2, k[1] + 1, RED[3]);  // 빛 받는 결
  // 버선 + 조리
  const [fx, fy] = [Math.round(foot[0]), Math.round(foot[1])];
  const tabi = near ? WHITE[2] : WHITE[1];
  fig.rect(fx - 1, fy, 4, 2, tabi);
  fig.set(fx + 3, fy + 1, tabi);
  fig.set(fx + 1, fy, near ? RED[2] : RED[1]);                               // 끈
  fig.line(fx - 1, fy + 2, fx + 3, fy + 2, SOLE);
}
function lower(p) {
  const fig = new Canvas(C, C);
  tail(fig, p);
  const hip = [HIP[0], HIP[1] + p.bob];
  leg(fig, [hip[0] - 1, hip[1]], [BX + p.far[0], ANKLE - p.far[1]], false);
  leg(fig, [hip[0] + 1, hip[1]], [BX + p.near[0], ANKLE - p.near[1]], true);
  return fig;
}

// ── 상체: 머리카락(뒤) → 저고리 → 허리띠 → 머리 → 삿갓 → 귀 → 가면 ──
function upper(fig, p) {
  const o = (x, y) => [x + (p.dx || 0), y + (p.dy || 0)];
  const P = pts => pts.map(([x, y]) => o(x, y));
  const set = (x, y, c) => { const [a, b] = o(x, y); fig.set(a, b, c); };
  const rect = (x, y, w, h, c) => { const [a, b] = o(x, y); fig.rect(a, b, w, h, c); };
  // 등 뒤로 흘러내린 머리
  fig.poly(P([[BX - 3, 18], [BX + 1, 17], [BX + 1, 33], [BX - 2, 35], [BX - 5, 34], [BX - 4, 26]]), HAIR[1]);
  fig.line(...o(BX - 3, 22), ...o(BX - 4, 32), HAIR[2]);
  const hairBack = () => {
    fig.poly(P([[BX - 3, 19], [BX + 0, 19], [BX - 1, 27], [BX - 2, 34], [BX - 5, 35], [BX - 6, 30], [BX - 5, 24]]), HAIR[1]);
    fig.line(...o(BX - 4, 23), ...o(BX - 5, 33), HAIR[2]);
  };
  // 흰 저고리
  fig.poly(P([[BX - 2, 25], [BX + 4, 25], [BX + 7, 30], [BX + 7, 37], [BX - 3, 37], [BX - 3, 29]]), WHITE[2]);
  fig.poly(P([[BX - 3, 29], [BX - 1, 27], [BX - 1, 37], [BX - 3, 37]]), WHITE[1]);  // 등 쪽 그늘
  fig.line(...o(BX + 1, 29), ...o(BX + 2, 35), WHITE[1]);
  hairBack();
  // 붉은 깃 (앞섶)
  fig.line(...o(BX + 2, 25), ...o(BX + 5, 30), RED[2]);
  fig.line(...o(BX + 3, 25), ...o(BX + 5, 28), WHITE[2]);
  // 허리띠와 앞 매듭
  rect(BX - 3, 35, 10, 2, RED[2]);
  rect(BX - 3, 35, 10, 1, RED[3]);
  set(BX + 7, 34, RED[2]); set(BX + 7, 37, RED[2]); set(BX + 8, 35, RED[1]); set(BX + 8, 36, RED[1]);
  // 목
  rect(BX + 1, 23, 2, 2, SKIN[0]);
  // 머리: 머리카락 덩어리 → 얼굴
  fig.ellipse(...o(BX + 2, 20.5), 4, 3.8, HAIR[1]);
  fig.ellipse(...o(BX + 4.2, 21.8), 2.4, 2.7, SKIN[1]);
  rect(BX + 2, 18, 5, 2, HAIR[1]);                 // 앞머리
  set(BX + 6, 20, HAIR[1]);
  set(BX + 2, 21, HAIR[2]);                        // 옆머리 결
  rect(BX + 3, 19, 4, 1, HAIR[1]);
  set(BX + 7, 22, SKIN[1]);                        // 코끝
  set(BX + 6, 24, SKIN[0]);                        // 턱 그늘
  const look = p.look || 0;
  if (p.hurt) {                                    // 찡그림 (> 눈, 벌린 입)
    set(BX + 4, 20 + look, HAIR[0]); set(BX + 5, 21 + look, HAIR[0]); set(BX + 4, 22 + look, HAIR[0]);
    set(BX + 6, 23, RED[1]);
  } else {
    set(BX + 4, 21 + look, HAIR[0]); set(BX + 5, 21 + look, EYE);   // 가늘게 겨눈 붉은 눈
    set(BX + 4, 20 + look, HAIR[0]);
    set(BX + 5, 23, SKIN[0]);
  }
  set(BX + 3, 22, SKIN[2]);                        // 볼 하이라이트
  // 삿갓: 넓고 납작한 원뿔, 왼쪽 위에서 빛
  const peak = [BX + 2.5, 10.5];
  fig.poly(P([[BX - 9, 18.5], [peak[0] - 0.5, peak[1]], [peak[0] + 0.5, peak[1]], [BX + 14, 18.5]]), STRAW[2]);
  fig.poly(P([[BX - 9, 18.5], [peak[0] - 0.5, peak[1]], [BX - 1, 18.5]]), STRAW[3]);
  for (const ex of [BX - 5, BX + 1, BX + 7, BX + 11]) fig.line(...o(peak[0], peak[1] + 1), ...o(ex, 18), STRAW[1]);
  fig.line(...o(BX - 9, 18), ...o(BX + 14, 18), STRAW[1]);
  fig.line(...o(BX - 8, 19), ...o(BX + 13, 19), STRAW[0]);   // 챙 밑면
  set(BX + 5, 20, SKIN[0]); set(BX + 6, 21, SKIN[0]);        // 챙 그늘이 얼굴에
  // 삿갓을 뚫고 나온 여우 귀 (먼 귀 → 가까운 귀)
  fig.poly(P([[BX - 2, 13], [BX + 0, 6], [BX + 3, 13]]), FOX[1]);
  fig.poly(P([[BX + 2.5, 13], [BX + 5, 5], [BX + 8.5, 13]]), FOX[2]);
  fig.poly(P([[BX + 4, 12.5], [BX + 5.2, 8], [BX + 7, 12.5]]), FOX[3]);     // 귓속
  fig.poly(P([[BX - 0.5, 12.5], [BX + 0.3, 9], [BX + 2, 12.5]]), FOX[2]);
  for (const [x, y] of [[BX + 5, 5], [BX + 5, 6], [BX + 4, 7], [BX + 6, 7], [BX + 0, 6], [BX + 0, 7]]) set(x, y, '#3a1a12');  // 귀 끝 짙은 털
  // 뒤통수에 비스듬히 쓴 여우 가면 (챙 위로 겹침)
  fig.ellipse(...o(BX - 4, 17.5), 2.3, 3.1, WHITE[2]);
  set(BX - 6, 14, WHITE[2]); set(BX - 2, 14, WHITE[2]);       // 가면 귀
  set(BX - 6, 15, WHITE[1]);
  set(BX - 5, 16, RED[2]); set(BX - 3, 16, RED[2]);           // 붉은 눈매
  set(BX - 5, 17, OUT); set(BX - 3, 17, OUT);
  set(BX - 4, 19, RED[2]);                                     // 입
  set(BX - 6, 18, WHITE[1]); set(BX - 6, 19, WHITE[1]);
}

// ── 총 층: 먼 팔·소매 → 총 → 가까운 팔·소매 → 손. a: 총열 각도(라디안, +는 아래), kick: 반동으로 밀린 거리 ──
function rifle(fig, fx, p) {
  const a = p.a, ux = Math.cos(a), uy = Math.sin(a), nx = -uy, ny = ux;
  const S = [SH[0] - ux * (p.kick || 0), SH[1] - uy * (p.kick || 0)];
  const Q = (s, n) => [S[0] + ux * s + nx * n, S[1] + uy * s + ny * n];
  const down = (q, d) => [q[0], q[1] + d];
  // 먼 팔: 어깨 → 앞 손잡이, 넓은 소매가 아래로 늘어진다
  const farHand = Q(13, 2.5);
  fig.poly([Q(1, 0), Q(10, 2), down(Q(10, 2), 5), down(Q(3, 1), 7)], WHITE[1]);
  bar(fig, down(Q(10, 2), 1), down(Q(10, 2), 5), 1, RED[1]);
  bar(fig, Q(8, 2), farHand, 2, WHITE[1]);
  fig.rect(Math.round(farHand[0]), Math.round(farHand[1]) - 1, 2, 2, SKIN[0]);
  // 저격총
  taper(fig, Q(-5, 1.5), Q(2, 1), 4, 3, GUN[1]);           // 개머리판
  bar(fig, Q(-5, 0.5), Q(-5, 2.5), 1, GUN[0]);
  bar(fig, Q(-4, 0), Q(2, 0), 1, GUN[2]);
  bar(fig, Q(2, 0.5), Q(14, 0.5), 2, GUN[1]);               // 몸통
  bar(fig, Q(2, 0), Q(14, 0), 1, GUN[2]);
  bar(fig, Q(6, 1.5), Q(5, 4.5), 2, GUN[1]);                // 손잡이
  bar(fig, Q(10, 1.5), Q(10.5, 4), 2, GUN[0]);              // 탄창
  bar(fig, Q(4, -2), Q(11, -2), 2, GUN[0]);                 // 조준경
  bar(fig, Q(5, -2.5), Q(10, -2.5), 1, GUN[2]);
  fig.set(...Q(11, -2).map(Math.round), GUN[3]);
  fig.set(...Q(6, -1).map(Math.round), GUN[0]); fig.set(...Q(9, -1).map(Math.round), GUN[0]);
  bar(fig, Q(14, 0), Q(29, 0), 1, GUN[1]);                  // 총열
  bar(fig, Q(29, 0), Q(31, 0), 2, GUN[0]);                  // 소염기
  // 가까운 팔: 어깨 → 팔꿈치 → 방아쇠 손, 소매 끝에 붉은 단
  const elbow = Q(1.5, 4), hand = Q(5.5, 2);
  fig.poly([Q(-3, -1), Q(4.5, 1.5), down(Q(4.5, 1.5), 6), down(Q(-1, 2), 8), Q(-3.5, 3)], WHITE[2]);
  fig.poly([down(Q(-1, 2), 5), down(Q(4.5, 1.5), 4), down(Q(4.5, 1.5), 6), down(Q(-1, 2), 8)], WHITE[1]);
  bar(fig, down(Q(4.5, 1.5), 1), down(Q(4.5, 1.5), 6), 1, RED[2]);
  bar(fig, elbow, hand, 2, WHITE[2]);
  fig.rect(Math.round(hand[0]), Math.round(hand[1]) - 1, 2, 2, SKIN[1]);
  // 사격 섬광
  if (p.flash && fx) {
    const m = Q(33, 0);
    fx.ellipse(m[0], m[1], 2.2, 1.6, '#fff6c8');
    fx.line(m[0], m[1], m[0] + ux * 5, m[1] + uy * 5, '#ffd060');
    fx.set(Math.round(m[0] + nx * 2.5 + ux), Math.round(m[1] + ny * 2.5 + uy), '#ffb040');
    fx.set(Math.round(m[0] - nx * 2.5 + ux), Math.round(m[1] - ny * 2.5 + uy), '#ffb040');
  }
  return Q(31, 0);  // 총구
}

const RIM = { outline: OUT, rim: '#a8d4f0', rimAmount: 0.22 };
function finished(drawFn) {
  const fig = new Canvas(C, C), fx = new Canvas(C, C);
  const ret = drawFn(fig, fx);
  const out = new Canvas(C, C);
  out.draw(finish(fig, RIM));
  out.draw(fx);
  out.ret = ret;
  return out;
}

// ── 동작 정의 ──
const lowerSets = {
  idle: [0, 1, 2, 3, 4, 5].map(i => ({ bob: 0, ph: i / 6 * TAU, sway: 1.1, near: [3, 0], far: [-3, 0] })),
  // 달리기: 디딤 → 지나감 → 체공, 두 발 번갈아. 허리 높이(bob)는 RUN_UPPER_BOB 와 같게
  run: [
    { bob: 0, near: [6, 0], far: [-6, 3] },
    { bob: -1, near: [1, 0], far: [-2, 6] },
    { bob: -2, near: [-4, 2], far: [4, 4] },
    { bob: 0, near: [-6, 3], far: [6, 0] },
    { bob: -1, near: [-2, 6], far: [1, 0] },
    { bob: -2, near: [4, 4], far: [-4, 2] },
  ].map((f, i) => ({ ...f, ph: i / 6 * TAU, sway: 2.2 })),
  jump: [{ bob: -1, near: [4, 5], far: [-4, 2], ph: 0, sway: 2.5 }, { bob: -2, near: [3, 8], far: [-2, 6], ph: 1, sway: 3 }],
  fall: [{ bob: 0, near: [3, 2], far: [-3, 1], ph: 2, sway: -2.5 }, { bob: 0, near: [2, 1], far: [-4, 2], ph: 3, sway: -3 }],
};
const RUN_BOB = lowerSets.run.map(f => f.bob);

const BANDS = { '': 0, _high: -22, _low: 30 };            // 그림의 총열 각도 (도, 화면 아래가 +) = AIM_ART_DEG 와 반대 부호
const LOOK = { '': 0, _high: -1, _low: 1 };
const SHOOT = [{ kick: 2, flash: true, dx: -1, lift: -2 }, { kick: 2, flash: false, dx: -1, lift: -4 }, { kick: 1, flash: false, dx: 0, lift: -1 }];

function strip(frames) {
  const n = frames.length, W = C * UP * n, H = C * UP, d = new Uint8ClampedArray(W * H * 4);
  frames.forEach((f, k) => {
    for (let y = 0; y < C; y++) for (let x = 0; x < C; x++) {
      const c = f.get(x, y); if (!c[3]) continue;
      for (let j = 0; j < UP; j++) for (let i = 0; i < UP; i++) d.set(c, ((y * UP + j) * W + (k * C + x) * UP + i) * 4);
    }
  });
  return { w: W, h: H, d };
}

function build() {
  const sets = { lower: {}, upper: {}, gun: {} }, muzzle = {};
  for (const name in lowerSets) sets.lower[name] = lowerSets[name].map(p => finished(f => f.draw(lower(p))));
  for (const suf in BANDS) {
    const a = BANDS[suf] * Math.PI / 180;
    sets.upper['aim' + suf] = [finished(f => upper(f, { look: LOOK[suf] }))];
    sets.gun['aim' + suf] = [finished((f, fx) => rifle(f, fx, { a }))];
    muzzle[suf] = sets.gun['aim' + suf][0].ret;
    sets.upper['shoot' + suf] = SHOOT.map(s => finished(f => upper(f, { look: LOOK[suf], dx: s.dx })));
    sets.gun['shoot' + suf] = SHOOT.map(s => finished((f, fx) => rifle(f, fx, { a: a + s.lift * Math.PI / 180, kick: s.kick, flash: s.flash })));
  }
  // 피격: 찡그린 얼굴, 총을 떨군 팔까지 상체 그림 하나에
  const hurtA = 25 * Math.PI / 180;
  sets.upper.hurt = [finished((f, fx) => { upper(f, { hurt: true }); return rifle(f, null, { a: hurtA, kick: 1 }); })];
  muzzle.hurt = sets.upper.hurt[0].ret;
  return { sets, muzzle };
}

function writeSets(dir, sets) {
  const put = (sub, name, frames) => {
    const p = path.join(dir, sub, name + '.png');
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, encode(strip(frames)));
  };
  for (const n in sets.lower) put('', n, sets.lower[n]);
  for (const n in sets.upper) put('upper', n, sets.upper[n]);
  for (const n in sets.gun) put('upper/gun', n, sets.gun[n]);
}

// 미리보기: 세 층을 겹친 모습 (총은 그림 각도 그대로, 코드의 추가 회전 없음)
function preview(file, sets) {
  const compose = (lo, up, gun, bob) => {
    const c = new Canvas(C, C);
    c.draw(lo); c.draw(up, 0, bob); if (gun) c.draw(gun, 0, bob);
    return c;
  };
  const rows = [
    sets.lower.idle.map(l => compose(l, sets.upper.aim[0], sets.gun.aim[0], 0)),
    sets.lower.run.map((l, i) => compose(l, sets.upper.aim[0], sets.gun.aim[0], RUN_BOB[i])),
    [compose(sets.lower.idle[0], sets.upper.aim_high[0], sets.gun.aim_high[0], 0), compose(sets.lower.idle[0], sets.upper.aim[0], sets.gun.aim[0], 0),
      compose(sets.lower.idle[0], sets.upper.aim_low[0], sets.gun.aim_low[0], 0), compose(sets.lower.idle[0], sets.upper.hurt[0], null, 0)],
    sets.upper.shoot.map((u, i) => compose(sets.lower.idle[0], u, sets.gun.shoot[i], 0))
      .concat(sets.lower.jump.map(l => compose(l, sets.upper.aim[0], sets.gun.aim[0], 0)), sets.lower.fall.map(l => compose(l, sets.upper.aim_low[0], sets.gun.aim_low[0], 0))),
  ];
  const S = 5, gap = 6, cols = Math.max(...rows.map(r => r.length));
  const W = cols * (C * S + gap) + gap, H = rows.length * (C * S + gap) + gap;
  const pv = new Canvas(W, H);
  pv.rect(0, 0, W, H, '#0d1230');
  rows.forEach((r, j) => r.forEach((f, i) => {
    const ox = gap + i * (C * S + gap), oy = gap + j * (C * S + gap);
    pv.rect(ox, oy + 58 * S, C * S, 1, '#3b4179');
    for (let y = 0; y < C; y++) for (let x = 0; x < C; x++) { const c = f.get(x, y); if (c[3] > 0) pv.rect(ox + x * S, oy + y * S, S, S, c); }
  }));
  fs.writeFileSync(file, encode(pv));
}

module.exports = { C, BX, HIP, SH, ANKLE, OUT, WHITE, RED, FOX, STRAW, HAIR, SKIN, GUN, SOLE, EYE, lower, upper, rifle, lowerSets, build };
if (require.main !== module) return;

const [, , outDir, previewFile] = process.argv;
const { sets, muzzle } = build();
if (outDir && outDir !== '-') writeSets(outDir, sets);
if (previewFile) preview(previewFile, sets);
// 게임 쪽 수치 (그림 px → Visual 단위 ×6, 플레이어 기준 월드 px)
const off = [(32 - BX) * UP, (15 - (ANKLE + 3 - 32)) * UP];
const world = q => [+(off[0] / UP + q[0] - 32).toFixed(1), +(off[1] / UP + q[1] - 32).toFixed(1)];
console.log('sprite_offset', off, ' upper_pivot', [(HIP[0] - 32) * UP, (HIP[1] - 32) * UP], ' gun_pivot', [(SH[0] - 32) * UP, (SH[1] - 32) * UP]);
console.log('RUN_UPPER_BOB', RUN_BOB.map(b => b * UP));
console.log('muzzle', JSON.stringify({ level: world(muzzle['']), _high: world(muzzle._high), _low: world(muzzle._low), hurt: world(muzzle.hurt) }));
