// AI 가 뽑은 "픽셀풍" 큰 그림에서 실제 픽셀 격자(한 칸 크기·시작 위치)를 찾는다.
// 열(행)마다 이웃 색 차이의 합을 구하고, 격자 경계에 차이가 몰리는 (칸 크기, 시작점)을 고른다.
// usage: node tools/grid-detect.js <src.png>
'use strict';
const { decode } = require('./png.js');
const im = decode(process.argv[2]);

function profile(axis) {
  const n = axis === 'x' ? im.w : im.h, m = axis === 'x' ? im.h : im.w, e = new Float64Array(n);
  for (let i = 1; i < n; i++) for (let j = 0; j < m; j++) {
    const [x0, y0, x1, y1] = axis === 'x' ? [i - 1, j, i, j] : [j, i - 1, j, i];
    const a = (y0 * im.w + x0) * 4, b = (y1 * im.w + x1) * 4;
    e[i] += Math.abs(im.d[a] - im.d[b]) + Math.abs(im.d[a + 1] - im.d[b + 1]) + Math.abs(im.d[a + 2] - im.d[b + 2]);
  }
  return e;
}
function best(e) {
  const total = e.reduce((s, v) => s + v, 0) / e.length;
  let top = [];
  for (let s = 3; s <= 12; s += 0.01) for (let o = 0; o < s; o += 0.25) {
    let sum = 0, cnt = 0;
    for (let k = 0; ; k++) { const x = Math.round(o + k * s); if (x >= e.length) break; if (x > 0) { sum += e[x]; cnt++; } }
    top.push({ s: +s.toFixed(2), o, score: sum / cnt / total });
  }
  top.sort((a, b) => b.score - a.score);
  return top.slice(0, 5);
}
for (const ax of ['x', 'y']) console.log(ax, JSON.stringify(best(profile(ax))));
