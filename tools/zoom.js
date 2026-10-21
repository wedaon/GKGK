// Debug view: crops a PNG, scales it up (nearest) and puts it on a checkerboard.
// usage: node tools/zoom.js <in.png> <out.png> [x0 y0 x1 y1 [scale]]
const [, , input, out, x0, y0, x1, y1, sc] = process.argv;
const { decode, encode } = require('./png.js');
const img = decode(input), s = +sc || 1;
const X0 = +x0 || 0, Y0 = +y0 || 0, X1 = +x1 || img.w, Y1 = +y1 || img.h;
const w = (X1 - X0) * s, h = (Y1 - Y0) * s, d = new Uint8ClampedArray(w * h * 4);
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const sx = X0 + ((x / s) | 0), sy = Y0 + ((y / s) | 0), o = (sy * img.w + sx) * 4, t = (y * w + x) * 4;
  const a = img.d[o + 3] / 255, c = ((((x / 8) | 0) + ((y / 8) | 0)) & 1) ? 40 : 70;
  d[t] = img.d[o] * a + c * (1 - a) * 0.4; d[t + 1] = img.d[o + 1] * a + c * (1 - a); d[t + 2] = img.d[o + 2] * a + c * (1 - a) * 1.6; d[t + 3] = 255;
}
require('fs').writeFileSync(out, encode({ w, h, d }));
console.log(w + 'x' + h);
