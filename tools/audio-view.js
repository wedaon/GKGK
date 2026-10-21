// 소리 확인용 그림: WAV 마다 파형(위) + 스펙트로그램(아래)을 그리고, 최대·평균 음량을 출력한다.
// usage: node tools/audio-view.js <out.png> <a.wav> [b.wav ...]
'use strict';
const fs = require('fs');
const path = require('path');
const { encode } = require('./png.js');

function readWav(file) {
  const b = fs.readFileSync(file);
  let o = 12, sr = 0, data = null;
  while (o < b.length - 8) {
    const id = b.toString('ascii', o, o + 4), size = b.readUInt32LE(o + 4);
    if (id === 'fmt ') sr = b.readUInt32LE(o + 12);
    if (id === 'data') { data = new Float32Array(size / 2); for (let i = 0; i < data.length; i++) data[i] = b.readInt16LE(o + 8 + i * 2) / 32768; }
    o += 8 + size + (size & 1);
  }
  return { sr, x: data };
}

// 작은 FFT (반복, 2의 거듭제곱)
function fft(re, im) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; } }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = -2 * Math.PI / len, wr = Math.cos(ang), wi = Math.sin(ang);
    for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < len / 2; k++) {
      const ar = re[i + k], ai = im[i + k], br = re[i + k + len / 2] * cr - im[i + k + len / 2] * ci, bi = re[i + k + len / 2] * ci + im[i + k + len / 2] * cr;
      re[i + k] = ar + br; im[i + k] = ai + bi; re[i + k + len / 2] = ar - br; im[i + k + len / 2] = ai - bi;
      const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } }
  }
}

const [, , outFile, ...files] = process.argv;
const W = 600, WH = 60, SH = 120, rowH = WH + SH + 18;
const img = { w: W, h: rowH * files.length, d: new Uint8ClampedArray(W * rowH * files.length * 4) };
const px = (x, y, c) => { if (x < 0 || y < 0 || x >= W || y >= img.h) return; const t = (y * W + x) * 4; img.d[t] = c[0]; img.d[t + 1] = c[1]; img.d[t + 2] = c[2]; img.d[t + 3] = 255; };
for (let i = 0; i < img.d.length; i += 4) { img.d[i] = 16; img.d[i + 1] = 18; img.d[i + 2] = 30; img.d[i + 3] = 255; }
files.forEach((f, k) => {
  const { sr, x } = readWav(f), y0 = k * rowH + 14;
  let peak = 0, sum = 0; for (const v of x) { peak = Math.max(peak, Math.abs(v)); sum += v * v; }
  console.log(path.basename(f).padEnd(18), (x.length / sr).toFixed(2) + 's', 'peak', (20 * Math.log10(peak)).toFixed(1) + 'dB', 'rms', (10 * Math.log10(sum / x.length)).toFixed(1) + 'dB');
  // 파형 (열마다 최대·최소)
  for (let c = 0; c < W; c++) {
    let lo = 1, hi = -1; const a = Math.floor(c / W * x.length), b = Math.floor((c + 1) / W * x.length);
    for (let i = a; i < b; i++) { lo = Math.min(lo, x[i]); hi = Math.max(hi, x[i]); }
    for (let y = Math.round((1 - hi) * WH / 2); y <= Math.round((1 - lo) * WH / 2); y++) px(c, y0 + y, [120, 200, 255]);
  }
  // 스펙트로그램 (0 ~ 12kHz, 로그 세기)
  const N = 1024;
  for (let c = 0; c < W; c++) {
    const start = Math.floor(c / W * Math.max(1, x.length - N)), re = new Float64Array(N), im = new Float64Array(N);
    for (let i = 0; i < N; i++) re[i] = (x[start + i] || 0) * (0.5 - 0.5 * Math.cos(2 * Math.PI * i / N));
    fft(re, im);
    for (let r = 0; r < SH; r++) {
      const bin = Math.floor((1 - r / SH) * (12000 / sr * N));
      const mag = Math.sqrt(re[bin] ** 2 + im[bin] ** 2), db = 20 * Math.log10(mag + 1e-9);
      const v = Math.max(0, Math.min(1, (db + 30) / 60));
      px(c, y0 + WH + 2 + r, [v * 255, v * v * 200, (1 - v) * v * 300]);
    }
  }
});
fs.writeFileSync(outFile, encode(img));
