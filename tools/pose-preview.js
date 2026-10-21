// Debug: shows the two layers the way the game composes them — a lower frame with an upper frame
// turned around the hip — for a list of "lowerAnim:frame:upperAnim:frame:tiltDeg[:gunDeg]" specs (tilt + = muzzle up;
// gunDeg = extra turn of the separate rifle layer around the shoulder, where the pose has one).
// PIVOT=x,y (env) overrides the turning point (cell px).
// usage: node tools/pose-preview.js out.png zoom spec [spec...]     e.g. idle:0:aim_low:0:-30
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , out, zoomArg, ...specs] = process.argv;
const dir = 'export/fox/strips', meta = JSON.parse(fs.readFileSync(dir + '/strips.json', 'utf8'));
const C = meta.cell, [hx, hy] = (process.env.PIVOT || meta.hip.join()).split(",").map(Number), zoom = +zoomArg, X0 = 40, Y0 = 130, X1 = C, Y1 = C - 10;
const cache = {};
const strip = (p) => cache[p] || (cache[p] = decode(p));
const W = (X1 - X0) * zoom * specs.length, H = (Y1 - Y0) * zoom, d = new Uint8ClampedArray(W * H * 4);
specs.forEach((spec, n) => {
  const [la, lf, ua, uf, tilt, gunTilt = 0] = spec.split(':');
  const lower = strip(`${dir}/${la}.png`), upper = strip(`${dir}/upper/${ua}.png`);
  const gun = fs.existsSync(`${dir}/upper/gun/${ua}.png`) ? strip(`${dir}/upper/gun/${ua}.png`) : null;
  const [gx, gy] = meta.gunPivot[(ua.match(/_(high|low)$/) || [''])[0]] || [0, 0], ga = -gunTilt * Math.PI / 180, gcos = Math.cos(ga), gsin = Math.sin(ga);
  const a = -tilt * Math.PI / 180, cos = Math.cos(a), sin = Math.sin(a); // screen rotation (y down): up = counter-clockwise
  for (let y = 0; y < H; y++) for (let x = 0; x < (X1 - X0) * zoom; x++) {
    const cx = X0 + x / zoom, cy = Y0 + y / zoom, t = (y * W + n * (X1 - X0) * zoom + x) * 4;
    const bg = ((((x / 8) | 0) + ((y / 8) | 0)) & 1) ? 40 : 70;
    let col = [bg * 0.4, bg, bg * 1.6];
    const put = (img, f, sx, sy) => {
      sx = Math.round(sx); sy = Math.round(sy);
      if (sx < 0 || sy < 0 || sx >= C || sy >= C) return;
      const o = (sy * img.w + f * C + sx) * 4, al = img.d[o + 3] / 255;
      col = col.map((v, c) => img.d[o + c] * al + v * (1 - al));
    };
    put(lower, +lf, cx, cy);
    const dx = cx - hx, dy = cy - hy;
    const ux = hx + dx * cos + dy * sin, uy = hy - dx * sin + dy * cos; // this pixel in the upper body's own frame
    put(upper, +uf, ux, uy);
    if (gun) put(gun, +uf, gx + (ux - gx) * gcos + (uy - gy) * gsin, gy - (ux - gx) * gsin + (uy - gy) * gcos);
    if (Math.round(cy) === meta.feet[1] || x === 0) col = [255, 255, 0];
    d[t] = col[0]; d[t + 1] = col[1]; d[t + 2] = col[2]; d[t + 3] = 255;
  }
});
fs.writeFileSync(out, encode({ w: W, h: H, d }));
console.log(out, W + 'x' + H);
