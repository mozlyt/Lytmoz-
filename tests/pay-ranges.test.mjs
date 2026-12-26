// Pay ranges (25 Dec 2026): the owner sets a monthly range per position; HR offers outside it are refused; people paid
// outside their range are listed in Payroll. Database run: tests/db/pay_ranges_test.sql (20 checks, passed on live
// Lytmoz inside a rolled-back run).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261225110000_pay_ranges.sql');
const pay = read('assets/payroll-app.js'), rc = read('assets/recruitment-app.js'), admin = read('admin.html');

test('ranges are private and only the owner sets them; no amounts are filled in', () => {
  assert.match(sql, /revoke all on public\.hq_pay_ranges from public, anon, authenticated;/);
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner sets pay ranges\.'/);
  assert.doesNotMatch(sql, /insert into public\.hq_pay_ranges\(position_id,currency,pay_min,pay_max,note,updated_by,updated_at\)\s+select/);
});

test('every new offer is checked; only the owner offers outside the range', () => {
  assert.match(sql, /create trigger hq_offers_pay_range before insert on public\.hq_offers/);
  assert.match(sql, /if public\.is_admin\(\) then return new; end if;/);
  assert.match(sql, /Only the owner can offer outside the range\./);
  assert.match(sql, /when 'daily' then amount\*22/);
});

test('Payroll shows Pay ranges; the offer form shows the range', () => {
  assert.match(pay, /\['ranges', 'Pay ranges'\]/);
  assert.match(pay, /rpc\('prg_save'/);
  assert.match(rc, /rpc\('prg_for_candidate'/);
  assert.ok(admin.includes('assets/payroll-app.js?v=4') && admin.includes('assets/recruitment-app.js?v=7'));
});
