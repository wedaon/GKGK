// Hand-pixelled edit of the PixelLab fox (export/pixellab/try3_dir2.png, 68×68, facing right):
// the rifle she carried on her back becomes a rifle shouldered and aimed forward, the hanging arm goes,
// and the fox ear is coloured orange so it no longer melts into the straw hat.
// Only the palette of the source sprite is used.
// usage: node tools/px-aim.js [out=export/pixellab/aim_level.png]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');

const out = process.argv[2] || 'export/pixellab/aim_level.png';
const img = decode('export/pixellab/try3_dir2.png');
const C = {
  k: [4, 3, 3], K: [17, 13, 6], q: [6, 7, 8], g: [81, 74, 86], G: [157, 148, 153], w: [227, 225, 236], W: [247, 244, 244],
  s: [250, 184, 172], S: [224, 136, 105], b: [187, 95, 68], B: [77, 25, 19], r: [138, 29, 38], e: [4, 58, 139],
  o: [248, 166, 37], h: [249, 204, 115], y: [249, 228, 190], n: [18, 21, 50], j: [15, 6, 3], N: [18, 17, 30],
};
const at = (x, y) => (y * img.w + x) * 4;
const get = (x, y) => { const o = at(x, y); return img.d[o + 3] ? `${img.d[o]},${img.d[o + 1]},${img.d[o + 2]}` : null; };
const put = (x, y, c) => { const o = at(x, y); if (c === '.') { img.d[o + 3] = 0; return; } const v = C[c]; img.d[o] = v[0]; img.d[o + 1] = v[1]; img.d[o + 2] = v[2]; img.d[o + 3] = 255; };
const rect = (x0, y0, x1, y1, c) => { for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) put(x, y, c); };
// ASCII stamp: '_' keeps what is there, any palette letter or '.' replaces it
const stamp = (x0, y0, rows) => rows.forEach((row, j) => [...row].forEach((ch, i) => { if (ch !== '_') put(x0 + i, y0 + j, ch); }));

// 1) ear: straw-yellow pixels inside the ear become fox orange
for (let y = 9; y <= 13; y++) for (let x = 29; x <= 34; x++) if (get(x, y) === C.h.join()) put(x, y, 'o');

// 2) the hanging arm and the rifle end poking out behind the skirt go
rect(38, 40, 41, 48, '.');
// torso front (white top) down to the waist, then the hakama top rows rebuilt without the hand
stamp(30, 33, [
  //0123456789
  '_wwwwwwk',  // y33
  '_wwwwwwk',  // y34
  'kwwwwwwk',  // y35
  'kwwwwwwk',  // y36
  'kwwwwwwk',  // y37
  'kwwwwwwk',  // y38
  'kkkkkkkk',  // y39 waist cord
  'jrrrrrrk',  // y40
  'jrrrrrrk',  // y41
  'jrrrrrrk',  // y42
  'jrrrrrrk',  // y43
  'jrrrrrrk',  // y44
]);

// 3) shouldered rifle, aimed straight ahead, with both arms in wide miko sleeves
//              x=30         x=40         x=50         x=60
stamp(30, 25, [
  '___________qqqqqqqq_______________', // y25 scope top
  '___________qGGggggeq______________', // y26 scope
  '_KKKKKK___qqqqqqqqqq______________', // y27 stock top / scope mount
  'KbbbbbbKqggGGGGggggqqqqqqqqqqqqqqq', // y28 stock + receiver + barrel top
  'KbbbbbbBqgggggggggggGGGGGGGGGGGGgq', // y29
  'KBBBBBBqssqgqqqgBBBBqqqqqqqqqqqqqq', // y30 stock bottom, rear hand, handguard
  '_wwwKKKKssKqqqKwBBBBsss___________', // y31 sleeve, magazine, front hand
  '_wwwwwwwkkkqqqkwwwwkssk___________', // y32 sleeves
  '_wwwwwwwwWWWWWWWwwwk______________', // y33 front sleeve hangs below the forearm (lit fold)
  '_kwwwwwwwwwwwwwwwk________________', // y34
  '__kkkwwwwwwwwwwkk_________________', // y35
  '_____kkkkkkkkkk___________________', // y36
]);
// muzzle brake
stamp(62, 27, ['qqqq', 'qGGq', 'qggq', 'qqqq']);

fs.writeFileSync(out, encode({ w: img.w, h: img.h, d: img.d }));
console.log(out);
