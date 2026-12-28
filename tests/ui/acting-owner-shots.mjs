// Phone pictures and checks of the acting owner (28 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// Owner: Acting owner tab (make one, see it, stop it), the dashboard notice and Your apps. Deputy: the Acting owner menu
// entry, only Dashboard and Approvals, the banner with what still needs the owner, and deciding each kind of approval.
// Usage: node tests/ui/acting-owner-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var DEP=${who === 'deputy'};
var ME=DEP?'d1':'u1', ago=function(h){return new Date(Date.now()-h*3600000).toISOString()}, inDays=function(d){return new Date(Date.now()+d*864e5).toISOString()};
var items=[{source:'payment',id:1,title:'Payment DEP-1',who:'Ama Bakery',since:ago(70),amount_cents:40000,currency:'GHS'},
 {source:'leave',id:2,title:'Annual leave: 05 Jan – 06 Jan (2 days)',who:'Kojo Asante',since:ago(50)},
 {source:'work',id:3,title:'Logo pack',who:'Yaw Asante',since:ago(30)},
 {source:'approval',id:4,title:'New laptop',who:'Kojo Asante',since:ago(26),kind:'purchase',step:3,steps:3,as:'The owner',amount_cents:1200000,currency:'GHS'},
 {source:'timesheet',id:5,title:'Timesheet, week of 21 Dec (38.5 h)',who:'Kojo Asante',since:ago(20)},
 {source:'design',id:6,title:'Design: Christmas flyer',who:'Esi Owusu',since:ago(12)},
 {source:'invite',id:7,title:'Invite Efua Mensah as Sales Representative',who:'Chy Okafor',since:ago(6)},
 {source:'post',id:8,title:'Team outing on Saturday',who:'Kojo Asante',since:ago(3)}];
if(!DEP) items.push({source:'report',id:9,title:'Reported conversation',detail:'Rude message',who:'Kojo Asante',since:ago(2)});
window.__ITEMS=items;
var dels=[], revs=[];
var status=function(){ if(DEP) return {owner:false,acting:true,starts_at:ago(24),ends_at:inDays(13),given_by:'Mensah Augustus',needs_owner:{signatures:1,leadership_invites:1,exceptions:0,reported_chats:1}};
  var live=dels.filter(function(d){return !revs.some(function(r){return r.delegation_id===d.id})&&new Date(d.ends_at)>new Date()});
  return {owner:true,acting:false,handovers:live.map(function(d){return {id:d.id,person:'Esi Owusu',starts_at:d.starts_at,ends_at:d.ends_at,running:new Date(d.starts_at)<=new Date()}})}; };
function q(data,cb){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){var v=cb?cb():data;return Promise.resolve({data:v,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:DEP?'esi@lytmoz.com':'x@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:DEP?'staff':'owner',error:null});
  if(n==='my_workspace'&&DEP)return Promise.resolve({data:{positions:[{id:17,title:'Sales Representative',level:5,blocks:['duties','work'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]},error:null});
  if(n==='owner_acting_status')return Promise.resolve({data:status(),error:null});
  if(n==='apv_inbox')return Promise.resolve({data:{items:window.__ITEMS.slice(),is_owner:!DEP,acting_owner:DEP,can_request:DEP},error:null});
  var done=function(){window.__DONE=(window.__DONE||[]).concat([[n,a]]);return Promise.resolve({data:n==='apv_decide'?{ok:true,status:'approved'}:'ok',error:null})};
  if(n==='owner_payment_decide'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='payment'&&x.id===a.pid)});return done()}
  if(n==='leave_decide'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='leave'&&x.id===a.rid)});return done()}
  if(n==='ts_decide'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='timesheet'&&x.id===a.sid)});return done()}
  if(n==='apv_decide'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='approval'&&x.id===a.aid)});return done()}
  if(n==='design_review'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='design'&&x.id===a.id_)});return done()}
  if(n==='work_act'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='work'&&x.id===a.item)});return done()}
  if(n==='decide_invite_request'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='invite'&&x.id===a.req)});return done()}
  if(n==='org_moderate'){window.__ITEMS=window.__ITEMS.filter(function(x){return !(x.source==='post'&&x.id===a.post)});return done()}
  if(n==='owner_health'&&DEP)return or('owner_health',a);
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&DEP)return q([{id:ME,name:'Esi Owusu',role:'staff',email:'esi@lytmoz.com'}]);
  if(t==='profiles')return q([{id:'u1',name:'Mensah Augustus',role:'admin'},{id:'d1',name:'Esi Owusu',role:'staff'},{id:'s5',name:'Kojo Asante',role:'staff'}]);
  if(t==='owner_delegations'){var p=q(null,function(){return dels.slice().reverse()});return new Proxy(p,{get:function(tt,k){if(k==='insert')return function(row){var d=Object.assign({id:'del-'+(dels.length+1),created_at:new Date().toISOString()},row);dels.push(d);window.__DEL=d;return q([d])};return p[k]}})}
  if(t==='owner_delegation_revocations'){var r=q(null,function(){return revs.slice()});return new Proxy(r,{get:function(tt,k){if(k==='insert')return function(row){var x=Object.assign({revoked_at:new Date().toISOString()},row);revs.push(x);return q([x])};return r[k]}})}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8771);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'deputy' ? 'staff' : 'owner'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8771') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8771/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const goTab = async (pg, key) => { await pg.evaluate((k) => document.querySelector('#owner-tabs [data-go="' + k + '"]').click(), key); await wait(1300); };
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(900); };
const T = () => (document.getElementById('owner-view') || {}).innerText || '';
const tabs = (pg) => pg.evaluate(() => [...document.querySelectorAll('#owner-tabs .own-tab')].map(x => x.textContent.trim()));
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const accept = (pg) => pg.evaluate(() => { var d = [...document.querySelectorAll('.lz-dlg button')].filter(x => /Confirm payment|Stop now|Mark not received/.test(x.textContent)); if (d[0]) d[0].click(); return !!d[0]; });

// ================= the owner =================
let { pg, errs } = await open('owner');
await go(pg, 'owner:delegations'); let t = await pg.evaluate(T);
ok('owner: tab is called Acting owner', (await tabs(pg)).some(x => /Acting owner/.test(x)), (await tabs(pg)).join(' | '));
ok('owner: empty state says every approval waits for you', t.includes('Nobody is acting owner. Every approval waits for you.'), t.slice(0, 400));
await shot(pg, '01-owner-acting-owner-tab-empty');
await tap(pg, '[data-ctl-new="del"]'); t = await pg.evaluate(T);
ok('owner: the form explains what the acting owner may do', t.includes('Make an acting owner') && t.includes('Organization Room posts') && t.includes('never their own items'), t.slice(0, 900));
ok('owner: no list of powers to choose from', await pg.evaluate(() => !document.querySelector('#ctl-del-form select[name=power]') && document.querySelector('#ctl-del-form [name=power]').value === 'acting_owner'));
await pg.evaluate(() => { var f = document.getElementById('ctl-del-form'); var o = [...f.who.options].find(x => /Esi/.test(x.textContent)); f.who.value = o ? o.value : ''; f.reason.value = 'Travelling to Lagos for 2 weeks'; f.scrollIntoView({ block: 'start' }); });
await shot(pg, '02-owner-make-acting-owner-form');
await tap(pg, '#ctl-del-form button[type=submit]'); await wait(800); t = await pg.evaluate(T);
ok('owner: saved as acting_owner for Esi', await pg.evaluate(() => window.__DEL && window.__DEL.power === 'acting_owner' && window.__DEL.delegate_id === 'd1'));
ok('owner: shows as Active', /Acting owner: every approval · Esi Owusu/.test(t) && t.includes('Active'), t.slice(0, 600));
await shot(pg, '03-owner-acting-owner-active');
await pg.evaluate(() => { var d = document.querySelector('details.card summary'); if (d) d.click(); }); await wait(300); t = await pg.evaluate(T);
ok('owner: lists what always stays with them', ['Transfer or share ownership', 'Pay money out', 'Read or close a reported private chat'].every(x => t.includes(x)), t.slice(-700));
await pg.evaluate(() => { var d = [...document.querySelectorAll('details.card')].pop(); d.scrollIntoView({ block: 'center' }); }); await wait(200);
await shot(pg, '04-owner-what-stays-with-you');
await go(pg, 'owner:dash'); t = await pg.evaluate(T);
ok('owner: dashboard says Esi is acting owner', /Esi Owusu is acting owner until/.test(t), t.slice(0, 400));
ok('owner: dashboard lists Your apps', t.includes('Your apps') && ['Approvals', 'Payments & invoices', 'Accounting', 'Members & Staff', 'Governance', 'Meetings & Video', 'Email & Inbox', 'Sign', 'Security & Access'].every(x => t.includes(x)), t.slice(-900));
ok('owner: no sideways scroll on the dashboard', await noSide(pg));
await shot(pg, '05-owner-dashboard-notice');
await pg.evaluate(() => document.querySelector('.own-apps').scrollIntoView({ block: 'center' })); await wait(300);
await shot(pg, '06-owner-your-apps');
// every app tile opens its app
const keys = await pg.evaluate(() => [...document.querySelectorAll('.own-app')].map(x => x.dataset.go)); const e0 = errs.length;
for (const k of keys) {
  await go(pg, 'owner:dash'); await pg.evaluate((kk) => document.querySelector('.own-app[data-go="' + kk + '"]').click(), k); await wait(700);
  const panel = k.startsWith('co:') ? 'company' : k;
  ok('owner: Your apps opens ' + k, await pg.evaluate((p) => { var s = document.querySelector('[data-panel="' + p + '"]'); return !!s && !s.hidden; }, panel));
}
ok('owner: no page errors from the Owner app while opening every app', !errs.slice(e0).some(x => /owner/.test(x)), errs.join(' | ')); errs.splice(e0);
// the owner sees every tab still
await go(pg, 'owner');
ok('owner: still has every tab', (await tabs(pg)).length >= 10, (await tabs(pg)).join(' | '));
await go(pg, 'owner:approvals'); t = await pg.evaluate(T);
ok('owner: still sees the reported conversation', t.includes('Reported conversation'));
ok('owner: still has Open buttons', await pg.evaluate(() => [...document.querySelectorAll('#owner-view .own-appr button')].some(x => x.textContent.trim() === 'Open')));
// stop the handover
await go(pg, 'owner:delegations');
await pg.evaluate(() => { var d = document.querySelector('details.own-item'); d.open = true; d.querySelector('input[name=reason]').value = 'Back early'; });
await tap(pg, '[data-ctl-revoke] button[type=submit]'); await wait(500); await shot(pg, '07a-owner-stop-confirm'); ok('owner: asks before stopping', await accept(pg)); await wait(900); t = await pg.evaluate(T);
ok('owner: Stop now ends it', t.includes('Stopped') && t.includes('Nobody is acting owner'), t.slice(0, 600));
await shot(pg, '07-owner-stopped');
ok('owner: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the acting owner =================
({ pg, errs } = await open('deputy'));
ok('deputy: menu shows Acting owner', await pg.evaluate(() => { var b = document.querySelector('.hq-nav .nav-i.own-staff'); return b && !b.hidden && getComputedStyle(b).display !== 'none'; }));
await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.own-staff').scrollIntoView({ block: 'center' })); await wait(200);
await shot(pg, '08-deputy-menu');
await tap(pg, '.hq-nav .nav-i.own-staff'); await wait(900); t = await pg.evaluate(T);
ok('deputy: only Dashboard and Approvals', JSON.stringify((await tabs(pg)).map(x => x.replace(/\d+/g, '').trim())) === JSON.stringify(['Dashboard', 'Approvals']), (await tabs(pg)).join(' | '));
ok('deputy: banner with end date and giver', /You are acting owner until/.test(t) && t.includes('Mensah Augustus handed you every approval'), t.slice(0, 500));
ok('deputy: what still needs the owner', t.includes('1 document waits for the owner\u2019s signature') && t.includes('1 invitation to the board, CEO or COO') && t.includes('1 reported conversation') && t.includes('signatures, transferring ownership and paying money out'), t.slice(0, 900));
ok('deputy: figure cards do not open other apps', await pg.evaluate(() => !document.querySelector('#owner-view .own-card[data-go]') && document.querySelectorAll('#owner-view .own-card.still').length === 5));
ok('deputy: no Your apps', !t.includes('Your apps'));
ok('deputy: no sideways scroll', await noSide(pg));
await shot(pg, '09-deputy-dashboard');
await shot(pg, '10-deputy-dashboard-whole', true);
await goTab(pg, 'owner:approvals'); t = await pg.evaluate(T);
ok('deputy: sees 8 approvals, no reported conversation', (await pg.evaluate(() => document.querySelectorAll('#owner-view .own-appr').length)) === 8 && !t.includes('Reported conversation'), t.slice(0, 300));
ok('deputy: no Open buttons', await pg.evaluate(() => ![...document.querySelectorAll('#owner-view .own-appr button')].some(x => x.textContent.trim() === 'Open')));
ok('deputy: every item has its own decide buttons', await pg.evaluate(() => [...document.querySelectorAll('#owner-view .own-appr')].every(c => c.querySelectorAll('[data-own-act]').length >= 1)));
await shot(pg, '11-deputy-approvals');
// decide each kind
const decide = async (kind, id, a, reason) => {
  const has = await pg.evaluate((k, i, x) => !!document.querySelector('[data-own-act="' + x + '"][data-kind="' + k + '"][data-id="' + i + '"]'), kind, id, a);
  if (!has) { ok('deputy: button for ' + kind + ' ' + a, false, await pg.evaluate(T)); return; }
  await pg.evaluate((k, i, x) => document.querySelector('[data-own-act="' + x + '"][data-kind="' + k + '"][data-id="' + i + '"]').click(), kind, id, a); await wait(700);
  if (kind === 'payment') { await accept(pg); await wait(900); }
  if (reason) { await pg.evaluate((k, i, r) => { var f = document.querySelector('[data-own-reason="' + k + ':' + i + '"]'); f.r.value = r; f.querySelector('button[type=submit]').click(); }, kind, id, reason); await wait(900); }
};
await decide('payment', 1, 'approve');
await decide('leave', 2, 'approve');
await decide('work', 3, 'approve');
await decide('approval', 4, 'approve');
await decide('timesheet', 5, 'return', 'Add Friday hours');
await pg.evaluate(() => { var f = document.querySelector('[data-own-act="return"][data-kind="design"]'); if (f) f.click(); }); await wait(600);
await pg.evaluate(() => { var f = document.querySelector('[data-own-reason="design:6"]'); if (!f) return; f.r.value = 'Make the price bigger'; f.scrollIntoView({ block: 'center' }); }); await wait(200);
await shot(pg, '12-deputy-ask-for-changes');
await pg.evaluate(() => { var b = document.querySelector('[data-own-reason="design:6"] button[type=submit]'); if (b) b.click(); }); await wait(900);
await decide('invitation', 7, 'approve');
await decide('post', 8, 'approve');
const done = await pg.evaluate(() => (window.__DONE || []).map(x => x[0] + ':' + JSON.stringify(x[1])));
const want = [['owner_payment_decide', '"pid":1,"confirm_":true'], ['leave_decide', '"rid":2,"approve":true'], ['work_act', '"item":3,"act":"approve"'], ['apv_decide', '"aid":4,"approve_":true'],
  ['ts_decide', '"sid":5,"approve":false,"note_":"Add Friday hours"'], ['design_review', '"id_":6,"decision_":"changes","note_":"Make the price bigger"'], ['decide_invite_request', '"req":7,"approve":true'], ['org_moderate', '"post":8,"act":"approve"']];
for (const [n, frag] of want) ok('deputy: ' + n + ' called with the right values', done.some(x => x.startsWith(n + ':') && x.includes(frag)), done.join(' | '));
t = await pg.evaluate(T);
ok('deputy: list is empty after deciding', t.includes('Nothing is waiting for you'), t.slice(0, 400));
await shot(pg, '13-deputy-all-decided');
ok('deputy: no page errors', !errs.length, errs.join(' | '));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
