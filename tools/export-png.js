// Writes the sprite sheet and Godot-ready 48px horizontal strips as PNG.
// usage: node tools/export-png.js <outDir> [--preview <dir> <scale>]
'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const core = require('../sprite-core.js');

const CRC = new Uint32Array(256).map((_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = CRC[(c ^ b) & 255] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png(buf) {
  const { w, h, d } = buf;
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    Buffer.from(d.buffer, d.byteOffset + y * w * 4, w * 4).copy(raw, y * (w * 4 + 1) + 1);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0)),
  ]);
}

// upscaled copy on a dark checker with frame borders, for eyeballing
function preview(src, scale) {
  const out = new core.Buf(src.w * scale, src.h * scale);
  for (let y = 0; y < out.h; y++) for (let x = 0; x < out.w; x++) {
    const sx = Math.floor(x / scale), sy = Math.floor(y / scale);
    const check = ((sx >> 2) + (sy >> 2)) & 1 ? [34, 30, 48] : [28, 24, 40];
    const edge = (sx % 48 === 0 && x % scale === 0) || (sy % 48 === 0 && y % scale === 0);
    out.set(x, y, edge ? [90, 80, 120] : check);
    const i = (sy * src.w + sx) * 4;
    if (src.d[i + 3]) out.set(x, y, [src.d[i], src.d[i + 1], src.d[i + 2]], src.d[i + 3] / 255);
  }
  return out;
}

const outDir = process.argv[2] || 'export';
fs.mkdirSync(outDir, { recursive: true });
const sheet = core.sheet();
fs.writeFileSync(path.join(outDir, 'spirit_sniper_sheet.png'), png(sheet));
for (const a of core.ANIMS) fs.writeFileSync(path.join(outDir, a.file), png(core.strip(a.key)));
console.log('wrote', outDir, sheet.w + 'x' + sheet.h, core.ANIMS.map((a) => `${a.file} ${a.frames * 48}x48`).join(', '));

const pi = process.argv.indexOf('--preview');
if (pi > 0) {
  const dir = process.argv[pi + 1], scale = +process.argv[pi + 2] || 6;
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'sheet_preview.png'), png(preview(sheet, scale)));
  for (const a of core.ANIMS) fs.writeFileSync(path.join(dir, a.key + '_preview.png'), png(preview(core.strip(a.key), scale)));
  console.log('previews in', dir);
}
