// Cuts the generated run/jump sheet (export/fox/src/sheet6.png: 6 run frames, 4 jump/fall frames
// on flat grey) into single transparent frames. Only their legs and tail are used later
// (build-fox.js), because the sheet redraws the character with a different body and rifle.
// usage: node tools/slice-fox-legs.js [outDir=export/fox/raw6]
'use strict';
const fs = require('fs');
const path = require('path');
const { encode } = require('./png.js');
const { loadKeyed, components } = require('./fox-lib.js');

const outDir = process.argv[2] || 'export/fox/raw6';
const k = loadKeyed('export/fox/src/sheet6.png', [168, 168, 168], { key: 22, pocketMin: 40, pocketTol: 14 });
for (let y = 20; y < 120; y++) for (let x = 1580; x < 2000; x++) k.alpha[y * k.w + x] = 0; // watermark
const frames = components(k.w, k.h, k.alpha, 300).sort((a, b) => (a.y0 > 500) - (b.y0 > 500) || a.x0 - b.x0);
fs.mkdirSync(outDir, { recursive: true });
frames.forEach((c, n) => {
  const w = c.x1 - c.x0 + 1, h = c.y1 - c.y0 + 1, d = new Uint8ClampedArray(w * h * 4);
  for (const i of c.members) {
    const t = ((((i / k.w) | 0) - c.y0) * w + (i % k.w) - c.x0) * 4;
    d[t] = k.d[i * 4]; d[t + 1] = k.d[i * 4 + 1]; d[t + 2] = k.d[i * 4 + 2]; d[t + 3] = 255;
  }
  const name = (c.y0 > 500 ? 'jump_' : 'run_') + n;
  fs.writeFileSync(path.join(outDir, name + '.png'), encode({ w, h, d }));
  console.log(name, `${w}x${h}`, `@${c.x0},${c.y0}`);
});
