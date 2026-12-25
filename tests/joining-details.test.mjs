// Joining details (25 Dec 2026): the new person fills in their Ghana Card, SSNIT, date of birth, address, emergency
// contact and pay details; HR sees last 4 digits and checks the card. Database run: tests/db/joining_details_test.sql
// (34 checks, passed on live Lytmoz inside a rolled-back run).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261225080000_joining_details.sql');
const rc = read('assets/recruitment-app.js'), pay = read('assets/payroll-app.js'), admin = read('admin.html');

test('the details are private: closed tables, masked numbers, every full number opened is recorded', () => {
  assert.match(sql, /alter table public\.hq_joining_details enable row level security;\nrevoke all on public\.hq_joining_details from public, anon, authenticated;/);
  assert.match(sql, /'ghana_card',public\.jd_mask\(d\.ghana_card\)/);
  assert.match(sql, /insert into public\.hq_joining_views\(profile_id,viewer,field\) values \(person,auth\.uid\(\),field_\);/);
  assert.match(sql, /if auth\.uid\(\) is null or not public\.jd_hr\(\) then raise exception 'Only HR and the owner can open full numbers\.'/);
  assert.match(sql, /revoke all on function public\.jd_mine\(\)[\s\S]*from public, anon;/);
});

test('the card photo sits in a private bucket, each person only in their own folder', () => {
  assert.match(sql, /values \('hq-staff-files','hq-staff-files',false,5242880/);
  assert.match(sql, /with check \(bucket_id='hq-staff-files' and \(storage\.foldername\(name\)\)\[1\] = auth\.uid\(\)::text and public\.is_staff\(\)\)/);
  assert.match(sql, /if path_ is null or split_part\(path_,'\/',1\) <> me::text/);
});

test('Ghana formats: Ghana Card as printed, SSNIT letter and 12 digits, 10-digit Mobile Money', () => {
  assert.match(sql, /ghana_card ~ '\^GHA-\[0-9\]\{9\}-\[0-9\]\$'/);
  assert.match(sql, /ssnit ~ '\^\[A-Z\]\[0-9\]\{12\}\$'/);
  assert.match(sql, /momo_network in \('MTN','Telecel','AirtelTigo'\)/);
});

test('the checklist ticks itself, HR checks the card, and a new card number asks for a new check', () => {
  assert.match(sql, /perform public\.jd_onb_tick\(me,'joining',null,''\);/);
  assert.match(sql, /perform public\.jd_onb_tick\(person,'documents',auth\.uid\(\),''\);/);
  assert.match(sql, /Their Ghana Card number changed\. Check the card again in person\./);
  assert.match(sql, /Where their pay goes has changed\. Confirm it with them before the next payroll\./);
});

test('screens: the person fills in and adds a photo; HR views, opens a number and checks the card; payslips show where pay goes', () => {
  assert.ok(rc.includes("rpc('jd_save', { ghana_card_: v.card"));
  assert.ok(rc.includes("sb.storage.from('hq-staff-files').upload(path, f"));
  assert.ok(rc.includes("rpc('jd_reveal', { person: person, field_: v.open })"));
  assert.ok(rc.includes("rpc('jd_check', { person: person })"));
  assert.ok(pay.includes("'Paid to: ' + s.pay_to"));
  assert.ok(admin.includes('assets/recruitment-app.js?v=6') && admin.includes('assets/payroll-app.js?v=3'));
});
