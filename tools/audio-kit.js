// 소리 합성 도구: 효과음·배경음악을 코드로 만든다 (외부 소리 파일 없음).
// 모노 Float32 버퍼에 악기·효과를 더하고, 16비트 WAV(필요하면 루프 지점 smpl 청크 포함)로 쓴다.
'use strict';
const fs = require('fs');

const TAU = Math.PI * 2;

class Buf {
  constructor(sr, seconds) { this.sr = sr; this.d = new Float32Array(Math.ceil(sr * seconds)); }
  get length() { return this.d.length; }
  // 다른 버퍼를 at 초 위치에 gain 배로 더한다
  mix(other, at = 0, gain = 1) {
    const o = Math.round(at * this.sr);
    for (let i = 0; i < other.d.length; i++) { const j = o + i; if (j >= 0 && j < this.d.length) this.d[j] += other.d[i] * gain; }
    return this;
  }
  // 반복곡: 끝을 넘친 꼬리(리버브 등)를 앞에 감아 붙인다
  mixWrapped(other, at, gain, loopLen) {
    const o = Math.round(at * this.sr), L = Math.round(loopLen * this.sr);
    for (let i = 0; i < other.d.length; i++) this.d[(o + i) % L] += other.d[i] * gain;
    return this;
  }
}

// 결정적 난수 (같은 결과를 다시 만들 수 있게)
function rng(seed) {
  let s = seed >>> 0 || 1;
  return () => { s ^= s << 13; s >>>= 0; s ^= s >> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; };
}

// ── 엔벨로프 ──
const env = {
  // 짧은 어택 뒤 지수 감쇠 (decay: 1/e 까지 초)
  perc: (t, attack, decay) => t < attack ? t / attack : Math.exp(-(t - attack) / decay),
  // 어택-유지-릴리스
  ar: (t, attack, hold, release) => t < attack ? t / attack : t < attack + hold ? 1 : Math.max(0, 1 - (t - attack - hold) / release),
};

// ── 필터 ──
function onePoleLP(x, cutoff, sr) {
  const a = Math.exp(-TAU * cutoff / sr); let y = 0;
  for (let i = 0; i < x.length; i++) { y = (1 - a) * x[i] + a * y; x[i] = y; }
  return x;
}
function onePoleHP(x, cutoff, sr) {
  const a = Math.exp(-TAU * cutoff / sr); let y = 0, px = 0;
  for (let i = 0; i < x.length; i++) { y = a * (y + x[i] - px); px = x[i]; x[i] = y; }
  return x;
}
// 공진 대역 통과 (상태 변수 필터). cutoff 는 숫자 또는 (i)=>Hz
function bandpass(x, cutoff, q, sr) {
  let low = 0, band = 0;
  for (let i = 0; i < x.length; i++) {
    const fc = typeof cutoff === 'function' ? cutoff(i) : cutoff;
    const f = 2 * Math.sin(Math.PI * Math.min(fc, sr * 0.45) / sr);
    const high = x[i] - low - band / q;
    band += f * high; low += f * band;
    x[i] = band;
  }
  return x;
}

// ── 리버브 (가벼운 Freeverb: 빗살 4 + 전역 통과 2) ──
function reverb(x, sr, { room = 0.78, damp = 0.25, wet = 0.25, pre = 0.01 } = {}) {
  const k = sr / 44100, out = new Float32Array(x.length);
  const combs = [1116, 1188, 1277, 1356].map(n => ({ buf: new Float32Array(Math.round(n * k)), i: 0, store: 0 }));
  const alls = [556, 441].map(n => ({ buf: new Float32Array(Math.round(n * k)), i: 0 }));
  const preN = Math.round(pre * sr);
  for (let n = 0; n < x.length; n++) {
    const input = (n >= preN ? x[n - preN] : 0) * 0.25;
    let s = 0;
    for (const c of combs) {
      const y = c.buf[c.i];
      c.store = y * (1 - damp) + c.store * damp;
      c.buf[c.i] = input + c.store * room;
      c.i = (c.i + 1) % c.buf.length;
      s += y;
    }
    for (const a of alls) {
      const b = a.buf[a.i];
      a.buf[a.i] = s + b * 0.5;
      s = b - s;
      a.i = (a.i + 1) % a.buf.length;
    }
    out[n] = x[n] * (1 - wet * 0.5) + s * wet;
  }
  return out;
}

// ── 악기 ──
const midi = m => 440 * Math.pow(2, (m - 69) / 12);
const NOTE = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
// 'F#5' → MIDI 번호
function noteNum(name) {
  const m = /^([A-G])(#|b)?(-?\d)$/.exec(name);
  if (!m) throw new Error('음 이름: ' + name);
  return 12 * (+m[3] + 1) + NOTE[m[1]] + (m[2] === '#' ? 1 : m[2] === 'b' ? -1 : 0);
}

// 고토 같은 뜯는 현 (Karplus-Strong). bright 0..1, decay: 한 바퀴마다 남는 비율 (0.990~0.999)
// 높은 음에서도 음정이 맞도록 지연 길이를 소수점까지 (선형 보간) 맞춘다
function pluck(sr, freq, seconds, { bright = 0.6, decay = 0.996, seed = 1 } = {}) {
  const b = new Buf(sr, seconds), D = sr / freq - 0.5, size = Math.ceil(D) + 4, line = new Float32Array(size), r = rng(seed);
  const exciteN = Math.ceil(D);
  // 들뜸 잡음: 밝기가 낮을수록 미리 부드럽게
  const ex = new Float32Array(exciteN);
  for (let i = 0; i < exciteN; i++) ex[i] = r() * 2 - 1;
  for (let pass = 0; pass < Math.round((1 - bright) * 4); pass++) for (let i = 1; i < exciteN; i++) ex[i] = (ex[i] + ex[i - 1]) * 0.5;
  let w = 0, prev = 0;
  for (let i = 0; i < b.length; i++) {
    let rp = w - D; while (rp < 0) rp += size;
    const i0 = Math.floor(rp), fr = rp - i0, y = line[i0 % size] * (1 - fr) + line[(i0 + 1) % size] * fr;
    line[w] = decay * 0.5 * (y + prev) + (i < exciteN ? ex[i] : 0);
    prev = y; w = (w + 1) % size;
    b.d[i] = y;
  }
  return b;
}

// 오르골 (사인 + 짧게 사라지는 배음, 살짝 맑은 딸깍)
function musicBox(sr, freq, seconds, { decay = 1.1 } = {}) {
  const b = new Buf(sr, seconds);
  for (let i = 0; i < b.length; i++) {
    const t = i / sr;
    const a = env.perc(t, 0.002, decay);
    b.d[i] = a * (Math.sin(TAU * freq * t) + 0.35 * Math.sin(TAU * freq * 2.01 * t) * Math.exp(-t / (decay * 0.35))
      + 0.18 * Math.sin(TAU * freq * 4.17 * t) * Math.exp(-t / (decay * 0.12)));
  }
  return b;
}

// 종 (방울·풍경). 비조화 배음
function bell(sr, freq, seconds, { decay = 0.8, partials = [1, 2.4, 3.9, 5.6], amps = [1, 0.5, 0.3, 0.2] } = {}) {
  const b = new Buf(sr, seconds);
  for (let i = 0; i < b.length; i++) {
    const t = i / sr; let s = 0;
    partials.forEach((p, k) => { s += amps[k] * Math.sin(TAU * freq * p * t) * Math.exp(-t / (decay / (1 + k * 0.6))); });
    b.d[i] = s * Math.min(1, t / 0.001);
  }
  return b;
}

// 부드러운 패드 (세모파 두 겹, 느린 어택, 저역 통과)
function pad(sr, freqs, seconds, { attack = 0.5, release = 0.8, cutoff = 1400 } = {}) {
  const b = new Buf(sr, seconds + release);
  for (let i = 0; i < b.length; i++) {
    const t = i / sr, a = env.ar(t, attack, Math.max(0, seconds - attack), release);
    let s = 0;
    for (const f of freqs) for (const det of [1, 1.004]) { const ph = (f * det * t) % 1; s += (ph < 0.5 ? 4 * ph - 1 : 3 - 4 * ph); }
    b.d[i] = a * s / (freqs.length * 2);
  }
  onePoleLP(b.d, cutoff, sr);
  return b;
}

// 북 (음높이가 떨어지는 사인 + 약간의 잡음)
function drum(sr, { f0 = 180, f1 = 90, seconds = 0.35, decay = 0.18, noise = 0.15, seed = 3 } = {}) {
  const b = new Buf(sr, seconds), r = rng(seed); let ph = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / sr, f = f1 + (f0 - f1) * Math.exp(-t / 0.04);
    ph += f / sr;
    b.d[i] = env.perc(t, 0.002, decay) * (Math.sin(TAU * ph) + noise * (r() * 2 - 1) * Math.exp(-t / 0.02));
  }
  return b;
}

// 잡음 한 번 (대역·길이 지정) — 쉐이커, 클릭, 바람
function noiseHit(sr, { seconds = 0.05, attack = 0.001, decay = 0.02, lo = 0, hi = 0, band = 0, q = 2, seed = 7 } = {}) {
  const b = new Buf(sr, seconds), r = rng(seed);
  for (let i = 0; i < b.length; i++) b.d[i] = (r() * 2 - 1) * env.perc(i / sr, attack, decay);
  if (band) bandpass(b.d, band, q, sr);
  if (hi) onePoleHP(b.d, hi, sr);
  if (lo) onePoleLP(b.d, lo, sr);
  return b;
}

// 음높이가 미끄러지는 단음 (뾰롱·폴짝). shape: 'sine' | 'tri' | 'square'
function chirp(sr, { f0, f1, seconds, attack = 0.003, decay = 0.08, shape = 'sine', vib = 0, vibRate = 9, curve = 1 } = {}) {
  const b = new Buf(sr, seconds); let ph = 0;
  for (let i = 0; i < b.length; i++) {
    const t = i / sr, k = Math.pow(Math.min(1, t / seconds), curve);
    const f = (f0 + (f1 - f0) * k) * (1 + vib * Math.sin(TAU * vibRate * t));
    ph = (ph + f / sr) % 1;
    const w = shape === 'sine' ? Math.sin(TAU * ph) : shape === 'tri' ? (ph < 0.5 ? 4 * ph - 1 : 3 - 4 * ph) : (ph < 0.5 ? 1 : -1) * 0.6;
    b.d[i] = w * env.perc(t, attack, decay);
  }
  return b;
}

// ── 마무리 ──
function softClip(x, drive = 1) { for (let i = 0; i < x.length; i++) x[i] = Math.tanh(x[i] * drive) / Math.tanh(drive); return x; }
function normalize(x, peakDb = -1) {
  let p = 0; for (const v of x) p = Math.max(p, Math.abs(v));
  const g = p ? Math.pow(10, peakDb / 20) / p : 1;
  for (let i = 0; i < x.length; i++) x[i] *= g;
  return x;
}
function fadeEdges(x, sr, fin = 0.002, fout = 0.01) {
  const a = Math.round(fin * sr), b = Math.round(fout * sr);
  for (let i = 0; i < a && i < x.length; i++) x[i] *= i / a;
  for (let i = 0; i < b && i < x.length; i++) x[x.length - 1 - i] *= i / b;
  return x;
}
// 앞뒤 무음 자르기 (효과음)
function trim(x, threshold = 0.0008) {
  let end = x.length; while (end > 1 && Math.abs(x[end - 1]) < threshold) end--;
  return x.subarray(0, end);
}
function rms(x) { let s = 0; for (const v of x) s += v * v; return Math.sqrt(s / x.length); }

// 16비트 모노 WAV. loop 가 있으면 smpl 청크로 루프 지점을 넣는다 (Godot 가 "WAV 에서 감지"로 읽음)
function writeWav(file, x, sr, loop = null) {
  const n = x.length, dataBytes = n * 2, smpl = loop ? 60 : 0;
  const buf = Buffer.alloc(44 + dataBytes + (loop ? 8 + smpl : 0));
  let o = 0;
  const str = s => { buf.write(s, o, 'ascii'); o += 4; };
  const u32 = v => { buf.writeUInt32LE(v, o); o += 4; };
  const u16 = v => { buf.writeUInt16LE(v, o); o += 2; };
  str('RIFF'); u32(buf.length - 8); str('WAVE');
  str('fmt '); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16);
  str('data'); u32(dataBytes);
  for (let i = 0; i < n; i++) { buf.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(x[i] * 32767))), o); o += 2; }
  if (loop) {
    str('smpl'); u32(smpl);
    u32(0); u32(0); u32(Math.round(1e9 / sr)); u32(60); u32(0); u32(0); u32(0); u32(1); u32(0);
    u32(0); u32(0); u32(loop[0]); u32(loop[1]); u32(0); u32(0);
  }
  fs.writeFileSync(file, buf);
}

module.exports = { TAU, Buf, rng, env, onePoleLP, onePoleHP, bandpass, reverb, midi, noteNum, pluck, musicBox, bell, pad, drum, noiseHit, chirp, softClip, normalize, fadeEdges, trim, rms, writeWav };
