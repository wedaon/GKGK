// Debug: shows chosen frames of a strip side by side (window crop, integer zoom, sole line marked).
// usage: node tools/strip-view.js strip.png out.png cell x0 y0 x1 y1 zoom [frames e.g. 0,1,2] [lineY]
const [, , input, out, cell, x0, y0, x1, y1, zoom, list, lineY] = process.argv;
const { decode, encode } = require('./png.js');
const i = decode(input), C = +cell, s = +zoom, n = i.w / C;
const ks = list ? list.split(',').map(Number) : [...Array(n).keys()];
const w = (x1 - x0) * s, h = (y1 - y0) * s, W = w * ks.length, d = new Uint8ClampedArray(W * h * 4);
ks.forEach((k, col) => {
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const sx = k * C + +x0 + ((x / s) | 0), sy = +y0 + ((y / s) | 0), o = (sy * i.w + sx) * 4, a = i.d[o + 3] / 255;
    const c = ((((x / 8) | 0) + ((y / 8) | 0)) & 1) ? 40 : 70, t = (y * W + col * w + x) * 4;
    d[t] = i.d[o] * a + c * 0.4 * (1 - a); d[t + 1] = i.d[o + 1] * a + c * (1 - a); d[t + 2] = i.d[o + 2] * a + c * 1.6 * (1 - a); d[t + 3] = 255;
    if (sy === +lineY || x === 0) { d[t] = 255; d[t + 1] = 255; d[t + 2] = 0; }
  }
});
require('fs').writeFileSync(out, encode({ w: W, h, d }));
console.log(out, W + 'x' + h);
