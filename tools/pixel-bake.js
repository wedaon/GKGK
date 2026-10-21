// Step 3 (optional) of the fox-sniper pipeline: re-bakes the smooth strips as real pixel art.
// Every frame is reduced to one fixed grid (1 art pixel = 1 game-world pixel), the silhouette is made
// hard-edged, and all frames share one small palette — so the soft AI-rendered look and the texture
// difference between the upper body and the generated legs disappear.
// usage: node tools/pixel-bake.js [inDir=export/fox/strips] [outDir=export/fox/strips_px] [colors=24] [scale=0.3]
//   scale 0.3 = 1 art pixel per game-world pixel (the size the game shows the smooth strips at); 0.6 = twice as fine
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const inDir = process.argv[2] || 'export/fox/strips', outDir = process.argv[3] || 'export/fox/strips_px';
const COLORS = +(process.argv[4] || 24);
const meta = JSON.parse(fs.readFileSync(path.join(inDir, 'strips.json'), 'utf8'));
const C = meta.cell, S = +(process.argv[5] || 0.3);
const N = Math.ceil(C * S / 2) * 2;                   // new cell (even, so the feet stay on the centre column)
const TX = N / 2 - meta.feet[0] * S, TY = Math.round((meta.feet[1] + 1) * S) - (meta.feet[1] + 1) * S;

// 1) area-average every frame down to the new grid; alpha becomes on/off
function shrink(img, frame) {
  const px = new Float32Array(N * N * 3), on = new Uint8Array(N * N);
  for (let Y = 0; Y < N; Y++) for (let X = 0; X < N; X++) {
    const x0 = (X - TX) / S, x1 = (X + 1 - TX) / S, y0 = (Y - TY) / S, y1 = (Y + 1 - TY) / S;
    let r = 0, g = 0, b = 0, a = 0, area = 0;
    for (let y = Math.floor(y0); y < Math.ceil(y1); y++) for (let x = Math.floor(x0); x < Math.ceil(x1); x++) {
      const w = (Math.min(x + 1, x1) - Math.max(x, x0)) * (Math.min(y + 1, y1) - Math.max(y, y0));
      area += w;
      if (x < 0 || y < 0 || x >= C || y >= C) continue;
      const o = (y * img.w + frame * C + x) * 4, al = img.d[o + 3] / 255 * w;
      r += img.d[o] * al; g += img.d[o + 1] * al; b += img.d[o + 2] * al; a += al;
    }
    if (a / area < 0.5) continue;
    const i = Y * N + X;
    on[i] = 1; px[i * 3] = r / a; px[i * 3 + 1] = g / a; px[i * 3 + 2] = b / a;
  }
  return { px, on };
}
const strips = [];
for (const [group, sub] of [['lower', ''], ['upper', 'upper']]) for (const [name, count] of Object.entries(meta[group])) {
  const img = decode(path.join(inDir, sub, name + '.png'));
  strips.push({ group, sub, name, frames: [...Array(count).keys()].map((k) => shrink(img, k)) });
}

// 2) one palette for everything: k-means over all opaque pixels (deterministic start: spread along luminance)
const samples = [];
for (const s of strips) for (const f of s.frames) for (let i = 0; i < N * N; i++) if (f.on[i]) samples.push([f.px[i * 3], f.px[i * 3 + 1], f.px[i * 3 + 2]]);
const lum = (c) => 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2];
const sorted = samples.slice().sort((p, q) => lum(p) - lum(q));
let palette = [...Array(COLORS).keys()].map((k) => sorted[Math.floor((k + 0.5) / COLORS * sorted.length)].slice());
const dist = (p, q) => 2 * (p[0] - q[0]) ** 2 + 4 * (p[1] - q[1]) ** 2 + 3 * (p[2] - q[2]) ** 2;
const nearest = (c) => { let best = 0, bd = Infinity; for (let k = 0; k < palette.length; k++) { const dd = dist(c, palette[k]); if (dd < bd) { bd = dd; best = k; } } return best; };
for (let iter = 0; iter < 16; iter++) {
  const sum = palette.map(() => [0, 0, 0, 0]);
  for (const c of samples) { const k = nearest(c); sum[k][0] += c[0]; sum[k][1] += c[1]; sum[k][2] += c[2]; sum[k][3]++; }
  // an empty cluster restarts on the sample that fits the palette worst
  palette = sum.map((s, k) => (s[3] ? [s[0] / s[3], s[1] / s[3], s[2] / s[3]] : palette[k]));
}
palette = palette.map((c) => c.map(Math.round));

// 3) write strips at the new cell size
for (const s of strips) {
  const w = N * s.frames.length, d = new Uint8ClampedArray(w * N * 4);
  s.frames.forEach((f, k) => {
    for (let i = 0; i < N * N; i++) {
      if (!f.on[i]) continue;
      const c = palette[nearest([f.px[i * 3], f.px[i * 3 + 1], f.px[i * 3 + 2]])], t = (((i / N) | 0) * w + k * N + (i % N)) * 4;
      d[t] = c[0]; d[t + 1] = c[1]; d[t + 2] = c[2]; d[t + 3] = 255;
    }
  });
  fs.mkdirSync(path.join(outDir, s.sub), { recursive: true });
  fs.writeFileSync(path.join(outDir, s.sub, s.name + '.png'), encode({ w, h: N, d }));
}
const out = { cell: N, feet: [N / 2, Math.round((meta.feet[1] + 1) * S) - 1], hip: [meta.hip[0] * S + TX, meta.hip[1] * S + TY], scale: S, colors: palette.length, lower: meta.lower, upper: meta.upper };
fs.writeFileSync(path.join(outDir, 'strips.json'), JSON.stringify(out, null, 1));
console.log(JSON.stringify(out));
console.log('palette', palette.map((c) => '#' + c.map((v) => v.toString(16).padStart(2, '0')).join('')).join(' '));
