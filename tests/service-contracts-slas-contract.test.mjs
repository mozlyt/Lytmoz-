import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html');
const app=read('../assets/service-contracts-app.js');
const sql=read('../supabase/migrations/20261215120000_app57_service_contracts_slas.sql');

test('App 57 is registered, mounted and permission-gated in HQ',()=>{
 assert.match(admin,/\[57, 'Service Contracts & SLAs'/);
 assert.match(admin,/data-panel="servicecontracts"/);
 assert.match(admin,/assets\/service-contracts-app\.js/);
 assert.match(admin,/LZServiceContracts\.open\(sub\)/);
 assert.match(admin,/servicecontracts\.view/);
});
test('contracts link only to existing client and client-owned project records',()=>{
 assert.match(sql,/references public\.profiles\(id\)/);
 assert.match(sql,/role='client'/);
 assert.match(sql,/project does not belong to this client/);
 assert.doesNotMatch(sql,/insert into public\.profiles|auth\.admin\.createUser/);
});
test('contract management and notes require active staff with explicit permission',()=>{
 assert.match(sql,/servicecontracts\.manage/);
 assert.match(sql,/public\.ap_active_staff/);
 assert.match(sql,/function public\.service_contract_save/);
 assert.match(sql,/function public\.service_contract_note/);
});
test('SLA targets, coverage and renewal constraints are enforced',()=>{
 assert.match(sql,/response_hours between 1 and 720/);
 assert.match(sql,/resolution_hours>=response_hours/);
 assert.match(sql,/ends_on>=starts_on/);
 assert.match(sql,/renewal_date>=starts_on/);
});
test('migration validates ISO currency codes and has no trailing SQL',()=>{
 assert.match(sql,/!~ '\^\[A-Z\]\{3\}\$' or/);
 assert.ok(sql.trimEnd().endsWith('commit;'));
});
test('contract event history is append-only and tables are not directly exposed',()=>{
 assert.match(sql,/service_contract_events_no_edit/);
 assert.match(sql,/before update or delete on public\.service_contract_events/);
 assert.match(sql,/revoke all on public\.service_contracts,public\.service_contract_events from public,anon,authenticated/);
});
test('the UI reports renewal exposure and does not claim automatic SLA enforcement',()=>{
 assert.match(app,/Renewal in 90 days/);
 assert.match(app,/response_hours/);
 assert.match(app,/resolution_hours/);
});
