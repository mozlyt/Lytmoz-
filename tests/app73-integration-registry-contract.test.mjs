import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html');
const app=read('../assets/connected-work.js');
const bridge=read('../supabase/functions/biz-bridge/index.ts');
const routes=read('../supabase/functions/biz-bridge/routes.ts');
const proposal=read('../supabase/proposals/connections-foundation.sql');
const description=JSON.parse(read('../supabase/bridges/mozlyt/description.json'));

test('App 73 uses the existing Connected Businesses panel and owner registry route',()=>{
 assert.match(admin,/data-panel="cx"/);
 assert.match(admin,/id="cx-root"/);
 assert.match(admin,/tab === 'cx' && window\.LZWork\) LZWork\.registry\(\)/);
 assert.match(app,/window\.LZWork = \{ mount: mount, staffEntry: staffEntry, registry: ropen \}/);
 assert.match(app,/rpc\('bz_overview'\)/);
});

test('registry supports business registration, description acceptance and routing maps',()=>{
 for(const fn of ['bz_register','bz_description_accept','bz_part_route','bz_who','bz_overview']) assert.ok(app.includes(fn),fn);
 assert.match(app,/Where its work goes/);
 assert.match(app,/Accept this description/);
 assert.match(app,/Send this work to/);
 assert.match(app,/data-cx-route/);
});

test('connection lifecycle is explicit and changes require a reason',()=>{
 for(const fn of ['bz_make_key','bz_set_public_key','bz_set_enabled']) assert.ok(app.includes(fn),fn);
 assert.match(app,/Reason \(needed\)/);
 assert.match(app,/Switched on/);
 assert.match(app,/Switched off/);
});

test('door credentials stay server-side and browser receives only a fingerprint',()=>{
 assert.match(app,/The key is made inside HQ\\'s Vault and never shown/);
 assert.match(app,/R\.fp\.fp/);
 assert.match(app,/This is not the key/);
 assert.match(bridge,/SUPABASE_SERVICE_ROLE_KEY/);
 assert.match(bridge,/bz_secret/);
 assert.match(bridge,/bz_ticket/);
 assert.doesNotMatch(app,/SUPABASE_SERVICE_ROLE_KEY|service_role/i);
});

test('bridge validates actions against accepted descriptions and records outcomes',()=>{
 assert.match(routes,/ticket\(/);
 assert.match(routes,/secret\(/);
 assert.match(routes,/record\(/);
 assert.match(routes,/description/);
 assert.match(routes,/action/);
 assert.match(proposal,/create table public\.connected_businesses/);
 assert.match(proposal,/create table public\.business_parts/);
 assert.match(proposal,/key_fingerprint/);
 assert.match(proposal,/before update or delete on public\.bridge_actions/);
});

test('business descriptions route work by functional kind, not by business identity',()=>{
 const parts=description.parts;
 assert.ok(Array.isArray(parts) && parts.length>0);
 for(const p of parts) {
   assert.ok(p.key && p.kind && p.label);
   assert.ok(p.list && p.item);
 }
 assert.match(proposal,/join public\.gov_applications a on a\.app_no = k\.app_no/);
 assert.match(proposal,/kind_override/);
});

test('owner registry presents a recent connection activity record',()=>{
 assert.match(app,/var rec = \(d\.recent \|\| \[\]\)/);
 for(const event of ['registered','description.accepted','part.routed','key.made','switched.on','switched.off']) assert.ok(app.includes(event),event);
});
