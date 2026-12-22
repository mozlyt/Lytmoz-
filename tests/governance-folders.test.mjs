import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const js = readFileSync(new URL('../assets/governance.js', import.meta.url), 'utf8');

test('Organization tab reads Documents folders through dc_context, not the locked table', () => {
  assert.doesNotMatch(js, /from\('hq_dc_folders'\)/);
  assert.match(js, /rpc\('dc_context'\)\.then\(function \(c\) \{ return c && Array\.isArray\(c\.folders\) \? c\.folders\.filter\(function \(x\) \{ return x\.active; \}\) : null; \}\)/);
});
