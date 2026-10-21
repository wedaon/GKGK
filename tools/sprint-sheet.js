// AI 로 뽑은 질주 시트(초록 배경, 가로 6칸, 칸 사이 흰 줄) → 게임 하체 칸 규격(384px 칸, 발 줄 343) 스트립.
// 초록 빼기 → 칸마다 같은 사각형으로 잘라 상대 위치 유지 → 줄여서(면적 평균) 384 칸 바닥 가운데에 놓는다.
// usage: node tools/sprint-sheet.js <src.png> <out.png> [목표 높이(칸 px, 기본 132)] [칸 수 6]
'use strict';
const fs = require('fs');
const { decode, encode } = require('./png.js');

const [, , src, out, targetArg, countArg] = process.argv;
const target = +targetArg || 132, count = +countArg || 6;
const CELL = 384, FEET = 343, CENTER = 192;
const im = decode(src);
const fw = im.w / count;

const isGreen = (r, g, b) => g > 110 && g > r + 50 && g > b + 50;
const isSeparator = (r, g, b) => r > 200 && g > 200 && b > 200;

// 칸마다 초록을 지운 RGBA, 그리고 모든 칸을 합친 몸 범위 (칸 안 상대 좌표)
const frames = [];
let bx0 = 1e9, by0 = 1e9, bx1 = -1, by1 = -1;
for (let k = 0; k < count; k++) {
  const x0 = Math.round(k * fw) + 4, x1 = Math.round((k + 1) * fw) - 4, w = x1 - x0;
  const d = new Uint8ClampedArray(w * im.h * 4);
  for (let y = 0; y < im.h; y++) for (let x = 0; x < w; x++) {
    const o = (y * im.w + x0 + x) * 4, t = (y * w + x) * 4;
    let r = im.d[o], g = im.d[o + 1], b = im.d[o + 2];
    if (isGreen(r, g, b)) continue;
    if (isSeparator(r, g, b) && (x < 3 || x > w - 4)) continue;
    // 가장자리에 남은 초록 기운 빼기
    const m = Math.max(r, b);
    if (g > m + 12) g = m + 12;
    d[t] = r; d[t + 1] = g; d[t + 2] = b; d[t + 3] = 255;
  }
  // 외톨이 점(노이즈) 지우기: 이웃 8칸 중 불투명이 2개 미만
  const keep = new Uint8ClampedArray(d);
  for (let y = 1; y < im.h - 1; y++) for (let x = 1; x < w - 1; x++) {
    if (d[(y * w + x) * 4 + 3] === 0) continue;
    let n = 0;
    for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) if ((i || j) && d[((y + j) * w + x + i) * 4 + 3]) n++;
    if (n < 2) keep[(y * w + x) * 4 + 3] = 0;
  }
  for (let y = 0; y < im.h; y++) for (let x = 0; x < w; x++) if (keep[(y * w + x) * 4 + 3]) {
    bx0 = Math.min(bx0, x); bx1 = Math.max(bx1, x); by0 = Math.min(by0, y); by1 = Math.max(by1, y);
  }
  frames.push({ w, d: keep });
}

// 발 아래쪽 40% 의 가운데를 몸 기준 x 로 (꼬리·끈이 뒤로 길어 전체 가운데는 치우침)
let sx = 0, sn = 0;
for (const f of frames) for (let y = Math.round(by1 - (by1 - by0) * 0.4); y <= by1; y++) for (let x = 0; x < f.w; x++) if (f.d[(y * f.w + x) * 4 + 3]) { sx += x; sn++; }
const anchorX = sx / sn;
const scale = target / (by1 - by0 + 1);
console.log(`몸 범위 ${bx0},${by0} ~ ${bx1},${by1} (높이 ${by1 - by0 + 1}px) → 배율 ${scale.toFixed(3)}, 기준 x ${anchorX.toFixed(1)}`);

const W = CELL * count, outD = new Uint8ClampedArray(W * CELL * 4);
frames.forEach((f, k) => {
  // 칸 좌표 (cx, cy) ← 원본 (anchorX + (cx - CENTER)/scale, by1 + (cy - FEET)/scale) 를 덮는 면적 평균
  for (let cy = 0; cy < CELL; cy++) for (let cx = 0; cx < CELL; cx++) {
    const sxa = anchorX + (cx - CENTER - 0.5) / scale, sxb = anchorX + (cx - CENTER + 0.5) / scale;
    const sya = by1 + (cy - FEET - 0.5) / scale, syb = by1 + (cy - FEET + 0.5) / scale;
    let r = 0, g = 0, b = 0, a = 0, n = 0;
    for (let y = Math.floor(sya); y < Math.ceil(syb); y++) for (let x = Math.floor(sxa); x < Math.ceil(sxb); x++) {
      n++;
      if (x < 0 || y < 0 || x >= f.w || y >= im.h) continue;
      const o = (y * f.w + x) * 4;
      if (!f.d[o + 3]) continue;
      r += f.d[o]; g += f.d[o + 1]; b += f.d[o + 2]; a++;
    }
    if (!a || a / n < 0.35) continue;
    const t = (cy * W + k * CELL + cx) * 4;
    outD[t] = r / a; outD[t + 1] = g / a; outD[t + 2] = b / a; outD[t + 3] = Math.min(255, Math.round(255 * Math.min(1, a / n / 0.7)));
  }
});
fs.writeFileSync(out, encode({ w: W, h: CELL, d: outD }));
console.log(out, W + 'x' + CELL);
