// 귀여운 효과음 만들기 → <출력 폴더>/<이름>.wav (44.1kHz 모노 16비트)
// 무섭거나 거친 소리 대신 통통 튀고 맑은 소리: 총은 "퐁 + 반짝", 장전은 "딸깍딸깍 + 신사 방울", 처치는 영혼이 풀려나는 오르골.
// usage: node tools/make-sfx.js <출력 폴더>
'use strict';
const fs = require('fs');
const path = require('path');
const K = require('./audio-kit.js');

const SR = 44100;
const out = process.argv[2];
fs.mkdirSync(out, { recursive: true });
const note = n => K.midi(K.noteNum(n));
const B = s => new K.Buf(SR, s);

const SFX = {
  // 저격: 짧은 "퐁"(아래로 떨어지는 몸통) + 터지는 잡음 + 뒤따르는 반짝임 두 번
  shoot() {
    const b = B(0.9);
    b.mix(K.chirp(SR, { f0: 1100, f1: 160, seconds: 0.16, decay: 0.07, shape: 'tri', curve: 0.45 }), 0, 0.9);
    b.mix(K.drum(SR, { f0: 160, f1: 60, seconds: 0.3, decay: 0.09, noise: 0.25, seed: 11 }), 0, 0.8);
    b.mix(K.noiseHit(SR, { seconds: 0.08, decay: 0.018, band: 2200, q: 1.4, seed: 5 }), 0, 0.9);
    b.mix(K.noiseHit(SR, { seconds: 0.25, attack: 0.002, decay: 0.08, lo: 1400, seed: 9 }), 0.005, 0.35);
    b.mix(K.musicBox(SR, note('A6'), 0.5, { decay: 0.18 }), 0.035, 0.22);
    b.mix(K.musicBox(SR, note('E7'), 0.5, { decay: 0.15 }), 0.07, 0.16);
    return K.reverb(b.d, SR, { wet: 0.18, room: 0.7 });
  },
  // 장전 완료: 딸깍-딸깍(볼트) + 작은 방울 흔들림
  reload() {
    const b = B(0.8);
    for (const [t, band, seed] of [[0, 3200, 21], [0.1, 2600, 22]]) {
      b.mix(K.noiseHit(SR, { seconds: 0.04, decay: 0.006, band, q: 3, seed }), t, 0.9);
      b.mix(K.bell(SR, 1850, 0.12, { decay: 0.05 }), t, 0.12);
    }
    const r = K.rng(31);
    for (let k = 0; k < 6; k++) b.mix(K.bell(SR, 3600 + r() * 1400, 0.35, { decay: 0.09 }), 0.19 + k * 0.022 + r() * 0.01, 0.12 * (1 - k * 0.12));
    return K.reverb(b.d, SR, { wet: 0.15 });
  },
  // 적 처치: 뿅 + 위로 올라가는 오르골 세 음 (영혼이 풀려남)
  kill() {
    const b = B(1.4);
    b.mix(K.chirp(SR, { f0: 520, f1: 1300, seconds: 0.09, decay: 0.05, shape: 'sine', curve: 0.6 }), 0, 0.7);
    ['D6', 'F#6', 'A6'].forEach((n, k) => b.mix(K.musicBox(SR, note(n), 1.0, { decay: 0.45 }), 0.05 + k * 0.055, 0.42));
    return K.reverb(b.d, SR, { wet: 0.32, room: 0.82 });
  },
  // 한 발로 여럿 처치: 더 길고 반짝이는 아르페지오
  multikill() {
    const b = B(2.0);
    b.mix(K.chirp(SR, { f0: 520, f1: 1500, seconds: 0.1, decay: 0.06 }), 0, 0.7);
    ['D6', 'E6', 'F#6', 'A6', 'B6', 'D7'].forEach((n, k) => b.mix(K.musicBox(SR, note(n), 1.2, { decay: 0.5 }), 0.04 + k * 0.05, 0.38));
    b.mix(K.bell(SR, note('A7'), 1.0, { decay: 0.4 }), 0.33, 0.1);
    return K.reverb(b.d, SR, { wet: 0.38, room: 0.84 });
  },
  // 피격: "뾰옹" 하고 내려가는 소리 + 말랑한 쿵
  hurt() {
    const b = B(0.6);
    b.mix(K.chirp(SR, { f0: 820, f1: 280, seconds: 0.26, decay: 0.15, shape: 'tri', vib: 0.06, vibRate: 22, curve: 0.8 }), 0, 0.8);
    b.mix(K.drum(SR, { f0: 140, f1: 70, seconds: 0.3, decay: 0.1, noise: 0.1 }), 0, 0.6);
    return K.reverb(b.d, SR, { wet: 0.12 });
  },
  // 쓰러짐: 내려가는 오르골 세 음 + 사르르 흩어지는 바람
  death() {
    const b = B(2.2);
    ['A5', 'F#5', 'D5'].forEach((n, k) => b.mix(K.musicBox(SR, note(n), 1.4, { decay: 0.7 }), k * 0.18, 0.45));
    const wind = K.noiseHit(SR, { seconds: 1.2, attack: 0.15, decay: 0.4, seed: 41 });
    K.bandpass(wind.d, i => 1800 - 1300 * (i / wind.d.length), 2, SR);
    b.mix(wind, 0.05, 0.35);
    return K.reverb(b.d, SR, { wet: 0.35, room: 0.85 });
  },
  // 목숨을 다 씀: "아잉~" 하고 내려가는 오르골 네 음 + 폭신한 쿵 + 은은한 종
  gameover() {
    const b = B(2.6);
    ['B5', 'G5', 'E5', 'D5'].forEach((n, k) => b.mix(K.musicBox(SR, note(n), 1.4, { decay: 0.65 }), k * 0.2, 0.42));
    b.mix(K.drum(SR, { f0: 130, f1: 70, seconds: 0.5, decay: 0.16, noise: 0.15, seed: 131 }), 0.62, 0.35);
    b.mix(K.bell(SR, 220, 2.0, { decay: 0.9, partials: [1, 2.0, 2.76], amps: [1, 0.5, 0.25] }), 0.62, 0.2);
    return K.reverb(b.d, SR, { wet: 0.38, room: 0.85 });
  },
  // 점프: 위로 튀는 "폴짝"
  jump() {
    const b = B(0.3);
    b.mix(K.chirp(SR, { f0: 360, f1: 760, seconds: 0.11, decay: 0.06, shape: 'sine', curve: 0.7 }), 0, 0.6);
    b.mix(K.noiseHit(SR, { seconds: 0.06, decay: 0.015, lo: 2500, seed: 51 }), 0, 0.2);
    return b.d;
  },
  // 착지: 폭신한 "툭"
  land() {
    const b = B(0.3);
    b.mix(K.drum(SR, { f0: 150, f1: 85, seconds: 0.2, decay: 0.05, noise: 0.3, seed: 61 }), 0, 0.7);
    b.mix(K.noiseHit(SR, { seconds: 0.08, decay: 0.02, lo: 900, seed: 62 }), 0, 0.5);
    return b.d;
  },
  // 발소리: 아주 작은 톡
  step() {
    const b = B(0.08);
    b.mix(K.noiseHit(SR, { seconds: 0.05, decay: 0.008, lo: 1600, seed: 71 }), 0, 0.6);
    b.mix(K.drum(SR, { f0: 240, f1: 160, seconds: 0.06, decay: 0.015, noise: 0 }), 0, 0.25);
    return b.d;
  },
  // 반동으로 날아오름: 위로 쓸려 올라가는 바람
  launch() {
    const b = B(0.5), w = K.noiseHit(SR, { seconds: 0.4, attack: 0.03, decay: 0.12, seed: 81 });
    K.bandpass(w.d, i => 500 + 2200 * (i / w.d.length), 2.5, SR);
    b.mix(w, 0, 0.9);
    return b.d;
  },
  // 속도 돌파: 휙 + 반짝
  speed() {
    const b = B(0.6), w = K.noiseHit(SR, { seconds: 0.3, attack: 0.01, decay: 0.09, seed: 91 });
    K.bandpass(w.d, i => 3000 - 2000 * (i / w.d.length), 2, SR);
    b.mix(w, 0, 0.7);
    b.mix(K.musicBox(SR, note('B6'), 0.4, { decay: 0.15 }), 0.06, 0.2);
    return K.reverb(b.d, SR, { wet: 0.15 });
  },
  // 체크포인트(등롱에 불): 오르골 아르페지오 + 풍경
  checkpoint() {
    const b = B(2.4);
    ['D6', 'E6', 'G6', 'A6', 'D7'].forEach((n, k) => b.mix(K.musicBox(SR, note(n), 1.4, { decay: 0.6 }), k * 0.09, 0.36));
    b.mix(K.bell(SR, note('A7'), 1.4, { decay: 0.6 }), 0.45, 0.12);
    return K.reverb(b.d, SR, { wet: 0.4, room: 0.86 });
  },
  // 되살아남: 부풀어 오르는 반짝임 + 맑은 종
  respawn() {
    const b = B(1.4), s = K.noiseHit(SR, { seconds: 0.5, attack: 0.45, decay: 0.05, hi: 5000, seed: 101 });
    b.mix(s, 0, 0.25);
    b.mix(K.musicBox(SR, note('D7'), 1.0, { decay: 0.4 }), 0.45, 0.3);
    b.mix(K.musicBox(SR, note('A6'), 1.0, { decay: 0.4 }), 0.45, 0.25);
    return K.reverb(b.d, SR, { wet: 0.35 });
  },
  // 저승문: 풍경이 쏟아지고 낮은 징이 은은하게
  gate() {
    const b = B(3.6), r = K.rng(111);
    b.mix(K.bell(SR, 110, 3.4, { decay: 1.6, partials: [1, 2.0, 2.76, 5.4], amps: [1, 0.6, 0.4, 0.15] }), 0, 0.45);
    const scale = ['D6', 'E6', 'G6', 'A6', 'B6', 'D7', 'E7'];
    for (let k = 0; k < 12; k++) b.mix(K.bell(SR, note(scale[Math.floor(r() * scale.length)]), 1.2, { decay: 0.5 }), 0.1 + k * 0.07 + r() * 0.03, 0.1);
    return K.reverb(b.d, SR, { wet: 0.42, room: 0.88 });
  },
  // 적 예비 동작 경고: 짧은 "삐삐"
  telegraph() {
    const b = B(0.3);
    b.mix(K.chirp(SR, { f0: 1350, f1: 1350, seconds: 0.06, decay: 0.03, shape: 'square' }), 0, 0.35);
    b.mix(K.chirp(SR, { f0: 1600, f1: 1600, seconds: 0.06, decay: 0.03, shape: 'square' }), 0.09, 0.35);
    K.onePoleLP(b.d, 4000, SR);
    return b.d;
  },
  // 적 공격: 휙
  enemy_attack() {
    const b = B(0.3), w = K.noiseHit(SR, { seconds: 0.2, attack: 0.02, decay: 0.05, seed: 121 });
    K.bandpass(w.d, i => 900 + 1600 * (i / w.d.length), 1.8, SR);
    b.mix(w, 0, 0.8);
    return b.d;
  },
  // 메뉴: 커서 이동 "톡", 결정 "삐뽕", 뒤로 "뽕삐", 일시정지 "뽀옹"
  ui_move() { return K.chirp(SR, { f0: 1500, f1: 1700, seconds: 0.05, decay: 0.02 }).d; },
  ui_confirm() {
    const b = B(0.5);
    b.mix(K.musicBox(SR, note('E6'), 0.4, { decay: 0.12 }), 0, 0.5);
    b.mix(K.musicBox(SR, note('A6'), 0.45, { decay: 0.2 }), 0.07, 0.5);
    return K.reverb(b.d, SR, { wet: 0.2 });
  },
  ui_back() {
    const b = B(0.5);
    b.mix(K.musicBox(SR, note('A6'), 0.4, { decay: 0.12 }), 0, 0.45);
    b.mix(K.musicBox(SR, note('E6'), 0.45, { decay: 0.2 }), 0.07, 0.45);
    return K.reverb(b.d, SR, { wet: 0.2 });
  },
  pause() {
    const b = B(0.5);
    b.mix(K.chirp(SR, { f0: 300, f1: 620, seconds: 0.16, decay: 0.08, shape: 'sine', curve: 0.5 }), 0, 0.6);
    return K.reverb(b.d, SR, { wet: 0.2 }).subarray(0, Math.round(0.4 * SR));
  },
};

for (const name in SFX) {
  let x = SFX[name]();
  x = K.trim(x);
  K.fadeEdges(x, SR, 0.0005, 0.02);
  K.normalize(x, name.startsWith('ui_') || name === 'step' ? -6 : -1.5);
  K.writeWav(path.join(out, name + '.wav'), x, SR);
  console.log(name.padEnd(13), (x.length / SR).toFixed(2) + 's');
}
