import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/marketing-automation-app.js'),sql=read('../supabase/migrations/20261215170000_app60_marketing_automation.sql');

test('App 60 is registered in HQ with its own panel, script, route and permission-gated navigation',()=>{
 assert.ok(admin.includes("[60, 'Marketing Automation'"));
 assert.ok(admin.includes('data-panel="marketingautomation"'));
 assert.ok(admin.includes('assets/marketing-automation-app.js'));
 assert.ok(admin.includes('LZMarketingAutomation.open(sub)'));
 assert.ok(admin.includes('marketingautomation.view'));
});
test('journeys validate supported triggers, statuses and bounded step actions',()=>{
 assert.ok(sql.includes("trigger_type in ('manual','contact_subscribed','tag_added','campaign_ready')"));
 assert.ok(sql.includes("status in ('draft','testing','active','paused','archived')"));
 assert.ok(sql.includes("coalesce(step->>'type','') not in ('wait','add_tag','create_task','prepare_email')"));
 assert.ok(sql.includes('jsonb_array_length(steps_) not between 1 and 20'));
});
test('simulation is explicitly non-executing and records immutable previews',()=>{
 assert.ok(sql.includes("run_mode text not null default 'simulation'"));
 assert.ok(sql.includes('step_results jsonb'));
 assert.ok(sql.includes('marketing_automation_runs_no_edit'));
 assert.ok(sql.includes('no contact was changed'));
 assert.ok(sql.includes('no task was created'));
 assert.ok(app.includes('does not process a real contact or perform any action'));
});
test('no email, social or external dispatch integration is present',()=>{
 assert.doesNotMatch(app,/fetch\(|sendEmail|send_email|smtp|oauth|access_token/i);
 assert.ok(app.includes('There is no event listener, scheduler'));
});
test('direct table access is revoked and history is append-only',()=>{
 assert.ok(sql.includes('enable row level security'));
 assert.ok(sql.includes('revoke all on public.marketing_automation_journeys'));
 assert.ok(sql.includes('marketing_automation_events_no_edit'));
 assert.ok(sql.includes('before update or delete on public.marketing_automation_events'));
});
test('management RPCs require active staff and explicit manage permission',()=>{
 assert.ok(sql.includes("marketingautomation.manage"));
 assert.ok(sql.includes('public.ap_active_staff'));
});
test('simulation is restricted to Testing or Active configuration and is manager-only',()=>{
 assert.ok(sql.includes("if not (public.is_admin() or public.has_permission('marketingautomation.manage'))"));
 assert.ok(sql.includes("j.status not in ('testing','active')"));
});
