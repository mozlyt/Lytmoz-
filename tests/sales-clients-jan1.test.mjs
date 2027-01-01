// Sales & Clients first three fixes (1 Jan 2027): won lead, one customer list, subscription states and reminders.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20270101150000_sales_clients_first_three.sql');
const crm = read('../assets/crm-app.js');
const sx = read('../assets/staff-apps.js');
const admin = read('../admin.html');

test('the contact list never blocks a lead, a sign-up or a sale', () => {
  assert.match(sql, /exception when others then\s+raise warning 'contact link skipped/);
  for (const t of ['leads', 'profiles', 'pos_customers', 'hq_loyalty_members', 'hq_partners'])
    assert.match(sql, new RegExp('create trigger hq_contact_sync after insert or update of [^\\n]+ or delete on public\\.' + t + '\\b'), t);
  assert.doesNotMatch(sql, /alter table public\.(leads|profiles|pos_customers|hq_loyalty_members|hq_partners) add/);
});
test('the new tables are closed to the browser and read only through checked functions', () => {
  assert.match(sql, /revoke all on public\.hq_contacts, public\.hq_contact_links from anon, authenticated;/);
  assert.match(sql, /revoke all on public\.hq_sub_reminders from anon, authenticated;/);
  assert.doesNotMatch(sql, /create policy/i);
  for (const f of ['sx_contacts', 'sx_contact_save', 'sx_subs', 'sx_add_sub']) assert.match(sql, new RegExp('function public\\.' + f + '\\([^)]*\\)[\\s\\S]{0,420}perform public\\.sx_need\\('), f);
  assert.match(sql, /revoke all on function public\.subs_remind_run\(\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.hq_contact_link\(/);
});
test('a portal account is never given a business or a plan by a phone match', () => {
  assert.doesNotMatch(sql, /insert into public\.organization_members/);
  assert.match(sql, /insert into public\.subscriptions \(client_id, organization_id, plan, amount_cents, currency, billing_interval, status, started_on, renews_on\)\s+values \(null, org,/);
});
test('winning a lead needs CRM and Subscriptions Manage, and sends nothing', () => {
  assert.match(sql, /public\.has_permission\('consultations\.manage'\) and public\.has_permission\('subs\.manage'\)/);
  assert.match(sql, /if d\.subscription_id is not null then raise exception 'This lead is already won/);
  const win = sql.slice(sql.indexOf('function public.crm_lead_win('), sql.indexOf('function public.crm_lead_wins('));
  assert.doesNotMatch(win, /invoices|nc_notify|client_mail|email_send/);
  assert.ok(crm.includes("rpc('crm_lead_win',"));
  assert.ok(crm.includes('Nothing is sent to the client and no invoice is made.'));
});
test('only the owner pauses, resumes or stops a plan; reminders go to the team only', () => {
  assert.match(sql, /function public\.sx_sub_set_status[\s\S]{0,200}if not public\.is_admin\(\) then raise exception 'Only the owner/);
  const rem = sql.slice(sql.indexOf('function public.subs_remind_run('), sql.indexOf("cron.schedule('subs-remind'"));
  assert.match(rem, /perform public\.nc_notify\(m,/);
  assert.doesNotMatch(rem, /client_mail|email_send|insert into public\.invoices/);
  assert.match(sql, /cron\.schedule\('subs-remind', '15 7 \* \* \*', 'select public\.subs_remind_run\(\)'\)/);
});
test('screens: dropdowns in one sideways row, owner opens the same screens', () => {
  assert.ok(crm.includes('<select id="crm-stage" aria-label="Pipeline stage">'));
  assert.doesNotMatch(crm, /class="own-tabs"/);
  assert.ok(sx.includes('row mk-xrow lz-scrollrow'));
  assert.ok(sx.includes('data-sx-show'));
  assert.ok(admin.includes("[45, 'Contacts', 'contacts', ['sx:contacts', 'members', 'orgs'], 'Clients & partners']"));
  assert.ok(admin.includes("[21, 'Subscriptions', 'subs', ['sx:subs', 'subs'], 'Recurring services']"));
  assert.ok(admin.includes('assets/staff-apps.js?v=2') && admin.includes('assets/crm-app.js?v=5'));
});
