import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix+', found '+f.length);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/surveys-feedback-app.js'),sql=mig('_app62_surveys_feedback.sql');

test('App 62 has a dedicated HQ panel, script, route and permission-gated navigation',()=>{
 assert.ok(admin.includes("[62, 'Surveys & Feedback'"));
 assert.ok(admin.includes('data-panel="surveys"'));
 assert.ok(admin.includes('assets/surveys-feedback-app.js'));
 assert.ok(admin.includes('LZSurveys.open(sub)'));
 assert.ok(admin.includes('surveys.view'));
});
test('survey definitions validate question count, prompt lengths and lifecycle states',()=>{
 assert.ok(sql.includes("status text not null default 'draft' check(status in ('draft','active','closed','archived'))"));
 assert.ok(sql.includes('jsonb_array_length(questions) between 1 and 20'));
 assert.ok(sql.includes('Every question needs a prompt between 2 and 300 characters.'));
});
test('response capture validates active survey, contact data, rating and answers',()=>{
 assert.ok(sql.includes('Only active surveys can receive responses.'));
 assert.ok(sql.includes("rating_ is not null and rating_ not between 1 and 5"));
 assert.ok(sql.includes("jsonb_typeof(answers_)<>'object'"));
 assert.ok(sql.includes('surveys_response_save'));
 assert.ok(sql.includes('questions_snapshot jsonb'));
 assert.ok(sql.includes('questions_snapshot_,rating_'));
});
test('response details and contact data are returned only to survey managers',()=>{
 assert.ok(sql.includes('case when can_manage then'));
 assert.ok(sql.includes("'surveys.manage'"));
});
test('direct table access is revoked and event history is append-only',()=>{
 assert.ok(sql.includes('enable row level security'));
 assert.ok(sql.includes('revoke all on public.hq_surveys,public.hq_survey_responses,public.hq_survey_events'));
 assert.ok(sql.includes('hq_survey_events_no_edit'));
 assert.ok(sql.includes('before update or delete on public.hq_survey_events'));
});
test('management and response RPCs require active staff and the correct permission',()=>{
 assert.ok(sql.includes('public.is_staff()'));
 assert.ok(sql.includes('surveys.respond'));
 assert.ok(app.includes("S.data.can_respond&&s.status==='active'"));
 assert.ok(sql.includes('surveys.manage'));
});
test('survey UI clearly excludes public links and external distribution',()=>{
 assert.ok(app.includes('public link anyone can answer'));assert.ok(app.includes('Automated email distribution'));
 assert.doesNotMatch(app,/sendEmail|smtp|oauth|access_token|stripe/i);
});

test('Wave 3: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app62_surveys_feedback.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
