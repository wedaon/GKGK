// Inlines sprite-core.js into index.html -> spirit-sniper.html (single file, opens by double-click)
'use strict';
const fs = require('fs');
const path = require('path');
const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
const core = fs.readFileSync(path.join(root, 'sprite-core.js'), 'utf8');
const tag = '<script src="sprite-core.js"></script>';
if (!html.includes(tag)) throw new Error('script tag not found');
const head = '<!doctype html>\n<html lang="ko">\n<meta charset="utf-8">\n' +
  '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">\n<style>body{margin:0}</style>\n';
const out = head + html.replace(tag, () => '<script>\n' + core + '\n</script>');
fs.writeFileSync(path.join(root, 'spirit-sniper.html'), out);
console.log('spirit-sniper.html', out.length, 'bytes');
