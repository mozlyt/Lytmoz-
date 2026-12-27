// Phone pictures of Owner app > Services: who answers each lytmoz.com request first and who does the work, with stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/services-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (role, day) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var STAFF=${role === 'staff'}; var day='${day}';
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
function st(id,part,title,hint,app,counter,count,days){return {id:id,position_id:11,position:'Team Leader',part:part,title:title,hint:hint,app:app,counter:counter,count:count,done:false,days:days||[1,2,3,4,5,6],sort:id,active:true}}
var mine=[st(1,'morning','Check your team today','See who is behind on their routine and help them first.',null,'team_open',5),
 st(2,'morning','Give each person their task for the day','Make sure everyone on your team knows their first job.','ws:work',null,null),
 st(3,'day','Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review',2),
 st(4,'evening','Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks',1),
 st(5,'evening','Weekly team note to your head','Send your head three lines in Messages: done, late, and help needed.','ws:chat',null,null,[5])];
var routine={day:day,as_of:day+'T08:10:00+00:00',positions:[{id:11,title:'Team Leader'}],steps:mine.filter(function(s){return s.days.indexOf(new Date(day+'T12:00:00Z').getUTCDay())>=0})};
function wk(d){return d.map(function(x,i){return {day:'2026-12-'+(22+i),due:x[1],done:x[0]}})}
var team={day:day,as_of:day+'T08:10:00+00:00',people:[
 {id:'s1',name:'Ama Mensah',positions:['Sales Representative','Customer Service Representative'],due:10,done:7,open:[{title:'Lead follow-ups due',part:'day'},{title:'Franchise stock orders',part:'day'},{title:'Finish or update your tasks',part:'evening'}],last_tick:day+'T08:02:00+00:00',week:wk([[9,10],[10,10],[8,10],[10,10],[9,11],[3,3],[7,10]])},
 {id:'s2',name:'Yaw Boateng',positions:['Software Developer'],due:6,done:4,open:[{title:'Learn something new',part:'day'},{title:'Send today\\u2019s work for review',part:'evening'}],last_tick:day+'T07:55:00+00:00',week:wk([[5,6],[6,6],[4,6],[6,6],[5,6],[0,0],[4,6]])}]};
var desk={day:day,as_of:day+'T07:40:00+00:00',morning:day+'T00:00:00+00:00',ticks:[],note:'',last_note:null,approvals:1,bell:{unread:2,urgent:0},
 sales:{open:1,overdue:0},bookings:{open:0,overdue:0},chats:{open:0,overdue:0},franchise:{open:0,overdue:0},mail:{open:2,open_nobody:0,unread:1,handed:0},evening:{since_morning:0,unread:0}};
var safety={day:day,as_of:day+'T07:40:00+00:00',sensitive_people:['Kojo Asante'],admins:1,joined:1,left:0,changes:2,invites:1,admin_code_rule:false,last_review:null,last_done:'${day === '2026-12-28' ? '2026-12-21' : '2026-12-28'}'};
window.__SV={unassigned:1,positions:[{code:'sales_rep',title:'Sales Representative',holders:['Ama Mensah']},{code:'bizdev_head',title:'Head of Business Development',holders:[]},{code:'developer',title:'Software Developer',holders:[]},{code:'marketing_officer',title:'Marketing Officer',holders:['Esi Owusu']}],
 services:[{key:'general',kind:'service',line:'Lytmoz',name:'Help choosing a service',first_position:'sales_rep',doer_position:null,reply_minutes:60,active:true,open:1},
 {key:'website-design',kind:'service',line:'Lytmoz',name:'Website design',first_position:'sales_rep',doer_position:'developer',reply_minutes:60,active:true,open:2},
 {key:'seo',kind:'service',line:'Lytmoz',name:'SEO and Google visibility',first_position:'sales_rep',doer_position:'marketing_officer',reply_minutes:60,active:true,open:0},
 {key:'ads',kind:'gig',line:'Lytmoz gigs',name:'Ads management',first_position:'sales_rep',doer_position:'marketing_officer',reply_minutes:60,active:true,open:0},
 {key:'move-stock',kind:'gig',line:'Lytmoz gigs',name:'Move my stock',first_position:'sales_rep',doer_position:'sales_rep',reply_minutes:30,active:true,open:0},
 {key:'fresh-3',kind:'starter',line:'Lytmoz gigs',name:'Starting fresh: Start selling',first_position:'sales_rep',doer_position:'developer',reply_minutes:60,active:true,open:0}]};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:11,title:'Team Leader',level:4,blocks:['duties','work','team'],reports_to:null}],permissions:['work.review','work.assign','meetings.view'],settings:{default_blocks:['duties','work','dept']},departments:[],teams:[]},error:null});
  if(n==='my_routine')return Promise.resolve({data:JSON.parse(JSON.stringify(routine)),error:null});
  if(n==='my_team_today')return Promise.resolve({data:JSON.parse(JSON.stringify(team)),error:null});
  if(n==='routine_tick'){mine.forEach(function(s){if(s.id===a.step_)s.done=!!a.on_});return Promise.resolve({data:mine.filter(function(s){return s.done}).map(function(s){return s.id}),error:null})}
  if(n==='mail_context')return Promise.resolve({data:{can:{read:true,owner:true,member:true},ready:true,domain:'lytmoz.com',domains:[{domain:'lytmoz.com',main:true}],aliases:[],counts:{}},error:null});
  if(n==='lz_services_overview')return Promise.resolve({data:JSON.parse(JSON.stringify(window.__SV)),error:null});
  if(n==='owner_desk')return Promise.resolve({data:JSON.parse(JSON.stringify(desk)),error:null});
  if(n==='owner_safety_check')return Promise.resolve({data:JSON.parse(JSON.stringify(safety)),error:null});
  if(n==='owner_desk_tick'){if(a.on_){if(desk.ticks.indexOf(a.step_)<0)desk.ticks.push(a.step_)}else desk.ticks=desk.ticks.filter(function(k){return k!==a.step_});return Promise.resolve({data:desk.ticks.slice().sort(),error:null})}
  return or(n,a)};
 c.from=function(t){ if(t==='lz_services'){var p=new Proxy(function(){},{get:function(x,k){if(k==='update'||k==='insert')return function(row){window.__SVW=[k,row];return {eq:function(){return Promise.resolve({data:null,error:null})},then:function(a,b){return Promise.resolve({data:null,error:null}).then(a,b)}}};return function(){return p}}});return p} if(t==='profiles'&&STAFF)return q([{id:'u1',name:'Kojo Asante',role:'staff',email:'kojo@lytmoz.com'}]); return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8775);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role, day) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role, day) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8775') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8775/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);


let { pg, errs } = await open('owner', '2026-12-28');
await go(pg, 'owner:services'); await wait(1200);
let t = await pg.evaluate(() => (document.getElementById('owner-view') || {}).innerText || '');
ok('Services page in the Owner app', /Who does each service/.test(t) && t.includes('Website design') && t.includes('Ads management'), t.slice(0, 400));
ok('first reply with holder', t.includes('First reply: Sales Representative, within 1 hour') && t.includes('Ama Mensah'));
ok('nobody yet is said plainly', t.includes('Nobody yet: you are told when one is won'));
ok('the first person decides for a general request', t.includes('Does the work: decided by the first person'));
ok('unassigned requests are flagged', t.includes('1 open request has nobody on it'));
ok('groups for each line of business', t.includes('Lytmoz gigs'));
ok('no sideways scroll', await pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1));
await pg.screenshot({ path: OUT + '/1-owner-services.png' });
await pg.evaluate(() => { var e = document.querySelector('[data-sv="website-design"]'); e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -200); }); await wait(300);
await tap(pg, '[data-sv-edit="website-design"]');
await pg.evaluate(() => { var e = document.querySelector('[data-sv-save]'); e.scrollIntoView({ block: 'center' }); }); await wait(300);
await pg.screenshot({ path: OUT + '/2-owner-change-service.png' });
await pg.evaluate(() => { var f = document.querySelector('[data-sv-save]'); f.mins.value = '30'; f.querySelector('button[type=submit]').click(); }); await wait(900);
ok('saving changes the service', await pg.evaluate(() => window.__SVW && window.__SVW[0] === 'update' && window.__SVW[1].reply_minutes === 30 && window.__SVW[1].doer_position === 'developer'));
await tap(pg, '[data-sv-add]');
await pg.evaluate(() => { var f = document.querySelector('[data-sv-save=""]'); f.name.value = 'Payroll set-up'; f.line.value = 'Lytmoz HR'; f.scrollIntoView({ block: 'center' }); }); await wait(300);
await pg.screenshot({ path: OUT + '/3-owner-add-service.png' });
await pg.evaluate(() => document.querySelector('[data-sv-save=""] button[type=submit]').click()); await wait(900);
ok('adding a service makes a new group', await pg.evaluate(() => window.__SVW && window.__SVW[0] === 'insert' && window.__SVW[1].key === 'payroll-set-up' && window.__SVW[1].line === 'Lytmoz HR'));
ok('page has no errors', !errs.length, errs.join(' | '));
await pg.close();
await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
