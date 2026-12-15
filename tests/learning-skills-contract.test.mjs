import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const admin = read('../admin.html');
const app = read('../assets/learning-skills-app.js');
const sql = read('../supabase/migrations/20261215110000_app56_learning_skills.sql');

test('App 56 is registered and mounted as a Learning & Skills workspace', () => {
 assert.match(admin, /\[56, 'Learning & Skills', 'cap', \['learning'\]/);
 assert.match(admin, /data-panel="learning"/);
 assert.match(admin, /assets\/learning-skills-app\.js/);
 assert.match(admin, /LZLearning\.open\(sub\)/);
 assert.match(admin, /learning\\.view/);
 assert.match(admin, /data-go="learning"/);
});
test('learning records reuse existing staff identities and do not create accounts', () => {
 assert.match(sql, /references public\.profiles\(id\)/);
 assert.match(sql, /from public\.staff/);
 assert.match(sql, /Active staff access is required/);
 assert.doesNotMatch(sql, /insert into public\.staff|auth\.admin\.createUser/);
});
test('programme management, assignment and progress are permission checked', () => {
 assert.match(sql, /learning\.manage/);
 assert.match(sql, /function public\.learning_course_save/);
 assert.match(sql, /function public\.learning_enrollment_assign/);
 assert.match(sql, /function public\.learning_progress_update/);
 assert.match(sql, /function public\.learning_record_review/);
});
test('learners can update only their own unverified progress', () => {
 assert.match(sql, /rec\.profile_id<>auth\.uid\(\)/);
 assert.match(sql, /verified or waived record cannot be changed by the learner/);
});
test('certificate references require manager-verified completion', () => {
 assert.match(sql, /certificate can only be issued for a completed programme/);
 assert.match(sql, /certificate_issued_at=case when status_='completed' and cert is not null then now\(\)/);
});
test('learning history is append-only and tables are not directly exposed', () => {
 assert.match(sql, /learning_events_no_edit/);
 assert.match(sql, /before update or delete on public\.learning_events/);
 assert.match(sql, /revoke all on public\.learning_courses,public\.learning_enrollments,public\.learning_events from public,anon,authenticated/);
});
