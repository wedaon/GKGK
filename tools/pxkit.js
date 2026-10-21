// 픽셀 그림 도구: 칸(Canvas)에 점·사각형·타원·선·다각형을 찍고, 자동 외곽선과 달빛 테두리를 입힌다.
// 적 스프라이트 생성기(enemy-px.js)가 쓴다. 좌표는 정수 픽셀, 색은 '#rrggbb' 또는 [r,g,b,a].
'use strict';

function rgba(c, a) {
  if (Array.isArray(c)) return a === undefined ? c : [c[0], c[1], c[2], a];
  const n = parseInt(c.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255, a === undefined ? 255 : a];
}

function mix(a, b, t) {
  a = rgba(a); b = rgba(b);
  return [0, 1, 2, 3].map(i => Math.round(a[i] + (b[i] - a[i]) * t));
}

class Canvas {
  constructor(w, h) { this.w = w; this.h = h; this.d = new Uint8ClampedArray(w * h * 4); }
  inside(x, y) { return x >= 0 && y >= 0 && x < this.w && y < this.h; }
  get(x, y) { if (!this.inside(x, y)) return [0, 0, 0, 0]; const o = (y * this.w + x) * 4; return [this.d[o], this.d[o + 1], this.d[o + 2], this.d[o + 3]]; }
  alpha(x, y) { return this.inside(x, y) ? this.d[(y * this.w + x) * 4 + 3] : 0; }
  set(x, y, c) {
    x = Math.round(x); y = Math.round(y);
    if (!this.inside(x, y) || c == null) return;
    const v = rgba(c), o = (y * this.w + x) * 4;
    if (v[3] >= 255 || this.d[o + 3] === 0) { this.d.set(v, o); return; }
    // 반투명은 위에 겹쳐 섞기
    const a = v[3] / 255, b = this.d[o + 3] / 255, out = a + b * (1 - a);
    for (let i = 0; i < 3; i++) this.d[o + i] = (v[i] * a + this.d[o + i] * b * (1 - a)) / out;
    this.d[o + 3] = out * 255;
  }
  clear(x, y) { if (this.inside(x, y)) this.d.fill(0, (y * this.w + x) * 4, (y * this.w + x) * 4 + 4); }
  rect(x, y, w, h, c) { for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) this.set(x + i, y + j, c); }
  // 채운 타원 (중심, 반지름). shade(nx, ny) 가 색을 돌려주면 위치마다 다른 색 (입체 명암용)
  ellipse(cx, cy, rx, ry, c) {
    for (let y = Math.floor(cy - ry); y <= Math.ceil(cy + ry); y++)
      for (let x = Math.floor(cx - rx); x <= Math.ceil(cx + rx); x++) {
        const nx = (x - cx) / (rx + 0.5), ny = (y - cy) / (ry + 0.5);
        if (nx * nx + ny * ny <= 1) this.set(x, y, typeof c === 'function' ? c(nx, ny, x, y) : c);
      }
  }
  line(x0, y0, x1, y1, c, width = 1) {
    x0 = Math.round(x0); y0 = Math.round(y0); x1 = Math.round(x1); y1 = Math.round(y1);
    const dx = Math.abs(x1 - x0), dy = -Math.abs(y1 - y0), sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
    let err = dx + dy;
    for (;;) {
      if (width <= 1) this.set(x0, y0, c);
      else this.rect(x0 - Math.floor((width - 1) / 2), y0 - Math.floor((width - 1) / 2), width, width, c);
      if (x0 === x1 && y0 === y1) break;
      const e2 = 2 * err;
      if (e2 >= dy) { err += dy; x0 += sx; }
      if (e2 <= dx) { err += dx; y0 += sy; }
    }
  }
  // 채운 다각형 (점 목록 [[x,y],...]), 스캔라인
  poly(pts, c) {
    const ys = pts.map(p => p[1]), y0 = Math.floor(Math.min(...ys)), y1 = Math.ceil(Math.max(...ys));
    for (let y = y0; y <= y1; y++) {
      const xs = [], yc = y + 0.5;
      for (let i = 0; i < pts.length; i++) {
        const [ax, ay] = pts[i], [bx, by] = pts[(i + 1) % pts.length];
        if ((ay <= yc && by > yc) || (by <= yc && ay > yc)) xs.push(ax + (yc - ay) / (by - ay) * (bx - ax));
      }
      xs.sort((a, b) => a - b);
      for (let k = 0; k + 1 < xs.length; k += 2)
        for (let x = Math.round(xs[k]); x < Math.round(xs[k + 1]); x++) this.set(x, y, typeof c === 'function' ? c(x, y) : c);
    }
  }
  // 문자 그림 찍기: rows 는 문자열 배열, pal 은 글자 → 색. '.' 과 ' ' 은 투명. flip 이면 좌우 뒤집어 찍는다.
  sprite(x, y, rows, pal, flip = false) {
    rows.forEach((row, j) => [...row].forEach((ch, i) => {
      if (ch === '.' || ch === ' ' || pal[ch] === undefined) return;
      this.set(flip ? x + row.length - 1 - i : x + i, y + j, pal[ch]);
    }));
  }
  draw(other, ox = 0, oy = 0) {
    for (let y = 0; y < other.h; y++) for (let x = 0; x < other.w; x++) {
      const c = other.get(x, y);
      if (c[3] > 0) this.set(x + ox, y + oy, c);
    }
  }
}

// 몸통(불투명 그림) 둘레에 1px 외곽선, 위·왼쪽 가장자리에 달빛 테두리
function finish(fig, opt = {}) {
  const outline = rgba(opt.outline || '#0b0814');
  const rim = opt.rim === null ? null : rgba(opt.rim || '#a8d4f0');
  const rimAmount = opt.rimAmount === undefined ? 0.4 : opt.rimAmount;
  const out = new Canvas(fig.w, fig.h);
  const solid = (x, y) => fig.alpha(x, y) > 40;
  for (let y = 0; y < fig.h; y++) for (let x = 0; x < fig.w; x++) {
    if (solid(x, y)) {
      let c = fig.get(x, y);
      if (rim && (!solid(x - 1, y) || !solid(x, y - 1)) && c[3] > 200) c = mix(c, rim, rimAmount);
      out.set(x, y, c);
    } else if (solid(x - 1, y) || solid(x + 1, y) || solid(x, y - 1) || solid(x, y + 1)) {
      out.set(x, y, outline);
    } else if (fig.alpha(x, y) > 0) {
      out.set(x, y, fig.get(x, y));
    }
  }
  return out;
}

// 색 단계(어두움 → 밝음)에서 빛 방향(왼쪽 위)으로 명암을 고르는 함수
// bands: 몇 단으로 나눌지 (기본 3단 — 비슷한 색이 많으면 흐려 보이므로 단을 줄이고 대비를 키운다)
function shader(ramp, bias = 0, light = [-0.55, -0.75], bands = 3) {
  return (nx, ny) => {
    const nz = Math.sqrt(Math.max(0, 1 - nx * nx - ny * ny));
    const l = -(nx * light[0] + ny * light[1]) * 0.75 + nz * 0.5 + bias;
    const t = Math.max(0, Math.min(0.999, (l + 0.35) / 1.35));
    const band = Math.floor(t * bands);
    const lo = ramp.length > 4 ? 1 : 0, hi = ramp.length - 1;
    return ramp[Math.round(lo + (hi - lo) * band / Math.max(1, bands - 1))];
  };
}

module.exports = { Canvas, rgba, mix, finish, shader };
