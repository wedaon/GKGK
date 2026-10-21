// Cuts the user's high-resolution pose sheet (2000x1125, grey background) into transparent
// full-resolution poses and Godot strips, without redrawing or resizing anything.
// usage: node tools/slice-hd.js <sheet.png> <outDir>
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const [, , input, outDir = 'export/hd'] = process.argv;
const img = decode(input);
const { w, h, d } = img;
const BG = [183, 181, 182], KEY = 22, FRINGE = 42;
const diff = (o) => Math.max(Math.abs(d[o] - BG[0]), Math.abs(d[o + 1] - BG[1]), Math.abs(d[o + 2] - BG[2]));
const alpha = new Uint8Array(w * h).fill(255);

// 1. background: flood fill from the image border through near-background pixels
const stack = [];
for (let x = 0; x < w; x++) stack.push(x, (h - 1) * w + x);
for (let y = 0; y < h; y++) stack.push(y * w, y * w + w - 1);
while (stack.length) {
  const i = stack.pop();
  if (!alpha[i] || diff(i * 4) > KEY) continue;
  alpha[i] = 0;
  const x = i % w, y = (i / w) | 0;
  if (x > 0) stack.push(i - 1); if (x < w - 1) stack.push(i + 1);
  if (y > 0) stack.push(i - w); if (y < h - 1) stack.push(i + w);
}
// enclosed background pockets (gaps between arm and body etc.): only large flat-grey regions,
// so the grey shading inside the white robe is kept
const POCKET_MIN = +(process.env.POCKET_MIN || 400), POCKET_TOL = +(process.env.POCKET_TOL || 14);
const seen = new Uint8Array(w * h), pockets = [];
for (let s0 = 0; s0 < w * h; s0++) {
  if (!alpha[s0] || seen[s0] || diff(s0 * 4) > POCKET_TOL) continue;
  const q = [s0], members = [];
  seen[s0] = 1;
  while (q.length) {
    const i = q.pop(); members.push(i);
    const x = i % w;
    for (const j of [x > 0 ? i - 1 : -1, x < w - 1 ? i + 1 : -1, i - w, i + w]) {
      if (j < 0 || j >= w * h || seen[j] || !alpha[j] || diff(j * 4) > POCKET_TOL) continue;
      seen[j] = 1; q.push(j);
    }
  }
  if (members.length >= POCKET_MIN) { for (const i of members) alpha[i] = 0; pockets.push(members.length); }
}

// 2. watermark (top-right logo) and the grey floor lines under each row of poses
for (let y = 30; y <= 112; y++) for (let x = 1600; x <= 1975; x++) alpha[y * w + x] = 0;
const neutralGrey = (o) => Math.max(d[o], d[o + 1], d[o + 2]) - Math.min(d[o], d[o + 1], d[o + 2]) < 14 && d[o] >= 56 && d[o] <= 172;
const lineRows = [];
for (let y = 0; y < h; y++) {
  let n = 0;
  for (let x = 0; x < w; x++) if (alpha[y * w + x] && neutralGrey((y * w + x) * 4)) n++;
  if (n > 420) lineRows.push(y);
}
for (const y of lineRows) for (let dy = -2; dy <= 2; dy++) {
  const yy = y + dy;
  if (yy < 0 || yy >= h) continue;
  for (let x = 0; x < w; x++) if (alpha[yy * w + x] && neutralGrey((yy * w + x) * 4)) alpha[yy * w + x] = 0;
}

// 3. soften the grey fringe left by the source's anti-aliasing
const edge = [];
for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
  const i = y * w + x;
  if (alpha[i] && (!alpha[i - 1] || !alpha[i + 1] || !alpha[i - w] || !alpha[i + w]) && diff(i * 4) < FRINGE) edge.push(i);
}
for (const i of edge) alpha[i] = Math.round(255 * Math.max(0, diff(i * 4) - KEY) / (FRINGE - KEY));

// 4. connected pieces -> poses, by where each piece's centre falls
const POSES = [
  ['01_idle', 25, 380, 20, 400], ['02_aim_a', 380, 830, 20, 400], ['03_aim_b', 830, 1210, 20, 400], ['04_fire', 1210, 2000, 20, 400],
  ['05_run_a', 25, 420, 400, 745], ['06_run_b', 420, 790, 400, 745], ['07_run_c', 790, 1165, 400, 745], ['08_kneel_aim', 1165, 1560, 400, 745], ['09_prone', 1560, 2000, 400, 745],
  ['10_summon', 15, 415, 745, 1125], ['11_laser', 415, 1060, 745, 1125], ['12_reload', 1060, 1460, 745, 1125], ['13_idle_spirit', 1460, 1950, 745, 1125],
];
const owner = new Int16Array(w * h).fill(-1);
const label = new Int32Array(w * h).fill(-1);
const comps = [];
for (let s = 0; s < w * h; s++) {
  if (alpha[s] < 40 || label[s] >= 0) continue;
  const id = comps.length, q = [s];
  label[s] = id;
  let sx = 0, sy = 0, n = 0;
  const members = [];
  while (q.length) {
    const i = q.pop(); members.push(i);
    const x = i % w, y = (i / w) | 0; sx += x; sy += y; n++;
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
      const xx = x + dx, yy = y + dy;
      if (xx < 0 || yy < 0 || xx >= w || yy >= h) continue;
      const j = yy * w + xx;
      if (alpha[j] >= 40 && label[j] < 0) { label[j] = id; q.push(j); }
    }
  }
  const cx = sx / n, cy = sy / n;
  const p = POSES.findIndex(([, x0, x1, y0, y1]) => cx >= x0 && cx < x1 && cy >= y0 && cy < y1);
  comps.push({ n, p });
  if (p >= 0 && n >= 6) for (const i of members) owner[i] = p; // drop specks
}
// faint fringe pixels (alpha < 40) follow their nearest owned neighbour
for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
  const i = y * w + x;
  if (alpha[i] && owner[i] < 0) for (const j of [i - 1, i + 1, i - w, i + w]) if (owner[j] >= 0) { owner[i] = owner[j]; break; }
}

// 5. write each pose at full resolution, tightly cropped; remember its feet anchor
fs.mkdirSync(path.join(outDir, 'poses'), { recursive: true });
const poses = POSES.map(([name], p) => {
  let x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (let i = 0; i < w * h; i++) if (owner[i] === p) { const x = i % w, y = (i / w) | 0; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  const pw = x1 - x0 + 1, ph = y1 - y0 + 1, pd = new Uint8ClampedArray(pw * ph * 4);
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
    const i = y * w + x;
    if (owner[i] !== p) continue;
    const o = ((y - y0) * pw + (x - x0)) * 4;
    pd[o] = d[i * 4]; pd[o + 1] = d[i * 4 + 1]; pd[o + 2] = d[i * 4 + 2]; pd[o + 3] = alpha[i];
  }
  // feet anchor: mean x of solid pixels in the lowest 12 rows
  let fx = 0, fn = 0;
  for (let y = ph - 12; y < ph; y++) for (let x = 0; x < pw; x++) if (pd[(y * pw + x) * 4 + 3] > 128) { fx += x; fn++; }
  const pose = { name, w: pw, h: ph, d: pd, feetX: Math.round(fn ? fx / fn : pw / 2), feetY: ph - 1, src: [x0, y0] };
  fs.writeFileSync(path.join(outDir, 'poses', name + '.png'), encode(pose));
  return pose;
});

// 6. Godot strips: one square cell size for every animation (the loader uses a single
//    frame_size), feet at the same point in every cell so poses do not jump
const ANIMS = {
  // idle uses the shouldered pose: the game's laser sight is always on, so a lowered rifle
  // would contradict it (the reference idle stays available as poses/01_idle.png)
  idle: ['02_aim_a'], run: ['05_run_a', '06_run_b', '07_run_c'], shoot: ['02_aim_a', '03_aim_b', '04_fire'],
  jump: ['05_run_a'], fall: ['07_run_c'],
  aim: ['02_aim_a', '03_aim_b'], kneel_aim: ['08_kneel_aim'], prone: ['09_prone'], summon: ['10_summon'],
  laser: ['11_laser'], reload: ['12_reload'], idle_spirit: ['13_idle_spirit'],
  // aiming down in game: kneeling aim, shifted so its hat lines up with the standing pose
  aim_low: ['08_kneel_aim'],
};
// horizontal shift (source px) per pose inside the cell: the kneeling pose's spread knee/foot
// pulls its feet anchor right of the body, which would make the head jump 14 game px on the switch
const POSE_SHIFT = { '08_kneel_aim': -143 };
const left = Math.max(...poses.map((p) => p.feetX)), right = Math.max(...poses.map((p) => p.w - p.feetX));
const up = Math.max(...poses.map((p) => p.feetY + 1));
// feet sit on the cell's centre column so flip_h (which mirrors around the centre) does not
// shift her sideways when she turns
const CELL = Math.ceil(Math.max(2 * Math.max(left, right), up) / 8) * 8;
const anchor = [CELL / 2, CELL - 1]; // feet x, feet y inside each cell
for (const [anim, names] of Object.entries(ANIMS)) {
  const sw = CELL * names.length, sd = new Uint8ClampedArray(sw * CELL * 4);
  names.forEach((n, k) => {
    const p = poses.find((q) => q.name === n), oy = anchor[1] - p.feetY;
    const ox = k * CELL + anchor[0] - p.feetX + (anim === 'aim_low' ? POSE_SHIFT[n] || 0 : 0);
    for (let y = 0; y < p.h; y++) for (let x = 0; x < p.w; x++) {
      const s = (y * p.w + x) * 4, t = ((oy + y) * sw + (ox + x)) * 4;
      if (p.d[s + 3]) { sd[t] = p.d[s]; sd[t + 1] = p.d[s + 1]; sd[t + 2] = p.d[s + 2]; sd[t + 3] = p.d[s + 3]; }
    }
  });
  fs.writeFileSync(path.join(outDir, anim + '.png'), encode({ w: sw, h: CELL, d: sd }));
}
const info = { pockets, cell: CELL, feetInCell: anchor, floorRows: lineRows, poses: poses.map(({ name, w: pw, h: ph, feetX, src }) => ({ name, w: pw, h: ph, feetX, src })), anims: ANIMS };
fs.writeFileSync(path.join(outDir, 'slices.json'), JSON.stringify(info, null, 2));
console.log(JSON.stringify({ pockets, cell: CELL, feet: anchor, floorRows: [lineRows[0], lineRows[lineRows.length - 1], lineRows.length], poses: info.poses.map((p) => `${p.name} ${p.w}x${p.h}`) }, null, 1));
