import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix+', found '+f.length);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/email-marketing-app.js'),sql=mig('_app58_email_marketing.sql');
test('App 58 is registered in HQ with its own panel, route and permission-gated navigation',()=>{
 assert.match(admin,/\[58, 'Email Marketing'/);assert.match(admin,/data-panel="emailmarketing"/);
 assert.match(admin,/assets\/email-marketing-app\.js/);assert.match(admin,/LZEmailMarketing\.open\(sub\)/);
 assert.match(admin,/emailmarketing\.view/);
});
test('only explicit opt-in contacts are eligible for campaign audiences',()=>{
 assert.match(sql,/consent_status='subscribed'/);assert.match(sql,/consented_at is not null and consent_source is not null/);
 assert.match(sql,/email_marketing_contact_save/);assert.match(sql,/email_marketing_contacts_email_key/);
});
test('campaign sending goes only through the campaign-send function, after a test, when the owner presses Send (23 Dec 2026)',()=>{
 const send=mig('_app58_email_sending.sql');
 assert.doesNotMatch(app,/smtp|api\.resend\.com/i);assert.match(app,/\/functions\/v1\/campaign-send/);
 assert.match(app,/data-em-confirm="send"/);assert.match(app,/Yes, send it/);
 assert.match(send,/Send yourself a test of this version first/);assert.match(send,/when 'send' then public\.is_admin\(\)/);
 assert.match(send,/c\.consent_status = 'subscribed' and c\.consented_at is not null/);
});
test('all direct table access is revoked and the event history is append-only',()=>{
 assert.match(sql,/enable row level security/);assert.match(sql,/revoke all on public\.email_marketing_contacts/);
 assert.match(sql,/email_marketing_events_no_edit/);assert.match(sql,/before update or delete on public\.email_marketing_events/);
});
test('management RPCs require staff (owner included) and explicit manage permission',()=>{
 assert.match(sql,/emailmarketing\.manage/);assert.match(sql,/public\.is_staff\(\)/);
});

test('Wave 3: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app58_email_marketing.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
