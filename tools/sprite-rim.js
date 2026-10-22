// 스프라이트 실루엣에 얇은 달빛 테두리(림 라이트)를 넣는다: 바깥과 맞닿은 어두운 점(머리카락·옷 그늘)만 달빛 색 쪽으로 밝힌다.
// 검은 외곽선 없이도 밤 배경에서 실루엣이 읽히게 (이나리식). 발바닥 쪽(아래 이웃만 빈 점)은 건드리지 않는다.
// usage: node tools/sprite-rim.js <in.png> <out.png> [rim=#8c90d8] [amount=0.45] [dark=90]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , input, out, rimArg = '#8c90d8', amountArg = 0.45, darkArg = 90] = process.argv;
const im = decode(input), W = im.w, H = im.h, d = im.d;
const rim = [1, 3, 5].map(i => parseInt(rimArg.slice(i, i + 2), 16)), amt = +amountArg, DARK = +darkArg;
const on = (x, y) => x >= 0 && y >= 0 && x < W && y < H && d[(y * W + x) * 4 + 3] > 0;
const edits = [];
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  if (!on(x, y)) continue;
  const open = !on(x, y - 1) || !on(x - 1, y) || !on(x + 1, y);  // 위·옆이 비었을 때만 (아래만 빈 발바닥 제외)
  if (!open) continue;
  const o = (y * W + x) * 4, lum = 0.3 * d[o] + 0.59 * d[o + 1] + 0.11 * d[o + 2];
  if (lum < DARK) edits.push(o);
}
for (const o of edits) for (let k = 0; k < 3; k++) d[o + k] = Math.round(d[o + k] * (1 - amt) + rim[k] * amt);
fs.writeFileSync(out, encode({ w: W, h: H, d }));
console.log('rim pixels', edits.length);
