// Lytmoz services to the right people (27 Dec 2026). Source checks; database checks are in tests/db/service-routing
// (run.sh, on a throw-away local database) and phone checks in tests/ui/services-shots.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227230000_lytmoz_service_routing.sql');
const site = read('../assets/site.js'), gigs = read('../assets/gigs-page.js'), gigList = read('../assets/gigs.js');
const page = read('../assets/services-owner.js'), admin = read('../admin.html'), index = read('../index.html'), gigsHtml = read('../gigs/index.html');

test('every gig on the gig menu is in the HQ list', () => {
  const ids = [...gigList.matchAll(/id: *'([a-z0-9-]+)'[^}]*?name: *'/g)].map(m => m[1]);
  assert.equal(ids.length, 19);
  for (const id of ids) assert.ok(sql.includes("('" + id + "', "), id);
});
test('the site says which service a request is for, and an unknown one never loses the request', () => {
  assert.match(site, /service_key: serviceKey\(\) \|\| 'general'/);
  assert.match(gigs, /service_key: order\.kind === 'gig' \? order\.g\.id : order\.s\.id/);
  assert.match(sql, /grant insert \(service_key\) on public\.leads to anon, authenticated;/);
  assert.match(sql, /not exists \(select 1 from public\.lz_services s where s\.key = new\.service_key and s\.active\) then\s+new\.service_key := null;/);
  assert.match(index, /assets\/site\.js\?v=5/);
  assert.match(gigsHtml, /assets\/gigs-page\.js\?v=2/);
});
test('routing never blocks a request: errors only warn', () => {
  assert.match(sql, /exception when others then raise warning 'Request % not routed: %'/);
  assert.match(sql, /exception when others then raise warning 'Won request % not handed over: %'/);
});
test('first reply: the service\'s position, then the Head of Business Development, then the owner', () => {
  assert.match(sql, /who := coalesce\(public\.lz_pick\(coalesce\(s\.first_position, 'sales_rep'\)\), public\.lz_pick\('bizdev_head'\)\);/);
  assert.match(sql, /next_action_at = now\(\) \+ make_interval\(mins => coalesce\(s\.reply_minutes, 60\)\)/);
  assert.match(sql, /from public\.profiles p where p\.role = 'admin';/);
});
test('won work becomes one task for the doing position', () => {
  assert.match(sql, /when \(new\.stage = 'won' and old\.stage is distinct from 'won'\)/);
  assert.match(sql, /if exists \(select 1 from public\.lz_handovers h where h\.lead_id = new\.lead_id\) then return new; end if;/);
  assert.match(sql, /insert into public\.work_items\(title, instructions, assignee, assigned_by, reviewer, priority, due_on\)/);
});
test('only the owner (or structure.manage) changes the list; staff read it; the public cannot', () => {
  assert.match(sql, /revoke all on public\.lz_services from anon, authenticated;/);
  assert.equal((sql.match(/\(select public\.is_admin\(\)\) or \(select public\.has_permission\('structure\.manage'\)\)/g) || []).length, 4);
  assert.match(sql, /create policy "staff read services" on public\.lz_services for select to authenticated using \(\(select public\.is_staff\(\)\)\)/);
  for (const f of ['lz_lead_service()', 'lz_pick(text)', 'lz_lead_route()', 'lz_lead_won()']) assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon, authenticated;'), f);
});
test('Owner app has a Services page', () => {
  assert.match(page, /LZOwner\.addPage\('services', 'services', 'Services'/);
  assert.match(page, /rpc\('lz_services_overview'\)/);
  assert.doesNotMatch(page, /\.from\('(?!lz_services)/);
  assert.match(admin, /<script src="assets\/routines\.js\?v=(2|3)"><\/script>\n<script src="assets\/services-owner\.js\?v=1"><\/script>/);
});
