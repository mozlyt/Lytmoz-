// Phone pictures and checks of the department desk (30 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// Head of Business Development: Department desk in the menu, overview, team, stuck work with a nudge, pipeline, weekly note.
// Owner: opens it from the Organization key, switches department, picks a job tab, sees money; reads Head notes in the CEO desk.
// Plain staff: no department desk.
// Usage: node tests/ui/department-desk-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',head:'k1',plain:'p1'}[WHO], STAFF=WHO!=='owner', HEAD=WHO==='head';
var POS={head:[2,'Head of Business Development',3],plain:[17,'Sales Representative',5]}[WHO];
var today=new Date().toISOString().slice(0,10), inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
var mon=(function(){var d=new Date();var k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return d.toISOString().slice(0,10)})();
var S={nudged:[],note:null,kinds:{4:'business',5:'technology',6:'legal',7:'finance',8:null}};
var DEPTS=[[4,'Business Development',['Kojo Asante']],[5,'Technology',[]],[6,'Legal & Compliance',[]],[7,'Finance & Administration',[]],[8,'Logistics',['Yaw Boateng']]];
var JOB={business:{'new':2,new_over_day:1,month:6,stages:[{stage:'contacted',n:3},{stage:'qualified',n:1},{stage:'proposal_sent',n:2}],due:2,won_90:3,lost_90:4,latest:[{name:'Kofi Shop',at:ago(30),status:'new'},{name:'Ama Bakery',at:ago(2),status:'new'}]},
 technology:{changes_open:3,changes_old:1,oldest:[{text:'Add a booking button to the home page',at:ago(150),project:'Osu Spa website'}],sites:{live:1,building:1},checks_7d:84,failed_7d:0,failing_now:[]},
 legal:{ending:[{number:'SC-0004',title:'Website care for Osu Spa',ends_on:inDays(12),auto_renew:false,notice_days:30}],active:3,drafts:1,unsigned_active:1,signing:[{ref:'SG-0007',title:'Offer letter',at:ago(50),waiting:1}]},
 finance:{payments:[{currency:'GHS',n:1,cents:50000,oldest:ago(20)}],expenses:{n:2,amount:420},spent_month:1300,overdue:[{currency:'GHS',n:1,cents:80000}],budget:{title:'January plan',status:'approved',target_profit:5000,planned_costs:9000}}};
var ctx=function(){return {owner:WHO==='owner',week_of:mon,departments:DEPTS.filter(function(d){return WHO==='owner'||d[0]===4}).map(function(d){return {id:d[0],name:d[1],kind:S.kinds[d[0]],mine:HEAD&&d[0]===4,heads:d[2]}})}};
var desk=function(id){var d=DEPTS.filter(function(x){return x[0]===id})[0], k=S.kinds[id];
 return {as_of:new Date().toISOString(),id:id,name:d[1],kind:k,mine:HEAD&&id===4,owner:WHO==='owner',week_of:mon,
  team:id===4?[{name:'Esi Owusu',role:'Sales Representative',open:4,late:1,review:0},{name:'Kojo Asante',role:null,open:2,late:0,review:1}]:[],
  work:id===4?{open:6,late:1,review:1}:{open:0,late:0,review:0},
  stuck:id===4?[{id:31,title:'Call Kofi Shop back about the website gig',reason:'late',due_on:inDays(-2),since:inDays(-2),holder:'Esi Owusu',mine:false,nudged_today:S.nudged.indexOf(31)>=0},{id:32,title:'Quote for Ama Bakery',reason:'returned',due_on:inDays(2),since:inDays(2),holder:'Kojo Asante',mine:HEAD,nudged_today:false}]:[],
  note:id===4&&S.note?S.note:null, job:k?JOB[k]:null}};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:POS[0],title:POS[1],level:POS[2],blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='is_dept_head')return R(HEAD); if(n==='is_coo'||n==='is_ceo')return R(false);
  if(n==='dept_desk_context')return HEAD||WHO==='owner'?R(ctx()):E('The department desk is for department Heads, the CEO, the COO and the owner.');
  if(n==='dept_desk')return R(desk(a.dept));
  if(n==='dept_nudge'){if(S.nudged.indexOf(a.item)>=0)return E('Already nudged today.');S.nudged.push(a.item);return R('late')}
  if(n==='dept_note_save'){if(!HEAD)return E('Only this department\\'s Head writes its weekly note.');S.note={went_well:a.went_well_,stuck:a.stuck_,fixes:a.fixes_,help:a.help_,author:'Kojo Asante',updated_at:new Date().toISOString()};return R(mon)}
  if(n==='dept_notes')return R((S.note?[Object.assign({department:'Business Development',week_of:mon},S.note)]:[]).concat([{department:'Business Development',week_of:inDays(-7-((new Date().getDay()+6)%7)),author:'Kojo Asante',went_well:'Five consultations answered the same day.',stuck:'Two proposals waited for prices.',fixes:'Price list in Documents.',help:'',updated_at:ago(170)}]));
  if(n==='dept_desk_kind_set'){if(WHO!=='owner')return E('Only the owner sets a department\\'s job tab.');S.kinds[a.dept]=a.kind_;return R(true)}
  if(n==='ceo_context')return R({owner:true,ceo:false,today:today,week_of:mon,holders:['Kwesi Mensah'],this_week:null,board_open:0,board:[]});
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF){var nm={head:'Kojo Asante',plain:'Yaw Asante'}[WHO];var d=[{id:ME,name:nm,role:'staff',email:WHO+'@lytmoz.com'}];
   var p=new Proxy(function(){},{get:function(tt,k){if(k==='then')return function(a2,b2){return Promise.resolve({data:d,error:null}).then(a2,b2)};if(k==='single'||k==='maybeSingle')return function(){return {then:function(a2,b2){return Promise.resolve({data:d[0],error:null}).then(a2,b2)}}};return function(){return p}},apply:function(){return p}});return p}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8776);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8776') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8776/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const T = () => (document.getElementById('dept-root') || {}).innerText || '';
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(T)); await wait(900); return f; };
const tab = (pg, k) => tap(pg, '#dept-root [data-dd-tab="' + k + '"]');
const shown = (pg) => pg.evaluate(() => { var s = document.querySelector('[data-panel="dept"]'); return !!s && !s.hidden; });
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const errsOf = (errs) => errs.filter(x => /dept-app|ceo-app/.test(x));

// ================= the Head of Business Development =================
let { pg, errs } = await open('head');
ok('head: menu shows Department desk', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.dept-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
await tap(pg, '.hq-nav .nav-i.dept-staff'); let t = await pg.evaluate(T);
ok('head: opens on his own department', await shown(pg) && t.includes('You head Business Development.') && !(await pg.evaluate(() => !!document.querySelector('[data-dd-dept]'))), t.slice(0, 300));
ok('head: overview shows work, team and the pipeline headline', /Open\s*6/.test(t) && /Late\s*1/.test(t) && /New consultations\s*2/.test(t) && /Follow-ups due\s*2/.test(t), t.slice(0, 900));
ok('head: asks for this week\'s note', t.includes('Not written yet. Write it by Friday evening.'));
ok('head: no job tab picker for a Head', !(await pg.evaluate(() => !!document.querySelector('[data-dd-kind]'))));
ok('head: the job tab is called Pipeline', /Pipeline/.test(await pg.evaluate(() => document.querySelector('#dept-root .own-tabs').innerText)));
ok('head: no sideways scroll', await noSide(pg));
await shot(pg, '01-head-overview'); await shot(pg, '02-head-overview-whole', true);
await tab(pg, 'team'); t = await pg.evaluate(T);
ok('head: team with late work', t.includes('Esi Owusu') && t.includes('1 late') && t.includes('Sales Representative'), t);
await shot(pg, '03-head-team');
await tab(pg, 'stuck'); t = await pg.evaluate(T);
ok('head: stuck work, his own task marked Yours', t.includes('Call Kofi Shop back') && t.includes('Sent back') && t.includes('Yours'), t);
await tap(pg, '[data-dd-nudge="31"]'); await wait(400); t = await pg.evaluate(T);
ok('head: nudge sent once, then Nudged today', await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'dept_nudge').length === 1) && t.includes('Nudged today'), t);
await shot(pg, '04-head-stuck-work', true);
await tab(pg, 'job'); t = await pg.evaluate(T);
ok('head: pipeline tab with consultations and stages', t.includes('Kofi Shop') && t.includes('Contacted') && t.includes('Proposal sent') && t.includes('3 won, 90 days'), t);
await shot(pg, '05-head-pipeline', true);
await tab(pg, 'note'); await wait(300);
await pg.evaluate(() => { var f = document.getElementById('dd-note'); f.went_well.value = 'Two new consultations answered the same day.'; f.stuck.value = 'One follow-up went late.'; f.fixes.value = 'Esi calls Kofi Shop first thing on Monday.'; f.help.value = 'Prices for the shop gig.'; });
await shot(pg, '06-head-weekly-note', true);
await tap(pg, '#dd-note button[type=submit]'); await wait(400); t = await pg.evaluate(T);
ok('head: note saved, earlier notes shown', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'dept_note_save' && x[1].dept === 4)) && t.includes('Saved. The owner, the CEO and the COO can read it now.') && /earlier notes/i.test(t), t.slice(0, 700));
ok('head: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= the owner =================
({ pg, errs } = await open('owner'));
await go(pg, 'dept'); t = await pg.evaluate(T);
ok('owner: opens from the Organization key with a department picker', await shown(pg) && t.includes('You are the owner.') && await pg.evaluate(() => document.querySelectorAll('[data-dd-dept] option').length === 5), t.slice(0, 300));
ok('owner: picks the job tab', await pg.evaluate(() => !!document.querySelector('[data-dd-kind]')));
await pg.evaluate(() => { var s = document.querySelector('[data-dd-dept]'); s.value = '7'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900);
await tab(pg, 'job'); t = await pg.evaluate(T);
ok('owner: money tab for Finance', t.includes('Client payments to confirm') && t.includes('GH\u20b5500') && t.includes('January plan') && t.includes('Paying money out stays with the owner.'), t);
await shot(pg, '07-owner-finance-money', true);
await pg.evaluate(() => { var s = document.querySelector('[data-dd-dept]'); s.value = '6'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900);
await tab(pg, 'job'); t = await pg.evaluate(T);
ok('owner: contracts tab for Legal', t.includes('SC-0004') && t.includes('Does not renew by itself') && t.includes('SG-0007') && t.includes('Each signature is the signer'), t);
await shot(pg, '08-owner-legal-contracts', true);
await pg.evaluate(() => { var s = document.querySelector('[data-dd-dept]'); s.value = '8'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900);
await tab(pg, 'home'); t = await pg.evaluate(T);
ok('owner: a new department has no job tab until picked', /No job tab/.test(await pg.evaluate(() => (document.querySelector('[data-dd-kind] option:checked') || {}).textContent || '')) && !(await pg.evaluate(() => !!document.querySelector('#dept-root [data-dd-tab="job"]'))));
await pg.evaluate(() => { var s = document.querySelector('[data-dd-kind]'); s.value = 'technology'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900); t = await pg.evaluate(T);
ok('owner: picking Tech adds the tab', t.includes('Saved. The Head sees this tab now.') && await pg.evaluate(() => !!document.querySelector('#dept-root [data-dd-tab="job"]')), t.slice(0, 900));
await shot(pg, '09-owner-new-department', true);
await go(pg, 'ceo'); await pg.evaluate(() => document.querySelector('#ceo-root [data-ceo-tab="heads"]').click()); await wait(900);
t = await pg.evaluate(() => document.getElementById('ceo-root').innerText);
ok('owner: CEO desk has the Head notes tab', t.includes('Business Development') && t.includes('Five consultations answered the same day.'), t.slice(0, 600));
await shot(pg, '10-owner-ceo-desk-head-notes');
ok('owner: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= ordinary staff =================
({ pg, errs } = await open('plain'));
ok('plain staff: no Department desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.dept-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
