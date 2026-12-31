// Team desk (31 Dec 2026): static checks of the desk screen, its wiring and its database rules.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync('admin.html', 'utf8'), js = fs.readFileSync('assets/team-app.js', 'utf8'), dept = fs.readFileSync('assets/dept-app.js', 'utf8');
const sql = fs.readFileSync('supabase/migrations/20261231180000_team_desk.sql', 'utf8'), routines = fs.readFileSync('assets/routines.js', 'utf8');
test('the team desk has a panel, a hidden staff menu entry, its script and the Organization tile', () => {
  assert.match(html, /<section data-panel="teamdesk"[^>]*hidden>[\s\S]*?id="teamdesk-root"/);
  assert.match(html, /class="nav-i team-staff"[^>]*data-tab="teamdesk" hidden/);
  assert.match(html, /<script src="assets\/team-app\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'teamdesk' && window\.LZTeam\) LZTeam\.open\(sub\);/);
  assert.match(html, /'LZDept', 'LZTeam'(, '[A-Za-z]+')*\]\.forEach/);
  assert.match(html, /\['co:departments', 'dept', 'teamdesk',/);
  assert.match(html, /\[data-panel="teamdesk"\] \[data-go\]/);
});
test('the desk only reads, nudges and writes its note', () => {
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/); assert.doesNotMatch(js, /\.from\(/);
  const rpcs = [...new Set([...js.matchAll(/rpc\('([a-z_]+)'/g)].map(m => m[1]))].sort();
  assert.deepEqual(rpcs, ['is_ceo', 'is_coo', 'is_dept_head', 'is_team_leader', 'team_desk', 'team_desk_context', 'team_note_save', 'team_notes', 'team_nudge']);
  assert.match(js, /Paying money out, hiring and signatures stay with the owner\./);
});
test('a new team needs nothing set up: the leader comes from Organization', () => {
  assert.match(sql, /t\.is_active and p is not null and t\.leader = p/);
});
test('nudges share the once-a-day rule and stay inside the leader\'s own team', () => {
  assert.match(sql, /insert into public\.hq_coo_nudges/); assert.match(sql, /You can nudge only people in your own team\./);
});
test('helpers are internal, the notes table is closed, and nothing is open to anon', () => {
  for (const f of ['team_leads_of(uuid)', 'team_can(bigint)', 'team_people(bigint)']) assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon, authenticated;'), f);
  assert.match(sql, /alter table public\.hq_team_notes enable row level security;/);
  assert.match(sql, /revoke all on public\.hq_team_notes from anon, authenticated;/);
});
test('the Head reads team notes on the department desk and routines open the team note', () => {
  assert.match(dept, /rpc\('team_notes', \{ tm: null, dept: D\.dept \}\)/);
  assert.match(routines, /\['teamdesk:note', 'Weekly note'\]/);
});
