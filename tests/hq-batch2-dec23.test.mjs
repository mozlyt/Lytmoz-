// Batch 2 of the 23 Dec 2026 duplicates-and-gaps fixes: each job has one home in the menu.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const html = fs.readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
const ch = fs.readFileSync(new URL('../assets/creative-app.js', import.meta.url), 'utf8');
const block = html.slice(html.indexOf('var DEPTS = ['), html.indexOf('var PUB = {'));
const apps = [...block.matchAll(/\[(\d+), '([^']+)', '[a-z-]+', \[([^\]]*)\], '[^']*'(?:, (?:null|'[^']*'), (\d+))?\]/g)]
  .map((m) => ({ n: +m[1], name: m[2], keys: [...m[3].matchAll(/'([^']+)'/g)].map((k) => k[1]), inside: m[4] ? +m[4] : null }));

test('every app is still in the register, and merged apps name the app they sit in', () => {
  assert.equal(apps.length, 79);
  const inside = Object.fromEntries(apps.filter((a) => a.inside).map((a) => [a.n, a.inside]));
  assert.deepEqual(inside, { 25: 40, 50: 76, 51: 53, 52: 48, 60: 72 });
});

test('no screen has two homes', () => {
  const seen = {};
  for (const a of apps) for (const k of a.keys) { assert.ok(!seen[k], `${k} is in app ${seen[k]} and app ${a.n}`); seen[k] = a.n; }
});

test('security, logs and governance each live in one app', () => {
  const where = (k) => apps.find((a) => a.keys.includes(k)).n;
  assert.equal(where('security'), 74); assert.equal(where('owner:governance'), 74);
  assert.equal(where('audit'), 75); assert.equal(where('activity'), 75); assert.equal(where('set:orecords'), 75);
  assert.equal(where('co:gov'), 1);
  assert.match(html, /\['tab:security', 'shield', 'Security & Access Control'/, 'General Settings points to the one security app');
});

test('the menu and home page skip merged apps and list their screens under the new home', () => {
  assert.match(html, /d\.apps\.filter\(function \(a\) \{ return !a\[6\]; \}\)\.map\(function \(a\) \{\n\s+var num/);
  assert.match(html, /if \(a\[6\]\) \(INSIDE\[a\[6\]\] = INSIDE\[a\[6\]\] \|\| \[\]\)\.push\(a\)/);
});

test('Creative House shows only tools that work today', () => {
  assert.match(ch, /function usable\(t\) \{ return t\[3\] !== 'soon' && t\[3\] !== 'paid'; \}/);
  assert.equal((ch.match(/\.filter\(usable\)/g) || []).length, 3);
});
