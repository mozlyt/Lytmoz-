import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const read = p => readFile(new URL(p, import.meta.url), 'utf8');

test('App 75 is registered as its own Owner workspace page', async () => {
  const html = await read('../admin.html');
  const app = await read('../assets/audit-compliance-app.js');
  assert.match(html, /assets\/audit-compliance-app\.js\?v=1/);
  assert.match(app, /LZOwner\.addPage\('audit', 'activity', 'Audit & Compliance'/);
});

test('audit view reads the central governance ledger without mutation APIs', async () => {
  const app = await read('../assets/audit-compliance-app.js');
  assert.match(app, /from\('gov_security_events'\)\.select\('id,at,actor,actor_tier,event,outcome,severity,target_profile,scope,reason,request_id'\)/);
  assert.match(app, /order\('id', \{ ascending: false \}\)\.limit\(500\)/);
  assert.doesNotMatch(app, /\.insert\(|\.update\(|\.delete\(|rpc\(/);
});

test('audit records can be filtered by text, outcome, severity and date range', async () => {
  const app = await read('../assets/audit-compliance-app.js');
  for (const id of ['audit-q','audit-outcome','audit-severity','audit-from','audit-to']) assert.ok(app.includes(id));
  assert.match(app, /r\.outcome !== A\.outcome/);
  assert.match(app, /r\.severity !== A\.severity/);
  assert.match(app, /new Date\(A\.from \+ 'T00:00:00'\)/);
  assert.match(app, /new Date\(A\.to \+ 'T23:59:59'\)/);
});

test('CSV evidence export is filtered and excludes before/after payloads and secrets', async () => {
  const app = await read('../assets/audit-compliance-app.js');
  assert.match(app, /function exportCsv\(\)/);
  assert.match(app, /lytmoz-audit-/);
  assert.match(app, /before\/after payloads and secrets are intentionally excluded/i);
  assert.match(app, /var rows = filtered\(\), header = \['id','at','actor','actor_tier','event','outcome','severity','target_profile','reason','request_id'\]/);
  assert.doesNotMatch(app, /SUPABASE_SERVICE_ROLE_KEY|service_role|access_token|refresh_token/i);
});

test('audit interface explicitly communicates read-only and immutable evidence', async () => {
  const app = await read('../assets/audit-compliance-app.js');
  assert.match(app, /Historical events are immutable/);
  assert.match(app, /This view is read-only/);
  assert.match(app, /exporting does not modify it/i);
  const sql = await read('../supabase/proposals/governance-engine.sql');
  assert.match(sql, /before update or delete on public\.gov_security_events/);
});

test('database backup workflow pins the Supabase CLI instead of resolving latest at runtime', async () => {
  const workflow = await read('../.github/workflows/database-backup.yml');
  assert.match(workflow, /supabase\/setup-cli@v1[\s\S]{0,80}version: 3\.6\.0/);
  assert.doesNotMatch(workflow, /version:\s*latest/);
});

test('App 75 does not create a parallel audit ledger or production migration', async () => {
  const app = await read('../assets/audit-compliance-app.js');
  assert.doesNotMatch(app, /create table|alter table|insert into|delete from/);
  const html = await read('../admin.html');
  assert.match(html, /assets\/governance\.js\?v=3/);
  assert.match(html, /assets\/audit-compliance-app\.js\?v=1/);
});
