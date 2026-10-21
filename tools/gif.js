// 아주 작은 GIF89a 인코더 (의존성 없음): RGBA 프레임들 → 반복 재생 GIF.
// 색이 256개를 넘으면 자주 쓰인 256색으로 줄이고 나머지는 가장 가까운 색으로 바꾼다.
'use strict';

function buildPalette(frames) {
  const count = new Map();
  for (const f of frames) for (let i = 0; i < f.d.length; i += 4) {
    const k = (f.d[i] << 16) | (f.d[i + 1] << 8) | f.d[i + 2];
    count.set(k, (count.get(k) || 0) + 1);
  }
  const colors = [...count.entries()].sort((a, b) => b[1] - a[1]).slice(0, 256).map(e => e[0]);
  while (colors.length < 2) colors.push(0);
  const index = new Map(colors.map((c, i) => [c, i]));
  const nearest = k => {
    if (index.has(k)) return index.get(k);
    const r = k >> 16, g = (k >> 8) & 255, b = k & 255;
    let best = 0, bd = Infinity;
    colors.forEach((c, i) => {
      const d = (r - (c >> 16)) ** 2 + (g - ((c >> 8) & 255)) ** 2 + (b - (c & 255)) ** 2;
      if (d < bd) { bd = d; best = i; }
    });
    index.set(k, best);
    return best;
  };
  let bits = 1;
  while ((1 << bits) < colors.length) bits++;
  return { colors, nearest, bits: Math.max(2, bits) };
}

function lzw(indices, minCode) {
  const out = [];
  let cur = 0, curBits = 0;
  const emit = (code, size) => {
    cur |= code << curBits; curBits += size;
    while (curBits >= 8) { out.push(cur & 255); cur >>>= 8; curBits -= 8; }
  };
  const clear = 1 << minCode, end = clear + 1;
  let size = minCode + 1, next = end + 1;
  let dict = new Map();
  emit(clear, size);
  let prefix = indices[0];
  for (let i = 1; i < indices.length; i++) {
    const k = indices[i], key = prefix * 4096 + k;
    if (dict.has(key)) { prefix = dict.get(key); continue; }
    emit(prefix, size);
    if (next < 4096) {
      dict.set(key, next++);
      if (next > (1 << size) && size < 12) size++;
    } else {
      emit(clear, size);
      dict = new Map(); size = minCode + 1; next = end + 1;
    }
    prefix = k;
  }
  emit(prefix, size);
  emit(end, size);
  if (curBits > 0) out.push(cur & 255);
  return out;
}

// frames: [{w, h, d: RGBA}], delays: 1/100초 단위 (프레임마다)
function encodeGif(frames, delays) {
  const { w, h } = frames[0];
  const pal = buildPalette(frames);
  const bytes = [];
  const push = (...b) => bytes.push(...b);
  const u16 = v => push(v & 255, (v >> 8) & 255);
  push(...Buffer.from('GIF89a'));
  u16(w); u16(h);
  push(0x80 | ((pal.bits - 1) << 4) | (pal.bits - 1), 0, 0);
  for (let i = 0; i < (1 << pal.bits); i++) {
    const c = pal.colors[i] || 0;
    push(c >> 16, (c >> 8) & 255, c & 255);
  }
  push(0x21, 0xff, 11, ...Buffer.from('NETSCAPE2.0'), 3, 1, 0, 0, 0);  // 무한 반복
  frames.forEach((f, n) => {
    push(0x21, 0xf9, 4, 0x04); u16(delays[n] || 10); push(0, 0);
    push(0x2c); u16(0); u16(0); u16(w); u16(h); push(0);
    const idx = new Array(w * h);
    for (let i = 0; i < w * h; i++) idx[i] = pal.nearest((f.d[i * 4] << 16) | (f.d[i * 4 + 1] << 8) | f.d[i * 4 + 2]);
    const data = lzw(idx, pal.bits);
    push(pal.bits);
    for (let i = 0; i < data.length; i += 255) {
      const chunk = data.slice(i, i + 255);
      push(chunk.length, ...chunk);
    }
    push(0);
  });
  push(0x3b);
  return Buffer.from(bytes);
}

module.exports = { encodeGif };
