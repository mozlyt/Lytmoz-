// Phone pictures and checks of the COO operations desk (30 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// COO: Operations desk in the menu, overview with targets, queues, stuck work with a nudge, departments, weekly note.
// Owner: opens it from the Executive Office key; reads the COO notes in the CEO desk. CEO: no operations desk. Plain staff: none.
// Usage: node tests/ui/coo-desk-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',coo:'k1',ceo:'x1',plain:'p1'}[WHO], STAFF=WHO!=='owner', COO=WHO==='coo';
var POS={coo:[7,'COO – Chief Operating Officer',2],ceo:[1,'CEO',2],plain:[17,'Sales Representative',5]}[WHO];
var today=new Date().toISOString().slice(0,10), inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
var mon=(function(){var d=new Date();var k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return d.toISOString().slice(0,10)})();
if(WHO==='coo')localStorage.removeItem('coo-test');
var S=JSON.parse(localStorage.getItem('coo-test')||'null')||{nudged:[],week:null,notes:[{week_of:inDays(-7-((new Date().getDay()+6)%7)),author:'Abena Owusu',went_well:'Every MOZLYT order went out within 4 hours.',stuck:'Two emails waited over a day because nobody was ticked on support@.',fixes:'Tick Kojo on support@.',help:'',updated_at:ago(170)}]};
var save=function(){localStorage.setItem('coo-test',JSON.stringify(S))};
var Q=[{k:'inbox',label:'Email',go:'mail:inbox',open:10,waiting:10,late:4,oldest:ago(80)},{k:'chats',label:'Live chats',go:'mail:chats',open:1,waiting:1,late:1,oldest:ago(3)},
 {k:'orders',label:'MOZLYT orders',go:'sl',open:3,waiting:1,late:1,oldest:ago(6)},{k:'tickets',label:'Helpdesk tickets',go:'hd',open:2,waiting:0,late:0,oldest:ago(20)},{k:'bookings',label:'Bookings',go:'ap',open:1,waiting:1,late:0,oldest:ago(1)}];
var ITEMS=[{id:11,title:'Call Ama Bakery about the shop gig',reason:'late',due_on:inDays(-2),since:inDays(-2),holder:'Kojo Asante',department:'Business Development'},
 {id:12,title:'Christmas flyer',reason:'review',due_on:null,since:ago(80),holder:'Esi Owusu',department:'Creative'},
 {id:13,title:'Quote for Kofi Shop',reason:'returned',due_on:inDays(3),since:inDays(3),holder:'Kojo Asante',department:'Business Development'}];
var ctx=function(){return {owner:WHO==='owner',coo:COO,today:today,week_of:mon,holders:['Abena Owusu'],this_week:S.week}};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:POS[0],title:POS[1],level:POS[2],blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='is_coo')return R(COO);
  if(n==='is_ceo')return R(WHO==='ceo');
  if(n==='coo_context')return COO||WHO==='owner'?R(ctx()):E('The operations desk is for the COO and the owner.');
  if(n==='coo_queues')return COO||WHO==='owner'?R({as_of:new Date().toISOString(),queues:Q}):E('no');
  if(n==='coo_stuck')return COO||WHO==='owner'?R({as_of:new Date().toISOString(),items:ITEMS.map(function(i){return Object.assign({nudged_today:S.nudged.indexOf(i.id)>=0},i)}),people:[{name:'Kojo Asante',open:7,late:2},{name:'Esi Owusu',open:5,late:0}]}):E('no');
  if(n==='coo_nudge'){if(S.nudged.indexOf(a.item)>=0)return E('Already nudged today.');S.nudged.push(a.item);save();return R('late')}
  if(n==='ceo_departments')return R([{id:1,name:'Business Development',head:'Ama Boateng',people:3,open:6,late:2,review:1},{id:2,name:'Creative',head:null,people:2,open:4,late:0,review:2}]);
  if(n==='coo_notes')return R((S.week?[Object.assign({week_of:mon,author:'Abena Owusu'},S.week)]:[]).concat(S.notes));
  if(n==='coo_note_save'){if(!COO)return E('Only the COO writes the weekly operations note.');S.week={went_well:a.went_well_,stuck:a.stuck_,fixes:a.fixes_,help:a.help_,updated_at:new Date().toISOString()};save();return R(mon)}
  if(n==='my_kpis')return R({as_of:new Date().toISOString(),positions:[POS?POS[1]:''],kpis:COO?[{key:'queue_on_time_all',name:'Chats, orders and bookings on time',unit:'percent',target:90,value:82,state:'close'},{key:'overdue_now',name:'Overdue right now',unit:'count',target:0,value:6,state:'behind'},{key:'company_tasks_on_time',name:'Company tasks on time',unit:'percent',target:85,value:88,state:'good'},{key:'staff_routine_done',name:'Staff routine done',unit:'percent',target:85,value:null,state:null}]:[]});
  if(n==='ceo_context')return WHO==='owner'||WHO==='ceo'?R({owner:WHO==='owner',ceo:WHO==='ceo',today:today,week_of:mon,holders:['Kwesi Mensah'],this_week:null,board_open:0,board:[]}):E('no');
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF){var nm={coo:'Abena Owusu',ceo:'Kwesi Mensah',plain:'Yaw Asante'}[WHO];var d=[{id:ME,name:nm,role:'staff',email:WHO+'@lytmoz.com'}];
   var p=new Proxy(function(){},{get:function(tt,k){if(k==='then')return function(a2,b2){return Promise.resolve({data:d,error:null}).then(a2,b2)};if(k==='single'||k==='maybeSingle')return function(){return {then:function(a2,b2){return Promise.resolve({data:d[0],error:null}).then(a2,b2)}}};return function(){return p}},apply:function(){return p}});return p}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8774);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8774') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8774/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(T)); await wait(900); return f; };
const tab = (pg, k) => tap(pg, '#coo-root [data-coo-tab="' + k + '"]');
const T = () => (document.getElementById('coo-root') || {}).innerText || '';
const shown = (pg, p) => pg.evaluate((pp) => { var s = document.querySelector('[data-panel="' + pp + '"]'); return !!s && !s.hidden; }, p || 'coo');
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });

// ================= the COO =================
let { pg, errs } = await open('coo');
ok('coo: menu shows Operations desk', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.coo-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
ok('coo: header shows name and position', await pg.evaluate(() => /Abena Owusu · COO/.test(document.getElementById('who').textContent)), await pg.evaluate(() => document.getElementById('who').textContent));
await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.coo-staff').scrollIntoView({ block: 'center' })); await wait(200);
await shot(pg, '01-coo-menu');
await tap(pg, '.hq-nav .nav-i.coo-staff'); await wait(900); let t = await pg.evaluate(T);
ok('coo: tapping it opens the desk', await shown(pg) && t.includes('You are the COO.'), t.slice(0, 300));
ok('coo: overview counts late queues and stuck work', /Waiting now\s*17/.test(t) && /Late\s*6/.test(t) && /Waiting review\s*1/.test(t), t.slice(0, 700));
ok('coo: overview shows own targets', t.includes('Your targets') && t.includes('Overdue right now') && t.includes('82% of 90%'), t);
ok('coo: overview asks for the weekly note', t.includes('Not written yet. Write it by Friday evening.'));
ok('coo: no sideways scroll', await noSide(pg));
await shot(pg, '02-coo-overview'); await shot(pg, '03-coo-overview-whole', true);
await tab(pg, 'queues'); t = await pg.evaluate(T);
ok('coo: queues late first with oldest wait', t.indexOf('Email') < t.indexOf('Helpdesk tickets') && t.includes('4 late') && t.includes('nobody has taken') && t.includes('Oldest has waited'), t.slice(0, 900));
const qkeys = await pg.evaluate(() => [...document.querySelectorAll('#coo-root [data-coo-q] [data-go]')].map(x => x.dataset.go));
await shot(pg, '04-coo-queues', true);
const e0 = errs.length;
const back = async (k) => { await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.coo-staff').click()); await wait(900); if (k) await tab(pg, k); };
for (const k of qkeys) {
  await back('queues'); await pg.evaluate((kk) => document.querySelector('#coo-root [data-coo-q] [data-go="' + kk + '"]').click(), k); await wait(900);
  const panel = k.split(':')[0];
  ok('coo: Open button reaches ' + k, await pg.evaluate((p) => { var s = document.querySelector('[data-panel="' + p + '"]'); return !!s && !s.hidden; }, panel));
}
ok('coo: no desk errors while opening each app', !errs.slice(e0).some(x => /coo-app/.test(x)), errs.slice(e0).join(' | ')); errs.splice(e0); // other apps run on stand-in data here
await back('stuck'); t = await pg.evaluate(T);
ok('coo: stuck work with reasons and holders', t.includes('Late') && t.includes('Waiting review') && t.includes('Sent back') && t.includes('Esi Owusu · Creative · reviewer') && t.includes('Who carries the most'), t.slice(0, 900));
await tap(pg, '[data-coo-nudge="11"]'); await wait(400); t = await pg.evaluate(T);
ok('coo: nudge sent once, then shows Nudged today', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'coo_nudge' && x[1].item === 11)) && t.includes('Nudged today') && !(await pg.evaluate(() => !!document.querySelector('[data-coo-nudge="11"]'))), t.slice(0, 900));
await shot(pg, '05-coo-stuck-work', true);
await tab(pg, 'depts'); t = await pg.evaluate(T);
ok('coo: departments at a glance', t.includes('Business Development') && t.includes('2 late'), t);
await shot(pg, '06-coo-departments');
await tab(pg, 'note'); await wait(300);
await pg.evaluate(() => { var f = document.getElementById('coo-note'); f.went_well.value = 'Orders and chats answered on time.'; f.stuck.value = 'Four emails waited over a day.'; f.fixes.value = 'Kojo takes support@ every morning.'; f.help.value = 'A second Customer Service Rep.'; });
await shot(pg, '07-coo-weekly-note-form', true);
await tap(pg, '#coo-note button[type=submit]'); await wait(400); t = await pg.evaluate(T);
ok('coo: note saved', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'coo_note_save' && /on time/.test(x[1].went_well_))) && t.includes('Saved. The owner and the CEO can read it now.') && /earlier notes/i.test(t), t.slice(0, 700));
ok('coo: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the owner =================
({ pg, errs } = await open('owner'));
await go(pg, 'coo'); t = await pg.evaluate(T);
ok('owner: operations desk opens from the Executive Office key', await shown(pg) && t.includes('You are the owner. You see the operations desk as the COO sees it.') && t.includes('COO: Abena Owusu'), t.slice(0, 300));
ok('owner: no targets block for the owner', !t.includes('Your targets'));
await tab(pg, 'note'); t = await pg.evaluate(T);
ok('owner: reads notes, no form', /the coo\u2019s notes/i.test(t) && !(await pg.evaluate(() => !!document.getElementById('coo-note'))), t.slice(0, 400));
await go(pg, 'ceo'); await pg.evaluate(() => document.querySelector('#ceo-root [data-ceo-tab="coo"]').click()); await wait(900);
t = await pg.evaluate(() => document.getElementById('ceo-root').innerText);
ok('owner: CEO desk has the COO notes tab', t.includes('Orders and chats answered on time.') && t.includes('A second Customer Service Rep.'), t.slice(0, 600));
await shot(pg, '08-owner-ceo-desk-coo-notes');
ok('owner: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the CEO =================
({ pg, errs } = await open('ceo'));
ok('ceo: no Operations desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.coo-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
ok('ceo: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= ordinary staff =================
({ pg, errs } = await open('plain'));
ok('plain staff: no Operations desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.coo-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
ok('plain staff: no page errors', !errs.length, errs.join(' | '));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
