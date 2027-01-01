// Sideways rows (1 Jan 2027, owner's report): the Owner app's tabs ran off the screen after Success with no way to
// reach the rest. Every tab row, the top menu and the other button strips now show arrows at the ends that have more.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const js = read('assets/lz-scrollrow.js');

test('HQ loads the sideways-row helper after the layout layer', () => {
  const html = read('admin.html');
  const a = html.indexOf('assets/lz-layout.js'), b = html.indexOf('assets/lz-scrollrow.js');
  assert.ok(a > 0 && b > a, 'lz-scrollrow.js loads after lz-layout.js');
  assert.ok(html.indexOf('assets/lz-scrollrow.js') < html.indexOf('<template id="lz-later">'), 'it loads with the home screen, not later');
});

test('the helper covers every sideways row that hides its scrollbar', () => {
  const rows = /var ROWS = '([^']+)'/.exec(js)[1].split(',');
  for (const r of ['.own-tabs', '.bar-menu', '.wsx-tabs', '.hq-nav', '.se-chips', '.se-tabs', '.gx-jump']) assert.ok(rows.includes(r), r);
  const css = read('assets/app.css');
  for (const m of css.matchAll(/(\.[a-z-]+)\{[^}]*overflow-x:auto[^}]*scrollbar-width:none/g)) assert.ok(rows.includes(m[1]), m[1] + ' hides its scrollbar but has no arrows');
});

test('the arrows are not buttons, so app button styles and button lists never pick them up', () => {
  assert.match(js, /createElement\('span'\)/);
  assert.doesNotMatch(js, /createElement\('button'\)/);
  assert.match(js, /role', 'presentation'/);
});

test('a mouse wheel moves a row only while it can still move, and the open tab is brought into view', () => {
  assert.match(js, /addEventListener\('wheel'/);
  assert.match(js, /x >= max - 1/);
  assert.match(js, /function showCurrent/);
});

test('the public gig menu page loads it for its jump row', () => {
  assert.match(read('gigs/index.html'), /\/assets\/lz-scrollrow\.js/);
});
