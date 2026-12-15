import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const read = p => readFile(new URL(p, import.meta.url), 'utf8');

test('App 79 registers the Partners & Franchises owner workspace', async () => {
 const html=await read('../admin.html'), app=await read('../assets/partners-franchises-app.js');
 assert.match(html,/assets\/partners-franchises-app\.js\?v=1/);
 assert.match(app,/LZOwner\.addPage\('partners','biz','Partners & Franchises'/);
});

test('partner records constrain network roles, statuses, rates and relationships', async () => {
 const sql=await read('../supabase/migrations/20261216005000_app79_partners_franchises.sql');
 for(const value of ['franchise','distributor','reseller','marketer','affiliate','agreement_status','commission_rate between 0 and 100','parent_partner_id']) assert.ok(sql.includes(value),value);
 assert.match(sql,/descendants/);
 assert.match(sql,/cannot be placed beneath one of its own descendants/);
});

test('commission and event ledgers are append-only', async () => {
 const sql=await read('../supabase/migrations/20261216005000_app79_partners_franchises.sql');
 assert.match(sql,/before update or delete on public\.hq_partner_commissions/);
 assert.match(sql,/before update or delete on public\.hq_partner_events/);
 assert.match(sql,/entry_type in \('earned','adjustment','reversal'\)/);
});

test('database access is mediated by staff-checked permissioned RPCs', async () => {
 const sql=await read('../supabase/migrations/20261216005000_app79_partners_franchises.sql');
 assert.match(sql,/public\.ap_active_staff\(auth\.uid\(\)\)/);
 assert.match(sql,/public\.has_permission\('partners\.manage'\)/);
 assert.match(sql,/public\.has_permission\('partners\.commission'\)/);
 assert.match(sql,/revoke all on public\.hq_partners,public\.hq_partner_commissions,public\.hq_partner_events from public,anon,authenticated/);
 assert.match(sql,/grant execute on function public\.partners_context\(\)/);
});

test('workspace exposes partner register, hierarchy, agreement and commission review', async () => {
 const app=await read('../assets/partners-franchises-app.js');
 for(const value of ['Partner register','Parent partner','Agreement','Commission ledger','Territory / branch','partners_context','partners_save','partners_commission_add']) assert.ok(app.includes(value),value);
});

test('commission totals remain separated by currency and no payment action is wired', async () => {
 const sql=await read('../supabase/migrations/20261216005000_app79_partners_franchises.sql');
 const app=await read('../assets/partners-franchises-app.js');
 assert.match(sql,/jsonb_object_agg\(x\.currency,x\.total\)/);
 assert.match(app,/no payment gateway or bank transfer is connected/i);
 assert.doesNotMatch(app,/stripe|paystack|flutterwave|transferFunds|payoutExecute/i);
});
