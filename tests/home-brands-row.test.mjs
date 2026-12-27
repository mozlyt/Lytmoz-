// Home page (27 Dec 2026): brands slide into one row, and the menu has an All services button.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const home = readFileSync(new URL('../index.html', import.meta.url), 'utf8');

test('brands sit in one list that the row reads from', () => {
  const list = home.slice(home.indexOf('<ul class="lz-brands"'), home.indexOf('</ul>', home.indexOf('<ul class="lz-brands"')));
  assert.ok(list.length > 0, 'brands list is on the page');
  const items = list.match(/<li class="lz-brand">/g) || [];
  assert.ok(items.length >= 3, 'Abina, MOZLYT and Lytmoz are listed');
  for (const name of ['Abina Community Farm', 'MOZLYT', 'Lytmoz']) assert.ok(list.includes(`lz-brand-name">${name}<`), name);
  assert.match(home, /\.lz-brands\{[^}]*display:flex[^}]*overflow-x:auto/, 'one row, swipes sideways when more brands are added');
});

test('brands slide in from the left and right, and stay still for reduced motion', () => {
  assert.match(home, /i < mid \? '-140px' : i > mid \? '140px'/);
  assert.match(home, /prefers-reduced-motion: reduce\)'\)\.matches\) \|\| !\('IntersectionObserver' in window\)\) return;/);
  assert.match(home, /@media \(prefers-reduced-motion: reduce\)\{\.lz-brands\.lz-slide \.lz-brand\{opacity:1;transform:none/);
});

test('the menu opens with an All services button', () => {
  const menu = home.slice(home.indexOf('<nav id="lz-menu"'), home.indexOf('</nav>', home.indexOf('<nav id="lz-menu"')));
  assert.match(menu, /<a href="\/services\/" data-close class="lz-menu-all"><span>All services<\/span>/);
});

test('MOZLYT shows its recent logo (the one on mozlyt.com)', () => {
  assert.match(home, /<img src="assets\/brands\/mozlyt\.png" width="200" height="200" alt="MOZLYT logo"/);
  assert.ok(readFileSync(new URL('../assets/brands/mozlyt.png', import.meta.url)).length > 1000);
});

test('logos only: names and places hidden from view, each logo still a link', () => {
  assert.match(home, /\.lz-brand-name,\.lz-brand-place\{position:absolute;width:1px;height:1px/);
  const list = home.slice(home.indexOf('<ul class="lz-brands"'), home.indexOf('</ul>', home.indexOf('<ul class="lz-brands"')));
  for (const href of ['https://mozlyt.com', '#now', '#top']) assert.ok(list.includes(`<a href="${href}"`), href);
});
