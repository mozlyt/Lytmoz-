import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { isPublic } from '../scripts/build-site.mjs';

test('website build leaves code, database files and notes off the site', () => {
  for (const p of ['docs/x.png', 'supabase/migrations/a.sql', 'tests/a.test.mjs', 'scripts/site-worker.js',
    '.github/workflows/a.yml', 'README.md', 'package.json', 'wrangler.jsonc', 'assets/models/README.md']) {
    assert.equal(isPublic(p), false, p);
  }
  for (const p of ['index.html', 'admin.html', 'login/index.html', 'assets/app.css', 'assets/profit-planner.mjs',
    'cloudflare/hq-mail-worker.js', 'sw.js', '404.html', 'robots.txt']) {
    assert.equal(isPublic(p), true, p);
  }
});

test('Cloudflare keeps page addresses as they were on GitHub Pages', () => {
  const cfg = readFileSync(new URL('../wrangler.jsonc', import.meta.url), 'utf8');
  assert.match(cfg, /"html_handling":\s*"none"/);
  assert.match(cfg, /"directory":\s*"\.\/_site"/);
  assert.match(cfg, /"main":\s*"scripts\/site-worker\.js"/);
});
