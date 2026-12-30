// Phone pictures and checks of the position dashboard (30 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// Staff (a Customer Service Representative): header with position and level, 4 figure cards, connected apps with Launch,
// approvals & passed-up tabs, my work with "Pass it up". Manager (HR Manager): a task passed up to her, answered.
// Usage: node tests/ui/position-dashboard-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={csr:'a1',mgr:'c1',none:'n1'}[WHO];
var POS={csr:[[15,'Customer Service Representative',5],[17,'Sales Representative',5]],mgr:[[9,'HR Manager',3]],none:[]}[WHO];
var inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
var S={up:[],toMe:WHO==='mgr'?[{id:5,title:'Call back the Osu client',note:'The client wants a 20 percent discount. I can only offer 5.',at:ago(3),from:'Ama Mensah'}]:[],hist:[]};
var APPS={csr:[[13,'use'],[15,'use'],[18,'use'],[19,'use'],[20,'use'],[21,'use'],[26,'use'],[41,'use'],[42,'use'],[69,'use'],[79,'use']],mgr:[[5,'use'],[6,'manage'],[7,'use'],[8,'use'],[54,'use'],[55,'use'],[56,'use']],none:[]}[WHO]
 .map(function(x){return {app_no:x[0],name:'',level:x[1],everyday:false}}).concat([71,46,16,40,45,6,43,44,70,56].map(function(n){return {app_no:n,name:'',level:'use',everyday:true}}));
var TASKS=WHO==='csr'?[{id:5,title:'Call back the Osu client',status:'in_progress',due_on:inDays(-1),late:true,passed_up:false},{id:6,title:'Send the price list to Kofi Shop',status:'returned',due_on:inDays(2),late:false,passed_up:false}]:[];
var KP={csr:[{name:'First reply within 1 hour',unit:'percent',target:90,value:84,state:'close'},{name:'Chats answered today',unit:'count',target:20,value:23,state:'good'},{name:'Bookings confirmed same day',unit:'percent',target:95,value:70,state:'behind'}],mgr:[],none:[]}[WHO];
var WORK={as_of:new Date().toISOString(),mine:WHO==='csr'?6:0,mine_late:WHO==='csr'?2:0,take:WHO==='csr'?3:0,groups:WHO==='csr'?[{k:'approvals',label:'Waiting for your yes',go:'av',mine:1,take:0,late:0,items:[{title:'Refund for order 118',at:ago(5),late:false,mine:true}]},{k:'tasks',label:'My tasks',go:'ws:work',mine:2,take:0,late:1,items:[]},{k:'chats',label:'Live chats',go:'mail:chats',mine:1,take:1,late:1,items:[]},{k:'inbox',label:'Email',go:'mail:inbox',mine:2,take:2,late:0,items:[]}]:[]};
var dash=function(){return {as_of:new Date().toISOString(),owner:false,positions:POS.map(function(p){return {id:p[0],title:p[1],level:p[2]}}),
 above:WHO==='csr'?{name:'Chy Okafor',title:'HR Manager',owner:false}:{name:'Monad Each',title:null,owner:true},kpis:KP,apps:APPS,
 tasks:TASKS.map(function(t){return Object.assign({},t,{passed_up:S.up.some(function(u){return u.id===t.id})})}),to_me:S.toMe,mine_up:S.up,history:S.hist,work:WORK}};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R('staff');
  if(n==='my_workspace')return R({positions:POS.map(function(p){return {id:p[0],title:p[1],level:p[2],blocks:['duties','company','org'],reports_to:null}}),permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R({owner:false,acting:false});
  if(n==='my_dashboard')return R(dash());
  if(n==='pass_up'){if((a.note_||'').length<5)return E('Say in a few words why you are passing it up.');var t=TASKS.filter(function(x){return x.id===a.item})[0];S.up.push({id:t.id,title:t.title,note:a.note_,at:new Date().toISOString(),to:'Chy Okafor'});return R({id:9,to:'c1'})}
  if(n==='pass_up_answer'){var e=S.toMe.filter(function(x){return x.id===a.eid})[0];S.toMe=S.toMe.filter(function(x){return x.id!==a.eid});S.hist.push({id:e.id,title:e.title,note:e.note,answer:a.answer_,at:new Date().toISOString(),mine:false,who:e.from});return R(true)}
  if(n==='my_apps')return R(APPS);
  if(n==='my_work_list')return R(WORK);
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'){var nm={csr:'Ama Mensah',mgr:'Chy Okafor',none:'Yaw New'}[WHO];var d=[{id:ME,name:nm,role:'staff',email:WHO+'@lytmoz.com'}];
   var p=new Proxy(function(){},{get:function(tt,k){if(k==='then')return function(a2,b2){return Promise.resolve({data:d,error:null}).then(a2,b2)};if(k==='single'||k==='maybeSingle')return function(){return {then:function(a2,b2){return Promise.resolve({data:d[0],error:null}).then(a2,b2)}}};return function(){return p}},apply:function(){return p}});return p}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8775);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument(() => { window.__ROLE = 'staff'; });
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8775') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8775/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3200);
  return { pg, errs };
}
const T = () => (document.getElementById('wsx-dash') || {}).innerText || '';
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(T)); await wait(700); return f; };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = async (pg, n, sel) => { if (sel) { const el = await pg.$(sel); if (el) return el.screenshot({ path: OUT + '/' + n + '.png' }); } return pg.screenshot({ path: OUT + '/' + n + '.png' }); };
const top = (pg, sel) => pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.scrollIntoView({ block: 'start' }); window.scrollBy(0, -150); }, sel);

// ================= a Customer Service Representative =================
let { pg, errs } = await open('csr');
let t = await pg.evaluate(T);
ok('csr: dashboard sits at the top of My Workspace', await pg.evaluate(() => { var d = document.getElementById('wsx-dash'), b = document.getElementById('wsx-blocks'); return d && b && (d.compareDocumentPosition(b) & 4) && d.querySelector('.pdx'); }), t.slice(0, 200));
ok('csr: header names the position and level', t.includes('Customer Service Representative') && /level 5/i.test(t) && t.includes('Also: Sales Representative'), t.slice(0, 300));
ok('csr: header says who Pass it up goes to', t.includes('Pass it up goes to Chy Okafor, HR Manager'));
ok('csr: 4 figure cards, 3 targets plus one work count', await pg.evaluate(() => document.querySelectorAll('#wsx-dash .pdx-kpi').length === 4) && t.includes('First reply within 1 hour') && t.includes('Target 90%') && t.includes('Waiting for me'), t.slice(0, 600));
ok('csr: a target behind and late work are marked', await pg.evaluate(() => document.querySelectorAll('#wsx-dash .pdx-kpi.bad').length === 2));
ok('csr: connected apps are the position apps only, with what each does', await pg.evaluate(() => document.querySelectorAll('#wsx-dash .pdx-app').length === 11) && t.includes('Read and answer client support tickets') && t.includes('plus 10 everyone has'), t.slice(0, 1200));
ok('csr: no sideways scroll', await noSide(pg));
await top(pg, '#wsx-dash'); await shot(pg, '01-staff-dashboard-top');
await top(pg, '#wsx-dash .pdx-kpis'); await shot(pg, '02-staff-figures-and-apps');
const launch = await pg.evaluate(() => [...document.querySelectorAll('#wsx-dash .pdx-app [data-go]')].map(x => x.dataset.go));
ok('csr: every app has a Launch button', launch.length === 11, launch.join(','));
await pg.evaluate(() => document.querySelector('#wsx-dash .pdx-app [data-go="hd"]').click()); await wait(1200);
ok('csr: Launch opens the app (Helpdesk)', await pg.evaluate(() => { var s = document.querySelector('[data-panel="hd"]'); return !!s && !s.hidden; }));
await pg.evaluate(() => document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]').click()); await wait(1500);
t = await pg.evaluate(T);
ok('csr: approvals tab lists the request waiting for her yes', t.includes('Refund for order 118') && t.includes('For you (1)'), t.slice(0, 2000));
await top(pg, '#wsx-dash .pdx-two > section:nth-child(2)'); await shot(pg, '03-staff-approvals');
await top(pg, '#wsx-dash > .pdx > section:last-child'); await shot(pg, '04-staff-my-work');
t = await pg.evaluate(T);
ok('csr: my work lists late tasks first with Pass it up, and other work with Open', t.indexOf('Call back the Osu client') < t.indexOf('Send the price list') && /late/.test(t) && t.includes('sent back to you') && t.includes('Live chats') && t.includes('1 yours · 1 to take · 1 late'), t.slice(-900));
await tap(pg, '#wsx-dash [data-pdx-open="p5"]');
await pg.evaluate(() => { var f = document.querySelector('#wsx-dash [data-pdx-pass="5"]'); f.t.value = 'The client wants a 20 percent discount. I can only offer 5.'; });
await top(pg, '#wsx-dash [data-pdx-pass="5"]'); await pg.evaluate(() => window.scrollBy(0, -120)); await shot(pg, '05-staff-pass-it-up');
t = await pg.evaluate(T);
ok('csr: the form says the task stays hers', t.includes('The task stays yours and unchanged.') && t.includes('Send to Chy'));
await tap(pg, '#wsx-dash [data-pdx-pass="5"] button[type=submit]'); await wait(600); t = await pg.evaluate(T);
ok('csr: passed up once, shown under Passed up', await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'pass_up').length === 1) && t.includes('Passed up. Chy Okafor has an alert.') && t.includes('Passed up to Chy Okafor') && t.includes('Passed up (1)'), t.slice(0, 2500));
ok('csr: the task now shows Passed up instead of the button', !(await pg.evaluate(() => !!document.querySelector('#wsx-dash [data-pdx-open="p5"]'))));
await top(pg, '#wsx-dash .pdx-two > section:nth-child(2)'); await shot(pg, '06-staff-passed-up');
ok('csr: no page errors from the dashboard', !errs.some(x => /dashboard\.js/.test(x)), errs.join(' | '));
await pg.close();

// ================= the HR Manager, one level above =================
({ pg, errs } = await open('mgr'));
t = await pg.evaluate(T);
ok('mgr: header level 3 and Pass it up goes to the owner', /level 3/i.test(t) && t.includes('Pass it up goes to Monad Each (the owner)'), t.slice(0, 300));
ok('mgr: with no targets, 4 work cards', await pg.evaluate(() => document.querySelectorAll('#wsx-dash .pdx-kpi').length === 4) && t.includes('Passed up to me'));
ok('mgr: the passed-up task waits for her with the note', t.includes('Call back the Osu client') && t.includes('Passed up by Ama Mensah') && t.includes('I can only offer 5'), t.slice(0, 2000));
await tap(pg, '#wsx-dash [data-pdx-open="a5"]');
await pg.evaluate(() => { var f = document.querySelector('#wsx-dash [data-pdx-answer="5"]'); f.t.value = 'Offer 5 percent and free delivery. No more.'; });
await top(pg, '#wsx-dash .pdx-two > section:nth-child(2)'); await shot(pg, '07-manager-answer');
await tap(pg, '#wsx-dash [data-pdx-answer="5"] button[type=submit]'); await wait(600); t = await pg.evaluate(T);
ok('mgr: answered, moves to History', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pass_up_answer' && x[1].eid === 5)) && t.includes('Answer sent.') && t.includes('You answered Ama Mensah') && t.includes('free delivery'), t.slice(0, 2000));
await top(pg, '#wsx-dash .pdx-two > section:nth-child(2)'); await shot(pg, '08-manager-history');
ok('mgr: no sideways scroll', await noSide(pg));
ok('mgr: no page errors from the dashboard', !errs.some(x => /dashboard\.js/.test(x)), errs.join(' | '));
await pg.close();

// ================= someone with no position yet =================
({ pg, errs } = await open('none'));
t = await pg.evaluate(T);
ok('none: says no position yet and no apps yet', t.includes('You hold no position yet') && t.includes('No apps are set for your position yet'), t.slice(0, 600));
await pg.close();

await b.close(); srv.close();
let pass = 0; for (const [n, c, i] of R) { console.log((c ? 'ok   ' : 'FAIL ') + n + (c || !i ? '' : '  [' + String(i).slice(0, 600) + ']')); if (c) pass++; }
console.log(pass + '/' + R.length + ' passed');
