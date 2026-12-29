// Phone pictures and checks of the HQ home blocks: the 8 blocks on My Workspace (staff) and the Admin Dashboard (owner), and the Position apps page (owner), with
// stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/home-blocks-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const BASE = fs.readFileSync(ROOT + '/tests/ui/owner-stub.js', 'utf8');
const EXTRA = (role) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; window.__ROWS=[]; var STAFF=${role === 'staff'};
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
var CSR='Customer Service Representative', SR='Sales Representative';
var staffB={as_of:'2026-12-29T09:10:00+00:00',owner:false,leader:false,level:5,positions:[CSR,SR],blocks:[
 {k:'apps',show:true,n:20},{k:'tasks',show:true,mine:3,late:1,take:2,due:6,done:4},{k:'approvals',show:false,n:0},{k:'authority',show:false,n:9,sensitive:0},
 {k:'admin',show:true,rules:8,leave:0},{k:'insight',show:false,reports:0},{k:'growth',show:false,n:0},{k:'kpis',show:true,good:3,close:2,behind:1,n:8}]};
var ownerB={as_of:'2026-12-29T15:40:00+00:00',owner:true,leader:true,level:0,positions:[],blocks:[
 {k:'apps',show:true,n:78},{k:'tasks',show:true,mine:2,late:0,take:0,due:0,done:0},{k:'approvals',show:true,n:4},{k:'authority',show:true,n:131,sensitive:12,positions:30},
 {k:'admin',show:true,rules:14,leave:1},{k:'insight',show:true,reports:3},{k:'growth',show:true,n:5},{k:'kpis',show:true,good:2,close:2,behind:1,n:6}]};
var sApps=[71,46,16,40,45,6,43,44,70,56].map(function(n){return {app_no:n,level:'use',everyday:true}}).concat([[69,'use'],[15,'use'],[18,'use'],[30,'manage'],[33,'use'],[20,'use'],[34,'use'],[22,'use'],[57,'use'],[25,'use']].map(function(x){return {app_no:x[0],level:x[1],everyday:false}}));
var P=[{id:15,title:CSR,level:5,is_active:true},{id:17,title:SR,level:5,is_active:true},{id:26,title:'Marketing Officer',level:5,is_active:true},{id:7,title:'COO',level:2,is_active:true}];
var PA=[{position_id:15,app_no:69,level:'use'},{position_id:15,app_no:15,level:'use'},{position_id:15,app_no:18,level:'use'},{position_id:17,app_no:30,level:'manage'},{position_id:17,app_no:33,level:'use'},{position_id:26,app_no:28,level:'use'}];
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:15,title:CSR,level:5,blocks:['duties','work','support'],reports_to:null},{id:17,title:SR,level:5,blocks:['duties','work','consult'],reports_to:null}],permissions:['email.inbox','appointments.manage','orders.manage','consultations.view','support.view','clients.view'],settings:{default_blocks:['duties','work','dept']},departments:[],teams:[]},error:null});
  if(n==='my_routine')return Promise.resolve({data:{day:'2026-12-29',as_of:'2026-12-29T09:10:00+00:00',positions:[{id:15,title:CSR}],steps:[{id:1,position_id:15,position:CSR,part:'morning',title:'Answer live chats',hint:'',app:'mail:chats',counter:'chats',count:2,done:false,days:[0,1,2,3,4,5,6]}]},error:null});
  if(n==='my_work_list')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',mine:0,take:0,groups:[]},error:null});
  if(n==='my_team_today')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',people:[]},error:null});
  if(n==='my_day')return Promise.resolve({data:null,error:{message:'not in this stand-in'}});
  if(n==='my_kpis')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',positions:[CSR],kpis:[{key:'reply_minutes',name:'First reply to emails',unit:'minutes',better:'down',scope:'person',period:'30d',app:'mail:inbox',target:60,value:42,n:3,state:'good',about:''}]},error:null});
  if(n==='my_team_kpis')return Promise.resolve({data:{people:[]},error:null});
  if(n==='home_blocks')return Promise.resolve({data:JSON.parse(JSON.stringify(STAFF?staffB:ownerB)),error:null});
  if(n==='my_apps')return Promise.resolve({data:STAFF?sApps:[],error:null});
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF)return q([{id:'u1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]);
  if(t==='positions')return q(P);
  if(t==='hq_everyday_apps')return q([71,46,16,40,45,6,43,44,70,56].map(function(n){return {app_no:n}}));
  if(t==='org_permissions')return q([{key:'email.inbox',app_no:69},{key:'helpdesk.view',app_no:15},{key:'consultations.view',app_no:18},{key:'orders.manage',app_no:30}]);
  if(t==='position_apps'){var b=q(PA);return new Proxy(b,{get:function(x,k){if(k==='upsert'||k==='delete')return function(row){window.__ROWS.push([k,row]);return q(null)};return b[k]}})}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8774);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8774') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8774/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);

const CSRn = 'Customer Service Representative';
// ---------- staff: Ama, Customer Service and Sales ----------
let { pg, errs } = await open('staff');
await pg.evaluate(() => { var b = document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]'); if (b) b.click(); }); await wait(2000);
let t = await pg.evaluate(() => (document.getElementById('wsx-blocks') || {}).innerText || '');
ok('staff see My desk with 4 of 8 blocks', t.includes('My desk') && t.includes('4 of 8 blocks'), t);
ok('only their own blocks', ['My Apps', 'My Tasks & Workflows', 'Administrative', 'My KPIs'].every(x => t.includes(x)) && !t.includes('My Approvals') && !t.includes('Growth & Scaling') && !t.includes('Authorities'), t);
ok('live lines', t.includes('20 apps for you') && t.includes('3 yours, 1 late') && t.includes('4 of 6 routine steps') && t.includes('8 rule documents') && t.includes('3 on target'), t);
ok('blocks sit above the KPIs and the routine', await pg.evaluate(() => { var a = document.getElementById('wsx-blocks'), b = document.getElementById('wsx-routine'); return a && b && (a.compareDocumentPosition(b) & 4); }));
ok('late work and behind KPIs are marked', await pg.evaluate(() => document.querySelectorAll('#wsx-blocks .hb-card.hot').length === 2));
ok('no sideways scroll', await noSide(pg));
await pg.evaluate(() => { document.getElementById('wsx-blocks').scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); }); await wait(300);
await pg.screenshot({ path: OUT + '/1-staff-my-desk.png' });
await tap(pg, '#wsx-blocks [data-hb-open="apps"]'); t = await pg.evaluate(() => document.getElementById('wsx-blocks').innerText);
ok('My Apps opens its catalog by area', /Your apps by area/.test(t) && t.includes('Email & Inbox') && /Everyone/.test(t) && /Manage/.test(t), t.slice(0, 1500));
await pg.evaluate(() => { document.getElementById('hb-cat').scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); }); await wait(300);
await pg.screenshot({ path: OUT + '/2-staff-my-apps.png' });
await tap(pg, '#wsx-blocks [data-hb-open="tasks"]'); t = await pg.evaluate(() => document.getElementById('wsx-blocks').innerText);
ok('a second block swaps the catalog', t.includes('Waiting for you') && t.includes('4 of 6 steps done today') && !t.includes('Your apps by area'), t);
await pg.evaluate(() => { document.getElementById('hb-cat').scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); }); await wait(300);
await pg.screenshot({ path: OUT + '/3-staff-tasks.png' });
await tap(pg, '#hb-cat [data-ws-go="work"]');
ok('Open My Tasks goes to their work', await pg.evaluate(() => !!document.querySelector('.nav-i[data-ws-tab="work"][aria-selected="true"]') || /Waiting for you|My Tasks/i.test((document.getElementById('ws-view') || {}).innerText || '')));
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- owner: Admin Dashboard and Position apps ----------
({ pg, errs } = await open('owner'));
await go(pg, 'dash'); await wait(800); t = await pg.evaluate(() => (document.getElementById('d-blocks') || {}).innerText || '');
ok('owner sees all 8 blocks on the dashboard', t.includes('Your company at a glance') && t.includes('8 of 8 blocks'), t);
ok('owner lines', t.includes('78 apps switched on') && t.includes('4 requests wait for you') && t.includes('30 positions') && t.includes('5 objectives') && t.includes('3 CEO reports'), t);
ok('blocks sit above the figures', await pg.evaluate(() => { var a = document.getElementById('d-blocks'), b = document.getElementById('d-stats'); return a && b && (a.compareDocumentPosition(b) & 4); }));
ok('no sideways scroll (owner)', await noSide(pg));
await pg.evaluate(() => { document.getElementById('d-blocks').scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); }); await wait(300);
await pg.screenshot({ path: OUT + '/4-owner-dashboard-blocks.png' });
await tap(pg, '#d-blocks [data-hb-open="authority"]'); t = await pg.evaluate(() => document.getElementById('d-blocks').innerText);
ok('Authorities opens Position apps among its screens', t.includes('Position Catalogue') && t.includes('Position apps'), t);
await pg.evaluate(() => { document.getElementById('hb-cat').scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); }); await wait(300);
await pg.screenshot({ path: OUT + '/5-owner-authorities.png' });
await tap(pg, '#hb-cat [data-go="owner:posapps"]'); await wait(800); t = await pg.evaluate(() => (document.getElementById('owner-view') || {}).innerText || '');
ok('Position apps page in the Owner app', t.includes('Which apps each position opens') && t.includes(CSRn) && t.includes('3 apps'), t.slice(0, 800));
await tap(pg, '[data-pa-open="15"]'); t = await pg.evaluate(() => document.getElementById('owner-view').innerText);
ok('a position opens its apps by area, owner-only apps left out', t.includes('Email & Inbox') && !/\nEquity\n/.test(t) && !t.includes('Security & Access\nOpens'), t.slice(0, 1200));
ok('an app with no rights yet says so', /Opens for staff once this app gets its rights/.test(t));
await pg.evaluate(() => { document.querySelector('[data-pa-open="15"]').scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); }); await wait(300);
await pg.screenshot({ path: OUT + '/6-owner-position-apps.png' });
await pg.evaluate(() => { var s = document.querySelector('[data-pa-set="15:69"]'); s.value = 'manage'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900);
ok('changing Use to Manage saves it', await pg.evaluate(() => window.__ROWS.some(r => r[0] === 'upsert' && r[1].position_id === 15 && r[1].app_no === 69 && r[1].level === 'manage')));
await pg.evaluate(() => { var s = document.querySelector('[data-pa-set="15:18"]'); s.value = ''; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900);
ok('No removes the tick', await pg.evaluate(() => window.__ROWS.some(r => r[0] === 'delete')));
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
