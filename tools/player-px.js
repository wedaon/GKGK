// 여우 저격수 픽셀 시안 (INARI · Katana ZERO 같은 작고 또렷한 고속 액션 픽셀 느낌).
// 지금 캐릭터 요소: 삿갓 + 여우 귀, 옆머리에 여우 가면, 긴 검은 머리, 흰 저고리(무녀복), 붉은 하카마, 주황 여우 꼬리, 긴 저격총.
// 속도감용으로 목에 붉은 끈을 달아 뒤로 흩날리게 했다.
// usage: node tools/player-px.js <미리보기.png>
'use strict';
const fs = require('fs');
const { Canvas, finish } = require('./pxkit.js');
const { encode } = require('./png.js');

const TAU = Math.PI * 2;
const C = 40, G = 39;
const RED = ['#4a0c18', '#8e1a2c', '#c8303c', '#ee5a5a'];
const WHITE = ['#6a7094', '#b4bad4', '#eef0fa'];
const HAIR = ['#0c0912', '#1c1626', '#342c48'];
const SKIN = ['#b07868', '#eec0a8', '#ffe2d2'];
const FOX = ['#6a280e', '#c0561c', '#ee8a3a', '#ffc678'];
const STRAW = ['#5a3c1c', '#96703a', '#cca45a', '#ead08a'];
const GUN = ['#101016', '#24262e', '#40444f', '#7e8698'];
const SCARF = ['#a01828', '#e8343c', '#ff7a70'];

function draw(fig, fx, p) {
  const by = p.by;
  // 붉은 끈: 목 뒤에서 뒤로 흩날림
  for (let k = 0; k < p.scarf; k++) {
    const x = 14 - k, y = 16 + by + Math.round(Math.sin(p.ph * 2 + k * 0.7) * (k / 4)) + Math.floor(k / 5);
    fig.set(x, y, SCARF[k < 3 ? 1 : 0]);
    if (k % 3 === 0) fig.set(x, y + 1, SCARF[0]);
  }
  // 꼬리: 엉덩이에서 뒤·위로 휘고 끝이 희다
  for (let k = 0; k < 11; k++) {
    const t = k / 10;
    const x = 13 - k * 0.9 + Math.sin(p.ph + t * 2) * p.tailSway, y = 26 + by - t * 7 + t * t * 4;
    const r = 3.2 - Math.abs(t - 0.5) * 2.4;
    fig.ellipse(x, y, r, r * 0.9, t > 0.8 ? WHITE[2] : FOX[t < 0.25 ? 1 : 2]);
  }
  // 다리 (하카마 자락 안의 다리): 먼 다리 → 가까운 다리
  const leg = (hx, fx2, col, sole) => {
    fig.poly([[hx - 2, 25 + by], [hx + 3, 25 + by], [fx2 + 4, G - 2], [fx2 - 4, G - 2]], col);
    fig.rect(fx2 - 1, G - 1, 3, 2, sole);
  };
  leg(16, 16 + p.farFoot, RED[1], HAIR[1]);
  leg(19, 19 + p.nearFoot, RED[2], HAIR[1]);
  for (const [fxp, c] of [[16 + p.farFoot, RED[0]], [19 + p.nearFoot, RED[1]]]) fig.line(fxp - 4, G - 2, fxp + 4, G - 2, c);  // 자락 끝단
  fig.line(19 + p.nearFoot - 1, 28 + by, 19 + p.nearFoot, G - 3, RED[1]);  // 주름
  fig.rect(14, 24 + by, 9, 3, RED[2]);
  fig.rect(14, 24 + by, 9, 1, RED[3]);
  fig.rect(14, 23 + by, 9, 1, RED[0]);  // 허리끈
  // 몸통: 흰 저고리, 넓은 소매
  fig.poly([[14, 15 + by], [21, 15 + by], [22, 23 + by], [13, 23 + by]], WHITE[2]);
  fig.line(15, 15 + by, 15, 23 + by, WHITE[1]);
  fig.line(18, 15 + by, 20, 19 + by, RED[2]);  // 깃 (붉은 동정)
  // 긴 머리 (등 뒤로)
  fig.poly([[12, 9 + by], [15, 8 + by], [15, 22 + by], [12, 20 + by]], HAIR[1]);
  fig.line(12, 12 + by, 12, 19 + by, HAIR[2]);
  // 머리·얼굴
  fig.ellipse(17.5, 11.5 + by, 3.6, 3.4, SKIN[1]);
  fig.rect(15, 8 + by, 6, 2, HAIR[1]);  // 앞머리
  fig.rect(15, 10 + by, 2, 3, HAIR[1]);  // 옆머리
  fig.rect(19, 11 + by, 2, 1, HAIR[0]);  // 눈 (가늘게 겨눔)
  fig.set(20, 11 + by, '#d82a30');
  fig.set(20, 14 + by, SKIN[0]);
  fig.set(18, 13 + by, SKIN[2]);
  // 머리 뒤의 여우 가면 (삿갓 아래 뒤통수에 비스듬히)
  fig.rect(11, 9 + by, 3, 3, WHITE[2]);
  fig.set(11, 10 + by, '#d82a30');
  fig.set(12, 8 + by, FOX[2]);
  // 여우 귀 + 삿갓 (넓고 납작한 원뿔)
  fig.poly([[13, 6 + by], [14, 2 + by], [16, 6 + by]], FOX[2]);
  fig.poly([[18, 6 + by], [20, 2 + by], [21, 6 + by]], FOX[2]);
  fig.set(14, 4 + by, FOX[3]); fig.set(20, 4 + by, FOX[3]);
  fig.poly([[9, 9 + by], [25, 9 + by], [19, 5 + by], [15, 5 + by]], STRAW[2]);
  fig.line(10, 9 + by, 24, 9 + by, STRAW[1]);
  fig.line(15, 5 + by, 19, 5 + by, STRAW[3]);
  fig.line(12, 8 + by, 22, 8 + by, STRAW[3]);
  // 팔과 저격총 (조준 높이 aim: 0 수평, 음수 위)
  const a = p.aim, ux = Math.cos(a), uy = Math.sin(a);
  const sx = 18, sy = 17 + by;  // 어깨·개머리판
  const gx = sx - 3 * ux, gy = sy - 3 * uy;
  fig.line(gx, gy, gx + ux * 10, gy + uy * 10, GUN[1], 2);  // 총몸
  fig.line(gx + ux * 10, gy + uy * 10, gx + ux * 22, gy + uy * 22, GUN[1]);  // 가는 총열
  fig.line(gx + ux * 2, gy + uy * 2 - 1, gx + ux * 10, gy + uy * 10 - 1, GUN[2]);
  fig.line(gx + ux * 22, gy + uy * 22, gx + ux * 24, gy + uy * 24, GUN[0], 2);  // 총구
  fig.rect(Math.round(gx + ux * 8 - 1), Math.round(gy + uy * 8 - 3), 5, 2, GUN[2]);  // 조준경
  fig.set(Math.round(gx + ux * 12), Math.round(gy + uy * 8 - 3), GUN[3]);
  fig.line(gx, gy + 1, gx - 2 * ux, gy + 3, GUN[1], 2);  // 개머리판
  fig.line(sx, sy + 1, gx + ux * 8, gy + uy * 8 + 2, WHITE[1], 2);  // 앞팔 소매
  fig.rect(Math.round(gx + ux * 8), Math.round(gy + uy * 8 + 1), 2, 2, SKIN[1]);  // 손
  // 사격 섬광
  if (p.flash) {
    const mx = gx + ux * 26, my = gy + uy * 26;
    fx.ellipse(mx, my, 3, 2, '#fff4c0');
    fx.line(mx, my, mx + 6 * ux, my + 6 * uy, '#ffd060');
    fx.set(Math.round(mx + 2), Math.round(my - 3), '#ffb040');
    fx.set(Math.round(mx + 2), Math.round(my + 3), '#ffb040');
  }
}

function frame(p) {
  const fig = new Canvas(C, C), fx = new Canvas(C, C);
  draw(fig, fx, p);
  const out = new Canvas(C, C);
  out.draw(finish(fig, { rim: '#ff9a8a', rimAmount: 0.25 }));
  out.draw(fx);
  return out;
}

const base = { by: 0, ph: 0, farFoot: -2, nearFoot: 2, aim: 0, flash: false, scarf: 8, tailSway: 0.6 };
const rows = [];
rows.push([0, 1, 2, 3].map(i => frame({ ...base, ph: i / 4 * TAU, by: i === 1 || i === 2 ? 1 : 0, scarf: 7 })));                 // 대기
rows.push([0, 1, 2, 3, 4, 5].map(i => {                                                                                        // 달리기
  const s = Math.sin(i / 6 * TAU);
  return frame({ ...base, ph: i / 6 * TAU, by: Math.abs(s) > 0.6 ? -1 : 0, farFoot: Math.round(-s * 5), nearFoot: Math.round(s * 5), scarf: 12, tailSway: 1.4 });
}));
rows.push([-0.5, 0, 0.45].map(a => frame({ ...base, aim: a })).concat([frame({ ...base, flash: true, by: 0 }), frame({ ...base, aim: -0.12, by: -1 })]));  // 조준 위/수평/아래 + 사격·반동
rows.push([frame({ ...base, by: -2, farFoot: -3, nearFoot: 3, scarf: 11, tailSway: 1.6 }), frame({ ...base, by: -1, farFoot: 2, nearFoot: -1, aim: 0.6, scarf: 12 })]);  // 점프·낙하

const S = 6, gap = 8;
const W = Math.max(...rows.map(r => r.length)) * (C * S + gap) + gap, H = rows.length * (C * S + gap) + gap;
const pv = new Canvas(W, H);
pv.rect(0, 0, W, H, '#0d1230');
rows.forEach((r, j) => r.forEach((f, i) => {
  const ox = gap + i * (C * S + gap), oy = gap + j * (C * S + gap);
  pv.rect(ox, oy + (C - 1) * S + S, C * S, 2, '#3b4179');
  for (let y = 0; y < C; y++) for (let x = 0; x < C; x++) { const c = f.get(x, y); if (c[3] > 0) pv.rect(ox + x * S, oy + y * S, S, S, c); }
}));
fs.writeFileSync(process.argv[2], encode(pv));
console.log('ok', W + 'x' + H);
