// Project Manager desk (31 Dec 2026): static checks of the desk screen, its wiring and its database rules.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync('admin.html', 'utf8'), js = fs.readFileSync('assets/project-desk.js', 'utf8');
const coo = fs.readFileSync('assets/coo-app.js', 'utf8'), ceo = fs.readFileSync('assets/ceo-app.js', 'utf8'), routines = fs.readFileSync('assets/routines.js', 'utf8');
const sql = fs.readFileSync('supabase/migrations/20261231190000_project_desk.sql', 'utf8');
test('the project desk has a panel, a hidden staff menu entry, its script and the Projects tile', () => {
  assert.match(html, /<section data-panel="pmdesk"[^>]*hidden>[\s\S]*?id="pmdesk-root"/);
  assert.match(html, /class="nav-i pm-staff"[^>]*data-tab="pmdesk" hidden/);
  assert.match(html, /<script src="assets\/project-desk\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'pmdesk' && window\.LZPmDesk\) LZPmDesk\.open\(sub\);/);
  assert.match(html, /'LZTeam', 'LZPmDesk'\]\.forEach/);
  assert.match(html, /\['pt', 'pmdesk', 'projects',/);
  assert.match(html, /\[data-panel="pmdesk"\] \[data-go\]/);
});
test('the desk only reads, nudges and writes its update', () => {
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/); assert.doesNotMatch(js, /\.from\(/);
  const rpcs = [...new Set([...js.matchAll(/rpc\('([a-z_]+)'/g)].map(m => m[1]))].sort();
  assert.deepEqual(rpcs, ['is_ceo', 'is_coo', 'is_project_manager', 'pm_note_save', 'pm_notes', 'project_desk', 'project_nudge']);
});
test('invoices show as a count only, never amounts', () => {
  assert.match(sql, /'invoices_late', \(select count\(\*\) from public\.invoices/);
  assert.doesNotMatch(sql.slice(sql.indexOf('function public.project_desk'), sql.indexOf('function public.project_nudge')), /amount_cents/);
});
test('nudges share the once-a-day rule and stay on active project work', () => {
  assert.match(sql, /insert into public\.hq_coo_nudges/); assert.match(sql, /You can nudge only on work in an active project\./);
});
test('helpers are internal, the updates table is closed, and nothing is open to anon', () => {
  for (const f of ['pm_holds(uuid)', 'pm_can()']) assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon, authenticated;'), f);
  assert.match(sql, /alter table public\.hq_pm_notes enable row level security;/);
  assert.match(sql, /revoke all on public\.hq_pm_notes from anon, authenticated;/);
});
test('the COO and the CEO read the updates, and routines open the desk', () => {
  assert.match(coo, /\['pm', 'projects', 'Project updates'\]/); assert.match(coo, /rpc\('pm_notes'\)/); assert.match(ceo, /rpc\('pm_notes'\)/);
  assert.match(routines, /\['pmdesk:note', 'Weekly project update'\]/);
});
