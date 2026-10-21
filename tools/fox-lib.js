// Shared helpers for slicing the fox-sniper sheets (grey background, baked labels and floor lines).
'use strict';
const { decode } = require('./png.js');

// Loads a sheet and keys out its background: flood fill from the border through the flat grey
// (and the dark rounded screenshot corners), then large enclosed grey pockets.
function loadKeyed(file, bg, { key = 20, pocketMin = 60, pocketTol = 12 } = {}) {
  const img = decode(file), { w, h, d } = img;
  const diff = (i) => Math.max(Math.abs(d[i * 4] - bg[0]), Math.abs(d[i * 4 + 1] - bg[1]), Math.abs(d[i * 4 + 2] - bg[2]));
  const corner = (i) => { const x = i % w, y = (i / w) | 0; return d[i * 4] < 40 && d[i * 4 + 1] < 40 && d[i * 4 + 2] < 40 && (Math.min(x, w - 1 - x) < 60 && Math.min(y, h - 1 - y) < 60); };
  const alpha = new Uint8Array(w * h).fill(255);
  const stack = [];
  for (let x = 0; x < w; x++) stack.push(x, (h - 1) * w + x);
  for (let y = 0; y < h; y++) stack.push(y * w, y * w + w - 1);
  while (stack.length) {
    const i = stack.pop();
    if (!alpha[i] || (diff(i) > key && !corner(i))) continue;
    alpha[i] = 0;
    const x = i % w, y = (i / w) | 0;
    if (x > 0) stack.push(i - 1); if (x < w - 1) stack.push(i + 1);
    if (y > 0) stack.push(i - w); if (y < h - 1) stack.push(i + w);
  }
  const seen = new Uint8Array(w * h);
  for (let s = 0; s < w * h; s++) {
    if (!alpha[s] || seen[s] || diff(s) > pocketTol) continue;
    const q = [s], members = []; seen[s] = 1;
    while (q.length) {
      const i = q.pop(); members.push(i);
      const x = i % w;
      for (const j of [x > 0 ? i - 1 : -1, x < w - 1 ? i + 1 : -1, i - w, i + w]) {
        if (j < 0 || j >= w * h || seen[j] || !alpha[j] || diff(j) > pocketTol) continue;
        seen[j] = 1; q.push(j);
      }
    }
    if (members.length >= pocketMin) for (const i of members) alpha[i] = 0;
  }
  return { w, h, d, alpha, diff };
}

// 8-connected components of opaque pixels: [{n, x0, y0, x1, y1, members}]
function components(w, h, alpha, min = 1) {
  const label = new Int32Array(w * h).fill(-1), out = [];
  for (let s = 0; s < w * h; s++) {
    if (!alpha[s] || label[s] >= 0) continue;
    const q = [s], members = []; label[s] = out.length;
    let x0 = w, y0 = h, x1 = -1, y1 = -1;
    while (q.length) {
      const i = q.pop(); members.push(i);
      const x = i % w, y = (i / w) | 0;
      if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const xx = x + dx, yy = y + dy;
        if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
        const j = yy * w + xx;
        if (alpha[j] && label[j] < 0) { label[j] = out.length; q.push(j); }
      }
    }
    if (members.length >= min) out.push({ n: members.length, x0, y0, x1, y1, members });
  }
  return out;
}
module.exports = { loadKeyed, components };
