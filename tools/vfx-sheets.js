// 내려받은 CC0 이펙트 그림(Kenney Smoke Particles) 가운데 게임에 맞는 것만 골라 게임 픽셀 크기로 줄여 game/assets/vfx/ 에 넣는다.
// 2026-10-22 실제 게임 화면에 띄워 고름 (tests/vfx_compare.tscn):
//   - 쓰는 것: 섬광(Flash) · 흰 연기(White puff) — 그림 1점 = 월드 2px 픽셀로 줄이면 소품·지형과 맞는다.
//   - 안 쓰는 것: Sinestesia 붉은 X 섬광(칼자국 모양이라 총에 안 맞음) · 노란 탄착(번개 마법 같음) · 피 튐 · 핏자국(사용자: 잔인해서 넣지 말 것) · 폭발 · 검은 연기(밤 배경에 묻혀 안 보임).
// 투명도는 몇 단계로 끊어 가장자리를 또렷하게 한다 (게임에서는 가장 가까운 점 필터로 그린다).
// usage: node tools/vfx-sheets.js <내려받은 폴더(dl_vfx 또는 assets-src/vfx_cc0)> <게임 폴더>
'use strict';
const fs = require('fs');
const path = require('path');
const { decode, encode } = require('./png.js');

const [, , dl, game] = process.argv;
const out = path.join(game, 'assets', 'vfx');
fs.mkdirSync(out, { recursive: true });
// 예전에 만들었던, 이제 안 쓰는 그림은 지운다
for (const f of fs.readdirSync(out)) {
  if (/^(red_cross|spark_hit|kill_burst|blood_splash|puff_fire_\d|splat_\d|flash_\d|puff_white_\d|puff_black_\d|puff_black_px_\d)\.png(\.import)?$/.test(f)) fs.unlinkSync(path.join(out, f));
}

// 면적 평균 축소 (미리 곱한 알파) + 투명도 단계
function pixelate(im, size) {
  const d = new Uint8ClampedArray(size * size * 4);
  const k = im.w / size;
  for (let ty = 0; ty < size; ty++) for (let tx = 0; tx < size; tx++) {
    let r = 0, g = 0, b = 0, a = 0, n = 0;
    for (let y = Math.floor(ty * k); y < Math.floor((ty + 1) * k); y++) for (let x = Math.floor(tx * k); x < Math.floor((tx + 1) * k); x++) {
      const i = (y * im.w + x) * 4, al = im.d[i + 3] / 255;
      r += im.d[i] * al; g += im.d[i + 1] * al; b += im.d[i + 2] * al; a += al; n++;
    }
    const cover = a / n;
    const step = cover < 0.15 ? 0 : cover < 0.5 ? 0.45 : cover < 0.8 ? 0.75 : 1;
    if (step === 0) continue;
    const o = (ty * size + tx) * 4;
    d[o] = r / a; d[o + 1] = g / a; d[o + 2] = b / a; d[o + 3] = step * 255;
  }
  return d;
}

const PICKS = [
  ['Flash', 'flash', [0, 3, 6], 'flash_px', 16],
  ['White puff', 'whitePuff', [0, 4, 8], 'puff_white_px', 16],
];
const meta = {};
for (const [dir, pre, ids, name, size] of PICKS) {
  ids.forEach((k, j) => {
    const im = decode(path.join(dl, 'kenney_smoke', 'PNG', dir, pre + String(k).padStart(2, '0') + '.png'));
    fs.writeFileSync(path.join(out, `${name}_${j}.png`), encode({ w: size, h: size, d: pixelate(im, size) }));
  });
  meta[name] = { count: ids.length, size, from: `Kenney Smoke Particles / ${dir}` };
}
fs.writeFileSync(path.join(out, 'vfx.json'), JSON.stringify(meta, null, 1));
console.log(JSON.stringify(meta));
