// Turns a "looks like pixel art" image from a chat image AI into a real pixel sprite:
//   1) finds the size and offset of its pixel grid from where the colour changes (separately for x and y)
//   2) takes the middle of every grid cell as that pixel's colour (the AI's soft edges are ignored)
//   3) keys out the flat background, and merges near-identical colours into a small palette
// usage: node tools/snap-grid.js <in.png> <out.png> [bg=r,g,b] [colors=16]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');
const [, , input, out, bgArg = '145,145,145', colorsArg = 16] = process.argv;
const img = decode(input), { w, h, d } = img,
  IGNORE = (process.env.IGNORE || '').split(';').filter(Boolean).map((r) => r.split(',').map(Number)), // x0,y0,x1,y1 areas to skip (watermarks)
   BG = bgArg.split(',').map(Number), K = +colorsArg;
const diff = (a, b) => Math.abs(d[a] - d[b]) + Math.abs(d[a + 1] - d[b + 1]) + Math.abs(d[a + 2] - d[b + 2]);

// edge strength profile along one axis
function profile(axis) {
  const n = axis === 'x' ? w - 1 : h - 1, p = new Float64Array(n);
  for (let y = 0; y < (axis === 'x' ? h : h - 1); y++) for (let x = 0; x < (axis === 'x' ? w - 1 : w); x++) {
    const a = (y * w + x) * 4, b = axis === 'x' ? a + 4 : a + w * 4, e = diff(a, b);
    if (e > 60) p[axis === 'x' ? x : y] += 1;
  }
  return p;
}
// best offset for one size along one axis: edges should sit on grid lines, not in the middle of cells
function fit(p, size) {
  let best = { score: -Infinity };
  for (let off = 0; off < size; off += 0.5) {
    {
      let hit = 0, miss = 0;
      for (let k = 0; off + k * size < p.length; k++) {
        const c = off + k * size, i = Math.round(c);
        hit += Math.max(p[i - 1] || 0, p[i] || 0, p[i + 1] || 0);
        const mid = Math.round(c + size / 2);
        miss += p[mid] || 0;
      }
      const score = (hit - 2 * miss) / (p.length / size); // per grid line, so small sizes do not win by count
      if (score > best.score) best = { score, size, off };
    }
  }
  return best;
}
// pixels are square: one size for both axes, chosen by the combined fit
const px = profile('x'), py = profile('y');
let gx, gy, top = -Infinity;
const [SMIN, SMAX] = (process.env.SIZES || "8,48").split(",").map(Number); // pixel size range to search
for (let size = SMIN; size <= SMAX; size += 0.05) {
  const fx = fit(px, size), fy = fit(py, size);
  if (fx.score + fy.score > top) { top = fx.score + fy.score; gx = fx; gy = fy; }
}
const cols = Math.floor((w - gx.off) / gx.size), rows = Math.floor((h - gy.off) / gy.size);
// cell colour: median of the middle half of the cell
const cells = [];
for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
  const x0 = gx.off + c * gx.size, y0 = gy.off + r * gy.size, rs = [], gs = [], bs = [];
  for (let y = Math.round(y0 + gy.size * 0.3); y < y0 + gy.size * 0.7; y++) for (let x = Math.round(x0 + gx.size * 0.3); x < x0 + gx.size * 0.7; x++) {
    const o = (y * w + x) * 4; rs.push(d[o]); gs.push(d[o + 1]); bs.push(d[o + 2]);
  }
  const med = (a) => a.sort((p, q) => p - q)[a.length >> 1];
  cells.push([med(rs), med(gs), med(bs)]);
}
const ignored = (i) => { const x = gx.off + (i % cols + 0.5) * gx.size, y = gy.off + (((i / cols) | 0) + 0.5) * gy.size; return IGNORE.some(([a, b, c, e]) => x >= a && x < c && y >= b && y < e); };
const isBg0 = (c) => Math.max(Math.abs(c[0] - BG[0]), Math.abs(c[1] - BG[1]), Math.abs(c[2] - BG[2])) < 24;
// palette: greedy merge of near colours, most frequent first
cells.forEach((c, i) => { if (ignored(i)) cells[i] = BG.slice(); });
const isBg = isBg0;
const counts = new Map();
for (const c of cells) if (!isBg(c)) { const k = c.map((v) => v >> 3 << 3).join(); counts.set(k, (counts.get(k) || 0) + 1); }
const pal = [];
for (const [k] of [...counts].sort((a, b) => b[1] - a[1])) {
  const c = k.split(',').map(Number);
  if (pal.length < K && !pal.some((p) => Math.abs(p[0] - c[0]) + Math.abs(p[1] - c[1]) + Math.abs(p[2] - c[2]) < 60)) pal.push(c);
}
const near = (c) => pal.reduce((b, p) => (Math.abs(p[0] - c[0]) + Math.abs(p[1] - c[1]) + Math.abs(p[2] - c[2]) < Math.abs(b[0] - c[0]) + Math.abs(b[1] - c[1]) + Math.abs(b[2] - c[2]) ? p : b), pal[0]);
// crop to the sprite with a 1px margin
let x0 = cols, y0 = rows, x1 = -1, y1 = -1;
cells.forEach((c, i) => { if (isBg(c)) return; const x = i % cols, y = (i / cols) | 0; x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y); });
const W = x1 - x0 + 3, H = y1 - y0 + 3, o = new Uint8ClampedArray(W * H * 4);
for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
  const c = cells[y * cols + x];
  if (isBg(c)) continue;
  const p = near(c), t = ((y - y0 + 1) * W + (x - x0 + 1)) * 4;
  o[t] = p[0]; o[t + 1] = p[1]; o[t + 2] = p[2]; o[t + 3] = 255;
}
fs.writeFileSync(out, encode({ w: W, h: H, d: o }));
console.log(JSON.stringify({ grid: [+gx.size.toFixed(2), +gy.size.toFixed(2)], offset: [gx.off, gy.off], cells: [cols, rows], sprite: [W, H], palette: pal.length }));
