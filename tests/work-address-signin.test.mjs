// Work-address sign-in (24 Dec 2026): staff sign in to HQ with their @lytmoz.com address.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261224120000_work_address_signin.sql');
const join = read('join.html'), admin = read('admin.html'), app = read('assets/mail-app.js');
const sj = read('supabase/functions/staff-join/index.ts'), sa = read('supabase/functions/staff-access/index.ts');

test('the account is made under the work address, and the invite still goes to the personal email', () => {
  assert.ok(sj.includes("createUser({ email: login, password"));
  assert.ok(sj.includes("login = String(info.work_email).toLowerCase();"));
  assert.match(sql, /if lower\(p\.email\) <> lower\(coalesce\(w, i\.email\)\) then raise exception/);
  assert.ok(join.includes("function login() { return (info && (info.work_email || info.email)) || ''; }"));
  assert.ok(!/signInWithPassword\(\{ email: info\.email/.test(join));
  assert.ok(admin.includes("work_local: (f.work.value || '').trim().toLowerCase().split('@')[0] || null"));
});

test('a work address belongs to one person at a time', () => {
  assert.match(sql, /is already someone''s sign-in/);
  assert.match(sql, /already belongs to someone/);
  assert.match(sql, /is already in another open invitation/);
  assert.match(sql, /'hello','support','info','admin'/);
});

test('joining gives the person the inbox for their address, with its earlier mail', () => {
  assert.match(sql, /insert into public\.hq_mail_alias_members \(alias_id, profile_id\) values \(aid, uid\)/);
  assert.match(sql, /on conflict \(local_part\) do update set updated_at = now\(\)/);
});

test('signing in opens the inbox, and a forgotten password goes through the owner', () => {
  assert.ok(admin.includes("if (role !== 'owner' && WORK_RE.test(p.email || '')) setTimeout(function () { goTo('mail'); }, 400);"));
  assert.ok(admin.includes("if (WORK_RE.test(email)) return LZ.setMsg($('login-msg'), 'For '"));
  assert.ok(sa.includes('generateLink({ type: "recovery", email: t.email'));
  assert.ok(!/resetPasswordForEmail|inviteUserByEmail/.test(sa), 'no email is sent to a work address');
});

test('only the owner acts on work sign-ins, after their code step', () => {
  assert.match(sql, /function public\.staff_access_target\(person uuid\)[\s\S]*?if not public\.is_admin\(\) then raise exception 'Only the owner can do this\.'[\s\S]*?perform public\.owner_step_up\(\);/);
  assert.ok(sa.indexOf('asUser.rpc("staff_access_target"') < sa.indexOf('generateLink('));
  assert.match(sql, /grant execute on function public\.staff_address_end\(uuid,uuid,text\) to service_role;/);
  assert.match(sql, /revoke all on function public\.staff_address_end\(uuid,uuid,text\) from authenticated;/);
});

test('ending an address stops the sign-in, keeps the mail and frees the address', () => {
  assert.ok(sa.includes('ban_duration: "876000h"'));
  assert.match(sql, /update public\.staff set status = 'suspended'/);
  assert.match(sql, /delete from public\.hq_mail_alias_members m using public\.hq_mail_aliases a where m\.alias_id = a\.id and m\.profile_id = person;/);
  assert.ok(!/delete from public\.hq_mail\b/.test(sql), 'mail is never deleted');
  assert.ok(app.includes("title: 'End ' + lp.address + '?', danger: true"));
});
