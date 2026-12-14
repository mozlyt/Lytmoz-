import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const source = readFileSync(new URL('../apps/calendar/calendar-app.js', import.meta.url), 'utf8');

test('Calendar uses its dark charcoal and copper app palette', () => {
  assert.match(source, /--cal-bg:#11100f/);
  assert.match(source, /--cal-surface:#191715/);
  assert.match(source, /--cal-copper:#c98f68/);
  assert.match(source, /background:var\(--cal-bg\)/);
  assert.match(source, /\.lzcal-cell\{[^}]*background:var\(--cal-surface\)/);
});

test('Calendar dates remain high contrast and readable', () => {
  assert.match(source, /\.lzcal-date button\{[^}]*color:#f4e8df/);
  assert.match(source, /font-weight:700;font-size:13px/);
  assert.match(source, /\.lzcal-cell\.outside \.lzcal-date button:first-child\{color:#8c8077\}/);
});

test('Calendar controls and event chips do not use white or lime surfaces', () => {
  assert.match(source, /\.lzcal-primary\{background:var\(--cal-copper\)/);
  assert.match(source, /background:#38271e!important;color:#f2c6a8!important/);
  assert.doesNotMatch(source, /background:#b9d77b|background:var\(--surface,#fff\)|background:var\(--panel2,#edf0e8\)/);
});
