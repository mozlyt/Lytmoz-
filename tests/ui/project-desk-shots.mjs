// Phone pictures and checks of the Project Manager desk (31 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// Project Manager: Project desk in the menu, projects, project work, stuck work with a nudge, weekly update.
// Owner: opens it from the Projects key; reads the updates in the COO desk.
// Plain staff: no project desk.
// Usage: node tests/ui/project-desk-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',pm:'p1',plain:'q1'}[WHO], STAFF=WHO!=='owner', PM=WHO==='pm';
var POS={pm:[27,'Project Manager',4],plain:[17,'Sales Representative',5]}[WHO];
var inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
var mon=(function(){var d=new Date();var k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return d.toISOString().slice(0,10)})();
var S={nudged:[],note:null};
var desk=function(){return {as_of:new Date().toISOString(),week_of:mon,owner:WHO==='owner',pm:PM,
 projects:[{id:31,name:'Osu Spa website',client:'Osu Spa',stage:5,due_on:inDays(-1),late:true,mine:PM,accountable:'Pat Mensah',open:3,late_tasks:1,review:1,changes:1,invoices_late:1,rating:4.5},
  {id:4,name:'Abina Community Farm',client:'Abina',stage:5,due_on:null,late:false,mine:false,accountable:null,open:2,late_tasks:0,review:0,changes:0,invoices_late:0,rating:null},
  {id:3,name:'MOZLYT',client:'MOZLYT',stage:8,due_on:inDays(30),late:false,mine:false,accountable:null,open:0,late_tasks:0,review:0,changes:0,invoices_late:0,rating:5}],
 people:[{name:'Esi Owusu',open:3,late:1,review:0},{name:'Kofi Darko',open:2,late:0,review:1}],
 stuck:[{id:51,title:'Build the booking page',reason:'late',due_on:inDays(-2),since:inDays(-2),project:'Osu Spa website',holder:'Esi Owusu',mine:false,nudged_today:S.nudged.indexOf(51)>=0},
  {id:52,title:'Farm photo gallery',reason:'review',due_on:inDays(2),since:ago(60),project:'Abina Community Farm',holder:'Kofi Darko',mine:false,nudged_today:false}],
 note:S.note}};
var NOTES=function(){return (S.note?[Object.assign({week_of:mon,author:'Pat Mensah'},S.note)]:[]).concat([{week_of:inDays(-7-((new Date().getDay()+6)%7)),author:'Pat Mensah',went_well:'MOZLYT monthly care done on time.',stuck:'Osu Spa waited for photos.',fixes:'Ask clients for photos in week 1.',help:'',updated_at:ago(170)}])};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:POS[0],title:POS[1],level:POS[2],blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='is_project_manager')return R(PM); if(n==='is_coo'||n==='is_ceo'||n==='is_team_leader'||n==='is_dept_head')return R(false);
  if(n==='project_desk')return PM||WHO==='owner'?R(desk()):E('The project desk is for the Project Manager, the CEO, the COO and the owner.');
  if(n==='project_nudge'){if(S.nudged.indexOf(a.item)>=0)return E('Already nudged today.');S.nudged.push(a.item);return R('late')}
  if(n==='pm_note_save'){if(!PM)return E('Only the Project Manager writes the weekly project update.');S.note={went_well:a.went_well_,stuck:a.stuck_,fixes:a.fixes_,help:a.help_,updated_at:new Date().toISOString()};return R(mon)}
  if(n==='pm_notes')return R(NOTES());
  if(n==='coo_context')return R({owner:true,coo:false,today:mon,week_of:mon,holders:[],this_week:null});
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF){var nm={pm:'Pat Mensah',plain:'Yaw Asante'}[WHO];var d=[{id:ME,name:nm,role:'staff',email:WHO+'@lytmoz.com'}];
   var p=new Proxy(function(){},{get:function(tt,k){if(k==='then')return function(a2,b2){return Promise.resolve({data:d,error:null}).then(a2,b2)};if(k==='single'||k==='maybeSingle')return function(){return {then:function(a2,b2){return Promise.resolve({data:d[0],error:null}).then(a2,b2)}}};return function(){return p}},apply:function(){return p}});return p}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8778);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8778') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8778/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const TX = () => (document.getElementById('pmdesk-root') || {}).innerText || '';
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(TX)); await wait(900); return f; };
const tab = (pg, k) => tap(pg, '#pmdesk-root [data-pd-tab="' + k + '"]');
const shown = (pg) => pg.evaluate(() => { var s = document.querySelector('[data-panel="pmdesk"]'); return !!s && !s.hidden; });
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const errsOf = (errs) => errs.filter(x => /project-desk|coo-app/.test(x));

// ================= the Project Manager =================
let { pg, errs } = await open('pm');
ok('pm: menu shows Project desk', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.pm-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
await tap(pg, '.hq-nav .nav-i.pm-staff'); let t = await pg.evaluate(TX);
ok('pm: opens on the projects', await shown(pg) && t.includes('You manage the client projects.') && t.includes('3 active projects, 1 past its due date, 1 late task.'), t.slice(0, 400));
ok('pm: Osu Spa marked yours and overdue, stage named', t.includes('Yours') && t.includes('Overdue') && /Stage 5 of 8/.test(t), t.slice(0, 900));
ok('pm: projects with no due date or owner say so', t.includes('No due date') && t.includes('Nobody is accountable yet.'));
ok('pm: invoices as a count, no money', /1\s*invoices past their date/.test(t));
ok('pm: no amounts on the desk', !/GH\u20b5|\bGHS\b/.test(t));
ok('pm: no sideways scroll', await noSide(pg));
await shot(pg, '01-pm-projects'); await shot(pg, '02-pm-projects-whole', true);
await tab(pg, 'work'); t = await pg.evaluate(TX);
ok('pm: project work by person', t.includes('Esi Owusu') && t.includes('1 late'), t);
await shot(pg, '03-pm-project-work', true);
await tab(pg, 'stuck'); t = await pg.evaluate(TX);
ok('pm: stuck work with project names', t.includes('Build the booking page') && t.includes('Osu Spa website · Esi Owusu') && t.includes('Waiting review'), t);
await tap(pg, '[data-pd-nudge="51"]'); await wait(400); t = await pg.evaluate(TX);
ok('pm: nudge sent once, then Nudged today', await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'project_nudge').length === 1) && t.includes('Nudged today'), t);
await shot(pg, '04-pm-stuck-work', true);
await tab(pg, 'note'); await wait(300);
await pg.evaluate(() => { var f = document.getElementById('pd-note'); f.went_well.value = 'MOZLYT monthly care done.'; f.stuck.value = 'Osu Spa booking page is late.'; f.fixes.value = 'Esi finishes the booking page first.'; f.help.value = 'A date from Abina for the farm site.'; });
await shot(pg, '05-pm-weekly-update', true);
await tap(pg, '#pd-note button[type=submit]'); await wait(400); t = await pg.evaluate(TX);
ok('pm: update saved, earlier updates shown', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pm_note_save')) && t.includes('Saved. The COO, the CEO and the owner can read it now.') && /earlier updates/i.test(t), t.slice(0, 700));
ok('pm: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= the owner =================
({ pg, errs } = await open('owner'));
await go(pg, 'pmdesk'); t = await pg.evaluate(TX);
ok('owner: opens from the Projects key', await shown(pg) && t.includes('You are the owner.'), t.slice(0, 300));
await go(pg, 'coo'); await pg.evaluate(() => { var x = document.querySelector('#coo-root [data-coo-tab="pm"]'); if (x) x.click(); }); await wait(1000);
t = await pg.evaluate(() => (document.getElementById('coo-root') || {}).innerText || '');
ok('owner: COO desk has the Project updates tab', t.includes('MOZLYT monthly care done on time.'), t.slice(0, 600));
await shot(pg, '06-owner-coo-desk-project-updates');
ok('owner: no page errors from the desk', !errsOf(errs).length, errsOf(errs).join(' | '));
await pg.close();

// ================= ordinary staff =================
({ pg, errs } = await open('plain'));
ok('plain staff: no Project desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.pm-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
