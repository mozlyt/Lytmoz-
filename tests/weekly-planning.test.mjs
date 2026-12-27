// Weekly planning in Meetings & Video (28 Dec 2026): source checks. The database checks are in tests/db/weekly-planning
// (run.sh, on a throw-away local database) and the phone checks in tests/ui/weekly-planning-shots.mjs.
import { test } from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261228000000_weekly_planning.sql'), js = read('../assets/weekly-planning.js'), mt = read('../assets/meetings-app.js'), admin = read('../admin.html');

test('the weekly planning screen loads before Meetings & Video and does not take the Planning app\'s name', () => {
  assert.ok(admin.includes('<script src="assets/weekly-planning.js?v=1"></script><script src="assets/meetings-app.js?v=2"></script>'));
  assert.ok(js.includes('window.LZWeeklyPlan ='));
  assert.ok(!/window\.LZPlanning\s*=/.test(js), 'LZPlanning belongs to the Planning app (App 12)');
  assert.ok(!/data-pl-/.test(js), 'data-pl-* belongs to the Planning app');
  assert.ok(mt.includes("tabs.unshift(['plan', 'Weekly planning'"));
});
test('inner functions stay closed and the tables are read only through functions', () => {
  assert.match(sql, /revoke all on function public\.pl_invitees\(bigint\), public\.pl_member\(bigint\), public\.pl_slot\(bigint, timestamptz\), public\.pl_next_start\(bigint\), public\.pl_ensure\(bigint\)/);
  assert.match(sql, /revoke all on public\.hq_meeting_series, public\.hq_meeting_parts, public\.hq_meeting_chat from public, anon, authenticated;/);
  assert.ok(!/grant[^;]*pl_ensure/.test(sql));
  assert.ok(!/to anon/.test(sql));
});
test('a Department Room post is only ever made in the person\'s own name, on their press', () => {
  const ins = sql.match(/insert into public\.dept_posts[^;]*;/g) || [];
  assert.equal(ins.length, 1);
  assert.match(ins[0], /values \(department_id_, me,/);
  assert.match(sql, /if not public\.dept_member\(department_id_\) then/);
  assert.ok(js.includes("action: 'Post it'"));
});
test('team tasks go through the usual work_assign rules, for the person\'s own team only', () => {
  assert.match(sql, /if assignee_ not in \(select public\.routine_team\(me\)\) then raise exception 'Choose someone on your own team\.'/);
  assert.match(sql, /return public\.work_assign\(assignee_, title_,/);
});
test('nothing touches money, pay, hiring, settings or rights', () => {
  assert.ok(!/permission_grants|payroll|finance\.|org_settings|recruitment|staff_invites/.test(sql));
});
test('a planning meeting is finalised, not just marked done', () => {
  assert.match(sql, /if status_ = 'completed' and m\.kind = 'planning' then raise exception 'Finalise a planning meeting in Weekly planning/);
  assert.match(mt, /if \(planning\(m\)\) return/);
});
