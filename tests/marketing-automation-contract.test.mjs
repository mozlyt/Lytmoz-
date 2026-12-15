import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/marketing-automation-app.js'),sql=read('../supabase/migrations/20261215170000_app60_marketing_automation.sql');
test('App 60 is registered in HQ with its own panel, script, route and permission-gated navigation',()=>{
 assert.match(admin,/\[60, 'Marketing Automation'/);assert.match(admin,/data-panel="marketingautomation"/);
 assert.match(admin,/assets\/marketing-automation-app\.js/);assert.match(admin,/LZMarketingAutomation\.open\(sub\)/);
 assert.match(admin,/marketingautomation\.view/);
});
test('journeys validate supported triggers, statuses and bounded step actions',()=>{
 assert.match(sql,/trigger_type in \('manual','contact_subscribed','tag_added','campaign_ready'\)/);
 assert.match(sql,/status in \('draft','testing','active','paused','archived'\)/);
 assert.match(sql,/coalesce(step->>'type','') not in \('wait','add_tag','create_task','prepare_email'\)/);
 assert.match(sql,/jsonb_array_length\(steps_\) not between 1 and 20/);
});
test('simulation is explicitly non-executing and records immutable previews',()=>{
 assert.match(sql,/run_mode text not null default 'simulation'/);
 assert.match(sql,/step_results jsonb/);assert.match(sql,/marketing_automation_runs_no_edit/);
 assert.match(sql,/no contact was changed/);assert.match(sql,/no task was created/);
 assert.match(app,/does not process a real contact or perform any action/);
});
test('no email, social or external dispatch integration is present',()=>{
 assert.doesNotMatch(app,/fetch\(|sendEmail|send_email|smtp|oauth|access_token/i);
 assert.match(app,/There is no event listener, scheduler/);
});
test('direct table access is revoked and history is append-only',()=>{
 assert.match(sql,/enable row level security/);assert.match(sql,/revoke all on public\.marketing_automation_journeys/);
 assert.match(sql,/marketing_automation_events_no_edit/);assert.match(sql,/before update or delete on public\.marketing_automation_events/);
});
test('management RPCs require active staff and explicit manage permission',()=>{
 assert.match(sql,/marketingautomation\.manage/);assert.match(sql,/public\.ap_active_staff/);
});
test('simulation is restricted to Testing or Active configuration and is manager-only',()=>{
 assert.match(sql,/not \(public\.is_admin\(\) or public\.has_permission\('marketingautomation.manage'\)\)/);
 assert.match(sql,/j.status not in \('testing','active'\)/);
});
