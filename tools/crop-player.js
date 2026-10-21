// Debug: finds the fox sniper in a game screenshot (by the straw-hat / fur colour) and saves a zoomed crop.
// usage: node tools/crop-player.js screenshot.png out.png [zoom=3] [halfWidth=120] [halfHeight=90]
'use strict';
const { decode, encode } = require('./png.js');
const [, , input, out, z = 3, hw = 120, hh = 90, dyArg = 0, dxArg = 0] = process.argv; // dy/dx shift the window from the hat
const img = decode(input), s = +z, HW = +hw, HH = +hh;
let sx = 0, sy = 0, n = 0;
for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) {
  const o = (y * img.w + x) * 4, r = img.d[o], g = img.d[o + 1], b = img.d[o + 2];
  if (r > 150 && r < 235 && g > 95 && g < 175 && b > 25 && b < 115 && r - b > 75) { sx += x; sy += y; n++; }
}
const cx = Math.round(sx / n) + +dxArg, cy = Math.round(sy / n) + +dyArg, W = HW * 2 * s, H = HH * 2 * s, d = new Uint8ClampedArray(W * H * 4);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const px = Math.min(img.w - 1, Math.max(0, cx - HW + ((x / s) | 0))), py = Math.min(img.h - 1, Math.max(0, cy - HH + ((y / s) | 0)));
  const o = (py * img.w + px) * 4, t = (y * W + x) * 4;
  d[t] = img.d[o]; d[t + 1] = img.d[o + 1]; d[t + 2] = img.d[o + 2]; d[t + 3] = 255;
}
require('fs').writeFileSync(out, encode({ w: W, h: H, d }));
console.log(out, `player at ${cx},${cy}`);
