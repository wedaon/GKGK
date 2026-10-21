// Debug: lays PNGs side by side (bottom aligned) on a checkerboard. usage: node tools/contact.js out.png scale a.png b.png ...
const [, , out, sc, ...files] = process.argv;
const { decode, encode } = require('./png.js');
const s = +sc, imgs = files.map((f) => decode(f)), gap = 6;
const W = imgs.reduce((n, i) => n + i.w * s + gap, gap), H = Math.max(...imgs.map((i) => i.h)) * s + 2 * gap;
const d = new Uint8ClampedArray(W * H * 4);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const c = ((((x / 8) | 0) + ((y / 8) | 0)) & 1) ? 40 : 70, t = (y * W + x) * 4; d[t] = c * 0.4; d[t + 1] = c; d[t + 2] = c * 1.6; d[t + 3] = 255; }
let ox = gap;
for (const im of imgs) {
  const oy = H - gap - im.h * s;
  for (let y = 0; y < im.h * s; y++) for (let x = 0; x < im.w * s; x++) {
    const o = (((y / s) | 0) * im.w + ((x / s) | 0)) * 4, a = im.d[o + 3] / 255, t = ((oy + y) * W + ox + x) * 4;
    for (let c = 0; c < 3; c++) d[t + c] = im.d[o + c] * a + d[t + c] * (1 - a);
  }
  ox += im.w * s + gap;
}
require('fs').writeFileSync(out, encode({ w: W, h: H, d }));
console.log(W + 'x' + H);
