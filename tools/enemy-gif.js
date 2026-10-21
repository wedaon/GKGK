// 적 다섯 종의 움직임 미리보기 GIF: 대기 2번 → 이동 2번 → 공격 → 사망, 게임 밤하늘 색 바탕에 4배.
// 다섯 종을 가로로 나란히 (발 맞춤). 애니메이션 속도는 게임과 같게 (대기 8, 이동 10, 공격 14, 사망 10 fps).
// usage: node tools/enemy-gif.js <게임 폴더> <out.gif> [kinds,comma]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode } = require('./png.js');
const { encodeGif } = require('./gif.js');

const [, , game, out, only] = process.argv;
const kinds = (only || 'lantern,gaki,oxhead,tengu,skull').split(',');
const S = 4, gap = 12;
const plan = [['idle', 2, 8], ['walk', 2, 10], ['attack', 1, 14], ['death', 1, 10]];
const strips = kinds.map(k => Object.fromEntries(plan.map(([a]) => [a, decode(path.join(game, 'assets/sprites/enemies', k, a + '.png'))])));
const cells = strips.map(s => s.idle.h);
const W = cells.reduce((w, c) => w + c * S + gap, gap), H = Math.max(...cells) * S + gap * 2;

// 시간 순서 만들기: 모든 종이 같은 동작을 같은 때 하도록, 동작마다 가장 긴 길이에 맞춘다 (짧은 쪽은 마지막 칸 유지)
const timeline = [];
for (const [anim, loops, fps] of plan) {
  const n = Math.max(...strips.map((s, i) => s[anim].w / cells[i]));
  for (let l = 0; l < loops; l++) for (let f = 0; f < n; f++) timeline.push({ anim, f, delay: Math.round(100 / fps) });
  if (anim === 'death') timeline.push({ anim, f: n - 1, delay: 60 });
}

const frames = timeline.map(({ anim, f }) => {
  const d = new Uint8ClampedArray(W * H * 4);
  for (let i = 0; i < W * H; i++) { d[i * 4] = 13; d[i * 4 + 1] = 18; d[i * 4 + 2] = 48; d[i * 4 + 3] = 255; }
  let ox = gap;
  strips.forEach((s, k) => {
    const cell = cells[k], im = s[anim], count = im.w / cell, fi = Math.min(f, count - 1);
    const oy = H - gap - cell * S;
    for (let x = 0; x < cell * S; x++) {  // 바닥 줄
      const t = ((oy + cell * S) * W + ox + x) * 4;
      if (oy + cell * S < H) { d[t] = 59; d[t + 1] = 65; d[t + 2] = 121; }
    }
    for (let y = 0; y < cell; y++) for (let x = 0; x < cell; x++) {
      const o = (y * im.w + fi * cell + x) * 4, a = im.d[o + 3] / 255;
      if (a === 0) continue;
      for (let j = 0; j < S; j++) for (let i = 0; i < S; i++) {
        const t = ((oy + y * S + j) * W + ox + x * S + i) * 4;
        for (let c = 0; c < 3; c++) d[t + c] = im.d[o + c] * a + d[t + c] * (1 - a);
      }
    }
    ox += cell * S + gap;
  });
  return { w: W, h: H, d };
});
fs.writeFileSync(out, encodeGif(frames, timeline.map(t => t.delay)));
console.log(out, W + 'x' + H, frames.length + ' frames');
