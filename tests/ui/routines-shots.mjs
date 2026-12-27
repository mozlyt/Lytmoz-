// Phone pictures and checks of position routines: Today's routine (staff) and Team today / Routines (owner), with
// stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/routines-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const BASE = fs.readFileSync(ROOT + '/tests/ui/owner-stub.js', 'utf8');
const EXTRA = (role) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; window.__ROWS=[]; var STAFF=${role === 'staff'};
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
var day='2026-12-28';
function st(id,pos,position,part,title,hint,app,counter,count,days){return {id:id,position_id:pos,position:position,part:part,title:title,hint:hint,app:app,counter:counter,count:count,done:false,days:days||[1,2,3,4,5,6],sort:id,active:true}}
var CSR='Customer Service Representative', SR='Sales Representative';
var mine=[st(1,15,CSR,'morning','Answer live chats','Start with chats the AI handed to a person, then the oldest.','mail:chats','chats',2,[0,1,2,3,4,5,6]),
 st(7,17,SR,'morning','Confirm new MOZLYT orders','Call or message each buyer, then confirm the order or mark it paid. An order is overdue 4 hours after it arrives.','sl','orders',3,[0,1,2,3,4,5,6]),
 st(2,15,CSR,'morning','Answer open emails','Tap Take it on each email you answer, so nobody answers twice.','mail:inbox','inbox',4),
 st(8,17,SR,'morning','Answer new consultations','Contact each new website request the same day.','leads','consultations',0),
 st(3,15,CSR,'day','Confirm bookings','Find a therapist for each booking nobody took. A booking is overdue 1 hour after it arrives.','ap','bookings',1,[0,1,2,3,4,5,6]),
 st(4,15,CSR,'day','Client support messages','Answer Lytmoz clients in Messages.','messages',null,null),
 st(9,17,SR,'day','Lead follow-ups due','Call or message each lead whose follow-up is due, and note what they said.','leads','leads_due',2),
 st(10,17,SR,'day','Franchise stock orders','Confirm or answer stock orders from franchises.','partners:franchises','franchise',1),
 st(5,15,CSR,'evening','Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks',1),
 st(12,17,SR,'evening','Weekly sales note to the owner','Send the owner three lines in Messages: orders, new leads, what buyers asked about.','ws:chat',null,null,[1])];
var routine={day:day,as_of:'2026-12-28T08:10:00+00:00',positions:[{id:15,title:CSR},{id:17,title:SR}],steps:mine};
var steps=[], P=[{id:13,title:'HR Officer',level:5},{id:9,title:'HR Manager',level:3},{id:26,title:'Marketing Officer',level:5},{id:17,title:SR,level:5},{id:15,title:CSR,level:5},{id:16,title:'Software Developer',level:5},{id:1,title:'CEO',level:2},{id:14,title:'Receptionist',level:5}];
mine.forEach(function(s){steps.push({id:s.id,position_id:s.position_id,part:s.part,days:s.days,sort:s.sort,title:s.title,hint:s.hint,app:s.app,counter:s.counter,active:true})});
[[13,'HR Officer',['Answer hr@ and career@ emails','Move new applicants forward','Check attendance','Your own training','Finish or update your tasks','Weekly HR note to the owner']],[9,'HR Manager',['Clear your alerts','Check the hiring pipeline','Check attendance and leave','Review your team\\u2019s work','Finish or update your tasks','Assign this week\\u2019s training']],
 [26,'Marketing Officer',['Write today\\u2019s MOZLYT post','Make the post\\u2019s picture','Market Lytmoz itself','Finish or update your tasks','Plan the week\\u2019s posts','Prepare one customer email']],[16,'Software Developer',['Check your tasks','Build for Lytmoz or a practice site','Client change requests','Learn something new','Send today\\u2019s work for review','Weekly demo note']]].forEach(function(x,j){x[2].forEach(function(t,i){steps.push({id:100+j*10+i,position_id:x[0],part:i<2?'morning':i<4?'day':'evening',days:i===5?[5]:[1,2,3,4,5,6],sort:i,title:t,hint:'',app:i===0?'mail:inbox':null,counter:null,active:true})})});
function wk(d){return d.map(function(x,i){return {day:'2026-12-'+(22+i),due:x[1],done:x[0]}})}
var team={day:day,as_of:'2026-12-28T15:40:00+00:00',routines:6,people:[
 {id:'s1',name:'Ama Mensah',positions:[SR,CSR],due:10,done:8,open:[{title:'Lead follow-ups due',part:'day'},{title:'Finish or update your tasks',part:'evening'}],last_tick:'2026-12-28T15:12:00+00:00',week:wk([[9,10],[10,10],[8,10],[10,10],[9,11],[3,3],[7,10]])},
 {id:'s2',name:'Chy',positions:['HR Manager'],due:5,done:1,open:[{title:'Check the hiring pipeline',part:'morning'},{title:'Check attendance and leave',part:'day'},{title:'Review your team\\u2019s work',part:'day'},{title:'Finish or update your tasks',part:'evening'}],last_tick:'2026-12-28T09:02:00+00:00',week:wk([[2,5],[4,5],[5,5],[3,5],[2,5],[0,0],[1,6]])},
 {id:'s3',name:'Esi Owusu',positions:['Marketing Officer'],due:4,done:0,open:[{title:'Write today\\u2019s MOZLYT post',part:'morning'},{title:'Make the post\\u2019s picture',part:'morning'},{title:'Market Lytmoz itself',part:'day'},{title:'Finish or update your tasks',part:'evening'}],last_tick:null,week:wk([[0,0],[0,0],[0,0],[0,0],[0,0],[0,0],[0,5]])}]};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:15,title:CSR,level:5,blocks:['duties','work','support'],reports_to:null},{id:17,title:SR,level:5,blocks:['duties','work','consult'],reports_to:null}],permissions:['email.inbox','appointments.manage','orders.manage','orders.franchise','consultations.view','support.view','support.reply','clients.view'],settings:{default_blocks:['duties','work','dept']},departments:[],teams:[]},error:null});
  if(n==='my_routine')return Promise.resolve({data:JSON.parse(JSON.stringify(routine)),error:null});
  if(n==='routine_tick'){mine.forEach(function(s){if(s.id===a.step_)s.done=!!a.on_});routine.steps=mine;return Promise.resolve({data:mine.filter(function(s){return s.done}).map(function(s){return s.id}),error:null})}
  if(n==='team_today')return Promise.resolve({data:JSON.parse(JSON.stringify(team)),error:null});
  if(n==='routine_preview'){var ps=steps.filter(function(s){return s.position_id===a.position_}).map(function(s){var p=P.filter(function(x){return x.id===s.position_id})[0];return Object.assign({},s,{position:p.title,done:false,count:s.counter?2:null})});return Promise.resolve({data:{day:day,as_of:'2026-12-28T15:40:00+00:00',positions:[{id:a.position_,title:(P.filter(function(x){return x.id===a.position_})[0]||{}).title}],steps:ps.filter(function(s){return s.days.indexOf(1)>=0})},error:null})}
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF)return q([{id:'u1',name:'Ama Mensah',role:'staff',email:'ama@lytmoz.com'}]);
  if(t==='positions')return q(P);
  if(t==='position_routine_steps'){var b=q(steps);return new Proxy(b,{get:function(x,k){if(k==='insert'||k==='update'||k==='delete')return function(row){window.__ROWS.push([k,row]);if(k==='insert')steps.push(Object.assign({id:900+steps.length,active:true},row));return q(null)};return b[k]}})}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8771);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8771') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8771/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);

// ---------- staff: one person in Customer Service and Sales ----------
let { pg, errs } = await open('staff');
await pg.evaluate(() => { var b = document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]'); if (b) b.click(); }); await wait(1500);
let t = await pg.evaluate(() => (document.getElementById('wsx-routine') || {}).innerText || '');
ok('staff home opens on Today\'s routine', /Today.s routine/i.test(t) && t.includes('Customer Service Representative'), t.slice(0, 200));
ok('first thing under the greeting', await pg.evaluate(() => { var r = document.getElementById('wsx-routine'), n = document.getElementById('wsx-needs'); return r && n && (r.compareDocumentPosition(n) & 4); }));
ok('a step both positions share shows once', (t.match(/Finish or update your tasks/g) || []).length === 1);
ok('0 of 10 steps', t.includes('0 of 10 steps done today'), t.slice(0, 300));
ok('counts in plain words', t.includes('2 chats waiting') && t.includes('3 orders waiting') && t.includes('4 open emails') && t.includes('1 booking waiting'), t);
ok('nothing waiting shows calmly', t.includes('Nothing waiting'));
ok('two positions: each step names its position', await pg.evaluate(() => document.querySelectorAll('#wsx-routine .rt-pos').length === 10));
ok('Monday-only step marked', t.includes('Mon only'));
ok('no sideways scroll', await noSide(pg));
await pg.evaluate(() => document.getElementById('wsx-routine').scrollIntoView({ block: 'start' }) || window.scrollBy(0, -80)); await wait(300);
await pg.screenshot({ path: OUT + '/1-staff-todays-routine.png' });
await tap(pg, '[data-rt-tick="1"]'); await tap(pg, '[data-rt-tick="7"]'); t = await pg.evaluate(() => document.getElementById('wsx-routine').innerText);
ok('ticks saved', t.includes('2 of 10 steps done today') && await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'routine_tick').length === 2), t.slice(0, 300));
await pg.evaluate(() => document.getElementById('wsx-routine').scrollIntoView({ block: 'start' }) || window.scrollBy(0, -80)); await wait(300);
await pg.screenshot({ path: OUT + '/2-staff-two-ticked.png' });
await pg.screenshot({ path: OUT + '/3-staff-whole-routine.png', fullPage: true });
await tap(pg, '[data-rt-tick="7"]'); t = await pg.evaluate(() => document.getElementById('wsx-routine').innerText);
ok('untick works', t.includes('1 of 10 steps done today'));
await tap(pg, '[data-rt-step="7"] [data-go="sl"]');
ok('Open Sales opens the Sales app', await pg.evaluate(() => { var s = document.querySelector('[data-panel="sl"]'); return s && !s.hidden; }));
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- owner: Team today and Routines ----------
({ pg, errs } = await open('owner'));
await go(pg, 'owner:team'); t = await pg.evaluate(() => (document.getElementById('owner-view') || {}).innerText || '');
ok('Team today tab in the Owner app', await pg.evaluate(() => [...document.querySelectorAll('#owner-tabs .own-tab')].some(x => /Team today/.test(x.textContent) && x.getAttribute('aria-current') === 'page')));
ok('each person with progress', t.includes('Ama Mensah') && t.includes('8 of 10 steps done today') && t.includes('1 of 5 steps done today') && t.includes('0 of 4 steps done today'), t.slice(0, 600));
ok('open steps listed', t.includes('Check the hiring pipeline'));
ok('7-day bars', await pg.evaluate(() => document.querySelectorAll('.rt-week').length === 3 && document.querySelectorAll('.rt-week span').length === 21));
ok('no ticks yet shown', t.includes('No ticks yet'));
ok('no sideways scroll (owner)', await noSide(pg));
await pg.screenshot({ path: OUT + '/4-owner-team-today.png' });
await pg.screenshot({ path: OUT + '/5-owner-team-today-whole.png', fullPage: true });
await tap(pg, '[data-rt-view="routines"]'); t = await pg.evaluate(() => document.getElementById('owner-view').innerText);
ok('Routines lists the six positions', ['HR Officer', 'HR Manager', 'Marketing Officer', 'Sales Representative', 'Customer Service Representative', 'Software Developer'].every(x => t.includes(x)), t.slice(0, 600));
ok('core settings line', t.includes('AI & Integrations, keys, payments and security, stay yours'));
await tap(pg, '[data-rt-open="13"]'); t = await pg.evaluate(() => document.getElementById('owner-view').innerText);
ok('a routine opens with its steps by part', t.includes('Answer hr@ and career@ emails') && t.includes('MORNING') || t.includes('Morning'), t.slice(0, 800));
await pg.screenshot({ path: OUT + '/6-owner-routines-hr-officer.png' });
await tap(pg, '[data-rt-preview="13"]'); t = await pg.evaluate(() => document.getElementById('owner-view').innerText);
ok('preview as the holder', /as hr officer sees it today/i.test(t), t.slice(0, 400));
await pg.evaluate(() => document.querySelector('.rt-preview').scrollIntoView({ block: 'start' })); await wait(300);
await pg.screenshot({ path: OUT + '/7-owner-preview.png' });
await tap(pg, '[data-rt-preview-close]'); await tap(pg, '[data-rt-add="13"]');
await pg.evaluate(() => { var f = document.querySelector('[data-rt-save]'); f.title.value = 'Update the staff list'; f.hint.value = 'Check each new person has a position and an address.'; f.part.value = 'day'; f.app.value = 'documents'; });
await pg.evaluate(() => document.querySelector('[data-rt-save]').scrollIntoView({ block: 'center' })); await wait(300);
await pg.screenshot({ path: OUT + '/8-owner-add-step.png' });
await tap(pg, '[data-rt-save] button[type=submit]');
ok('adding a step saves it to the position', await pg.evaluate(() => window.__ROWS.some(r => r[0] === 'insert' && r[1].position_id === 13 && r[1].title === 'Update the staff list' && r[1].part === 'day' && r[1].days.length === 6)));
await tap(pg, '[data-rt-del="100"]');
ok('remove asks first', await pg.evaluate(() => /Remove this step\?/.test(document.body.innerText)));
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
