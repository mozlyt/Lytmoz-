// Hiring links (24 Dec 2026): Recruitment, the Position Catalogue, onboarding, Learning & Skills, Documents,
// Email & Inbox and Fixed Assets work as one flow. The database run is tests/db/hiring_links_test.sql (60 checks).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261224160000_hiring_links.sql');
const rc = read('assets/recruitment-app.js'), admin = read('admin.html');

test('link 1: Recruitment\'s invitation names the work address', () => {
  assert.match(sql, /public\.rc_invite\(cand_ bigint, work_local_ text default null\)/);
  assert.match(sql, /drop function if exists public\.rc_invite\(bigint\);/);
  assert.ok(rc.includes("rpc('rc_invite', { cand_: Number(b.dataset.id), work_local_:"));
  assert.ok(rc.includes("Their work address becomes their only HQ sign-in"));
});

test('link 2: taking a position gives its starter pack, and a failure never blocks the assignment', () => {
  assert.match(sql, /create trigger position_assignment_pack after insert on public\.position_assignments/);
  assert.match(sql, /exception when others then\s+raise warning 'Starter pack skipped/);
  assert.match(sql, /insert into public\.learning_enrollments\(course_id, profile_id, assigned_by\)/);
  assert.match(sql, /insert into public\.hq_mail_alias_members\(alias_id, profile_id\) select a\.id, person/);
  assert.ok(admin.includes("sb.rpc('pos_pack_choices')"));
  assert.ok(admin.includes("pack_courses: picks('pk_c'), pack_rules: picks('pk_r'), pack_addresses: picks('pk_a')"));
});

test('link 3: steps tick themselves, and only the person accepts a company rule', () => {
  assert.match(sql, /create trigger learning_enrollment_pack after insert or update of status on public\.learning_enrollments/);
  assert.match(sql, /if it\.ref_kind = 'rule' then raise exception 'Only % can accept this/);
  assert.match(sql, /create or replace function public\.rc_rule_accept\(file_ bigint\)/);
  assert.ok(rc.includes("rpc('rc_rule_accept', { file_: Number(b.dataset.id) })"));
  assert.ok(rc.includes("rpc('rc_onboard_handover'"));
});

test('link 4: leaving ends positions, rights and admin roles, and asks for equipment back', () => {
  assert.match(sql, /update public\.position_assignments set ends_on = current_date - 1 where profile_id = person/);
  assert.match(sql, /delete from public\.permission_grants where profile_id = person;/);
  assert.match(sql, /update public\.gov_admin_roles set revoked_at = now\(\)/);
  assert.match(sql, /'Collect equipment from '/);
  assert.match(sql, /grant execute on function public\.staff_address_end\(uuid,uuid,text\) to service_role;/);
});

test('link 5: interviewers score each requirement the position lists', () => {
  assert.match(sql, /Score every requirement the position lists/);
  assert.match(sql, /'req_scores',s\.req_scores/);
  assert.ok(rc.includes("req_scores_: reqs.map(function (r, i) { return { label: r, score: Number(v['req' + i]) }; })"));
  assert.ok(admin.includes('What a person needs for this position · one per line'));
});

test('internal pack functions stay closed to signed-in users', () => {
  assert.match(sql, /revoke all on function public\.pk_lines\(text,int\), public\.pk_onb_for\(uuid\), public\.pk_sync\(uuid\), public\.pk_apply\(uuid,bigint,uuid\),\s+public\.pk_on_assign\(\), public\.pk_on_learning\(\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on public\.hq_rule_accepts from public, anon, authenticated;/);
});
