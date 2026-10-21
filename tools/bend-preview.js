// Debug: previews the soft joints before they go into the game's shader (same maths as
// game/scripts/visual/upper_bend.gdshader). Top row: rigid layers. Bottom row: with
//   waist  — the upper body bends above the hip instead of hinging on it (what is at / below the hip stays put)
//   sleeve — the cloth under the shoulder is dragged part of the way with the rifle
// usage: node tools/bend-preview.js out.png zoom spec...   spec = lowerAnim:frame:upperAnim:frame:bodyDeg:gunDeg (+ = up)
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , out, zoomArg, ...specs] = process.argv;
const dir = 'export/fox/strips', meta = JSON.parse(fs.readFileSync(dir + '/strips.json', 'utf8'));
const C = meta.cell, hip = meta.hip, zoom = +zoomArg, X0 = 90, Y0 = 150, X1 = 350, Y1 = C - 20;
const WAIST = +(process.env.WAIST || 14), SHARE = +(process.env.SHARE || 0.6);
const smooth = (a, b, v) => { const t = Math.min(1, Math.max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t); };
const rot = ([x, y], a) => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a)]; // screen: + = clockwise
const about = (p, c, a) => { const r = rot([p[0] - c[0], p[1] - c[1]], a); return [c[0] + r[0], c[1] + r[1]]; };
const cache = {};
const strip = (p) => cache[p] || (cache[p] = decode(p));
const pick = (img, f, [x, y]) => {
  x = Math.floor(x); y = Math.floor(y);
  if (x < 0 || y < 0 || x >= C || y >= C) return [0, 0, 0, 0];
  const o = (y * img.w + f * C + x) * 4;
  return [img.d[o], img.d[o + 1], img.d[o + 2], img.d[o + 3] / 255];
};
const cellW = (X1 - X0) * zoom, cellH = (Y1 - Y0) * zoom, W = cellW * specs.length, H = cellH * 2, d = new Uint8ClampedArray(W * H * 4);
specs.forEach((spec, n) => {
  const [la, lf, ua, uf, bodyDeg, gunDeg] = spec.split(':');
  const lower = strip(`${dir}/${la}.png`), upper = strip(`${dir}/upper/${ua}.png`), gun = strip(`${dir}/upper/gun/${ua}.png`);
  const S = meta.gunPivot[(ua.match(/_(high|low)$/) || [''])[0]];
  const body = -bodyDeg * Math.PI / 180, gunA = -gunDeg * Math.PI / 180; // screen angles
  const sleeveW = (p) => { // how much of the rifle's turn the cloth at p takes
    const dx = p[0] - S[0], dy = p[1] - S[1];
    return SHARE * (1 - smooth(8, 52, Math.hypot(dx, dy))) * smooth(-4, 10, dy) * smooth(-22, -6, dx);
  };
  for (let row = 0; row < 2; row++) for (let y = 0; y < cellH; y++) for (let x = 0; x < cellW; x++) {
    const q = [X0 + (x + 0.5) / zoom, Y0 + (y + 0.5) / zoom], t = ((row * cellH + y) * W + n * cellW + x) * 4;
    const bg = ((((x / 8) | 0) + ((y / 8) | 0)) & 1) ? 40 : 70;
    let col = [bg * 0.4, bg, bg * 1.6];
    const put = (c) => { col = col.map((v, k) => c[k] * c[3] + v * (1 - c[3])); };
    put(pick(lower, +lf, q));
    let p;
    if (row === 0) p = about(q, hip, -body);
    else {
      // undo the waist bend: the turn grows from 0 at the hip to the full lean WAIST px above it
      let p1 = q;
      for (let k = 0; k < 5; k++) p1 = about(q, hip, -body * smooth(0, WAIST, hip[1] - p1[1]));
      // undo the sleeve drag
      p = p1;
      for (let k = 0; k < 5; k++) p = about(p1, S, -gunA * sleeveW(p));
    }
    put(pick(upper, +uf, p));
    put(pick(gun, +uf, about(about(q, hip, -body), S, -gunA)));
    if (Math.round(q[1]) === meta.feet[1] && (y % zoom) === 0 || x === 0 || y === 0) col = [255, 255, 0];
    d[t] = col[0]; d[t + 1] = col[1]; d[t + 2] = col[2]; d[t + 3] = 255;
  }
});
fs.writeFileSync(out, encode({ w: W, h: H, d }));
console.log(out, W + 'x' + H);
