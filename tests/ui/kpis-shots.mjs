// Phone pictures and checks of position KPIs: My KPIs and My team's KPIs (staff) and the KPIs page (owner), with
// stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/kpis-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const BASE = fs.readFileSync(ROOT + '/tests/ui/owner-stub.js', 'utf8');
const EXTRA = (role) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; window.__ROWS=[]; var STAFF=${role === 'staff'};
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
var CSR='Customer Service Representative', SR='Sales Representative';
function K(key,name,unit,better,scope,period,app,target,value,state,about){return {key:key,name:name,unit:unit,better:better,scope:scope,period:period,app:app,target:target,value:value,n:value===null?0:3,state:state,about:about||''}}
var mine={as_of:'2026-12-29T09:10:00+00:00',positions:[CSR,SR],kpis:[
 K('reply_minutes','First reply to emails','minutes','down','person','30d','mail:inbox',60,42,'good'),
 K('queue_on_time','Chats, orders and bookings on time','percent','up','person','30d','mail:chats',95,81,'close'),
 K('convs_done_today','Conversations closed today','count','up','person','today','mail:inbox',null,6,null),
 K('routine_done','Routine done','percent','up','person','7d',null,85,92,'good'),
 K('lead_first_contact','Leads contacted within 1 hour','percent','up','person','30d','leads',90,50,'behind'),
 K('leads_overdue','Leads with an overdue next step','count','down','person','now','leads',0,1,'close'),
 K('won_month','Clients won this month','count','up','person','month','leads',2,null,null),
 K('team_tasks_on_time','Team tasks on time','percent','up','team','30d','ws:work',85,88,'good')]};
var team={as_of:'2026-12-29T09:10:00+00:00',people:[
 {id:'s2',name:'Kwame Boateng',positions:[CSR],kpis:[K('reply_minutes','First reply to emails','minutes','down','person','30d','mail:inbox',60,95,'behind'),K('queue_on_time','Chats, orders and bookings on time','percent','up','person','30d','mail:chats',95,97,'good'),K('routine_done','Routine done','percent','up','person','7d',null,85,70,'close')]},
 {id:'s3',name:'Esi Owusu',positions:['Marketing Officer'],kpis:[K('posts_week','Posts published this week','count','up','person','7d','socialmedia',5,6,'good'),K('designs_month','Designs approved this month','count','up','person','month','design',8,9,'good')]}]};
var lib=[], pk=[], P=[{id:15,title:CSR,level:5},{id:17,title:SR,level:5},{id:26,title:'Marketing Officer',level:5},{id:16,title:'Software Developer',level:5},{id:13,title:'HR Officer',level:5},{id:9,title:'HR Manager',level:3},{id:7,title:'COO',level:2},{id:12,title:'Accountant',level:5},{id:14,title:'Receptionist',level:5}];
[['reply_minutes','reply_minutes','First reply to emails','minutes','down','person','30d','mail:inbox',60,'Average minutes from a client\\u2019s email to your first reply, last 30 days.'],['queue_on_time','queue_on_time','Chats, orders and bookings on time','percent','up','person','30d','mail:chats',95,'Those you took in the last 30 days that you acted on before they became overdue.'],
 ['convs_done_today','convs_done_today','Conversations closed today','count','up','person','today','mail:inbox',null,'Email conversations you marked done today.'],['routine_done','routine_done','Routine done','percent','up','person','7d',null,85,'Share of your routine steps ticked over the last 7 days.'],
 ['lead_first_contact','lead_first_contact','Leads contacted within 1 hour','percent','up','person','30d','leads',90,''],['leads_overdue','leads_overdue','Leads with an overdue next step','count','down','person','now','leads',0,''],['won_month','won_month','Clients won this month','count','up','person','month','leads',2,''],
 ['win_rate','win_rate','Win rate','percent','up','person','90d','leads',25,''],['posts_week','posts_week','Posts published this week','count','up','person','7d','socialmedia',5,''],['tasks_on_time','tasks_on_time','Tasks on time','percent','up','person','30d','ws:work',85,''],
 ['queue_on_time_all','queue_on_time','Chats, orders and bookings on time','percent','up','company','30d','mail:chats',90,''],['overdue_now','overdue_now','Overdue right now','count','down','company','now','mail:chats',0,''],['company_tasks_on_time','tasks_on_time','Company tasks on time','percent','up','company','30d','ws:work',85,''],
 ['staff_routine_done','routine_done','Staff routine done','percent','up','company','7d',null,85,''],['new_leads_month','new_leads_month','New enquiries this month','count','up','company','month','leads',20,''],['company_win_rate','win_rate','Company win rate','percent','up','company','90d','leads',25,'']]
 .forEach(function(x,i){lib.push({key:x[0],measure:x[1],name:x[2],unit:x[3],better:x[4],scope:x[5],period:x[6],app:x[7],default_target:x[8],about:x[9],sort:i})});
[[15,['reply_minutes','queue_on_time','convs_done_today','routine_done']],[17,['lead_first_contact','leads_overdue','won_month','win_rate']],[26,['posts_week','new_leads_month']],[7,['queue_on_time_all','overdue_now','company_tasks_on_time','staff_routine_done']]].forEach(function(x){x[1].forEach(function(k,i){var l=lib.filter(function(y){return y.key===k})[0];pk.push({id:pk.length+1,position_id:x[0],kpi_key:k,target:l.default_target,sort:i+1,active:true})})});
var owner={as_of:'2026-12-29T15:40:00+00:00',company:[K('company_tasks_on_time','Company tasks on time','percent','up','company','30d','ws:work',85,79,'close'),K('staff_routine_done','Staff routine done','percent','up','company','7d',null,85,88,'good'),K('queue_on_time_all','Chats, orders and bookings on time','percent','up','company','30d','mail:chats',90,93,'good'),K('overdue_now','Overdue right now','count','down','company','now','mail:chats',0,3,'behind'),K('new_leads_month','New enquiries this month','count','up','company','month','leads',20,14,'close'),K('company_win_rate','Company win rate','percent','up','company','90d','leads',25,null,null)],
 people:[{id:'s1',name:'Ama Mensah',positions:[SR,CSR],kpis:mine.kpis.filter(function(k){return k.scope!=='company'})}].concat(team.people)};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:15,title:CSR,level:5,blocks:['duties','work','support'],reports_to:null},{id:17,title:SR,level:5,blocks:['duties','work','consult'],reports_to:null}],permissions:['email.inbox','appointments.manage','orders.manage','consultations.view','support.view','clients.view'],settings:{default_blocks:['duties','work','dept']},departments:[],teams:[]},error:null});
  if(n==='my_routine')return Promise.resolve({data:{day:'2026-12-29',as_of:'2026-12-29T09:10:00+00:00',positions:[{id:15,title:CSR}],steps:[{id:1,position_id:15,position:CSR,part:'morning',title:'Answer live chats',hint:'Start with chats the AI handed to a person.',app:'mail:chats',counter:'chats',count:2,done:false,days:[0,1,2,3,4,5,6]}]},error:null});
  if(n==='my_work_list')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',mine:0,take:0,groups:[]},error:null});
  if(n==='my_team_today')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',people:[]},error:null});
  if(n==='my_day')return Promise.resolve({data:null,error:{message:'not in this stand-in'}});
  if(n==='my_kpis')return Promise.resolve({data:JSON.parse(JSON.stringify(mine)),error:null});
  if(n==='my_team_kpis')return Promise.resolve({data:JSON.parse(JSON.stringify(team)),error:null});
  if(n==='team_kpis')return Promise.resolve({data:JSON.parse(JSON.stringify(owner)),error:null});
  if(n==='kpi_preview')return Promise.resolve({data:{holders:1,kpis:mine.kpis.slice(0,4)},error:null});
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF)return q([{id:'u1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]);
  if(t==='positions')return q(P);
  if(t==='kpi_library')return q(lib);
  if(t==='position_kpis'){var b=q(pk);return new Proxy(b,{get:function(x,k){if(k==='insert'||k==='update'||k==='delete')return function(row){window.__ROWS.push([k,row]);if(k==='insert')pk.push(Object.assign({id:900+pk.length,active:true},row));return q(null)};return b[k]}})}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8773);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8773') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8773/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);

// ---------- staff: Ama, Customer Service and Sales, leading two people ----------
let { pg, errs } = await open('staff');
await pg.evaluate(() => { var b = document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]'); if (b) b.click(); }); await wait(1800);
let t = await pg.evaluate(() => (document.getElementById('wsx-routine') || {}).innerText || '');
ok('My KPIs opens My Workspace, above Waiting for you', /MY KPIS|My KPIs/.test(t) && t.search(/MY KPIS|My KPIs/) < t.search(/WAITING FOR YOU|Waiting for you/), t.slice(0, 300));
ok('headline counts', t.includes('3 on target') && t.includes('2 close') && t.includes('1 behind'), t.slice(0, 300));
ok('figures in plain units', t.includes('42 min') && t.includes('81%') && t.includes('Target: 1 h or less') && t.includes('Target: 95% or more') && t.includes('Target: 0\n'), t.slice(0, 900));
ok('a KPI with nothing to measure says so', t.includes('Nothing to measure yet'));
ok('a count with no target says so', t.includes('No target set'));
ok('8 cards with colours', await pg.evaluate(() => document.querySelectorAll('#wsx-routine .kp-card').length === 8 && document.querySelectorAll('#wsx-routine .kp-card.kp-behind').length === 1 && document.querySelectorAll('#wsx-routine .kp-card.kp-good').length === 3));
ok('My team\'s KPIs at the bottom', t.includes('Kwame Boateng') && t.includes('Esi Owusu') && t.includes('1 person behind on something') && t.search('Kwame Boateng') > t.search(/TODAY.S ROUTINE|Today.s routine/), t.slice(-600));
ok('no sideways scroll', await noSide(pg));
await pg.evaluate(() => document.getElementById('wsx-routine').scrollIntoView({ block: 'start' }) || window.scrollBy(0, -80)); await wait(300);
await pg.screenshot({ path: OUT + '/1-staff-my-kpis.png' });
await pg.evaluate(() => { var x = [...document.querySelectorAll('#wsx-routine .kp')].pop(); x.scrollIntoView({ block: 'start' }); }); await wait(300);
await pg.screenshot({ path: OUT + '/2-staff-my-teams-kpis.png' });
await pg.screenshot({ path: OUT + '/3-staff-whole-workspace.png', fullPage: true });
await tap(pg, '#wsx-routine .kp-card[data-go="leads"]');
ok('tapping a figure opens its app', await pg.evaluate(() => { var s = document.querySelector('[data-panel="leads"]'); return s && !s.hidden; }));
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- owner: KPIs page ----------
({ pg, errs } = await open('owner'));
await go(pg, 'owner:kpis'); t = await pg.evaluate(() => (document.getElementById('owner-view') || {}).innerText || '');
ok('KPIs tab in the Owner app', await pg.evaluate(() => [...document.querySelectorAll('#owner-tabs .own-tab')].some(x => /KPIs/.test(x.textContent) && x.getAttribute('aria-current') === 'page')));
ok('company figures', t.includes('Company tasks on time') && t.includes('79%') && t.includes('Overdue right now'), t.slice(0, 600));
ok('everyone\'s KPIs', t.includes('Ama Mensah') && t.includes('Kwame Boateng') && t.includes('Esi Owusu'), t.slice(0, 900));
ok('positions with KPIs listed', t.includes('4 of 9 positions') && t.includes('5 positions without KPIs'), t);
ok('no sideways scroll (owner)', await noSide(pg));
await pg.screenshot({ path: OUT + '/4-owner-kpis.png' });
await pg.screenshot({ path: OUT + '/5-owner-kpis-whole.png', fullPage: true });
await tap(pg, '[data-kp-open="15"]');
await pg.evaluate(() => document.querySelector('[data-kp-open="15"]').scrollIntoView({ block: 'start' })); await wait(300);
await pg.screenshot({ path: OUT + '/6-owner-csr-targets.png' });
await pg.evaluate(() => { var f = document.querySelector('[data-kp-save="1"]'); f.target.value = '30'; });
await tap(pg, '[data-kp-save="1"] button[type=submit]');
ok('changing a target saves it', await pg.evaluate(() => window.__ROWS.some(r => r[0] === 'update' && r[1].target === 30)));
await pg.evaluate(() => { var f = document.querySelector('[data-kp-add="15"]'); f.k.value = 'win_rate'; });
await tap(pg, '[data-kp-add="15"] button[type=submit]');
ok('adding a KPI saves it with its usual target', await pg.evaluate(() => window.__ROWS.some(r => r[0] === 'insert' && r[1].position_id === 15 && r[1].kpi_key === 'win_rate' && r[1].target === 25)));
await tap(pg, '[data-kp-preview="15"]'); t = await pg.evaluate(() => document.getElementById('owner-view').innerText);
ok('preview as its holder', /as its 1 holder sees it today/i.test(t), t.slice(0, 600));
await pg.evaluate(() => document.querySelector('.kp-preview').scrollIntoView({ block: 'start' })); await wait(300);
await pg.screenshot({ path: OUT + '/7-owner-preview.png' });
await tap(pg, '[data-kp-del="2"]');
ok('remove asks first', await pg.evaluate(() => /Remove this KPI\?/.test(document.body.innerText)));
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
