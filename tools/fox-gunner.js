// Turns the "Gunner" of the Forest Gunner pack (RockyMullet, CC-BY 4.0) into the fox shrine-maiden sniper:
//   - the hood is replaced by a straw kasa with fox ears, a small fox mask, black hair and a face
//   - long hair and a fox tail are drawn behind the body
//   - grey shirt → white top, purple trousers → red hakama, grey boots → white tabi, arms → white sleeves
//   - the blue gun becomes a gunmetal sniper rifle with a longer barrel and a scope
// The new parts are drawn once and placed on each frame from where that frame's hood is, so they follow
// the body's bob in every animation.
// usage: node tools/fox-gunner.js <Gunner folder> <outDir> [frame names...]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');
const [, , srcDir, outDir, ...only] = process.argv;

const hex = (r, g, b) => `${r},${g},${b}`;
// source colours → new colours, by body part
const SHIRT = { [hex(103, 112, 139)]: [236, 232, 228], [hex(97, 103, 126)]: [204, 200, 210], [hex(78, 83, 113)]: [172, 168, 188], [hex(131, 140, 162)]: [250, 248, 244] };
const SLEEVE = { [hex(228, 184, 129)]: [236, 232, 228], [hex(229, 174, 120)]: [214, 210, 220], [hex(229, 186, 145)]: [244, 240, 236], [hex(227, 199, 172)]: [252, 250, 248], [hex(214, 153, 105)]: [180, 176, 194], [hex(223, 173, 120)]: [214, 210, 220], [hex(221, 163, 112)]: [200, 196, 208] };
const PANTS = { [hex(127, 59, 134)]: [186, 38, 48], [hex(155, 77, 157)]: [222, 72, 70], [hex(82, 40, 97)]: [122, 22, 34] };
const GUN = { [hex(13, 61, 134)]: [92, 96, 112], [hex(13, 47, 109)]: [58, 60, 72], [hex(15, 77, 163)]: [128, 134, 150], [hex(8, 39, 94)]: [34, 35, 46], [hex(13, 66, 142)]: [74, 78, 94], [hex(12, 55, 122)]: [66, 68, 82] };
const BOOT = { [hex(103, 112, 139)]: [232, 230, 226], [hex(70, 73, 98)]: [70, 44, 40], [hex(131, 140, 162)]: [250, 248, 244] };
const HOOD = new Set([hex(20, 16, 32), hex(103, 112, 139), hex(29, 26, 45), hex(97, 103, 126), hex(78, 83, 113), hex(131, 140, 162)]);

const P = {
  a: [20, 16, 32], S: [236, 196, 116], s: [204, 156, 84], z: [150, 102, 56], O: [236, 132, 48], o: [186, 86, 36], P: [255, 214, 186],
  H: [30, 26, 40], h: [64, 60, 86], F: [246, 206, 170], f: [222, 168, 132], E: [40, 18, 30], R: [196, 44, 56], W: [246, 242, 236], M: [206, 46, 56],
  w: [214, 210, 220],
};
// head, placed with its top-left at (hood left - 5, hood top - 8)
const HEAD = [
  //0123456789012345678901
  '.........aa...........', // 0 hat tip
  '...aa...aSSa....aa....', // 1 ear tips
  '..aOPa.aSSSsa..aPOa...', // 2
  '..aOOOaSSSSssaaOOOa...', // 3
  '...aaaSSSSSsssaaaa....', // 4
  '..aWWaSSSSSssssSa.....', // 5 small fox mask on the hat's side
  '.aWMWaSSSSSsssssSa....', // 6
  'aaWWWasSSSSSsssssSa...', // 7
  'aszaWaszsSSSsssssssSa.', // 8 brim
  'aaaaaaaaaaaaaaaaaaaaaa', // 9 brim underside
  '....aHHHHHHHHHHHa.....', // 10 bangs
  '...aHHHhHHFFFHHFa.....', // 11
  '...aHHHHHHFFFFERFa....', // 12 eye
  '...aHHHHHFFFFFERFa....', // 13
  '...aHHHHHHFFFFFFFa....', // 14
  '....aHHHHHaFFFfFa.....', // 15 chin
  '....aHHHHa.aaaaa......', // 16
];
// long hair hanging down the back, behind the body (same origin as the head)
const BACK_HAIR = [
  '....aHHHHa......', // 14
  '...aHHHHa.......', // 15
  '...aHHHHa.......', // 16
  '..aHHHhHa.......', // 17
  '..aHHHHa........', // 18
  '..aHHHHa........', // 19
  '..aHhHHa........', // 20
  '..aHHHa.........', // 21
  '...aHHa.........', // 22
  '....aa..........', // 23
];
// fox tail behind the hip, curling up and back; bottom-right end tucks behind the hakama
const TAIL = [
  //01234567890123
  '..aaa.........',
  '.aWWWa........',
  'aWWWWa........',
  'aWWOOa........',
  'aOOOOOa.......',
  'aOOOOOOa......',
  'aoOOOOOOa.....',
  '.aoOOOOOOaa...',
  '..aooOOOOOOaa.',
  '...aaooooOOOOa',
  '.....aaaaaoooa',
  '.........aaaa.',
];

function convert(file) {
  const img = decode(file), { w, h, d } = img;
  const at = (x, y) => (y * w + x) * 4, col = (x, y) => hex(d[at(x, y)], d[at(x, y) + 1], d[at(x, y) + 2]);
  const op = (x, y) => x >= 0 && y >= 0 && x < w && y < h && d[at(x, y) + 3] > 0;
  // hood: top opaque row; its left edge three rows lower
  let top = h;
  for (let y = 0; y < h && top === h; y++) for (let x = 0; x < w; x++) if (op(x, y)) { top = y; break; }
  let left = w;
  for (let x = 0; x < w; x++) if (op(x, top + 3)) { left = x; break; }
  const ox = left - 5, oy = top - 8;
  const out = new Uint8ClampedArray(w * h * 4);
  const put = (x, y, c) => { if (x < 0 || y < 0 || x >= w || y >= h) return; const o = at(x, y); out[o] = c[0]; out[o + 1] = c[1]; out[o + 2] = c[2]; out[o + 3] = 255; };
  const stamp = (art, x0, y0, under) => art.forEach((row, j) => [...row].forEach((ch, i) => {
    if (ch === '.') return;
    if (under && out[at(x0 + i, y0 + j) + 3]) return; // behind: only where nothing is drawn yet
    put(x0 + i, y0 + j, P[ch]);
  }));
  // 1) recoloured body without the hood (hood = head colours above the shoulder row)
  const shoulder = top + 9, waist = top + 22, feet = h - 3;
  let gunRight = -1, gunTop = h;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    if (!op(x, y)) continue;
    const c = col(x, y);
    if (y < shoulder && x >= left - 1 && x <= left + 13 && HOOD.has(c)) continue;
    let n = GUN[c] || PANTS[c];
    if (!n && y >= feet) n = BOOT[c];
    if (!n && y < waist) n = SHIRT[c] || SLEEVE[c];
    if (!n && y >= waist && SHIRT[c]) n = [122, 22, 34]; // belt → hakama waistband
    const o = at(x, y);
    put(x, y, n || [d[o], d[o + 1], d[o + 2]]);
    if (GUN[c]) { gunRight = Math.max(gunRight, x); gunTop = Math.min(gunTop, y); }
  }
  // 2) longer barrel and a scope on the rifle
  if (gunRight > 0) {
    const r = gunRight + 1, by = gunTop + 1;
    for (let x = r; x < Math.min(w, r + 9); x++) { put(x, by - 1, P.a); put(x, by, [92, 96, 112]); put(x, by + 1, [58, 60, 72]); put(x, by + 2, P.a); }
    put(Math.min(w - 1, r + 9), by, P.a); put(Math.min(w - 1, r + 9), by + 1, P.a);
    const sx = gunRight - 12; // scope above the receiver
    for (let x = sx; x < sx + 8; x++) { put(x, gunTop - 3, P.a); put(x, gunTop - 2, x === sx + 6 ? [120, 190, 230] : [70, 72, 86]); }
    put(sx - 1, gunTop - 2, P.a); put(sx + 8, gunTop - 2, P.a); put(sx + 2, gunTop - 1, P.a); put(sx + 5, gunTop - 1, P.a);
  }
  // 3) head on top, hair and tail behind
  stamp(HEAD, ox, oy, false);
  stamp(BACK_HAIR, ox, oy + 16, true);
  stamp(TAIL, left - 11, waist - 9, true);
  return { w, h, d: out };
}

fs.mkdirSync(outDir, { recursive: true });
const names = only.length ? only : fs.readdirSync(srcDir).filter((f) => /^Gunner_.*\.png$/.test(f)).map((f) => f.slice(0, -4));
for (const n of names) fs.writeFileSync(path.join(outDir, n.replace('Gunner_', 'Fox_') + '.png'), encode(convert(path.join(srcDir, n + '.png'))));
console.log(names.length, 'frames');
