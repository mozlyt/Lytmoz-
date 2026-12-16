import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const read = p => readFile(new URL(p, import.meta.url), 'utf8');

test('App 78 registers the dedicated Data Import & Export workspace', async () => {
  const html = await read('../admin.html');
  const app = await read('../assets/data-import-export-app.js');
  assert.match(html, /assets\/data-import-export-app\.js\?v=1/);
  assert.match(app, /LZOwner\.addPage\('data-transfer', 'up', 'Data Import & Export'/);
});

test('exports are restricted to reviewed, explicit read-only datasets', async () => {
  const app = await read('../assets/data-import-export-app.js');
  assert.match(app, /gov_security_events/);
  assert.match(app, /activity_logs/);
  assert.match(app, /\.select\(cfg\.columns\)\.order\(cfg\.order, \{ ascending: true \}\)\.limit\(5000\)/);
  assert.doesNotMatch(app, /\.insert\(|\.upsert\(|\.update\(|\.delete\(/);
});

test('CSV export quotes fields and protects embedded quotes', async () => {
  const app = await read('../assets/data-import-export-app.js');
  assert.match(app, /replace\(\/"\/g, '""'\)/);
  assert.match(app, /text\/csv;charset=utf-8/);
  assert.match(app, /\.csv/);
});

test('CSV import preview validates file size, headers, duplicates and row width', async () => {
  const app = await read('../assets/data-import-export-app.js');
  assert.match(app, /5 \* 1024 \* 1024/);
  assert.match(app, /unclosed quoted field/);
  assert.match(app, /headers must be unique/);
  assert.match(app, /r\.length !== width/);
  assert.match(app, /first five rows/);
});

test('import preparation cannot mutate destination tables', async () => {
  const app = await read('../assets/data-import-export-app.js');
  assert.match(app, /does not write into HQ tables/);
  assert.match(app, /Import into live business tables is intentionally disabled/);
  assert.doesNotMatch(app, /\.insert\(|\.upsert\(|\.update\(|\.delete\(|rpc\(/);
});

test('CSV file handling is user initiated and errors are visible', async () => {
  const app = await read('../assets/data-import-export-app.js');
  assert.match(app, /data-import-file/);
  assert.match(app, /reader\.onerror/);
  assert.match(app, /role="alert"/);
});

test('phone and desktop browser acceptance covers CSV export and import validation', async () => {
  const workflow = await read('../.github/workflows/data-import-export-browser.yml');
  const browserTest = await read('../tests/ui/data_import_export_ui.py');
  assert.match(workflow, /tests\/ui\/data_import_export_ui\.py/);
  assert.match(browserTest, /"phone"/);
  assert.match(browserTest, /"desktop"/);
  assert.match(browserTest, /unclosed quoted field/);
});
