// 수평 조준 그림 한 장으로 위·아래 조준 그림을 만든다: 허리띠 위 상체(머리·팔·총)만 허리를 축으로 돌리고,
// 하카마·다리·꼬리는 그대로 둔다 (지금 주인공이 상체를 젖혀 조준하는 것과 같은 원리).
//   허리: 빨간 하카마가 몸통 가운데 줄의 40% 넘게 처음 나오는 줄 (돌리는 축은 그보다 8줄 위)
//   꼬리: 가장 왼쪽 점에서 시작해 주황·흰 털색으로 이어진 덩어리 (돌리지 않음)
// 각도(도, 화면 기준 시계 방향 +)마다 <출력 폴더>/<이름>.png 를 쓰고, 총구 칸 좌표를 돌려 출력한다.
// usage: node tools/bend-aim.js <aim.png> <출력 폴더> <총구x,총구y> <이름:각도,...>
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const [, , input, outDir, muzzleArg, listArg] = process.argv;
const im = decode(input), W = im.w, H = im.h, d = im.d;
const [mx, my] = muzzleArg.split(',').map(Number);
const A = (x, y) => d[(y * W + x) * 4 + 3];
const C = (x, y) => [d[(y * W + x) * 4], d[(y * W + x) * 4 + 1], d[(y * W + x) * 4 + 2]];
// 몸통 가운데: 맨 아래 발 사이 가운데 x (칸 가운데에 맞춰 둠)
const cx = W / 2;
const isRed = ([r, g, b]) => r > 140 && g < 90 && b < 90;
let waist = -1;
for (let y = 0; y < H && waist < 0; y++) {
  let red = 0, op = 0;
  for (let x = Math.round(cx - 12); x <= cx + 12; x++) if (A(x, y) > 128) { op++; if (isRed(C(x, y))) red++; }
  if (op > 6 && red / op > 0.4) waist = y;
}
// 꼬리 덩어리
const isFur = ([r, g, b]) => (r > 190 && g > 80 && b < 120) || (r > 200 && g > 190 && b > 170);
const tail = new Uint8Array(W * H);
let sx = W, sy = 0;
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (A(x, y) > 128 && x < sx) { sx = x; sy = y; }
const stack = [[sx, sy]];
while (stack.length) {
  const [x, y] = stack.pop();
  if (x < 0 || y < 0 || x >= W || y >= H || tail[y * W + x] || A(x, y) < 40) continue;
  if (A(x, y) > 128 && !isFur(C(x, y))) continue;
  if (x > cx - 6) continue;  // 몸통까지 번지지 않게
  tail[y * W + x] = 1;
  stack.push([x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]);
}
const upper = (x, y) => y < waist + 2 && !tail[y * W + x];
const pivot = [cx, waist - 8];  // 축은 허리띠보다 조금 위(가슴) — 덜 꺾이고 총구가 몸 쪽으로 덜 말려 들어온다
fs.mkdirSync(outDir, { recursive: true });
const muzzles = {};
for (const item of listArg.split(',')) {
  const [name, degArg] = item.split(':'), deg = +degArg, rad = deg * Math.PI / 180, cs = Math.cos(rad), sn = Math.sin(rad);
  const out = new Uint8ClampedArray(W * H * 4);
  // 아래층: 상체가 아닌 점 그대로
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (!upper(x, y) && A(x, y)) out.set(d.subarray((y * W + x) * 4, (y * W + x) * 4 + 4), (y * W + x) * 4);
  // 위층: 상체를 돌려 덮는다 (역방향으로 원본 위치를 찾아 이중 선형 보간, 미리 곱한 알파)
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const dx = x + 0.5 - pivot[0], dy = y + 0.5 - pivot[1];
    const ux = pivot[0] + dx * cs + dy * sn - 0.5, uy = pivot[1] - dx * sn + dy * cs - 0.5;
    const x0 = Math.floor(ux), y0 = Math.floor(uy), fx = ux - x0, fy = uy - y0;
    let r = 0, g = 0, b = 0, a = 0;
    for (const [px, py, w] of [[x0, y0, (1 - fx) * (1 - fy)], [x0 + 1, y0, fx * (1 - fy)], [x0, y0 + 1, (1 - fx) * fy], [x0 + 1, y0 + 1, fx * fy]]) {
      if (px < 0 || py < 0 || px >= W || py >= H || !upper(px, py)) continue;
      const o = (py * W + px) * 4, al = d[o + 3] / 255 * w;
      r += d[o] * al; g += d[o + 1] * al; b += d[o + 2] * al; a += al;
    }
    if (a < 0.02) continue;
    const o = (y * W + x) * 4, base = out[o + 3] / 255, na = a + base * (1 - a);
    out[o] = (r + out[o] * base * (1 - a)) / na; out[o + 1] = (g + out[o + 1] * base * (1 - a)) / na; out[o + 2] = (b + out[o + 2] * base * (1 - a)) / na; out[o + 3] = na * 255;
  }
  fs.writeFileSync(path.join(outDir, name + '.png'), encode({ w: W, h: H, d: out }));
  const ddx = mx + 0.5 - pivot[0], ddy = my + 0.5 - pivot[1];
  muzzles[name] = [+(pivot[0] + ddx * cs - ddy * sn - 0.5).toFixed(1), +(pivot[1] + ddx * sn + ddy * cs - 0.5).toFixed(1)];
}
console.log(JSON.stringify({ waist, pivot, tailPixels: tail.reduce((s, v) => s + v, 0), muzzles }));
