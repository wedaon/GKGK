// Debug: renders poses the way the game shows them on a 1280×720 screen (camera zoom 1.6), then magnifies.
// Top row: the smooth strips (shrunk with filtering, as now). Bottom row: the pixel-baked strips (nearest).
// usage: node tools/compare-bake.js out.png magnify spec [spec...]   spec = lowerAnim:frame:upperAnim:frame:tiltDeg
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , out, magArg, ...specs] = process.argv;
const MAG = +magArg, ZOOM = 1.6, W0 = 150, H0 = 120; // screen-pixel window around the character
const BG = [22, 16, 40];

function render(dir, smooth, spec) {
  const meta = JSON.parse(fs.readFileSync(dir + '/strips.json', 'utf8'));
  const C = meta.cell, [hx, hy] = meta.hip, perScreen = 1 / (0.3 / (meta.scale || 1) * ZOOM); // cell px per screen px (smooth strips are shown at 0.3 of their size)
  const [la, lf, ua, uf, tilt] = spec.split(':');
  const lower = decode(`${dir}/${la}.png`), upper = decode(`${dir}/upper/${ua}.png`);
  const a = -tilt * Math.PI / 180, cos = Math.cos(a), sin = Math.sin(a);
  const sample = (cx, cy) => { // composite colour at a cell position: upper (turned around the hip) over lower
    let col = BG.slice();
    const put = (img, f, x, y) => {
      x = Math.floor(x); y = Math.floor(y);
      if (x < 0 || y < 0 || x >= C || y >= C) return;
      const o = (y * img.w + f * C + x) * 4, al = img.d[o + 3] / 255;
      col = col.map((v, c) => img.d[o + c] * al + v * (1 - al));
    };
    put(lower, +lf, cx, cy);
    const dx = cx - hx, dy = cy - hy;
    put(upper, +uf, hx + dx * cos + dy * sin, hy - dx * sin + dy * cos);
    return col;
  };
  const px = new Float32Array(W0 * H0 * 3), K = smooth ? 4 : 1; // smooth art: 4×4 samples per screen pixel
  for (let y = 0; y < H0; y++) for (let x = 0; x < W0; x++) {
    const acc = [0, 0, 0];
    for (let j = 0; j < K; j++) for (let i = 0; i < K; i++) {
      const sx = x + (i + 0.5) / K - W0 * 0.42, sy = y + (j + 0.5) / K - H0 * 0.86; // feet centre at 42% / 86% of the window
      const c = sample(meta.feet[0] + sx * perScreen, meta.feet[1] + 1 + sy * perScreen);
      acc[0] += c[0]; acc[1] += c[1]; acc[2] += c[2];
    }
    px.set(acc.map((v) => v / (K * K)), (y * W0 + x) * 3);
  }
  return px;
}

const rows = (process.env.ROWS || 'export/fox/strips,export/fox/strips_px').split(',').map((d) => [d, !/_px/.test(d)]);
const W = W0 * MAG * specs.length, H = H0 * MAG * rows.length, d = new Uint8ClampedArray(W * H * 4);
rows.forEach(([dir, smooth], r) => specs.forEach((spec, n) => {
  const px = render(dir, smooth, spec);
  for (let y = 0; y < H0 * MAG; y++) for (let x = 0; x < W0 * MAG; x++) {
    const o = (((y / MAG) | 0) * W0 + ((x / MAG) | 0)) * 3, t = ((r * H0 * MAG + y) * W + n * W0 * MAG + x) * 4;
    d[t] = px[o]; d[t + 1] = px[o + 1]; d[t + 2] = px[o + 2]; d[t + 3] = 255;
  }
}));
fs.writeFileSync(out, encode({ w: W, h: H, d }));
console.log(out, W + 'x' + H);
