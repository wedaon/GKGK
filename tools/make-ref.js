// Makes small reference images of the current fox pose for pixel-art AI tools (upload as reference / init image):
// the clean level-aim pose, area-shrunk to fit a square canvas with a 2px margin, hard alpha, limited palette.
// usage: node tools/make-ref.js <raw pose png> <out png> <size> [colors=24]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , input, out, sizeArg, colorsArg = 24] = process.argv;
const img = decode(input), N = +sizeArg, K = +colorsArg;
const s = (N - 4) / Math.max(img.w, img.h), ox = (N - img.w * s) / 2, oy = N - 2 - img.h * s; // feet on the bottom margin
const px = [], on = new Uint8Array(N * N), rgb = new Float32Array(N * N * 3);
for (let Y = 0; Y < N; Y++) for (let X = 0; X < N; X++) {
  const x0 = (X - ox) / s, x1 = (X + 1 - ox) / s, y0 = (Y - oy) / s, y1 = (Y + 1 - oy) / s;
  let r = 0, g = 0, b = 0, a = 0, area = 0;
  for (let y = Math.floor(y0); y < Math.ceil(y1); y++) for (let x = Math.floor(x0); x < Math.ceil(x1); x++) {
    const w = (Math.min(x + 1, x1) - Math.max(x, x0)) * (Math.min(y + 1, y1) - Math.max(y, y0));
    area += w;
    if (x < 0 || y < 0 || x >= img.w || y >= img.h) continue;
    const o = (y * img.w + x) * 4, al = img.d[o + 3] / 255 * w;
    r += img.d[o] * al; g += img.d[o + 1] * al; b += img.d[o + 2] * al; a += al;
  }
  if (a / area < 0.45) continue;
  const i = Y * N + X;
  on[i] = 1; rgb[i * 3] = r / a; rgb[i * 3 + 1] = g / a; rgb[i * 3 + 2] = b / a; px.push(i);
}
// palette: k-means started along luminance
const lum = (i) => 0.3 * rgb[i * 3] + 0.59 * rgb[i * 3 + 1] + 0.11 * rgb[i * 3 + 2];
const sorted = px.slice().sort((p, q) => lum(p) - lum(q));
let pal = [...Array(K).keys()].map((k) => { const i = sorted[Math.floor((k + 0.5) / K * sorted.length)]; return [rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]]; });
const near = (i) => { let best = 0, bd = Infinity; pal.forEach((c, k) => { const d = 2 * (rgb[i * 3] - c[0]) ** 2 + 4 * (rgb[i * 3 + 1] - c[1]) ** 2 + 3 * (rgb[i * 3 + 2] - c[2]) ** 2; if (d < bd) { bd = d; best = k; } }); return best; };
for (let it = 0; it < 12; it++) {
  const sum = pal.map(() => [0, 0, 0, 0]);
  for (const i of px) { const k = near(i); sum[k][0] += rgb[i * 3]; sum[k][1] += rgb[i * 3 + 1]; sum[k][2] += rgb[i * 3 + 2]; sum[k][3]++; }
  pal = sum.map((t, k) => (t[3] ? [t[0] / t[3], t[1] / t[3], t[2] / t[3]] : pal[k]));
}
const d = new Uint8ClampedArray(N * N * 4);
for (const i of px) { const c = pal[near(i)]; d[i * 4] = c[0]; d[i * 4 + 1] = c[1]; d[i * 4 + 2] = c[2]; d[i * 4 + 3] = 255; }
fs.writeFileSync(out, encode({ w: N, h: N, d }));
console.log(out, `${N}x${N}`, `scale ${s.toFixed(3)}`);
