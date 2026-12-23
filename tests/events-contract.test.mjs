import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix+', found '+f.length);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/events-app.js'),sql=mig('_app61_events.sql');

test('App 61 has a dedicated HQ panel, script, route and permission-gated navigation',()=>{
 assert.ok(admin.includes("[61, 'Events'"));
 assert.ok(admin.includes('data-panel="events"'));
 assert.ok(admin.includes('assets/events-app.js'));
 assert.ok(admin.includes('LZEvents.open(sub)'));
 assert.ok(admin.includes('events.view'));
});
test('event records validate required names, statuses and chronological date ranges',()=>{
 assert.ok(sql.includes("status text not null default 'draft' check(status in ('draft','published','cancelled','completed'))"));
 assert.ok(sql.includes('constraint hq_events_valid_range check(ends_at>starts_at)'));
 assert.ok(sql.includes('ends_at_<=starts_at_'));
});
test('attendee records are tied to valid non-cancelled events and validate contact fields',()=>{
 assert.ok(sql.includes('references public.hq_events(id) on delete restrict'));
 assert.ok(sql.includes('events_attendee_save'));
 assert.ok(sql.includes("status in ('registered','attended','cancelled')"));
 assert.ok(sql.includes("Choose an existing event that is not cancelled."));
});
test('attendee contact details are returned only to event managers',()=>{
 assert.ok(sql.includes("case when can_manage then"));
 assert.ok(sql.includes("'events.manage'"));
});
test('direct table access is revoked and event history is append-only',()=>{
 assert.ok(sql.includes('enable row level security'));
 assert.ok(sql.includes('revoke all on public.hq_events,public.hq_event_attendees,public.hq_event_events'));
 assert.ok(sql.includes('hq_event_events_no_edit'));
 assert.ok(sql.includes('before update or delete on public.hq_event_events'));
});
test('all management RPCs require staff (owner included) and manage permission',()=>{
 assert.ok(sql.includes('public.is_staff()'));
 assert.ok(sql.includes('events.manage'));
});
test('event workspace does not claim ticketing, payment or external invitation support',()=>{
 assert.ok(app.includes('Ticket payments, email invitations, QR check-in'));assert.ok(app.includes('public sign-up link'));
 assert.doesNotMatch(app,/createPayment|stripe|sendEmail|smtp|oauth|access_token/i);
});

test('Wave 3: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app61_events.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
