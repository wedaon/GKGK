// Packs the snapped pixel frames (export/pixellab/run2_*.png) into game strips for a trial in the game:
// every frame is placed in a 96×96 cell with the hat lined up (so the head does not wobble) and the
// lowest grounded foot on the bottom row. Writes game/assets/sprites/player_px/{idle,run,jump,fall}.png
// usage: node tools/build-px.js [outDir=../game/assets/sprites/player_px]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');
const outDir = process.argv[2] || '../game/assets/sprites/player_px';
const CELL = 96; // wide enough for the rifle; the body sits on the centre column so turning around does not shift her
const frames = [0, 1, 2, 3].map((n) => decode(`export/pixellab/run2_${n}.png`));
// hat: the straw-yellow pixels; its top row and centre line up between frames
const hatOf = (f) => {
  let top = f.h, sx = 0, n = 0;
  for (let y = 0; y < f.h; y++) for (let x = 0; x < f.w; x++) {
    const o = (y * f.w + x) * 4, r = f.d[o], g = f.d[o + 1], b = f.d[o + 2];
    if (f.d[o + 3] && r > 150 && g > 120 && b < 120 && r - b > 60) { top = Math.min(top, y); sx += x; n++; }
  }
  return [sx / n, top];
};
const lowest = (f) => { for (let y = f.h - 1; y >= 0; y--) for (let x = 0; x < f.w; x++) if (f.d[(y * f.w + x) * 4 + 3]) return y; return 0; };
const hats = frames.map(hatOf);
// shared anchor: hat centre at x = 30, hat top chosen so the deepest foot (stride frames 0 and 2) reaches row 63
const HAT_X = CELL / 2, hatTop = CELL - 1 - Math.max(lowest(frames[0]) - hats[0][1], lowest(frames[2]) - hats[2][1]);
const place = (f, [hx, ht]) => {
  const d = new Uint8ClampedArray(CELL * CELL * 4), dx = Math.round(HAT_X - hx), dy = hatTop - ht;
  for (let y = 0; y < f.h; y++) for (let x = 0; x < f.w; x++) {
    const X = x + dx, Y = y + dy, o = (y * f.w + x) * 4;
    if (!f.d[o + 3] || X < 0 || Y < 0 || X >= CELL || Y >= CELL) continue;
    d.set(f.d.subarray(o, o + 4), (Y * CELL + X) * 4);
  }
  return d;
};
const cells = frames.map((f, k) => place(f, hats[k]));
const strip = (list) => {
  const w = CELL * list.length, d = new Uint8ClampedArray(w * CELL * 4);
  list.forEach((c, k) => { for (let y = 0; y < CELL; y++) d.set(c.subarray(y * CELL * 4, (y + 1) * CELL * 4), (y * w + k * CELL) * 4); });
  return { w, h: CELL, d };
};
fs.mkdirSync(outDir, { recursive: true });
const out = { run: [0, 1, 2, 3], idle: [0], jump: [1], fall: [3] };
for (const [name, ks] of Object.entries(out)) fs.writeFileSync(path.join(outDir, name + '.png'), encode(strip(ks.map((k) => cells[k]))));
console.log(JSON.stringify({ hats, hatTop, lowest: frames.map(lowest) }));
