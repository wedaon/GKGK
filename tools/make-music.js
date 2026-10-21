// 배경음악 만들기 → <출력 폴더>/<이름>.wav (32kHz 모노, 이음매 없이 반복되도록 smpl 루프 청크 포함)
// 귀여운 사후세계: 고토(뜯는 현) · 오르골 · 부드러운 패드 · 작은 손북. 밝은 5음계 위주.
//   title  타이틀 — 오르골 자장가 (D장조, 76bpm)
//   ch1    제1장 넋의 산길 — 통통 걷는 산책 (D장조 5음계, 104bpm)
//   ch2    제2장 삼도천 — 물결처럼 굴러가는 아르페지오 (F장조 5음계, 92bpm)
//   ch3    제3장 저승문 — 조금 신비롭지만 귀여운 (A단조 5음계, 84bpm)
// 반복 이음매: 곡을 두 번 이어 그린 뒤 리버브를 걸고 두 번째 바퀴만 잘라 쓴다 (첫 바퀴의 잔향이 앞에 자연스럽게 깔림).
// usage: node tools/make-music.js <출력 폴더> [곡 이름...]
'use strict';
const fs = require('fs');
const path = require('path');
const K = require('./audio-kit.js');

const SR = 32000;
const [, , outDir, ...only] = process.argv;
fs.mkdirSync(outDir, { recursive: true });
const hz = n => K.midi(K.noteNum(n));
const shift = (n, oct) => { const m = /^([A-G][#b]?)(-?\d)$/.exec(n); return m[1] + (+m[2] + oct); };

// "F#5:1 A5:.5 r:1" → [{n, beats}]
function parse(str) {
  return str.trim().split(/\s+/).map(tok => { const [n, b] = tok.split(':'); return { n: n === 'r' ? null : n, b: +b }; });
}

function song({ bpm, bars, chords, melody, counter, arp, bass = true, drums = 'none', drops = false, drone = null, padCut = 1300, wet = 0.24, seed = 1 }) {
  const beat = 60 / bpm, barLen = beat * 4, L = bars * barLen;
  const total = L * 2 + 4;  // 두 바퀴 + 잔향 여유
  const buf = new K.Buf(SR, total);
  const r = K.rng(seed);
  for (const cycle of [0, 1]) {
    const t0 = cycle * L;
    // 멜로디 (악기, 음량, 옥타브)
    for (const [line, inst, gain, oct, bright] of [[melody, 'koto', 0.5, 0, 0.75], ...(counter ? [[counter.line, counter.inst, counter.gain, counter.oct || 0, 0.8]] : [])]) {
      let t = t0;
      for (const { n, b } of parse(line)) {
        if (n) {
          const note = shift(n, oct), dur = b * beat;
          const v = inst === 'box'
            ? K.musicBox(SR, hz(note), Math.min(3, dur + 1.2), { decay: Math.min(1.2, 0.35 + dur * 0.4) })
            : K.pluck(SR, hz(note), Math.min(3, dur + 1.5), { bright, decay: 0.997, seed: 7 + Math.floor(r() * 1000) });
          buf.mix(v, t + (r() - 0.5) * 0.006, gain * (0.9 + r() * 0.15));
        }
        t += b * beat;
      }
    }
    chords.forEach((ch, bar) => {
      const tb = t0 + bar * barLen;
      const tones = ch.split(' ');
      // 패드 (화음 전체, 한 마디)
      buf.mix(K.pad(SR, tones.map(hz), barLen, { attack: 0.35, release: 0.6, cutoff: padCut }), tb, 0.16);
      // 베이스: 근음 (한 옥타브 아래) 1박·3박, 5음 2.5박
      if (bass) {
        const root = shift(tones[0], -1), fifth = shift(tones[2] || tones[0], -1);
        for (const [at, n, g] of [[0, root, 0.34], [2, root, 0.26], [3.5, fifth, 0.18]])
          buf.mix(K.pluck(SR, hz(n), 1.4, { bright: 0.25, decay: 0.995, seed: 300 + bar }), tb + at * beat, g);
      }
      // 아르페지오 (8분음표, 화음 음을 오르내림)
      if (arp) {
        const seq = [0, 1, 2, 3, 2, 1, 2, 3].map(k => k === 3 ? shift(tones[0], 1) : tones[k]);
        seq.forEach((n, k) => buf.mix(K.pluck(SR, hz(shift(n, arp.oct || 0)), 1.2, { bright: 0.6, decay: 0.996, seed: 500 + bar * 8 + k }), tb + k * beat / 2, arp.gain));
      }
      // 손북 · 림 · 쉐이커
      if (drums === 'walk') {
        buf.mix(K.drum(SR, { f0: 170, f1: 95, seconds: 0.4, decay: 0.14, noise: 0.12, seed: 21 }), tb, 0.36);
        buf.mix(K.drum(SR, { f0: 150, f1: 90, seconds: 0.3, decay: 0.1, noise: 0.1, seed: 22 }), tb + 2.5 * beat, 0.2);
        buf.mix(K.noiseHit(SR, { seconds: 0.05, decay: 0.012, band: 2600, q: 3, seed: 23 }), tb + 2 * beat, 0.22);
        for (let k = 0; k < 8; k++) buf.mix(K.noiseHit(SR, { seconds: 0.05, attack: 0.004, decay: 0.012, hi: 6000, seed: 24 + k }), tb + k * beat / 2, k % 2 ? 0.06 : 0.035);
      } else if (drums === 'soft') {
        for (let k = 1; k < 8; k += 2) buf.mix(K.noiseHit(SR, { seconds: 0.05, attack: 0.004, decay: 0.012, hi: 6000, seed: 40 + k }), tb + k * beat / 2, 0.035);
      } else if (drums === 'taiko') {
        buf.mix(K.drum(SR, { f0: 120, f1: 62, seconds: 0.6, decay: 0.22, noise: 0.08, seed: 31 }), tb, 0.4);
        buf.mix(K.drum(SR, { f0: 115, f1: 60, seconds: 0.5, decay: 0.18, noise: 0.08, seed: 32 }), tb + 2 * beat, 0.22);
        if (bar % 2 === 1) buf.mix(K.bell(SR, hz('A6'), 1.4, { decay: 0.6 }), tb + 3 * beat, 0.07);
      }
      // 물방울: 가끔 높은 맑은 음
      if (drops) for (let k = 0; k < 2; k++) if (r() < 0.6) {
        const pick = tones[Math.floor(r() * tones.length)];
        buf.mix(K.musicBox(SR, hz(shift(pick, 2)), 0.8, { decay: 0.25 }), tb + Math.floor(r() * 8) * beat / 2, 0.07);
      }
      if (drone) buf.mix(K.pad(SR, [hz(drone)], barLen, { attack: 0.8, release: 1.0, cutoff: 500 }), tb, 0.12);
    });
  }
  // 리버브 → 두 번째 바퀴 잘라내기
  let x = K.reverb(buf.d, SR, { wet, room: 0.84, damp: 0.3 });
  const a = Math.round(L * SR), out = x.slice(a, a * 2);
  // 곡마다 체감 음량을 맞춘다: 평균 음량(RMS) -18dB 로 맞추고, 튀는 봉우리만 부드럽게 눌러 -1.5dB 아래로
  const g = Math.pow(10, -18 / 20) / K.rms(out);
  for (let i = 0; i < out.length; i++) out[i] *= g;
  K.softClip(out, 1.0);
  let peak = 0; for (const v of out) peak = Math.max(peak, Math.abs(v));
  if (peak > Math.pow(10, -1.5 / 20)) K.normalize(out, -1.5);
  return out;
}

const SONGS = {
  title: () => song({
    bpm: 76, bars: 16, seed: 5, wet: 0.32, bass: false, drums: 'none', padCut: 1000,
    chords: [...'D4 F#4 A4|G4 B4 D5|E4 G4 B4|A4 C#5 E5|D4 F#4 A4|G4 B4 D5|A4 C#5 E5|D4 F#4 A4'.split('|'), ...'B3 D4 F#4|G4 B4 D5|D4 F#4 A4|A4 C#5 E5|B3 D4 F#4|G4 B4 D5|A4 C#5 E5|D4 F#4 A4'.split('|')],
    melody: 'r:64',  // 고토 선율 없이 오르골이 노래하고, 고토는 잔잔한 아르페지오만
    counter: { inst: 'box', gain: 0.55, oct: 0, line:
      'A5:1 F#5:1 A5:1 D6:1 B5:2 A5:2 G5:1 B5:1 A5:1 F#5:1 E5:4 A5:1 F#5:1 A5:1 D6:1 E6:2 D6:1 B5:1 A5:1 B5:1 A5:1 E5:1 D5:4 ' +
      'F#6:1 E6:1 D6:1 B5:1 D6:2 B5:2 A5:1 B5:1 D6:1 E6:1 F#6:4 E6:1 D6:1 B5:1 A5:1 B5:2 A5:1 F#5:1 E5:1 F#5:1 A5:1 E5:1 D5:4' },
    arp: { gain: 0.07, oct: 0 },
  }),
  ch1: () => song({
    bpm: 104, bars: 16, seed: 11, drums: 'walk',
    chords: 'D4 F#4 A4|B3 D4 F#4|G4 B4 D5|A4 C#5 E5|D4 F#4 A4|B3 D4 F#4|G4 B4 D5|D4 F#4 A4|G4 B4 D5|D4 F#4 A4|E4 G4 B4|A4 C#5 E5|G4 B4 D5|D4 F#4 A4|E4 G4 B4|D4 F#4 A4'.split('|'),
    melody:
      'F#5:1 A5:.5 B5:.5 A5:1 F#5:1  E5:1 F#5:.5 E5:.5 D5:2  B4:1 D5:.5 E5:.5 F#5:1 A5:1  E5:3 r:1 ' +
      'F#5:1 A5:.5 B5:.5 D6:1 B5:1  A5:1 B5:.5 A5:.5 F#5:2  E5:1 F#5:.5 A5:.5 E5:1 F#5:.5 E5:.5  D5:3 r:1 ' +
      'B5:1.5 A5:.5 B5:1 D6:1  A5:2 F#5:2  E5:1 F#5:1 A5:1 B5:1  A5:3 r:1 ' +
      'B5:1 D6:1 E6:1 D6:1  B5:1 A5:1 F#5:2  E5:1 F#5:.5 E5:.5 A4:1 B4:1  D5:3 r:1',
    counter: { inst: 'box', gain: 0.18, oct: 1, line:
      'r:32 B5:1.5 A5:.5 B5:1 D6:1  A5:2 F#5:2  E5:1 F#5:1 A5:1 B5:1  A5:3 r:1  B5:1 D6:1 E6:1 D6:1  B5:1 A5:1 F#5:2  E5:1 F#5:.5 E5:.5 A4:1 B4:1  D5:3 r:1' },
  }),
  ch2: () => song({
    bpm: 92, bars: 16, seed: 23, drums: 'soft', drops: true, wet: 0.32, bass: true,
    chords: 'F4 A4 C5|D4 F4 A4|Bb3 D4 F4|C4 E4 G4|F4 A4 C5|D4 F4 A4|Bb3 D4 F4|F4 A4 C5|F4 A4 C5|D4 F4 A4|Bb3 D4 F4|C4 E4 G4|F4 A4 C5|D4 F4 A4|C4 E4 G4|F4 A4 C5'.split('|'),
    melody: 'r:64',
    counter: { inst: 'box', gain: 0.5, oct: 0, line:
      'A5:2 C6:2  D6:3 C6:1  A5:2 G5:1 F5:1  G5:4  A5:2 C6:1 D6:1  F6:2 D6:2  C6:1 D6:1 C6:1 A5:1  F5:4 ' +
      'C6:2 D6:2  F6:3 D6:1  C6:2 A5:1 G5:1  A5:4  C6:2 D6:1 F6:1  G6:2 F6:2  D6:1 C6:1 A5:1 G5:1  F5:4' },
    arp: { gain: 0.16, oct: 0 },
  }),
  ch3: () => song({
    bpm: 84, bars: 16, seed: 37, drums: 'taiko', drone: 'A2', padCut: 900, wet: 0.3,
    chords: 'A3 C4 E4|F3 A3 C4|G3 B3 D4|E3 G3 B3|A3 C4 E4|F3 A3 C4|G3 B3 D4|A3 C4 E4|A3 C4 E4|F3 A3 C4|G3 B3 D4|E3 G3 B3|A3 C4 E4|F3 A3 C4|G3 B3 D4|A3 C4 E4'.split('|'),
    melody:
      'E5:1 G5:1 A5:2  G5:1 E5:1 D5:2  C5:1 D5:1 E5:1 G5:1  E5:4  A5:1 C6:1 D6:1 C6:1  A5:2 G5:2  E5:1 G5:.5 E5:.5 D5:1 C5:1  A4:4 ' +
      'r:1 E5:1 G5:1 A5:1  C6:2 A5:2  G5:1 A5:1 G5:1 E5:1  D5:4  E5:1 G5:1 A5:1 C6:1  D6:2 C6:1 A5:1  G5:1 E5:1 D5:1 C5:1  A4:4',
    counter: { inst: 'box', gain: 0.16, oct: 1, line: 'r:32 E5:4 D5:4 C5:4 B4:4 C5:4 A4:4 B4:4 A4:4' },
  }),
};

for (const name of only.length ? only : Object.keys(SONGS)) {
  const x = SONGS[name]();
  K.writeWav(path.join(outDir, name + '.wav'), x, SR, [0, x.length - 1]);
  console.log(name.padEnd(6), (x.length / SR).toFixed(1) + 's', 'rms', (20 * Math.log10(K.rms(x))).toFixed(1) + 'dB');
}
