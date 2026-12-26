// Email Marketing campaign sending (23 Dec 2026): consent, unsubscribe, the free Resend allowance and who presses Send.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261223150000_app58_email_sending.sql');
const fn = read('../supabase/functions/campaign-send/index.ts'), lib = read('../supabase/functions/campaign-send/campaign.ts');
const app = read('../assets/email-marketing-app.js'), unsub = read('../unsubscribe/index.html'), admin = read('../admin.html');

test('only people marked as agreed are ever queued or handed out', () => {
  assert.match(sql, /function public\.em_audience[\s\S]*consent_status = 'subscribed' and c\.consented_at is not null/);
  assert.match(sql, /select c\.id, a\.id, a\.email from public\.em_audience\(c\.audience_tag\)/);
  assert.match(sql, /and k\.consent_status = 'subscribed';/); // checked again at the moment of sending
  assert.match(sql, /set status = 'skipped', error = 'No longer subscribed\.'/);
});
test('HQ clients come in waiting for consent, never as agreed', () => {
  assert.match(sql, /array\['clients'\], 'pending', p\.id/);
  assert.doesNotMatch(sql.slice(sql.indexOf('email_marketing_add_clients()'), sql.indexOf('em_render')), /'subscribed'/);
});
test('re-subscribing someone who stopped needs a new, later agreement', () => {
  assert.match(sql, /old\.consent_status in \('unsubscribed','bounced','complaint'\)/);
  assert.match(sql, /create trigger em_consent_guard before update of consent_status/);
});
test('every email carries a working unsubscribe link and header', () => {
  assert.match(sql, /'https:\/\/lytmoz\.com\/unsubscribe\/\?t=' \|\|/);
  assert.match(lib, /"List-Unsubscribe": "<" \+ it\.unsubscribe \+ ">"/);
  assert.match(lib, /Unsubscribe<\/a>/);
  assert.match(sql, /grant execute on function public\.email_marketing_unsub_info\(uuid\), public\.email_marketing_unsubscribe\(uuid\) to anon, authenticated/);
  assert.match(unsub, /email_marketing_unsubscribe/); assert.match(unsub, /This was a test email/);
  assert.match(unsub, /<meta name="robots" content="noindex">/);
  assert.match(unsub, /b\.onclick=/); // a press, so link scanners in mail apps do not unsubscribe people
});
test('two sending runs never hand out the same email', () => {
  assert.match(sql, /mine := mine \|\| r\.id;/); assert.match(sql, /where s\.id = any\(mine\) and k\.consent_status = 'subscribed'/);
});
test('a bounce or a spam complaint stops future campaigns to that address', () => {
  assert.match(sql, /set consent_status = case when e = 'bounced' then 'bounced' else 'complaint' end/);
});
test('the owner sends a test first and presses Send; others cannot', () => {
  assert.match(sql, /when 'send' then public\.is_admin\(\)/);
  assert.match(sql, /test_sent_at < c\.content_at then raise exception 'Send yourself a test of this version first/);
  assert.match(sql, /changed := c\.subject is distinct from/);
  assert.match(sql, /select \* into me from public\.profiles where id = auth\.uid\(\)/); // the test goes to the owner's own email
  assert.match(app, /Yes, send it/); assert.match(app, /An email cannot be taken back/);
});
test('the free plan is respected: 100 a day and 3,000 a month, shared with Email & Inbox, with a reserve', () => {
  assert.match(sql, /'day_limit', 100, 'month_limit', 3000/);
  assert.match(sql, /least\(100 - s\.reserve - public\.mail_quota_used\(interval '24 hours'\), 3000 - public\.mail_quota_used\(interval '30 days'\)\)/);
  assert.match(sql, /left_ := least\(greatest\(coalesce\(max_, 50\), 0\), 50, \(public\.email_marketing_budget\(\) ->> 'campaign_left'\)::int\)/);
  assert.match(sql, /public\.mail_quota_used\(interval '24 hours'\) >= 100 or public\.mail_quota_used\(interval '30 days'\) >= 3000/);
  assert.match(sql, /direction = 'in'/); // received mail counts toward the quota too
});
test('scheduling and the sending job', () => {
  assert.match(sql, /status = 'scheduled', scheduled_at = at_/);
  assert.match(sql, /cron\.schedule\('email-campaigns', '\*\/10 \* \* \* \*', 'select public\.em_tick\(\)'\)/);
  assert.match(sql, /'x-campaign-hook', hook/);
  assert.match(fn, /same\(req\.headers\.get\("x-campaign-hook"\)/);
});
test('the sending functions are closed to browsers', () => {
  assert.match(sql, /grant execute on function public\.em_hook\(\), public\.em_claim\(int\), public\.em_sent\(jsonb\)[\s\S]*to service_role;/);
  for (const f of ['em_claim', 'em_sent', 'em_events', 'em_hook', 'em_test_done', 'em_queue', 'em_kick'])
    assert.doesNotMatch(sql.slice(sql.indexOf('-- ---------- grants')), new RegExp('grant execute on function [^;]*public\\.' + f + '\\([^;]* to (anon|authenticated)'));
  assert.match(sql, /revoke all on public\.email_marketing_sends from anon, authenticated/);
  assert.match(sql, /revoke all on public\.email_marketing_settings from anon, authenticated/);
});
test('HQ loads the new screen', () => {
  assert.match(admin, /assets\/email-marketing-app\.js\?v=[2-9]/);
  assert.match(app, /H\(\)\.page\(/); assert.match(app, /LZHome\b|H\(\)\.head\('emailmarketing'/);
});
