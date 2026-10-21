// Step 1 of the fox-sniper pipeline: cuts the usable poses out of the two source sheets
// (export/fox/src/sheet4.png, sheet5.png) into clean transparent PNGs at source resolution.
// Fixes applied here, per pose:
//   - baked labels, watermark, floor lines and neighbouring frames are removed
//   - ear tips cut off by the top edge of the sheet are closed with a short taper
//   - down_aim: the previous frame's muzzle covering the tail is painted out
//   - fire frames: the muzzle flash clipped by the sheet edge is replaced by the complete one
//     from the other sheet (down_fire gets the level flash, turned to the barrel angle)
// usage: node tools/slice-fox.js [outDir=export/fox/raw]
'use strict';
const fs = require('fs');
const path = require('path');
const { encode } = require('./png.js');
const { loadKeyed, components } = require('./fox-lib.js');

const outDir = process.argv[2] || 'export/fox/raw';
const SHEETS = {
  4: { file: 'export/fox/src/sheet4.png', bg: [170, 170, 170],
       erase: [[100, 0, 240, 24], [0, 150, 206, 178], [0, 296, 300, 326], [930, 385, 990, 432]] },
  5: { file: 'export/fox/src/sheet5.png', bg: [166, 166, 166],
       erase: [[100, 0, 240, 16], [0, 144, 204, 170], [0, 288, 242, 314], [0, 476, 1053, 485]] },
};
const SHEET5_TO_4 = [2, 8]; // the same frames sit 2px left / 8px higher in sheet 5
const DOWN_SCALE = 1.21;    // the "diagonal down" row is drawn this much larger than the level row
const DOWN_BARREL_DEG = 31;  // barrel angle of the "diagonal down" poses below horizontal (measured on the art)
const PAD = 28;             // spare room around each pose box for pasted flashes and ear tips

const inPoly = (poly, x, y) => {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i], [xj, yj] = poly[j];
    if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
};
const sat = (r, g, b) => Math.max(r, g, b) - Math.min(r, g, b);
const gunGrey = (r, g, b) => sat(r, g, b) < 42 && Math.max(r, g, b) < 175;
const RECOIL_GUN = [[808, 418], [832, 430], [859, 455], [861, 464], [853, 468], [822, 458], [808, 460]];
const FOREIGN_MUZZLE = [[196, 410], [206, 420], [224, 439], [240, 447], [243, 463], [231, 467], [212, 460], [203, 456], [196, 452]];
const TAIL_PATCH = [[206, 418], [203, 428], [202, 438], [204, 448], [209, 456], [217, 462], [227, 466], [237, 469], [245, 464], [241, 442], [225, 430], [213, 420]];
const DOWN_FLASH = [[593, 437], [583, 458], [574, 470], [574, 486], [668, 486], [652, 440], [637, 424], [600, 424]];
const frameEdge = (y) => (y < 440 ? 630 : y < 452 ? 634 : 634 + (y - 452) * 0.62); // down_fire | down_recoil

const POSES = [
  { name: 'level_aim', sheet: 4, box: [208, 0, 432, 152] },
  { name: 'level_recoil', sheet: 4, box: [586, 0, 802, 152] },
  { name: 'level_fire', sheet: 4, box: [803, 0, 1041, 152], flash: { from: [985, 28, 1053, 100], old: [986, 30, 1041, 112] } },
  { name: 'up_aim', sheet: 4, box: [212, 153, 400, 296] },
  { name: 'up_recoil', sheet: 4, box: [400, 153, 600, 293] },
  { name: 'up_fire', sheet: 4, box: [815, 153, 1041, 296], flash: { from: [984, 148, 1053, 206], old: [986, 156, 1041, 214] } },
  { name: 'down_aim', sheet: 5, box: [196, 288, 424, 477], own: (x, y) => x >= 205 && (x < 411 || y > 446), foreignMuzzle: FOREIGN_MUZZLE, tailPatch: TAIL_PATCH, floorGuard: [396, 440, 424, 473] },
  { name: 'down_fire', sheet: 5, box: [410, 288, 650, 477],
    own: (x, y) => !(x < 424 && y > 446) && x < frameEdge(y) && !inPoly(DOWN_FLASH, x, y),
    rotatedFlash: { at: [587, 449] } },
  // the same frame without a flash or shell casing: its wincing face is used for the hit reaction
  { name: 'down_wince', sheet: 5, box: [410, 288, 650, 477], bodyOnly: true,
    own: (x, y) => !(x < 424 && y > 446) && x < frameEdge(y) && !inPoly(DOWN_FLASH, x, y) },
  { name: 'down_recoil', sheet: 5, box: [625, 288, 864, 477],
    own: (x, y, r, g, b) => x >= frameEdge(y) && !inPoly(DOWN_FLASH, x, y) && (x < 816 || (inPoly(RECOIL_GUN, x, y) && gunGrey(r, g, b))),
    floorGuard: [816, 440, 864, 477] },
  // clean, larger poses from the "aim lowering" row (kept as references, not used in game)
  { name: 'ref_up', sheet: 4, box: [10, 293, 300, 492] },
  { name: 'ref_down', sheet: 4, box: [318, 293, 600, 492] },
  { name: 'ref_level', sheet: 4, box: [600, 293, 925, 492] },
];

const keyed = {};
for (const [n, s] of Object.entries(SHEETS)) {
  const k = loadKeyed(s.file, s.bg);
  for (const [x0, y0, x1, y1] of s.erase) for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) k.alpha[y * k.w + x] = 0;
  keyed[n] = k;
}

// muzzle flash of a sheet inside `box`: the warm blob around the brightest pixel (not the gun, not the charm)
function flashPixels(k, [x0, y0, x1, y1]) {
  const w = x1 - x0, h = y1 - y0, m = new Uint8Array(w * h);
  let seed = -1, top = 0;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const X = x0 + x, Y = y0 + y;
    if (X >= k.w || Y >= k.h || !k.alpha[Y * k.w + X]) continue;
    const o = (Y * k.w + X) * 4, r = k.d[o], g = k.d[o + 1], b = k.d[o + 2];
    if (r > 150 && r - b > 22) { m[y * w + x] = 1; if (r + g + b > top) { top = r + g + b; seed = y * w + x; } }
  }
  const c = components(w, h, m).find((q) => q.members.includes(seed));
  const blob = new Uint8Array(w * h), out = new Uint8Array(w * h), st = [];
  for (const i of c.members) blob[i] = 1;
  for (let x = 0; x < w; x++) st.push(x, (h - 1) * w + x);
  for (let y = 0; y < h; y++) st.push(y * w, y * w + w - 1);
  while (st.length) { // everything not reachable from the box border is inside the blob
    const i = st.pop();
    if (i < 0 || i >= w * h || out[i] || blob[i]) continue;
    out[i] = 1;
    const x = i % w;
    if (x > 0) st.push(i - 1); if (x < w - 1) st.push(i + 1); st.push(i - w, i + w);
  }
  const res = [];
  for (let i = 0; i < w * h; i++) if (!out[i]) res.push([x0 + (i % w), y0 + ((i / w) | 0)]);
  return res;
}
// the level flash of sheet 5 is the only one drawn completely: reused for the downward shot
const LEVEL_FLASH = { pixels: flashPixels(keyed[5], [985, 28, 1053, 100]), muzzle: [990, 67] };

fs.mkdirSync(outDir, { recursive: true });
const report = [];
for (const pose of POSES) {
  const k = keyed[pose.sheet], [bx0, by0, bx1, by1] = pose.box;
  const W = bx1 - bx0 + 2 * PAD, H = by1 - by0 + 2 * PAD;
  const px = new Uint8ClampedArray(W * H * 4); // pose-local RGBA; local = sheet - box origin + PAD
  const L = (X, Y) => (Y - by0 + PAD) * W + (X - bx0 + PAD);
  for (let Y = by0; Y < Math.min(by1, k.h); Y++) for (let X = bx0; X < Math.min(bx1, k.w); X++) {
    const i = Y * k.w + X;
    if (!k.alpha[i] || (pose.own && !pose.own(X, Y, k.d[i * 4], k.d[i * 4 + 1], k.d[i * 4 + 2]))) continue;
    const t = L(X, Y) * 4;
    px[t] = k.d[i * 4]; px[t + 1] = k.d[i * 4 + 1]; px[t + 2] = k.d[i * 4 + 2]; px[t + 3] = 255;
  }
  const A = (i) => (i >= 0 && i < W * H ? px[i * 4 + 3] : 0), rgb = (i) => [px[i * 4], px[i * 4 + 1], px[i * 4 + 2]];
  const notes = [];

  // previous frame's muzzle lying over this frame's tail: remove it and repaint the tail there
  if (pose.foreignMuzzle) {
    const hole = [];
    for (let Y = by0; Y < by1; Y++) for (let X = bx0; X < bx1; X++) {
      const i = L(X, Y);
      const [r, g, b] = rgb(i), fur = (r > 200 && g > 110 && g < 190 && b < 110) || (r > 215 && g > 195 && b > 150);
      if (A(i) && (inPoly(pose.foreignMuzzle, X, Y) || inPoly(pose.tailPatch, X, Y)) && !fur) { px[i * 4 + 3] = 0; hole.push(i); }
    }
    // the tail outline hidden under that muzzle, traced by hand: everything inside it is tail
    const inside = [];
    for (let Y = by0; Y < by1; Y++) for (let X = bx0; X < bx1; X++) if (!A(L(X, Y)) && inPoly(pose.tailPatch, X, Y)) inside.push(L(X, Y));
    const insideSet = new Set(inside);
    for (const i of inside) { // colour: nearest remaining warm (tail) pixel
      const x = i % W, y = (i / W) | 0;
      let sw = 0; const c = [0, 0, 0];
      for (let dy = -18; dy <= 18; dy++) for (let dx = -18; dx <= 18; dx++) {
        const j = (y + dy) * W + x + dx, dd = dx * dx + dy * dy;
        if (!A(j) || insideSet.has(j) || !(px[j * 4] > 200 && px[j * 4 + 1] > 110 && px[j * 4 + 1] < 190 && px[j * 4 + 2] < 110)) continue;
        const wgt = 1 / (dd * dd + 1);
        sw += wgt; c[0] += px[j * 4] * wgt; c[1] += px[j * 4 + 1] * wgt; c[2] += px[j * 4 + 2] * wgt;
      }
      if (sw) { px[i * 4] = c[0] / sw; px[i * 4 + 1] = c[1] / sw; px[i * 4 + 2] = c[2] / sw; } else { px[i * 4] = 226; px[i * 4 + 1] = 140; px[i * 4 + 2] = 70; }
    }
    for (const i of inside) px[i * 4 + 3] = 255;
    for (const i of inside) if (!A(i - 1) || !A(i + 1) || !A(i - W) || !A(i + W)) { px[i * 4] = 62; px[i * 4 + 1] = 34; px[i * 4 + 2] = 22; } // outline
    notes.push(`foreign muzzle removed ${hole.length}px, tail repainted ${inside.length}px`);
  }

  // floor: a light grey band with a dark line under it, drawn below the feet
  {
    let yb = H - 1;
    const rowCount = (y) => { let n = 0; for (let x = 0; x < W; x++) if (A(y * W + x)) n++; return n; };
    while (yb > 0 && rowCount(yb) === 0) yb--;
    const guarded = (x, y) => { const g = pose.floorGuard; if (!g) return false; const X = x + bx0 - PAD, Y = y + by0 - PAD; return X >= g[0] && X < g[2] && Y >= g[1] && Y < g[3]; };
    const dark = (i) => { const [r, g, b] = rgb(i); return A(i) && Math.max(r, g, b) < 112 && sat(r, g, b) < 26; };
    const light = (i) => { const [r, g, b] = rgb(i); return A(i) && sat(r, g, b) < 20 && Math.max(r, g, b) > 118 && Math.max(r, g, b) < 192; };
    let removed = 0;
    const runs = (y, test, minLen, fn) => {
      for (let x = 0; x < W;) {
        if (!test(y * W + x) || guarded(x, y)) { x++; continue; }
        let e = x; while (e < W && test(y * W + e) && !guarded(e, y)) e++;
        if (e - x >= minLen) fn(x, e);
        x = e;
      }
    };
    for (let y = yb; y > yb - 5; y--) runs(y, dark, 12, (x, e) => { for (; x < e; x++) { px[(y * W + x) * 4 + 3] = 0; removed++; } });
    const stack = [];
    for (let y = yb; y > yb - 7; y--) runs(y, light, 5, (x, e) => { for (; x < e; x++) stack.push(y * W + x); });
    while (stack.length) {
      const i = stack.pop(), y = (i / W) | 0;
      if (y < yb - 9 || !light(i) || guarded(i % W, y)) continue;
      px[i * 4 + 3] = 0; removed++;
      stack.push(i - 1, i + 1, i - W, i + W);
    }
    // whatever neutral grey is still lying in the last rows is floor too (short dark foot outlines included)
    const neutral = (i) => { const [r, g, b] = rgb(i); return A(i) && sat(r, g, b) < 26 && Math.max(r, g, b) < 200; };
    for (let y = yb; y > yb - 7; y--) runs(y, neutral, 8, (x, e) => { for (; x < e; x++) { px[(y * W + x) * 4 + 3] = 0; removed++; } });
    notes.push(`floor ${removed}px`);
  }

  // muzzle flash
  if (pose.flash) {
    for (const [X, Y] of flashPixels(k, pose.flash.old)) px[L(X, Y) * 4 + 3] = 0;
    const k5 = keyed[5];
    for (const [X, Y] of flashPixels(k5, pose.flash.from)) {
      const s = (Y * k5.w + X) * 4, t = L(X + SHEET5_TO_4[0], Y + SHEET5_TO_4[1]) * 4;
      px[t] = k5.d[s]; px[t + 1] = k5.d[s + 1]; px[t + 2] = k5.d[s + 2]; px[t + 3] = 255;
    }
    notes.push('flash replaced from sheet 5');
  }
  if (pose.rotatedFlash) {
    const k5 = keyed[5], ang = DOWN_BARREL_DEG * Math.PI / 180;
    const cos = Math.cos(ang), sin = Math.sin(ang), [mx, my] = pose.rotatedFlash.at, [fx, fy] = LEVEL_FLASH.muzzle;
    const src = new Set(LEVEL_FLASH.pixels.map(([X, Y]) => Y * k5.w + X));
    for (let Y = my - 70; Y < my + 70; Y++) for (let X = mx - 70; X < mx + 90; X++) {
      const dx = (X - mx) / DOWN_SCALE, dy = (Y - my) / DOWN_SCALE;
      const sx = Math.round(fx + dx * cos + dy * sin), sy = Math.round(fy - dx * sin + dy * cos);
      if (!src.has(sy * k5.w + sx)) continue;
      const lx = X - bx0 + PAD, ly = Y - by0 + PAD;
      if (lx < 0 || ly < 0 || lx >= W || ly >= H) continue;
      const s = (sy * k5.w + sx) * 4, t = (ly * W + lx) * 4;
      px[t] = k5.d[s]; px[t + 1] = k5.d[s + 1]; px[t + 2] = k5.d[s + 2]; px[t + 3] = 255;
    }
    notes.push(`level flash pasted at barrel angle ${(ang * 180 / Math.PI).toFixed(1)}deg`);
  }

  // ear tips cut flat by the top edge of the sheet: close each run with a short taper
  if (by0 === 0) {
    const y = PAD;
    let added = 0;
    for (let x = 0; x < W;) {
      if (!A(y * W + x)) { x++; continue; }
      let e = x; while (e < W && A(y * W + e)) e++;
      for (let a = x + 1, b = e - 1, yy = y - 1; b - a >= 1 && yy > 0; a++, b--, yy--) for (let q = a; q < b; q++) {
        const s = (q === a || q === b - 1) ? (y * W + (q === a ? x : e - 1)) : ((yy + 1) * W + q), t = (yy * W + q) * 4;
        px[t] = px[s * 4]; px[t + 1] = px[s * 4 + 1]; px[t + 2] = px[s * 4 + 2]; px[t + 3] = 255; added++;
      }
      x = e;
    }
    notes.push(`ear tips +${added}px`);
  }

  // keep the body and loose parts that belong to it (shell casing); drop specks and clipped neighbours
  const mask = new Uint8Array(W * H);
  for (let i = 0; i < W * H; i++) mask[i] = A(i) ? 1 : 0;
  const comps = components(W, H, mask).sort((p, q) => q.n - p.n), body = comps[0];
  for (const c of comps) {
    const cut = c.x0 <= PAD || (c.x1 >= W - PAD - 1 && !pose.flash);
    if (c !== body && (pose.bodyOnly || !(c.n >= 40 && !cut && c.y1 < body.y1 - 4))) for (const i of c.members) px[i * 4 + 3] = 0;
  }
  let x0 = W, y0 = H, x1 = -1, y1 = -1;
  for (let i = 0; i < W * H; i++) if (A(i)) { const x = i % W, y = (i / W) | 0; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  const pw = x1 - x0 + 1, ph = y1 - y0 + 1, pd = new Uint8ClampedArray(pw * ph * 4);
  for (let y = 0; y < ph; y++) pd.set(px.subarray(((y + y0) * W + x0) * 4, ((y + y0) * W + x0 + pw) * 4), y * pw * 4);
  fs.writeFileSync(path.join(outDir, pose.name + '.png'), encode({ w: pw, h: ph, d: pd }));
  report.push({ name: pose.name, sheet: pose.sheet, src: [bx0 - PAD + x0, by0 - PAD + y0], w: pw, h: ph, notes });
}
fs.writeFileSync(path.join(outDir, 'raw.json'), JSON.stringify(report, null, 1));
for (const r of report) console.log(`${r.name.padEnd(13)} sheet${r.sheet} @${r.src} ${r.w}x${r.h}  ${r.notes.join('; ')}`);
