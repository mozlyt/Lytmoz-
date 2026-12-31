// Phone pictures and checks of the app rights for apps that opened empty (31 Dec 2026): Contacts, Subscriptions and Quality for staff, and the Position apps notes (owner), with
// stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/app-rights-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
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
var sApps=[71,46,16,40,45,6,43,44,70,56].map(function(n){return {app_no:n,level:'use',everyday:true}}).concat([[69,'use'],[45,'use'],[21,'manage'],[32,'use'],[77,'use'],[33,'use'],[20,'use'],[34,'use'],[22,'use'],[57,'use'],[25,'use']].map(function(x){return {app_no:x[0],level:x[1],everyday:false}}));
var P=[{id:15,title:CSR,level:5,is_active:true},{id:17,title:SR,level:5,is_active:true},{id:26,title:'Marketing Officer',level:5,is_active:true},{id:7,title:'COO',level:2,is_active:true}];
var PA=[{position_id:15,app_no:69,level:'use'},{position_id:15,app_no:15,level:'use'},{position_id:15,app_no:18,level:'use'},{position_id:17,app_no:30,level:'manage'},{position_id:17,app_no:33,level:'use'},{position_id:26,app_no:28,level:'use'}];
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:15,title:CSR,level:5,blocks:['duties','work','support'],reports_to:null},{id:17,title:SR,level:5,blocks:['duties','work','consult'],reports_to:null}],permissions:['email.inbox','contacts.view','subs.view','subs.manage','quality.view','monitor.view'],settings:{default_blocks:['duties','work','dept']},departments:[],teams:[]},error:null});
  if(n==='my_routine')return Promise.resolve({data:{day:'2026-12-29',as_of:'2026-12-29T09:10:00+00:00',positions:[{id:15,title:CSR}],steps:[{id:1,position_id:15,position:CSR,part:'morning',title:'Answer live chats',hint:'',app:'mail:chats',counter:'chats',count:2,done:false,days:[0,1,2,3,4,5,6]}]},error:null});
  if(n==='my_work_list')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',mine:0,take:0,groups:[]},error:null});
  if(n==='my_team_today')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',people:[]},error:null});
  if(n==='my_day')return Promise.resolve({data:null,error:{message:'not in this stand-in'}});
  if(n==='my_kpis')return Promise.resolve({data:{as_of:'2026-12-29T09:10:00+00:00',positions:[CSR],kpis:[{key:'reply_minutes',name:'First reply to emails',unit:'minutes',better:'down',scope:'person',period:'30d',app:'mail:inbox',target:60,value:42,n:3,state:'good',about:''}]},error:null});
  if(n==='my_team_kpis')return Promise.resolve({data:{people:[]},error:null});
  if(n==='sx_contacts')return Promise.resolve({data:{manage:false,clients:[{id:'c1',name:'Akosua Mensah',email:'akosua@bakes.com',phone:'024 111 2222',company:'Akosua Bakes',prefers:'whatsapp',best_time:'mornings',joined:'2026-12-02'},{id:'c2',name:'Kofi Boateng',email:'kofi@motors.com',phone:'020 333 4444',company:'Kofi Motors',prefers:'email'}],businesses:[{id:1,name:'Akosua Bakes',since:'2026-12-02'},{id:2,name:'Kofi Motors',since:'2026-12-10'}]},error:null});
  if(n==='sx_subs')return Promise.resolve({data:{manage:true,clients:[{id:'c1',name:'Akosua Mensah'},{id:'c2',name:'Kofi Boateng'}],subs:[{id:1,plan:'Website care \u00b7 Standard',status:'active',amount_cents:15000,currency:'GHS',interval:'month',renews_on:'2027-01-03',client:'Akosua Mensah',business:'Akosua Bakes'},{id:2,plan:'Shop gig \u00b7 Basic',status:'paused',amount_cents:5000,currency:'GHS',interval:'month',renews_on:'2027-02-01',client:'Kofi Boateng',business:'Kofi Motors'}]},error:null});
  if(n==='sx_quality')return Promise.resolve({data:{manage:false,projects:[],reviews:[{id:1,project:'Akosua Bakes website',passed:true,note:'All pages load on a phone.',by:'Owner',at:'2026-12-20T10:00:00Z'},{id:2,project:'Kofi Motors app',passed:false,note:'Login page breaks on small phones.',by:'Owner',at:'2026-12-28T10:00:00Z'}],ratings:[{id:1,project:'Akosua Bakes website',rating:5,comment:'Lovely site.',client:'Akosua Mensah',at:'2026-12-22T10:00:00Z'}]},error:null});
  if(n==='sx_add_sub'){window.__ROWS.push(['sx_add_sub',a]);return Promise.resolve({data:3,error:null});}
  if(n==='home_blocks')return Promise.resolve({data:JSON.parse(JSON.stringify(STAFF?staffB:ownerB)),error:null});
  if(n==='my_apps')return Promise.resolve({data:STAFF?sApps:[],error:null});
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF)return q([{id:'u1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]);
  if(t==='positions')return q(P);
  if(t==='hq_everyday_apps')return q([71,46,16,40,45,6,43,44,70,56].map(function(n){return {app_no:n}}));
  if(t==='org_permissions'){var none=[1,50,51,53,74,76,28,46,16,17,6,2,3],sens=[34,35,48,75],rows=[];for(var i=1;i<=79;i++){if(none.indexOf(i)<0)rows.push({key:'app'+i+'.view',app_no:i,sensitivity:sens.indexOf(i)>=0?'sensitive':'normal'});}return q(rows);}
  if(t==='position_apps'){var b=q(PA);return new Proxy(b,{get:function(x,k){if(k==='upsert'||k==='delete')return function(row){window.__ROWS.push([k,row]);return q(null)};return b[k]}})}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8775);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8775') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8775/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);

// ---------- staff: Ama, with Contacts, Subscriptions (Manage), Quality and Monitoring ----------
let { pg, errs } = await open('staff');
await pg.evaluate(() => { var b = document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]'); if (b) b.click(); }); await wait(4000);
ok('My Workspace lists the new apps', await pg.evaluate(() => ['sx:contacts', 'sx:subs', 'sx:quality', 'monitor'].every(g => document.querySelector('.hq-nav .ws-b[data-go="' + g + '"]')) && !document.querySelector('.hq-nav .ws-b[data-go="audit"]')));
await pg.evaluate(() => document.querySelector('.hq-nav .ws-b[data-go="sx:contacts"]').click()); await wait(500); await wait(800); let t = await pg.evaluate(() => (document.querySelector('[data-panel="sx"]') || {}).innerText || '');
ok('Contacts opens with clients and businesses', t.includes('Contacts') && t.includes('Akosua Mensah') && t.includes('Prefers WhatsApp') && t.includes('Kofi Motors') && !t.includes('Add a business') && !t.includes('Rename'), t.slice(0, 700));
ok('no sideways scroll (Contacts)', await noSide(pg));
await pg.screenshot({ path: OUT + '/1-staff-contacts.png' });
await pg.evaluate(() => { var i = document.querySelector('#sx-root [data-sx-q]'); i.value = 'kofi'; i.dispatchEvent(new Event('input', { bubbles: true })); }); await wait(300);
t = await pg.evaluate(() => document.getElementById('sx-root').innerText);
ok('search narrows the list', t.includes('Kofi Boateng') && !t.includes('Akosua Mensah'), t.slice(0, 400));
await pg.evaluate(() => document.querySelector('.hq-nav .ws-b[data-go="sx:subs"]').click()); await wait(500); await wait(800); t = await pg.evaluate(() => document.querySelector('[data-panel="sx"]').innerText);
ok('Subscriptions lists plans with status and renewal', t.includes('Subscriptions') && t.includes('Website care') && t.includes('Active') && t.includes('Paused') && /renews/.test(t) && t.includes('Add a subscription'), t.slice(0, 800));
await pg.screenshot({ path: OUT + '/2-staff-subscriptions.png' });
await tap(pg, '#sx-root [data-sx-add]');
await pg.evaluate(() => { var f = document.querySelector('#sx-root [data-sx-sub]'); f.c.value = 'c2'; f.p.value = 'Website care \u00b7 Basic'; f.a.value = '150'; f.r.value = '2027-01-31'; }); await wait(200);
await pg.evaluate(() => { var f = document.querySelector('#sx-root [data-sx-sub]'); f.scrollIntoView({ block: 'start' }); window.scrollBy(0, -80); }); await wait(300);
await pg.screenshot({ path: OUT + '/3-staff-add-subscription.png' });
await tap(pg, '#sx-root [data-sx-sub] button[type=submit]');
ok('adding a subscription sends the right amount', await pg.evaluate(() => window.__ROWS.some(r => r[0] === 'sx_add_sub' && r[1].client_ === 'c2' && r[1].amount_cents_ === 15000 && r[1].interval_ === 'month' && r[1].renews_on_ === '2027-01-31')));
await pg.evaluate(() => document.querySelector('.hq-nav .ws-b[data-go="sx:quality"]').click()); await wait(500); await wait(800); t = await pg.evaluate(() => document.querySelector('[data-panel="sx"]').innerText);
ok('Quality shows reviews and ratings, read only', t.includes('Delivery reviews') && t.includes('Needs fixes') && t.includes('5 of 5') && t.includes('5.0 of 5 on average') && !t.includes('Record a delivery review'), t.slice(0, 800));
await pg.screenshot({ path: OUT + '/4-staff-quality.png' });
ok('no sideways scroll (Quality)', await noSide(pg));
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- owner: Position apps notes ----------
({ pg, errs } = await open('owner'));
await go(pg, 'owner:posapps'); await wait(800); await tap(pg, '[data-pa-open="15"]');
t = await pg.evaluate(() => document.getElementById('owner-view').innerText);
ok('open apps say who they open for', t.includes('Open to all staff') && t.includes('Opens for whoever holds a board position'), t.slice(0, 1500));
ok('money, income and audit say they are given by hand', (t.match(/Its rights are sensitive: give them by hand in Position Catalogue/g) || []).length >= 3, t.slice(0, 2500));
ok('nothing says it opens once it gets rights', !t.includes('once this app gets its rights'));
await pg.evaluate(() => { var x = [...document.querySelectorAll('.hb-tick strong')].find(s => s.textContent === 'Accounting'); x.scrollIntoView({ block: 'center' }); }); await wait(300);
await pg.screenshot({ path: OUT + '/5-owner-position-apps-notes.png' });
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
