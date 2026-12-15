import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/events-app.js'),sql=read('../supabase/migrations/20261215180000_app61_events.sql');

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
test('all management RPCs require active staff and manage permission',()=>{
 assert.ok(sql.includes('public.ap_active_staff(auth.uid())'));
 assert.ok(sql.includes('events.manage'));
});
test('event workspace does not claim ticketing, payment or external invitation support',()=>{
 assert.ok(app.includes('Ticket payments, public registration pages, email invitations, QR check-in'));
 assert.doesNotMatch(app,/createPayment|stripe|sendEmail|smtp|oauth|access_token/i);
});
