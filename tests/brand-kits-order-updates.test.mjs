// Brand kits for email and order updates for buyers (27 Dec 2026). Source checks; the database checks are in
// tests/db/brand-kits-order-updates (run.sh, on throw-away local databases).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227030000_brand_kits_order_updates.sql');
const bridge = read('../supabase/bridges/mozlyt/order-tracking.sql');
const fn = read('../supabase/functions/campaign-send/index.ts'), hook = read('../supabase/functions/biz-hook/logic.ts');
const app = read('../assets/email-marketing-app.js');

test('order updates start OFF and only the owner switches them', () => {
  assert.match(sql, /enabled boolean not null default false/);
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner switches order updates on or off/);
  assert.match(sql, /if not found or not s\.enabled or s\.enabled_at is null/);
  assert.match(sql, /at_ < s\.enabled_at/); // orders placed before switch-on never get emails
  assert.match(app, /Real buyers start getting these emails/);
});
test('each order stage is told once, never after a later one, and only to a real email', () => {
  assert.match(sql, /unique \(business, order_ref, stage\)/);
  assert.match(sql, /public\.ou_rank\(u\.stage\) >= public\.ou_rank\(st\)/);
  assert.match(sql, /em !~\* '\^\[A-Z0-9/);
});
test('order updates stay inside the company\'s free allowance with room for replies', () => {
  assert.match(sql, /day_cap int not null default 40 check \(day_cap between 1 and 90\)/);
  assert.match(sql, /98 - public\.mail_quota_for\(p, interval '24 hours'\)/);
  assert.match(sql, /function public\.mail_quota_for\(provider_ text, since interval\)/);
  assert.match(sql, /public\.mail_quota_for\(dm\.key_provider, interval '24 hours'\) >= 100/); // Email & Inbox checks the sending company's own account
});
test('consent is per company: a campaign reaches only people who agreed to hear from that company', () => {
  assert.match(sql, /where c\.brand_domain = coalesce\(brand_/);
  assert.match(sql, /create unique index email_marketing_contacts_email_key on public\.email_marketing_contacts\(lower\(email\), brand_domain\)/);
  assert.match(sql, /Agreeing to hear from one company is not agreeing to another/);
  assert.match(sql, /Choose an address of the same company/);
});
test('emails are built safely: text is escaped, links and logos must be https', () => {
  assert.match(sql, /function public\.em_esc\(s text\)/);
  assert.match(sql, /logo_url', ''\) ~ '\^https:\/\//);
  assert.match(sql, /button_url_, ''\) ~ '\^https:\/\//);
  assert.match(sql, /The logo must be a web address that starts with https/);
  assert.match(app, /sandbox=""/); // previews are shown in a sealed frame
});
test('the sending functions and queue stay closed to browsers', () => {
  const g = sql.slice(sql.indexOf('-- ---------- grants'));
  for (const f of ['ou_queue', 'ou_claim', 'ou_sent', 'ou_render']) assert.doesNotMatch(g, new RegExp('grant execute on function [^;]*public\\.' + f + '\\([^;]* to (anon|authenticated)'));
  assert.match(sql, /revoke all on public\.hq_order_updates from anon, authenticated/);
});
test('each company sends with its own Resend key; order updates go with the campaign run', () => {
  assert.match(fn, /byProvider\(items\)/); assert.match(fn, /admin\.rpc\("ou_claim"/); assert.match(fn, /admin\.rpc\("ou_sent"/);
  assert.match(hook, /part === "orders" && d\.orderUpdates/);
});
test('the tracking page shows nothing without the order\'s private key, and nothing personal with it', () => {
  assert.match(bridge, /where id = p_order and track_key = p_key/);
  assert.doesNotMatch(bridge.slice(bridge.indexOf('function public.track_order'), bridge.indexOf('revoke all on function public.track_order')), /customer_(name|phone|email)|address/);
  assert.match(bridge, /grant execute on function public\.track_order\(bigint, uuid\) to anon, authenticated/);
  assert.match(bridge, /revoke all on function public\.lytmoz_delivery_notify\(\) from public, anon, authenticated/);
});
