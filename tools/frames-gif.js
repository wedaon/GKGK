// 연속 캡처 PNG(f_000.png …)를 반복 재생 GIF 로: 절반 크기로 줄이고(4점 평균), 프레임 간격은 [간격(1/100초)=2].
// usage: node tools/frames-gif.js <프레임 폴더> <out.gif> [간격=2] [축소=2]
'use strict';
const fs = require('fs');
const path = require('path');
const { decode } = require('./png.js');
const { encodeGif } = require('./gif.js');

const [, , dir, out, delayArg = 2, shrinkArg = 2] = process.argv;
const delay = +delayArg, S = +shrinkArg;
const files = fs.readdirSync(dir).filter(f => /^f_\d+\.png$/.test(f)).sort();
const frames = files.map(f => {
  const im = decode(path.join(dir, f));
  const w = Math.floor(im.w / S), h = Math.floor(im.h / S), d = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const sum = [0, 0, 0];
    for (let dy = 0; dy < S; dy++) for (let dx = 0; dx < S; dx++) {
      const i = ((y * S + dy) * im.w + x * S + dx) * 4;
      sum[0] += im.d[i]; sum[1] += im.d[i + 1]; sum[2] += im.d[i + 2];
    }
    const o = (y * w + x) * 4;
    d[o] = sum[0] / (S * S); d[o + 1] = sum[1] / (S * S); d[o + 2] = sum[2] / (S * S); d[o + 3] = 255;
  }
  return { w, h, d };
});
const delays = frames.map((_, i) => i === frames.length - 1 ? 80 : delay);
fs.writeFileSync(out, encodeGif(frames, delays));
console.log(frames.length, 'frames →', out, fs.statSync(out).size, 'bytes');
