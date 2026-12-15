import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html');
const app=read('../assets/workflow-automation-app.js');
const sql=read('../supabase/migrations/20261216004000_app72_workflow_automation.sql');

test('App 72 is registered with its own HQ panel, launcher route and permission-gated navigation',()=>{
 assert.ok(admin.includes("[72, 'Workflow Automation'"));
 assert.ok(admin.includes('data-panel="workflowautomation"'));
 assert.ok(admin.includes('id="wa-root"'));
 assert.ok(admin.includes('data-go="workflowautomation"'));
 assert.ok(admin.includes('assets/workflow-automation-app.js'));
 assert.ok(admin.includes("tab === 'workflowautomation' && window.LZWorkflowAutomation"));
});

test('workflow definitions constrain event types, actions, statuses and JSON configuration',()=>{
 for(const v of ['task_overdue','approval_requested','appointment_booked','order_received','invoice_overdue','support_ticket_created','create_task','request_approval','assign_owner','add_tag','enabled','paused']) assert.ok(sql.includes(v));
 assert.ok(sql.includes("jsonb_typeof(coalesce(conditions_,'{}'::jsonb))"));
 assert.ok(sql.includes("jsonb_typeof(coalesce(action_config_,'{}'::jsonb))"));
});

test('rules, dry runs and history have RLS, revoked direct access and immutable history',()=>{
 assert.ok(sql.includes('enable row level security'));
 assert.ok(sql.includes('revoke all on public.workflow_automation_rules'));
 assert.ok(sql.includes('before update or delete on public.workflow_automation_events'));
 assert.ok(sql.includes('before update or delete on public.workflow_automation_runs'));
});

test('all data operations require active staff and workflow management permission',()=>{
 assert.ok(sql.includes("public.has_permission('workflowautomation.manage')"));
 assert.ok(sql.includes('public.ap_active_staff(auth.uid())'));
 assert.ok(sql.includes('workflow_automation_context'));
});

test('dry run records a preview but never executes or mutates operational actions',()=>{
 assert.ok(sql.includes("w.status not in ('testing','enabled')"));
 assert.ok(sql.includes("'execution','not_executed'"));
 assert.ok(sql.includes('no operational action executed'));
 assert.ok(app.includes('No event is emitted'));
 assert.ok(app.includes('no task, notification, approval or record is created'));
 assert.ok(app.includes('no live action dispatcher'));
});

test('UI exposes rules, event/action catalogue, editing and simulation history',()=>{
 for(const v of ['Create workflow rule','Simulation history','Event &amp; action catalogue','Run dry test','workflow_automation_rule_save','workflow_automation_simulate']) assert.ok(app.includes(v));
 assert.ok(!/\b(prompt|alert|confirm)\s*\(/.test(app));
});
