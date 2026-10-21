// Step 2 of the fox-sniper pipeline: turns the cleaned poses (export/fox/raw, from slice-fox.js)
// into Godot animation strips for the three aim bands (level / high / low).
//   - every pose is brought to one character size (the sheet rows were drawn at different scales)
//     and placed with its feet on the same point of a square cell
//   - the sheets only contain standing aim/fire poses, so idle sway, run, jump and fall are made
//     here by gently warping each band's aim pose (tail swing, foot steps, body bob)
// usage: node tools/build-fox.js [rawDir=export/fox/raw] [outDir=export/fox/strips]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');
const { components } = require('./fox-lib.js');

const rawDir = process.argv[2] || 'export/fox/raw', outDir = process.argv[3] || 'export/fox/strips';
const CELL = 384, AX = CELL / 2, AY = CELL - 40; // feet centre (AX) and sole line (AY) inside each cell
// size of each sheet row relative to the level row (measured on hat, tail and hair areas)
const BANDS = {
  level: { suffix: '', scale: 1, feetHalf: 36 },
  up: { suffix: '_high', scale: 1 / 0.88, feetHalf: 36 },
  down: { suffix: '_low', scale: 1 / 1.21, feetHalf: 44 },
};

// ── float RGBA layers (premultiplied) ──
const layer = () => new Float32Array(CELL * CELL * 4);
function sample(img, x, y, out, o) { // bilinear
  const x0 = Math.floor(x), y0 = Math.floor(y), fx = x - x0, fy = y - y0;
  for (let c = 0; c < 4; c++) {
    let v = 0;
    for (let j = 0; j < 2; j++) for (let i = 0; i < 2; i++) {
      const xx = x0 + i, yy = y0 + j;
      if (xx < 0 || yy < 0 || xx >= CELL || yy >= CELL) continue;
      v += img[(yy * CELL + xx) * 4 + c] * (i ? fx : 1 - fx) * (j ? fy : 1 - fy);
    }
    out[o + c] = v;
  }
}
function warp(img, back) { // out(q) = img(back(q)); back returns the source point for q
  const out = layer(), p = [0, 0];
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) { back(x, y, p); sample(img, p[0], p[1], out, (y * CELL + x) * 4); }
  return out;
}
function over(top, bottom) {
  const out = layer();
  for (let i = 0; i < CELL * CELL * 4; i += 4) { const a = top[i + 3]; for (let c = 0; c < 4; c++) out[i + c] = top[i + c] + bottom[i + c] * (1 - a); }
  return out;
}
const smooth = (a, b, v) => { const t = Math.min(1, Math.max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t); };

// raw pose → cell: scaled to the common size, feet centre on (AX, AY)
function place(name, band) {
  const img = decode(path.join(rawDir, name + '.png')), s = band.scale;
  // anchor in the raw pose: centre of the red skirt (x), lowest row under it (y)
  let red = 0, rx = 0;
  for (let y = (img.h * 0.5) | 0; y < img.h; y++) for (let x = 0; x < img.w; x++) {
    const p = (y * img.w + x) * 4, r = img.d[p], g = img.d[p + 1], b = img.d[p + 2];
    if (img.d[p + 3] && r > 90 && g < 70 && b < 70 && r > g * 1.8) { red++; rx += x; }
  }
  const cx = rx / red;
  let yb = -1, f0 = 1e9, f1 = -1;
  const xa = Math.max(0, (cx - band.feetHalf) | 0), xb = Math.min(img.w, cx + band.feetHalf);
  for (let y = img.h - 1; y >= 0 && yb < 0; y--) for (let x = xa; x < xb; x++) if (img.d[(y * img.w + x) * 4 + 3]) { yb = y; break; }
  for (let y = yb - 4; y <= yb; y++) for (let x = xa; x < xb; x++) if (img.d[(y * img.w + x) * 4 + 3]) { if (x < f0) f0 = x; if (x > f1) f1 = x; }
  const ax = (f0 + f1) / 2, ay = yb + 1;
  const out = layer();
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    // cell pixel centre → raw pose coordinates
    const sx = (x + 0.5 - AX) / s + ax - 0.5, sy = (y + 0.5 - AY) / s + ay - 0.5;
    const x0 = Math.floor(sx), y0 = Math.floor(sy), fx = sx - x0, fy = sy - y0, o = (y * CELL + x) * 4;
    for (let j = 0; j < 2; j++) for (let i = 0; i < 2; i++) {
      const xx = x0 + i, yy = y0 + j;
      if (xx < 0 || yy < 0 || xx >= img.w || yy >= img.h) continue;
      const p = (yy * img.w + xx) * 4, wgt = (i ? fx : 1 - fx) * (j ? fy : 1 - fy) * img.d[p + 3] / 255;
      out[o] += img.d[p] * wgt; out[o + 1] += img.d[p + 1] * wgt; out[o + 2] += img.d[p + 2] * wgt; out[o + 3] += wgt;
    }
  }
  return out;
}

// tail of an aim pose: the fur-coloured blob behind the body, plus its outline
function tailOf(img) {
  const fur = new Uint8Array(CELL * CELL);
  for (let y = AY - 80; y < AY; y++) for (let x = 0; x < AX - 12; x++) {
    const o = (y * CELL + x) * 4, a = img[o + 3];
    if (a < 0.5) continue;
    const r = img[o] / a, g = img[o + 1] / a, b = img[o + 2] / a;
    if ((r > 185 && g > 100 && g < 200 && b < 130 && r - b > 70) || (r > 205 && g > 185 && b > 140)) fur[y * CELL + x] = 1;
  }
  const blob = components(CELL, CELL, fur, 30).sort((p, q) => q.n - p.n)[0];
  // solid region: close small gaps, fill enclosed holes, then take 2px of surrounding outline
  let m = new Uint8Array(CELL * CELL);
  for (const i of blob.members) m[i] = 1;
  const morph = (src, r, grow) => {
    const out = new Uint8Array(CELL * CELL);
    for (let y = r; y < CELL - r; y++) for (let x = r; x < CELL - r; x++) {
      let hit = !grow;
      for (let dy = -r; dy <= r && hit !== grow; dy++) for (let dx = -r; dx <= r; dx++) if (dx * dx + dy * dy <= r * r && !!src[(y + dy) * CELL + x + dx] === grow) { hit = grow; break; }
      out[y * CELL + x] = hit ? 1 : 0;
    }
    return out;
  };
  m = morph(morph(m, 3, true), 3, false);
  const outside = new Uint8Array(CELL * CELL), st = [0];
  while (st.length) {
    const i = st.pop();
    if (i < 0 || i >= CELL * CELL || outside[i] || m[i]) continue;
    outside[i] = 1;
    const x = i % CELL;
    if (x > 0) st.push(i - 1); if (x < CELL - 1) st.push(i + 1); st.push(i - CELL, i + CELL);
  }
  m = morph(outside.map((v) => 1 - v), 3, true);
  const mask = new Float32Array(CELL * CELL);
  for (let i = 0; i < CELL * CELL; i++) mask[i] = m[i] && img[i * 4 + 3] > 0 ? 1 : 0;
  // thin leftovers of the tail outline (not part of the solid body) go with the tail too
  const rest = new Uint8Array(CELL * CELL);
  for (let i = 0; i < CELL * CELL; i++) rest[i] = !mask[i] && img[i * 4 + 3] > 0.05 ? 1 : 0;
  const solid = morph(morph(rest, 2, false), 2, true), nearTail = morph(m, 6, true);
  for (let i = 0; i < CELL * CELL; i++) if (rest[i] && !solid[i] && nearTail[i]) mask[i] = 1;
  // where it joins the body: right side, a little below the middle
  const base = [blob.x1 - 3, blob.y0 + (blob.y1 - blob.y0) * 0.68];
  // under-paint: what shows when the tail swings away from the body — the neighbouring body colour, 6px deep
  const under = layer();
  for (let y = 8; y < CELL - 8; y++) for (let x = 8; x < CELL - 8; x++) {
    const i = y * CELL + x;
    if (!mask[i] || Math.hypot(x - base[0], y - base[1]) > 34) continue; // only near the root: further out a gap is fine
    let best = 50;
    for (let dy = -6; dy <= 6; dy++) for (let dx = -6; dx <= 6; dx++) {
      const j = (y + dy) * CELL + x + dx, dd = dx * dx + dy * dy;
      if (dd >= best || dd > 36 || mask[j] || !solid[j] || img[j * 4 + 3] < 0.9) continue;
      best = dd;
      for (let c = 0; c < 4; c++) under[i * 4 + c] = img[j * 4 + c];
    }
  }
  return { mask, under, base, box: [blob.x0, blob.y0, blob.x1, blob.y1] };
}

// The tail of an aim pose as its own layer, swung around its base (ang in rad, + lifts the tip).
// The swing fades in with distance from the base, so the root stays where it joins the body.
function swingTail(img, tail, ang) {
  const tl = layer();
  for (let i = 0; i < CELL * CELL; i++) if (tail.mask[i]) for (let c = 0; c < 4; c++) tl[i * 4 + c] = img[i * 4 + c];
  if (ang === 0) return tl;
  const [bx, by] = tail.base;
  return warp(tl, (x, y, p) => {
    const dx = x - bx, dy = y - by, a = -ang * smooth(3, 32, Math.hypot(dx, dy)), c = Math.cos(a), s = Math.sin(a);
    p[0] = bx + dx * c - dy * s; p[1] = by + dx * s + dy * c; // inverse of rotating the tip up by a
  });
}

// ── real leg motion: legs from the generated run/jump sheet, under this character's own upper body and tail ──
// the generated character is taller and slimmer: its legs are squashed to this chibi body (wide and short)
const LEG_DIR = 'export/fox/raw6', LEG_SX = 0.8, LEG_SY = 0.54, WAIST = 46, HIP_X = AX - 4;

// legs of a generated frame: hakama and feet. Its tail is left behind (the character keeps her own tail),
// and so is everything else in it, which belongs to a different-looking character.
function lowerOf(name) {
  const img = decode(path.join(LEG_DIR, name + '.png')), { w, h, d } = img, N = w * h;
  const red = new Uint8Array(N), fur = new Uint8Array(N);
  for (let i = 0; i < N; i++) {
    if (!d[i * 4 + 3]) continue;
    const r = d[i * 4], g = d[i * 4 + 1], b = d[i * 4 + 2];
    // hakama red has equal green and blue; the brown rim of the tail does not
    if (r > 90 && g < 90 && b < 90 && r > 1.5 * Math.max(g, b) && g < 0.45 * r && g - b < 28) red[i] = 1;
    else if (r > 110 && r - b > 60 && g > 0.38 * r && g < 0.8 * r && b < 125) fur[i] = 1;
  }
  const mask = new Uint8Array(N); // 1 hakama, 2 feet
  let y0 = h, y1 = 0, cx = 0, cy = 0, n = 0;
  for (const c of components(w, h, red, 120)) {
    if ((c.y0 + c.y1) / 2 < h * 0.45) continue; // mask markings, eyes
    for (const i of c.members) { mask[i] = 1; cx += i % w; cy += (i / w) | 0; n++; }
    y0 = Math.min(y0, c.y0); y1 = Math.max(y1, c.y1);
  }
  cx /= n; cy /= n;
  // the tail: the big fur piece below the hat, its pale tip, and a 3px margin for its outline
  const tail = components(w, h, fur, 200).filter((c) => (c.y0 + c.y1) / 2 > h * 0.4).sort((p, q) => q.n - p.n)[0];
  const keepOut = new Uint8Array(N);
  let far = 0, front = tail.members.slice();
  for (const i of tail.members) { keepOut[i] = 1; far = Math.max(far, Math.hypot(i % w - cx, ((i / w) | 0) - cy)); }
  while (front.length) {
    const i = front.pop();
    for (const j of [i - 1, i + 1, i - w, i + w]) {
      if (j < 0 || j >= N || keepOut[j] || !d[j * 4 + 3]) continue;
      const r = d[j * 4], g = d[j * 4 + 1], b = d[j * 4 + 2];
      if (r > 200 && g > 180 && b > 140 && Math.hypot(j % w - cx, ((j / w) | 0) - cy) > far * 0.6) { keepOut[j] = 1; front.push(j); }
    }
  }
  for (let pass = 0; pass < 3; pass++) {
    const grow = [];
    for (let i = w; i < N - w; i++) if (!keepOut[i] && (keepOut[i - 1] || keepOut[i + 1] || keepOut[i - w] || keepOut[i + w])) grow.push(i);
    for (const i of grow) keepOut[i] = 1;
  }
  // feet: whatever hangs below the hakama, reached from it within a few pixels
  front = [];
  for (let i = 0; i < N; i++) if (mask[i] === 1) front.push(i);
  for (let step = 0; step < 30 && front.length; step++) {
    const next = [];
    for (const i of front) for (const j of [i - 1, i + 1, i - w, i + w]) {
      if (j < 0 || j >= N || mask[j] || keepOut[j] || !d[j * 4 + 3] || ((j / w) | 0) < y0 + (y1 - y0) * 0.45) continue;
      mask[j] = 2; next.push(j);
    }
    front = next;
  }
  for (let pass = 0; pass < 2; pass++) { // dark outline around those parts (next to the tail: only what touches the hakama itself)
    const add = [];
    for (let i = w; i < N - w; i++) {
      if (mask[i] || !d[i * 4 + 3] || Math.max(d[i * 4], d[i * 4 + 1], d[i * 4 + 2]) > 85) continue;
      const m = mask[i - 1] || mask[i + 1] || mask[i - w] || mask[i + w];
      if (m && (!keepOut[i] || (pass === 0 && (red[i - 1] || red[i + 1] || red[i - w] || red[i + w])))) add.push([i, m]);
    }
    for (const [i, m] of add) mask[i] = m;
  }
  // holes inside those parts (shading that matched no colour test) belong to them too
  const outside = new Uint8Array(N), st = [];
  for (let x = 0; x < w; x++) st.push(x, (h - 1) * w + x);
  for (let y = 0; y < h; y++) st.push(y * w, y * w + w - 1);
  while (st.length) {
    const i = st.pop();
    if (i < 0 || i >= N || outside[i] || mask[i]) continue;
    outside[i] = 1;
    const x = i % w;
    if (x > 0) st.push(i - 1); if (x < w - 1) st.push(i + 1); st.push(i - w, i + w);
  }
  for (let i = w; i < N - w; i++) if (!mask[i] && !outside[i] && d[i * 4 + 3] && !keepOut[i]) mask[i] = mask[i - 1] || mask[i - w] || 1;
  // hip: the first row where the hakama is properly wide (thin bits above it are trim and folds)
  const rowW = new Int32Array(h), rowX = new Float64Array(h);
  let low = 0;
  for (let i = 0; i < N; i++) {
    const y = (i / w) | 0;
    if (mask[i] === 1) { rowW[y]++; rowX[y] += i % w; }
    if (mask[i] && y > low) low = y;
  }
  let hipY = y0;
  while (hipY < y1 && rowW[hipY] < 22) hipY++;
  let hx = 0, hn = 0;
  for (let y = hipY; y < Math.min(h, hipY + 5); y++) { hx += rowX[y]; hn += rowW[y]; }
  return { w, h, d, mask, hip: [hx / hn, hipY], legLen: low - hipY + 1 };
}

// the lower body scaled into a cell with its hip at (cx, cy)
// shear > 0 pulls the feet back under the body (the generated falling poses kick the legs far forward)
function placeLower(lower, sx0, sy0, cx, cy, shear = 0) {
  const out = layer(), { w, h, d, mask, hip } = lower, K = 3;
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const o = (y * CELL + x) * 4;
    for (let j = 0; j < K; j++) for (let i = 0; i < K; i++) { // 3×3 supersampling (the frames are shrunk)
      const sy = Math.floor((y + (j + 0.5) / K - cy) / sy0 + hip[1]), sx = Math.floor((x + (i + 0.5) / K - cx) / sx0 + hip[0] + shear * (sy - hip[1]));
      if (sx < 0 || sy < 0 || sx >= w || sy >= h || !mask[sy * w + sx]) continue;
      const p = (sy * w + sx) * 4;
      out[o] += d[p] / (K * K); out[o + 1] += d[p + 1] / (K * K); out[o + 2] += d[p + 2] / (K * K); out[o + 3] += 1 / (K * K);
    }
  }
  return out;
}

// an aim pose without its own tail, hakama and feet.
// Below the waist only the hanging sleeve (light), the hair and a lowered rifle (neutral dark, solid) stay.
function upperOf(img, tail) {
  const keep = new Uint8Array(CELL * CELL), zone = new Uint8Array(CELL * CELL);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const i = y * CELL + x, o = i * 4, a = img[o + 3];
    if (a <= 0.02 || tail.mask[i]) continue;
    const hgt = AY - y, dx = x - AX;
    if (hgt >= WAIST + 4 || Math.abs(dx) > 56) { keep[i] = 1; continue; }
    zone[i] = 1;
    const r = img[o] / a, g = img[o + 1] / a, b = img[o + 2] / a, mx = Math.max(r, g, b), sat = mx - Math.min(r, g, b);
    const light = mx - sat > 105 && sat < 75 && !(r > 165 && r - b > 45 && hgt < 30) && hgt >= 10; // sleeve, not skin or sandals
    const neutral = sat < 30 && mx < 185;                                                           // hair, rifle, outlines
    // the last rows hold only feet and floor leftovers; the long hair on the left is all that stays there
    if (hgt >= 14 && (light || neutral)) keep[i] = 1; // the last rows hold only feet and floor leftovers
  }
  // thin dark leftovers (outlines of the removed hakama and legs) go; solid pieces stay
  const solid = new Uint8Array(CELL * CELL);
  for (let y = 2; y < CELL - 2; y++) for (let x = 2; x < CELL - 2; x++) {
    const i = y * CELL + x;
    if (!keep[i]) continue;
    let n = 0;
    for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) n += keep[i + dy * CELL + dx];
    solid[i] = n >= 17 ? 1 : 0;
  }
  const out = layer();
  for (let y = 2; y < CELL - 2; y++) for (let x = 2; x < CELL - 2; x++) {
    const i = y * CELL + x;
    if (!keep[i]) continue;
    if (zone[i]) { let near = 0; for (let dy = -1; dy <= 1 && !near; dy++) for (let dx = -1; dx <= 1; dx++) if (solid[i + dy * CELL + dx]) { near = 1; break; } if (!near) continue; }
    for (let c = 0; c < 4; c++) out[i * 4 + c] = img[i * 4 + c];
  }
  return out;
}

// drops loose crumbs (pieces smaller than `min` px) left by the cutting
function crumbs(img, min) {
  const solid = new Uint8Array(CELL * CELL);
  for (let i = 0; i < CELL * CELL; i++) solid[i] = img[i * 4 + 3] > 0.1 ? 1 : 0;
  for (const c of components(CELL, CELL, solid)) if (c.n < min) for (const i of c.members) img.fill(0, i * 4, i * 4 + 4);
  return img;
}

function toStrip(frames) {
  const w = CELL * frames.length, d = new Uint8ClampedArray(w * CELL * 4);
  frames.forEach((f, k) => {
    for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
      const o = (y * CELL + x) * 4, a = f[o + 3], t = (y * w + k * CELL + x) * 4;
      if (a < 1 / 255) continue;
      d[t] = f[o] / a; d[t + 1] = f[o + 1] / a; d[t + 2] = f[o + 2] / a; d[t + 3] = a * 255;
    }
  });
  return { w, h: CELL, d };
}

// The game draws the character as two layers so the rifle can follow the aim:
//   lower (outDir)        legs + tail — the same for every aim direction: idle, run, jump, fall
//   upper (outDir/upper)  head, torso, arms, rifle — turned around the hip by the game: aim, shoot (per band), hurt
fs.mkdirSync(path.join(outDir, 'upper', 'gun'), { recursive: true });
const LEGS = {};
for (const f of fs.readdirSync(LEG_DIR)) if (/^(run|jump)_\d+\.png$/.test(f)) LEGS[f.slice(0, -4)] = lowerOf(f.slice(0, -4));
const DEG = Math.PI / 180, meta = { cell: CELL, feet: [AX, AY], hip: [HIP_X, AY - WAIST], gunPivot: {}, lower: {}, upper: {}, gun: {} };
const save = (group, name, frames) => {
  fs.writeFileSync(path.join(outDir, { lower: '', upper: 'upper', gun: 'upper/gun' }[group], name + '.png'), encode(toStrip(frames)));
  meta[group][name] = frames.length;
};

// charm hanging from the muzzle: only two of the source poses have it and it vanishes in the shot frames → removed
const CHARM = {
  level: (x, y) => x >= 305 && x < 323 && y >= 279 && y < 310,
  up: (x, y) => x >= 294.5 && x < 311 && y < 273 && y > 244.4 - 0.478 * (x - 293.2) + 2.5,
};
// muzzle tip of each aim pose (cell px) and barrel direction (y down): where the flash sits and the recoil pushes
const MUZZLE = { level: [331, 271, 0], up: [314.4, 232.4, -22], down: [294, 338, 30] };
const placed = (name, bandName) => {
  const img = place(name, BANDS[bandName]), charm = /_aim$/.test(name) && CHARM[bandName];
  if (charm) for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) if (charm(x, y)) img.fill(0, (y * CELL + x) * 4, (y * CELL + x) * 4 + 4);
  return img;
};
const upperPose = (name, bandName) => { const img = placed(name, bandName); return crumbs(upperOf(img, tailOf(img)), 60); };
function move(img, dx, dy) { // whole-pixel shift
  const out = layer(), mx = Math.round(dx), my = Math.round(dy);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const sx = x - mx, sy = y - my;
    if (sx >= 0 && sy >= 0 && sx < CELL && sy < CELL) for (let c = 0; c < 4; c++) out[(y * CELL + x) * 4 + c] = img[(sy * CELL + sx) * 4 + c];
  }
  return out;
}
// muzzle flash and ejected casing of a fire frame, moved onto the aim pose's muzzle.
// The fire frames themselves are not used: they redraw mask, hat and rifle slightly differently,
// which made the head jump for one frame on every shot.
function shotExtras(bandName) {
  const fire = upperPose(bandName + '_fire', bandName), [mx, my, deg] = MUZZLE[bandName];
  const dir = [Math.cos(deg * DEG), Math.sin(deg * DEG)], warm = new Uint8Array(CELL * CELL), solid = new Uint8Array(CELL * CELL);
  let core = -1, top = 0;
  for (let i = 0; i < CELL * CELL; i++) {
    const a = fire[i * 4 + 3];
    if (a < 0.5) continue;
    solid[i] = 1;
    const r = fire[i * 4] / a, g = fire[i * 4 + 1] / a, b = fire[i * 4 + 2] / a;
    if (r > 150 && r - b > 22 && i % CELL > AX + 60) { warm[i] = 1; if (r + g + b > top) { top = r + g + b; core = i; } }
  }
  const proj = (i) => (i % CELL) * dir[0] + ((i / CELL) | 0) * dir[1];
  const blob = components(CELL, CELL, warm).find((c) => c.members.includes(core)).members.filter((i) => proj(i) > proj(core) - 14);
  // enclosed white-hot pixels belong to the flash too
  const inFlash = new Uint8Array(CELL * CELL);
  for (const i of blob) inFlash[i] = 1;
  for (const i of blob) for (const j of [i - 1, i + 1, i - CELL, i + CELL]) if (solid[j] && !inFlash[j] && Math.min(fire[j * 4], fire[j * 4 + 1], fire[j * 4 + 2]) > 200) { inFlash[j] = 1; blob.push(j); }
  const base = Math.min(...blob.map(proj));
  let bx = 0, by = 0, bn = 0;
  for (const i of blob) if (proj(i) < base + 2.5) { bx += i % CELL; by += (i / CELL) | 0; bn++; }
  const flash = layer();
  for (const i of blob) for (let c = 0; c < 4; c++) flash[i * 4 + c] = fire[i * 4 + c];
  const extras = move(flash, mx - 2 * dir[0] - bx / bn, my - 2 * dir[1] - by / bn);
  // casing: the small loose piece near the scope
  const body = components(CELL, CELL, solid).sort((p, q) => q.n - p.n);
  for (const c of body.slice(1)) if (c.n >= 40 && c.n < 400 && c.y1 < AY - 70 && !c.members.some((i) => inFlash[i])) for (const i of c.members) for (let k = 0; k < 4; k++) extras[i * 4 + k] = fire[i * 4 + k];
  return { extras, dir };
}
// Every aim pose in two pieces: the rifle (with the hands on it) and the body behind it. The game leans the
// upper body only a little and turns the rifle the rest of the way around the shoulder, so the torso does
// not swing about the waist and she can aim straight up or down. All outlines are traced by hand on the
// placed aim poses (cell px).
//   poly: rifle + hands   bed: the part of it lying over the body (filled in behind; the rest is over air)
//   pivot: shoulder, where the rifle turns
const GUN = {
  level: {
    pivot: [212, 274],
    poly: [[211, 269], [222, 266], [222, 253], [240, 250], [262, 249], [275, 251], [276, 263], [272, 266], [284, 265], [306, 266], [307, 262],
      [332, 262], [333, 279], [307, 279], [305, 284], [298, 286], [272, 292], [253, 292], [253, 295], [241, 295], [234, 292], [224, 288],
      [212, 287], [211, 278]],
    bed: [[211, 269], [222, 266], [222, 253], [232, 251], [232, 266], [246, 270], [246, 295], [234, 292], [224, 288], [212, 287], [211, 278]],
  },
  up: {
    pivot: [200, 276],
    poly: [[200, 273], [216, 268], [216, 256], [214, 251], [222, 248], [236, 238], [241, 233], [252, 231], [261, 236], [262, 243],
      [270, 241], [290, 235], [309, 222], [318, 227], [318, 238], [309, 245], [296, 253], [286, 258], [272, 263], [265, 270], [262, 276],
      [252, 284], [240, 286], [229, 283], [228, 288], [212, 289], [203, 283]],
    bed: [[200, 273], [216, 268], [216, 256], [214, 251], [222, 248], [236, 238], [244, 234], [240, 262], [232, 289], [212, 289], [203, 283]],
  },
  down: {
    pivot: [204, 282],
    poly: [[197, 274], [207, 272], [217, 271], [237, 276], [250, 285], [254, 290], [254, 298], [251, 301], [273, 314], [276, 322], [296, 333],
      [297, 340], [291, 345], [281, 340], [268, 332], [264, 334], [259, 333], [247, 326], [240, 320], [238, 324], [231, 325], [230, 319],
      [236, 314], [229, 310], [226, 316], [209, 316], [208, 303], [202, 297], [201, 290], [200, 284], [196, 279]],
    bed: [[196, 279], [197, 274], [207, 272], [217, 271], [228, 274], [228, 310], [226, 316], [209, 316], [208, 303], [202, 297], [201, 290], [200, 284]],
  },
};
function inPoly(poly, x, y) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i], [xj, yj] = poly[j];
    if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}
function splitGun(img, { poly, bed }) {
  const gun = layer(), body = layer(), taken = new Uint8Array(CELL * CELL);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const i = y * CELL + x, o = i * 4;
    if (img[o + 3] <= 0) continue;
    const into = inPoly(poly, x + 0.5, y + 0.5) ? gun : body;
    if (into === gun) taken[i] = 1;
    for (let c = 0; c < 4; c++) into[o + c] = img[o + c];
  }
  // behind the rifle: the nearest body colour (straw of the brim, hair, sleeve) carried into the hole
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const i = y * CELL + x;
    if (!taken[i] || !inPoly(bed, x + 0.5, y + 0.5)) continue;
    let best = 1e9, from = -1;
    for (let dy = -24; dy <= 24; dy++) for (let dx = -24; dx <= 24; dx++) {
      const j = (y + dy) * CELL + x + dx, dd = dx * dx + dy * dy;
      if (dd < best && !taken[j] && img[j * 4 + 3] > 0.9) { best = dd; from = j; }
    }
    if (from >= 0) for (let c = 0; c < 4; c++) body[i * 4 + c] = img[from * 4 + c];
  }
  return { body: crumbs(body, 80), gun: crumbs(gun, 80) }; // rim pixels left on the wrong side of the traced outline
}

const uppers = {}, guns = {};
for (const bandName of Object.keys(BANDS)) {
  const aimPose = upperPose(bandName + '_aim', bandName), { extras, dir } = shotExtras(bandName);
  // shot: the same drawing pushed back along the barrel — 6px with the flash, 3px, then back on target
  const shot = (img, withFlash) => ({ aim: img, fire: move(withFlash ? over(extras, img) : img, -6 * dir[0], -6 * dir[1]), recoil: move(img, -3 * dir[0], -3 * dir[1]) });
  const { body, gun } = splitGun(aimPose, GUN[bandName]);
  uppers[bandName] = shot(body, false);
  uppers[bandName].whole = aimPose; // body and rifle together: what the pose covers
  guns[bandName] = shot(gun, true);
}
// hip pad: hakama colour under the waist, so no hole opens when the upper body leans.
// It only exists where every upper body covers it, so it never shows while she stands straight.
const pad = layer();
for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
  const i = y * CELL + x, e = ((x - HIP_X) / 24) ** 2 + ((y - (AY - WAIST + 8)) / 14) ** 2;
  if (e > 1 || !Object.values(uppers).every((u) => u.aim[i * 4 + 3] > 0.9)) continue;
  const c = e > 0.78 ? [58, 16, 16] : [138, 34, 34];
  pad[i * 4] = c[0]; pad[i * 4 + 1] = c[1]; pad[i * 4 + 2] = c[2]; pad[i * 4 + 3] = 1;
}

const aim = placed('level_aim', 'level'), tail = tailOf(aim), upperL = uppers.level.whole;
// The art only shows the parts of the hakama that the sleeves and hair leave free. Once the upper body
// leans, the rest must exist too: every row between the outermost red pixels is filled in behind
// (rows from hMin up to the waist, closing to a narrow waistband at the top).
function fillHakama(img, hMin) {
  const span = [];
  for (let hgt = hMin; hgt <= WAIST; hgt++) {
    const y = AY - hgt;
    let x0 = CELL, x1 = -1;
    for (let x = 0; x < CELL; x++) {
      const o = (y * CELL + x) * 4, a = img[o + 3];
      if (a < 0.5 || Math.abs(x - AX) > 62) continue;
      const r = img[o] / a, g = img[o + 1] / a, b = img[o + 2] / a;
      if (r > 70 && g < 95 && b < 95 && r > 1.45 * Math.max(g, b)) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
    }
    span.push(x1 < 0 ? null : [x0, x1]);
  }
  const top = span.length - 1;
  for (let k = 0; k <= top; k++) { // rows without visible red take the row below; the top rows narrow to the waistband
    if (!span[k]) span[k] = k > 0 && span[k - 1] ? span[k - 1].slice() : [HIP_X - 16, HIP_X + 16];
    const t = smooth(top - 12, top, k);
    span[k] = [span[k][0] + (HIP_X - 15 - span[k][0]) * t, span[k][1] + (HIP_X + 15 - span[k][1]) * t];
  }
  const fill = layer();
  for (let k = 0; k <= top; k++) {
    const y = AY - (hMin + k), [x0, x1] = span[k];
    for (let x = Math.round(x0); x <= Math.round(x1); x++) {
      const edge = x - x0 < 1.5 || x1 - x < 1.5 || k === top, c = edge ? [58, 16, 16] : [138, 34, 34], o = (y * CELL + x) * 4;
      fill[o] = c[0]; fill[o + 1] = c[1]; fill[o + 2] = c[2]; fill[o + 3] = 1;
    }
  }
  return over(img, fill);
}
// every lower frame: legs over her own tail (swung by tailDeg), the hidden hakama filled in behind
const lowerLayer = (img, hMin, tailDeg) => crumbs(over(over(fillHakama(img, hMin), pad), swingTail(aim, tail, tailDeg * DEG)), 150);
// standing legs: what is left of the level pose once its upper body is taken off
const standing = (img) => {
  const out = layer();
  for (let i = 0; i < CELL * CELL; i++) if (upperL[i * 4 + 3] <= 0 && !tail.mask[i]) for (let c = 0; c < 4; c++) out[i * 4 + c] = img[i * 4 + c];
  return out;
};
// generated legs: the hip always sits at the same point, so the upper body needs no per-frame offset.
// Grounded frames are stretched or squashed a little so the lowest foot touches the sole line.
const legs = (name, grounded, shear = 0) => {
  const l = LEGS[name], sy = grounded ? Math.min(0.58, Math.max(0.44, WAIST / l.legLen)) : LEG_SY;
  return placeLower(l, LEG_SX, sy, HIP_X, AY - WAIST, shear);
};
const legsOf = standing(aim);
// the tail is the same drawing in every animation: a slow sway while standing, streaming back on the run,
// trailing down while rising and lifted while falling
save('lower', 'idle', [0, 1, 2, 3, 4, 5].map((k) => lowerLayer(legsOf, 14, 4 * Math.sin(k * Math.PI / 3))));
save('lower', 'run', [0, 1, 2, 3, 4, 5].map((k) => lowerLayer(legs('run_' + k, k % 3 !== 2), WAIST - 12, -15 + 6 * Math.sin(k * 2 * Math.PI / 3)))); // contact, push off, mid-air, ×2
save('lower', 'jump', [6, 7].map((k, n) => lowerLayer(legs('jump_' + k, false), WAIST - 12, [-22, -27][n])));
save('lower', 'fall', [8, 9].map((k, n) => lowerLayer(legs('jump_' + k, false, 0.35), WAIST - 12, [18, 24][n])));

for (const [bandName, band] of Object.entries(BANDS)) {
  const u = uppers[bandName];
  save('upper', 'aim' + band.suffix, [u.aim]);
  // the shot is instant, so the flash frame comes first: fire → recoil → back on target
  save('upper', 'shoot' + band.suffix, [u.fire, u.recoil, u.aim]);
  const g = guns[bandName];
  save('gun', 'aim' + band.suffix, [g.aim]);
  save('gun', 'shoot' + band.suffix, [g.fire, g.recoil, g.aim]);
  meta.gunPivot[band.suffix] = GUN[bandName].pivot;
}
// flinch: the wincing face of the downward shot, without its muzzle flash
save('upper', 'hurt', [upperPose('down_wince', 'down')]);
fs.writeFileSync(path.join(outDir, 'strips.json'), JSON.stringify(meta, null, 1));
console.log(JSON.stringify(meta));
