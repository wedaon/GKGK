// 캐릭터 파트 편집기(character-editor.html)를 만든다: 템플릿에 지금 여우비 그림(이나리식, 칸 160)을 data URL 로 넣는다.
// usage: node tools/build-character-editor.js [게임 폴더=../game] [출력=character-editor.html]
'use strict';
const fs = require('fs');
const path = require('path');
const game = process.argv[2] || path.join(__dirname, '..', '..', 'game');
const out = process.argv[3] || path.join(__dirname, 'character-editor.html');
const dir = path.join(game, 'assets', 'sprites', 'player_inari');
const poses = [['idle', '서기'], ['aim', '조준'], ['jump', '점프'], ['hurt', '피격'], ['run', '달리기']];
const sprites = [];
for (const [file, label] of poses) {
  const p = path.join(dir, file + '.png');
  if (fs.existsSync(p)) sprites.push({ key: file, label: `${label} (${file}.png)`, file, src: 'data:image/png;base64,' + fs.readFileSync(p).toString('base64') });
}
const tpl = fs.readFileSync(path.join(__dirname, 'character-editor.template.html'), 'utf8');
fs.writeFileSync(out, tpl.replace('__SPRITES__', JSON.stringify(sprites)));
console.log('wrote', out, sprites.length, 'poses');
