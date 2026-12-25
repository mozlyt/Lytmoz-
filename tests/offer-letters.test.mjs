// Offer letters (24 Dec 2026): HR makes an offer at the Offer stage, the hire accepts it on offer.html by typing their
// name, accepting marks them hired, the staff invitation needs an accepted offer, and joining fills a draft contract.
// The database run is tests/db/offer_letters_test.sql (40 checks, passed on live Lytmoz inside a rolled-back run).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261224230000_offer_letters.sql');
const rc = read('assets/recruitment-app.js'), page = read('offer.html'), admin = read('admin.html');

test('offers are private: the table is closed and the link token is long', () => {
  assert.match(sql, /alter table public\.hq_offers enable row level security;\nrevoke all on public\.hq_offers from public, anon, authenticated;/);
  assert.match(sql, /token text not null unique default replace\(gen_random_uuid\(\)::text \|\| gen_random_uuid\(\)::text, '-', ''\)/);
  assert.match(sql, /where o\.token = tok and char_length\(tok\) >= 40 and c\.purged_at is null/);
  assert.match(sql, /grant execute on function public\.offer_info\(text\), public\.offer_respond\(text,boolean,text,text\) to anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.rc_offer_money\(text,numeric,text\), public\.rc_offer_accept_do\(public\.hq_offers,text,uuid\) from public, anon, authenticated;/);
});

test('only people who manage hiring make, record or withdraw offers', () => {
  for (const fn of ['rc_offer_make', 'rc_offer_record', 'rc_offer_withdraw']) {
    const body = sql.slice(sql.indexOf('create or replace function public.' + fn + '('));
    assert.match(body.slice(0, 900), /if not public\.rc_can\('manage'\) then raise exception 'You cannot manage hiring\.'/);
  }
});

test('the terms follow Ghana basics: at least 15 days leave, probation up to 6 months', () => {
  assert.match(sql, /leave_days int not null default 15 check \(leave_days between 15 and 60\)/);
  assert.match(sql, /probation_months int not null default 3 check \(probation_months between 0 and 6\)/);
  assert.ok(sql.includes('PAYE tax and SSNIT contributions are deducted as the law requires.'));
});

test('accepting needs the full name, and hired comes only from an accepted offer', () => {
  assert.match(sql, /Type your full name exactly as it appears on the letter/);
  assert.match(sql, /They are marked hired when they accept the offer letter\./);
  assert.match(sql, /They need to accept the offer letter first\./);
});

test('joining fills a draft contract and the HR record, without ever blocking the join', () => {
  assert.match(sql, /insert into public\.employment_contracts\(profile_id,title,contract_type,starts_on,status,currency,pay_amount,pay_frequency,notes,created_by,updated_by\)/);
  assert.match(sql, /exception when others then raise warning 'Offer details not carried to the contract/);
  assert.match(sql, /confirmation_date=coalesce\(confirmation_date, case when f\.probation_months > 0/);
});

test('the offer page writes the letter with textContent only and never asks for a password', () => {
  assert.ok(page.includes("sb.rpc('offer_info', { tok: token })"));
  assert.ok(page.includes("sb.rpc('offer_respond', { tok: token, accept_: yes"));
  assert.ok(!/innerHTML/.test(page));
  assert.ok(!/type="password"/.test(page));
  assert.ok(page.includes('<meta name="referrer" content="no-referrer">'));
});

test('Recruitment makes, sends and tracks the offer', () => {
  assert.ok(rc.includes("rpc('rc_offer_make', { cand_: c.id, pay_: Number(v.pay)"));
  assert.ok(rc.includes("location.origin + '/offer.html?t=' + c.offer.token"));
  assert.ok(rc.includes("'https://wa.me/' + waNumber(c.phone)"));
  assert.ok(rc.includes("rpc('rc_offer_record'") && rc.includes("rpc('rc_offer_withdraw'"));
  assert.ok(admin.includes('assets/recruitment-app.js?v=4'));
});
