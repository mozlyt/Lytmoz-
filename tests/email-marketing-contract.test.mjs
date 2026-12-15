import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/email-marketing-app.js'),sql=read('../supabase/migrations/20261215130000_app58_email_marketing.sql');
test('App 58 is registered in HQ with its own panel, route and permission-gated navigation',()=>{
 assert.match(admin,/\[58, 'Email Marketing'/);assert.match(admin,/data-panel="emailmarketing"/);
 assert.match(admin,/assets\/email-marketing-app\.js/);assert.match(admin,/LZEmailMarketing\.open\(sub\)/);
 assert.match(admin,/emailmarketing\.view/);
});
test('only explicit opt-in contacts are eligible for campaign audiences',()=>{
 assert.match(sql,/consent_status='subscribed'/);assert.match(sql,/consented_at is not null and consent_source is not null/);
 assert.match(sql,/email_marketing_contact_save/);assert.match(sql,/email_marketing_contacts_email_key/);
});
test('campaign preparation does not implement email delivery or pretend to send',()=>{
 assert.doesNotMatch(app,/sendEmail|send_email|smtp|fetch\(/i);assert.match(app,/No email delivery provider is connected/);
 assert.match(sql,/status in \('draft','ready','archived'\)/);
});
test('all direct table access is revoked and the event history is append-only',()=>{
 assert.match(sql,/enable row level security/);assert.match(sql,/revoke all on public\.email_marketing_contacts/);
 assert.match(sql,/email_marketing_events_no_edit/);assert.match(sql,/before update or delete on public\.email_marketing_events/);
});
test('management RPCs require active staff and explicit manage permission',()=>{
 assert.match(sql,/emailmarketing\.manage/);assert.match(sql,/public\.ap_active_staff/);
});
