// Department desk (30 Dec 2026): static checks of the desk screen, its wiring and its database rules.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync('admin.html', 'utf8'), js = fs.readFileSync('assets/dept-app.js', 'utf8'), ceo = fs.readFileSync('assets/ceo-app.js', 'utf8');
const sql = fs.readFileSync('supabase/migrations/20261230220000_department_desk.sql', 'utf8'), routines = fs.readFileSync('assets/routines.js', 'utf8');
test('the department desk has a panel, a hidden staff menu entry, its script and the Organization tile', () => {
  assert.match(html, /<section data-panel="dept"[^>]*hidden>[\s\S]*?id="dept-root"/);
  assert.match(html, /class="nav-i dept-staff"[^>]*data-tab="dept" hidden/);
  assert.match(html, /<script src="assets\/dept-app\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'dept' && window\.LZDept\) LZDept\.open\(sub\);/);
  assert.match(html, /'LZCoo', 'LZDept'(, '[A-Za-z]+')*\]\.forEach/);
  assert.match(html, /\[4, 'Organization & People', 'team', \['co:departments', 'dept',/);
  assert.match(html, /\[data-panel="dept"\] \[data-go\]/);
});
test('the desk only reads, nudges, writes its note and the owner\'s job tab pick', () => {
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/);
  assert.doesNotMatch(js, /\.from\(/);
  const rpcs = [...new Set([...js.matchAll(/rpc\('([a-z_]+)'/g)].map(m => m[1]))].sort();
  assert.deepEqual(rpcs, ['dept_desk', 'dept_desk_context', 'dept_desk_kind_set', 'dept_note_save', 'dept_notes', 'dept_nudge', 'is_ceo', 'is_coo', 'is_dept_head', 'team_notes']);
  assert.match(js, /Paying money out stays with the owner\./);
  assert.match(js, /Each signature is the signer\\u2019s own\./);
});
test('a new department needs nothing set up: Heads come from Organization or a level 1-3 position in it', () => {
  assert.match(sql, /d\.head = p and exists \(select 1 from public\.staff s/);
  assert.match(sql, /x\.department_id is not null and x\.level <= 3/);
  assert.match(sql, /desk_kind text check \(desk_kind in \('business', 'technology', 'legal', 'finance'\)\)/);
});
test('each job tab needs its own right before showing figures', () => {
  for (const r of ["has_permission('consultations.view')", "has_permission('clients.view')", "has_permission('servicecontracts.view')", "has_permission('finance.view')"]) assert.ok(sql.includes(r), r);
});
test('nudges share the COO\'s once-a-day rule and stay inside the Head\'s own department', () => {
  assert.match(sql, /insert into public\.hq_coo_nudges/);
  assert.match(sql, /You can nudge only on work in your own department\./);
});
test('helpers are internal, the notes table is closed, and nothing is open to anon', () => {
  for (const f of ['dept_heads_of(uuid)', 'dept_can(bigint)', 'dept_people(bigint)']) assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon, authenticated;'), f);
  assert.match(sql, /alter table public\.hq_dept_notes enable row level security;/);
  assert.match(sql, /revoke all on public\.hq_dept_notes from anon, authenticated;/);
});
test('the CEO desk reads the Head notes and routines open the desk', () => {
  assert.match(ceo, /\['heads', 'flow', 'Head notes'\]/); assert.match(ceo, /rpc\('dept_notes', \{ dept: null \}\)/);
  assert.match(routines, /\['dept:note', 'Weekly note'\]/); assert.match(routines, /\['dept:job', 'Department desk'\]/);
});
