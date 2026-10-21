// Cuts the white cat of the pet pack (PACK/cat 3 (64х64).png: 64×64 cells, one animation per row)
// into the game's strips. Only side-view rows facing right are used; the game mirrors them for left.
// The pack's row labels say "left"/"right" the other way round for walking, so rows were checked by eye.
// usage: node tools/cat-strips.js <cat sheet png> [outDir=../game/assets/sprites/pet]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');
const [, , input, outDir = '../game/assets/sprites/pet'] = process.argv;
const sheet = decode(input), C = 64;
const ANIMS = {
  idle: { row: 26, frames: [0, 1, 2, 3, 4] }, // tail wag, standing
  walk: { row: 5, frames: [0, 1, 2, 3, 4, 5] },
  run: { row: 10, frames: [0, 1, 2, 3, 4] },
  air: { row: 64, frames: [2] }, // the leap frame of the jump
  sit: { row: 22, frames: [0, 1, 2, 3, 4] }, // tail wag, sitting
  sleep: { row: 45, frames: [0, 1] },
  hiss: { row: 61, frames: [0, 1] },
};
fs.mkdirSync(outDir, { recursive: true });
for (const [name, { row, frames }] of Object.entries(ANIMS)) {
  const w = C * frames.length, d = new Uint8ClampedArray(w * C * 4);
  frames.forEach((f, k) => {
    for (let y = 0; y < C; y++) d.set(sheet.d.subarray(((row * C + y) * sheet.w + f * C) * 4, ((row * C + y) * sheet.w + f * C + C) * 4), (y * w + k * C) * 4);
  });
  fs.writeFileSync(path.join(outDir, name + '.png'), encode({ w, h: C, d }));
  console.log(name, `row ${row}`, `${frames.length} frames`);
}
