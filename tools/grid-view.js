// Debug: magnified crop of one strip frame with a coordinate grid (grey every 10 cell px, yellow every 50),
// for tracing outlines by hand. usage: node tools/grid-view.js strip.png out.png x0 y0 x1 y1 [zoom=12] [frame=0] [cell=384]
const [, , input, out, x0, y0, x1, y1, z = 12, frame = 0, cell = 384] = process.argv;
const { decode, encode } = require('./png.js');
const i = decode(input), X0 = +x0, Y0 = +y0, s = +z, w = (x1 - X0) * s, h = (y1 - Y0) * s, d = new Uint8ClampedArray(w * h * 4);
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const sx = X0 + ((x / s) | 0), sy = Y0 + ((y / s) | 0), o = (sy * i.w + frame * cell + sx) * 4, a = i.d[o + 3] / 255, t = (y * w + x) * 4;
  let c = [i.d[o] * a + 20 * (1 - a), i.d[o + 1] * a + 60 * (1 - a), i.d[o + 2] * a + 110 * (1 - a)];
  if (x % s === 0 || y % s === 0) {
    const big = (x % s === 0 && sx % 50 === 0) || (y % s === 0 && sy % 50 === 0), mid = (x % s === 0 && sx % 10 === 0) || (y % s === 0 && sy % 10 === 0);
    if (big) c = [255, 255, 0]; else if (mid) c = c.map((v) => v * 0.55 + 110);
  }
  d[t] = c[0]; d[t + 1] = c[1]; d[t + 2] = c[2]; d[t + 3] = 255;
}
require('fs').writeFileSync(out, encode({ w, h, d }));
console.log(out, w + 'x' + h);
