// The Owner's desk (App 01, 27 Dec 2026). Source checks; the database checks are in tests/db/owner-desk (run.sh, on a
// throw-away local database) and the phone checks in tests/ui/owner-desk-shots.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227040000_owner_desk.sql');
const desk = read('../assets/owner-desk.js'), owner = read('../assets/owner.js'), assist = read('../assets/assistant.js');
const ai = read('../supabase/functions/ai-build/index.ts'), admin = read('../admin.html'), css = read('../assets/app.css');

test('the desk is the owner\'s only', () => {
  for (const f of ['owner_desk()', 'owner_desk_tick(step_ text, on_ boolean)', 'owner_desk_note(note_ text)'])
    assert.ok(sql.includes('function public.' + f), f);
  assert.equal((sql.match(/if not public\.is_admin\(\) then raise exception 'Only the owner has the Owner''s desk\.'/g) || []).length, 3);
  assert.match(sql, /alter table public\.owner_desk_days enable row level security;\nrevoke all on public\.owner_desk_days from anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.owner_desk\(\), public\.owner_desk_tick\(text, boolean\), public\.owner_desk_note\(text\) from public, anon;/);
});
test('ticks belong to the day in Accra, so each morning starts fresh', () => {
  assert.match(sql, /\(now\(\) at time zone 'Africa\/Accra'\)::date/);
  assert.match(sql, /primary key \(owner, day\)/);
  assert.match(sql, /not \(step_ = any \(public\.owner_desk_steps\(\)\)\)/);
  assert.match(sql, /array\['bell','sales','bookings','inbox','franchise','evening_bell','tomorrow'\]/);
});
test('the desk only reads: it changes no order, booking, mail or approval', () => {
  assert.doesNotMatch(sql, /update public\.(wr_cards|hq_mail_convs|hq_notifications|chat_ai_chats|gov_approvals)/);
  assert.doesNotMatch(sql, /insert into public\.(wr_cards|hq_mail|hq_notifications)/);
  assert.match(sql, /owner_desk\(\)\n returns jsonb language plpgsql stable security definer/);
  assert.doesNotMatch(desk, /\.from\(|rpc\('(?!owner_desk|owner_safety_check)/); // the screen calls only the desk's own functions and the weekly safety check
});
test('the counts use the same records the apps use, with franchise work kept apart', () => {
  assert.match(sql, /public\.apv_inbox\(\)/);
  assert.match(sql, /account_ref is null and app_no = 19/);
  assert.match(sql, /account_ref is null and app_no = 13/);
  assert.match(sql, /account_ref is not null/);
  assert.match(sql, /due_at < now\(\)/);
  assert.match(sql, /from public\.hq_mail_convs v where v\.status <> 'done'/);
  assert.match(sql, /from public\.chat_ai_chats a where a\.person/);
});
test('each step opens its app', () => {
  for (const k of ['owner:approvals', 'notifications', 'sl', 'ap', 'mail:inbox', 'mail:chats', 'partners:franchises']) assert.ok(desk.includes("go('" + k + "'"), k);
});
test('the Owner app opens on the desk, and the menu lists it', () => {
  assert.match(desk, /LZOwner\.addPage\('desk', 'checklist', 'Owner\\u2019s desk', \{ load: load, render: render \}, true\)/);
  assert.match(owner, /: PAGES\[0\]\[0\];/);
  assert.match(owner, /var at = first \? 0 :/);
  assert.match(admin, /\[1, 'Owner \/ Founder', 'crown', \['owner', 'owner:desk', 'co:owner', 'co:gov'\]/);
  assert.match(admin, /<script src="assets\/owner-desk\.js\?v=2"><\/script>/);
  assert.ok(admin.indexOf('assets/owner.js?v=8') < admin.indexOf('assets/owner-desk.js?v=2'));
});
test('outlined buttons, and colours the cream look keeps', () => {
  assert.match(css, /\.od-go\{[^}]*background:transparent;box-shadow:inset 0 0 0 1px var\(--line2\)/);
  assert.match(css, /\.od-go\.main\{box-shadow:inset 0 0 0 2px var\(--copper\)/);
  assert.doesNotMatch(desk, /class="btn/);
});
test('Ask AI: the owner gets "What needs me today?" and the answer comes from owner_desk()', () => {
  assert.match(assist, /\(A\.owner \? \['What needs me today\?'\] : \[\]\)/);
  assert.match(assist, /window\.LZAssist = \{ start: start, ask: ask \}/);
  assert.match(ai, /if \(access\.owner\) \{ const \{ data: desk, error: deskErr \} = await asUser\.rpc\("owner_desk"\)/);
  assert.match(ai, /Never invent counts/);
});
test('Ask AI reads counts and the owner\'s note, in the routine\'s order', () => {
  const src = ai.slice(ai.indexOf('function ownerDeskText'), ai.indexOf('Deno.serve('))
    .replace('(d: any): string', '(d)').replace(/\((\w+): (unknown|any|string)\)/g, '($1)').replace('const ticks: string[] =', 'const ticks =');
  const ownerDeskText = new Function(src + '; return ownerDeskText;')();
  const t = ownerDeskText({ day: '2026-12-27', as_of: '2026-12-27T08:05:00.1+00:00', ticks: ['bell'], note: '', last_note: { day: '2026-12-26', note: 'Call  the\nKumasi franchise' },
    approvals: 2, bell: { unread: 5, urgent: 1 }, sales: { open: 3, overdue: 1 }, bookings: { open: 1, overdue: 1 }, chats: { open: 1, overdue: 0 },
    franchise: { open: 2, overdue: 0 }, mail: { open: 4, open_nobody: 2, unread: 3, handed: 1 }, evening: { since_morning: 7, unread: 3 } });
  assert.match(t, /live from HQ at 08:05 Accra time, 2026-12-27/);
  assert.match(t, /1\. Bell and Approvals: 2 waiting for the owner's decision; 5 unread alerts \(1 high priority\)\. Open Owner, Approvals, and the bell\. \(ticked done today\)/);
  assert.match(t, /2\. Sales: 3 MOZLYT customer orders open, 1 overdue/);
  assert.match(t, /3\. Appointments: 1 MOZLYT bookings need a person, 1 overdue/);
  assert.match(t, /4\. Email & Inbox: 4 open email conversations \(2 not taken by anyone, 3 unread emails\); 1 MOZLYT live chats waiting; 1 chats the AI handed/);
  assert.match(t, /5\. Partners & Franchises: 2 franchise requests open\./);
  assert.match(t, /note for tomorrow: not written yet/);
  assert.match(t, /The owner's note from 2026-12-26 for today: "Call the Kumasi franchise"/);
  assert.ok(t.indexOf('1. Bell') < t.indexOf('2. Sales') && t.indexOf('2. Sales') < t.indexOf('5. Partners'));
});
