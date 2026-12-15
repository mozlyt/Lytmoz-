import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const source = readFileSync(new URL('../assets/connected-work.js', import.meta.url), 'utf8');

test('App 19 exposes a status filter derived from connected-business order data', () => {
  assert.match(source, /var statuses = \[\];[\s\S]*if \(W\.app === 19\) \(W\.data \|\| \[\]\)\.forEach/);
  assert.match(source, /data-cw-status=/);
  assert.match(source, /aria-label="Filter orders by status"/);
});

test('status choices include counts and a safe empty-status option', () => {
  assert.match(source, /value: v, count: 0/);
  assert.match(source, /'__none__'/);
  assert.match(source, /\(x\.count\)/);
});

test('status filtering is local to the displayed Sales queue and does not hard-code business statuses', () => {
  assert.match(source, /var rows = W\.app === 19 \? \(W\.data \|\| \[\]\)\.filter/);
  assert.match(source, /String\(c\.status\) === W\.status/);
  assert.doesNotMatch(source, /pending.*confirmed.*shipped/);
});

test('changing the order status repaints the queue without issuing a business action', () => {
  assert.match(source, /document\.addEventListener\('change',[\s\S]*data-cw-status[\s\S]*W\.status = x\.value \|\| 'all';[\s\S]*paint\(W\)/);
  assert.match(source, /data-cw-action/);
});

test('changing queue view or connected business clears a stale status filter', () => {
  assert.match(source, /W\.view = x\.dataset\.cwView; W\.status = 'all'/);
  assert.match(source, /W\.biz = x\.dataset\.cwBiz \|\| null; W\.status = 'all'/);
});

test('Sales remains routed through the shared Work Router as App 19', () => {
  assert.match(source, /function mount\(el, app, opts\)/);
  const admin = readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
  assert.match(admin, /LZWork\.mount\(\$\('sl-root'\), 19\)/);
});
