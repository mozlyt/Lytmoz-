// Phone check of every HQ screen (22 Dec 2026): guards for the problems it found.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const html = read('admin.html');
const css = read('assets/app.css');

test('every element id written in admin.html is used once, except screens that are never on show together', () => {
  const ids = [...html.matchAll(/ id="([^"]+)"/g)].map((m) => m[1]);
  const seen = {}; ids.forEach((i) => { seen[i] = (seen[i] || 0) + 1; });
  // set-form and ws-post-form are alternative renderings of one screen, only one exists at a time
  const twice = Object.keys(seen).filter((k) => seen[k] > 1 && !['set-form', 'ws-post-form'].includes(k));
  assert.deepEqual(twice, []);
});

test('Service Contracts paints into its own screen, not Security & Access', () => {
  assert.match(html, /data-panel="servicecontracts"[\s\S]*?id="scon-root"/);
  assert.match(read('assets/service-contracts-app.js'), /\$\('scon-root'\)/);
  assert.match(read('assets/security-app.js'), /getElementById\('sc-root'\)/);
});

test('client rows that are buttons are styled like list rows, not browser buttons', () => {
  assert.match(css, /button\.item\{[^}]*background:none[^}]*border:0/);
  assert.match(read('assets/whatsapp-app.js'), /<button type="button" class="item"/);
});

test('Authority Settings stacks each rule with labelled switches on a phone', () => {
  assert.match(html, /<table class="co-rules">/);
  assert.match(html, /cell\(r\[1\], false, 'Department head'\)/);
  assert.match(css, /table\.co-rules td\[data-l\]::before\{content:attr\(data-l\)/);
});

test('figure tiles never swallow record cards that hold buttons, links or pills', () => {
  assert.match(read('assets/lz-appframe.js'), /!x\.querySelector\('button,a,input,select,textarea,\.pill'\)/);
});

test('the month calendar drops the per-day + on narrow phones and New event starts on the chosen day', () => {
  const cal = read('apps/calendar/calendar-app.js');
  assert.match(cal, /@media\(max-width:560px\)\{\.lzcal-cell \.lzcal-date \[data-new-day\]\{display:none\}/);
  assert.match(cal, /if\(a==='new'\)\{openForm\(null,state\.selected\|\|undefined\);return;\}/);
});

test('phones get room under the Ask AI button, readable figure labels and finger-sized controls', () => {
  assert.match(css, /@media \(max-width:640px\)\{[\s\S]*\.hq,body\.owner-mode \.hq-main,body\.staff-mode \.hq-main\{padding-bottom:110px\}/);
  assert.match(css, /\.lzf-kpi small,\.lzf-kpi span\{font-size:12px\}/);
  assert.match(css, /@media \(pointer:coarse\)\{[\s\S]*\.btn\.small\{min-height:40px\}/);
});
