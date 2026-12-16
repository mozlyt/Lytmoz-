import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const read = p => readFile(new URL(p, import.meta.url), 'utf8');

test('App 77 is registered as a dedicated Owner workspace', async () => {
  const html = await read('../admin.html');
  const app = await read('../assets/system-monitoring-app.js');
  assert.match(html, /assets\/system-monitoring-app\.js\?v=1/);
  assert.match(app, /LZOwner\.addPage\('monitor', 'monitor', 'System Monitoring'/);
});

test('monitoring performs explicit read-only checks against existing services', async () => {
  const app = await read('../assets/system-monitoring-app.js');
  assert.match(app, /sb\.auth\.getSession\(\)/);
  assert.match(app, /from\('profiles'\)\.select\('id', \{ count: 'exact', head: true \}\)/);
  assert.match(app, /from\('gov_security_events'\)\.select\('id', \{ count: 'exact', head: true \}\)/);
  assert.match(app, /rpc\('owner_health'\)/);
  assert.doesNotMatch(app, /\.insert\(|\.update\(|\.delete\(|rpc\([^)]*(?:set|update|delete|create)/i);
});

test('each probe records a measured response and an explicit outcome', async () => {
  const app = await read('../assets/system-monitoring-app.js');
  assert.match(app, /performance\.now\(\)/);
  assert.match(app, /ok: true/);
  assert.match(app, /ok: false/);
  assert.match(app, /checkedAt: new Date\(\)\.toISOString\(\)/);
  assert.match(app, /err\.message/);
});

test('refresh is user initiated and no background polling or alert delivery is claimed', async () => {
  const app = await read('../assets/system-monitoring-app.js');
  assert.match(app, /monitor-refresh/);
  assert.doesNotMatch(app, /setInterval|setTimeout|Notification\(|fetch\(/);
  assert.match(app, /not independent external uptime monitoring/);
});

test('phone and desktop browser acceptance runs in the App 77 workflow', async () => {
  const workflow = await read('../.github/workflows/system-monitoring-browser.yml');
  const browserTest = await read('../tests/ui/system_monitoring_ui.py');
  assert.match(workflow, /tests\/ui\/system_monitoring_ui\.py/);
  assert.match(browserTest, /"phone"/);
  assert.match(browserTest, /"desktop"/);
  assert.match(browserTest, /Simulated database denial/);
});

test('monitoring uses the authenticated session and does not expose credentials', async () => {
  const app = await read('../assets/system-monitoring-app.js');
  assert.match(app, /signed-in HQ session/);
  assert.doesNotMatch(app, /service_role|access_token|refresh_token|SUPABASE_.*KEY/i);
});
