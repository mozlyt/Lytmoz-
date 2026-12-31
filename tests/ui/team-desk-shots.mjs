// Phone pictures and checks of the team desk (31 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// Team Leader of Sales: Team desk in the menu, today's routine, team work, stuck work with a nudge, weekly note.
// Owner: opens it from the Organization key, switches team, sees a team with no leader yet.
// Head of Business Development: reads the Team Leader's note on the department desk.
// Plain staff: no team desk.
// Usage: node tests/ui/team-desk-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',lead:'l1',head:'k1',plain:'p1'}[WHO], STAFF=WHO!=='owner', LEAD=WHO==='lead', HEAD=WHO==='head';
var POS={lead:[11,'Team Leader',4],head:[2,'Head of Business Development',3],plain:[17,'Sales Representative',5]}[WHO];
var today=new Date().toISOString().slice(0,10), inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
var mon=(function(){var d=new Date();var k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return d.toISOString().slice(0,10)})();
var S={nudged:[],note:null};
var TEAMS=[[6,'Sales','Business Development','Lami Mensah'],[7,'Marketing','Business Development',null],[8,'Web & Apps','Technology',null],[9,'Billing','Finance & Administration',null]];
var ctx=function(){return {owner:WHO==='owner',week_of:mon,teams:TEAMS.filter(function(t){return WHO==='owner'||(HEAD&&t[2]==='Business Development')||(LEAD&&t[0]===6)}).map(function(t){return {id:t[0],name:t[1],department:t[2],mine:LEAD&&t[0]===6,leader:t[3]}})}};
var desk=function(id){var t=TEAMS.filter(function(x){return x[0]===id})[0], s=id===6;
 return {as_of:new Date().toISOString(),id:id,name:t[1],department:t[2],leader:t[3],mine:LEAD&&s,owner:WHO==='owner',week_of:mon,day:today,
  today:s?[{id:'e1',name:'Esi Owusu',due:4,done:1,open:[{title:'Call back new leads',part:'morning'},{title:'Update the CRM',part:'day'},{title:'Send quotes',part:'day'}]},{id:'k2',name:'Kofi Darko',due:4,done:4,open:[]},{id:'l1',name:'Lami Mensah',due:5,done:2,open:[{title:'Review submitted work',part:'day'},{title:'Finish or update your tasks',part:'evening'},{title:'Write the weekly note to your Head',part:'evening'}]}]:[],
  team:s?[{name:'Lami Mensah',role:'Team leader',leader:true,open:1,late:0,review:1},{name:'Esi Owusu',role:'Sales Representative',leader:false,open:3,late:1,review:0},{name:'Kofi Darko',role:'Sales Representative',leader:false,open:2,late:0,review:0}]:[],
  work:s?{open:6,late:1,review:1}:{open:0,late:0,review:0},
  stuck:s?[{id:41,title:'Call Kofi Shop back about the website gig',reason:'late',due_on:inDays(-2),since:inDays(-2),holder:'Esi Owusu',mine:false,nudged_today:S.nudged.indexOf(41)>=0},{id:42,title:'Quote for Ama Bakery',reason:'review',due_on:inDays(1),since:ago(60),holder:'Lami Mensah',mine:LEAD,nudged_today:false}]:[],
  note:s&&S.note?S.note:null}};
var TNOTES=function(){return (S.note?[Object.assign({team:'Sales',team_id:6,week_of:mon},S.note)]:[]).concat([{team:'Sales',team_id:6,week_of:inDays(-7-((new Date().getDay()+6)%7)),author:'Lami Mensah',went_well:'Eight calls made, three quotes sent.',stuck:'Two quotes waited for prices.',fixes:'Price list pinned in Documents.',help:'',updated_at:ago(170)}])};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:POS[0],title:POS[1],level:POS[2],blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='is_team_leader')return R(LEAD); if(n==='is_dept_head')return R(HEAD); if(n==='is_coo'||n==='is_ceo')return R(false);
  if(n==='team_desk_context')return LEAD||HEAD||WHO==='owner'?R(ctx()):E('The team desk is for Team Leaders, department Heads, the CEO, the COO and the owner.');
  if(n==='team_desk')return R(desk(a.tm));
  if(n==='team_nudge'){if(S.nudged.indexOf(a.item)>=0)return E('Already nudged today.');S.nudged.push(a.item);return R('late')}
  if(n==='team_note_save'){if(!LEAD)return E('Only this team\\'s leader writes its weekly note.');S.note={went_well:a.went_well_,stuck:a.stuck_,fixes:a.fixes_,help:a.help_,author:'Lami Mensah',updated_at:new Date().toISOString()};return R(mon)}
  if(n==='team_notes')return R(TNOTES());
  if(n==='dept_desk_context')return R({owner:false,week_of:mon,departments:[{id:4,name:'Business Development',kind:'business',mine:true,heads:['Kojo Asante']}]});
  if(n==='dept_desk')return R({as_of:new Date().toISOString(),id:4,name:'Business Development',kind:'business',mine:true,owner:false,week_of:mon,team:[],work:{open:0,late:0,review:0},stuck:[],note:null,job:{needs:'consultations'}});
  if(n==='dept_notes')return R([]);
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF){var nm={lead:'Lami Mensah',head:'Kojo Asante',plain:'Yaw Asante'}[WHO];var d=[{id:ME,name:nm,role:'staff',email:WHO+'@lytmoz.com'}];
   var p=new Proxy(function(){},{get:function(tt,k){if(k==='then')return function(a2,b2){return Promise.resolve({data:d,error:null}).then(a2,b2)};if(k==='single'||k==='maybeSingle')return function(){return {then:function(a2,b2){return Promise.resolve({data:d[0],error:null}).then(a2,b2)}}};return function(){return p}},apply:function(){return p}});return p}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8777);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8777') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8777/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const TX = () => (document.getElementById('teamdesk-root') || {}).innerText || '';
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(TX)); await wait(900); return f; };
const tab = (pg, k) => tap(pg, '#teamdesk-root [data-td-tab="' + k + '"]');
const shown = (pg) => pg.evaluate(() => { var s = document.querySelector('[data-panel="teamdesk"]'); return !!s && !s.hidden; });
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const errsOf = (errs) => errs.filter(x => /team-app|dept-app/.test(x));

// ================= the Team Leader of Sales =================
let { pg, errs } = await open('lead');
ok('leader: menu shows Team desk', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.team-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
await tap(pg, '.hq-nav .nav-i.team-staff'); let t = await pg.evaluate(TX);
ok('leader: opens on Sales, no team picker', await shown(pg) && t.includes('You lead Sales.') && !(await pg.evaluate(() => !!document.querySelector('[data-td-team]'))), t.slice(0, 300));
ok('leader: today shows each person\'s routine', t.includes('1 of 4 done') && t.includes('4 of 4 done') && t.includes('Still to do: Call back new leads'), t.slice(0, 900));
ok('leader: asks for this week\'s note', t.includes('Not written yet. Write it by Friday evening.'));
ok('leader: no sideways scroll', await noSide(pg));
await shot(pg, '01-leader-today'); await shot(pg, '02-leader-today-whole', true);
await tab(pg, 'work'); t = await pg.evaluate(TX);
ok('leader: team work per person', t.includes('Esi Owusu') && t.includes('1 late') && t.includes('Leader') && t.includes('Give or review tasks in Work'), t);
await shot(pg, '03-leader-team-work', true);
await tab(pg, 'stuck'); t = await pg.evaluate(TX);
ok('leader: stuck work, own review marked Yours', t.includes('Call Kofi Shop back') && t.includes('Waiting review') && t.includes('Yours'), t);
await tap(pg, '[data-td-nudge="41"]'); await wait(400); t = await pg.evaluate(TX);
ok('leader: nudge sent once, then Nudged today', await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'team_nudge').length === 1) && t.includes('Nudged today'), t);
await shot(pg, '04-leader-stuck-work', true);
await tab(pg, 'note'); await wait(300);
await pg.evaluate(() => { var f = document.getElementById('td-note'); f.went_well.value = 'Six calls made, two quotes sent.'; f.stuck.value = 'One call went late.'; f.fixes.value = 'Esi starts calls at 9.'; f.help.value = 'Prices for the shop gig.'; });
await shot(pg, '05-leader-weekly-note', true);
await tap(pg, '#td-note button[type=submit]'); await wait(400); t = await pg.evaluate(TX);
ok('leader: note saved, earlier notes shown', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'team_note_save' && x[1].tm === 6)) && t.includes('Saved. Your Head can read it now.') && /earlier notes/i.test(t), t.slice(0, 700));
ok('leader: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= the owner =================
({ pg, errs } = await open('owner'));
await go(pg, 'teamdesk'); t = await pg.evaluate(TX);
ok('owner: opens from the Organization key with a team picker', await shown(pg) && t.includes('You are the owner.') && await pg.evaluate(() => document.querySelectorAll('[data-td-team] option').length === 4), t.slice(0, 300));
await pg.evaluate(() => { var s = document.querySelector('[data-td-team]'); s.value = '8'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(900); t = await pg.evaluate(TX);
ok('owner: a team with no leader says so', t.includes('Nobody leads Web & Apps yet.') && t.includes('Nobody in this team yet'), t.slice(0, 500));
await shot(pg, '06-owner-team-without-leader');
ok('owner: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= the Head of Business Development =================
({ pg, errs } = await open('head'));
ok('head: menu shows Team desk too', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.team-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
await tap(pg, '.hq-nav .nav-i.dept-staff'); await pg.evaluate(() => document.querySelector('#dept-root [data-dd-tab="note"]').click()); await wait(1000);
t = await pg.evaluate(() => document.getElementById('dept-root').innerText);
ok('head: reads the Team Leaders\' notes on the department desk', /team leaders\u2019 notes/i.test(t) && t.includes('Eight calls made, three quotes sent.') && t.includes('Sales · Lami Mensah'), t.slice(0, 800));
await shot(pg, '07-head-team-notes', true);
ok('head: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= ordinary staff =================
({ pg, errs } = await open('plain'));
ok('plain staff: no Team desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.team-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
