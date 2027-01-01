// Phone pictures and checks of the Projects & Services first batch (1 Jan 2027), with stand-in data (no network, nothing saved anywhere).
// Owner: Projects board with client stage and a dropdown filter, stage and billing rate on a project, Planning with a site job and
// a day off, Timesheets hours to bill. Staff: logs time on a site job and a ticket.
// Usage: node tests/ui/projects-services-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',staff:'s1'}[WHO], STAFF=WHO!=='owner';
var iso=function(d){return d.getFullYear()+'-'+('0'+(d.getMonth()+1)).slice(-2)+'-'+('0'+d.getDate()).slice(-2)};
var inDays=function(n){var d=new Date();d.setDate(d.getDate()+n);return iso(d)};
var mon=(function(){var d=new Date();var k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return iso(d)})();
var addD=function(s,n){var d=new Date(s+'T00:00:00');d.setDate(d.getDate()+n);return iso(d)};
var at=function(day,h){return new Date(day+'T'+('0'+h).slice(-2)+':00:00').toISOString()};
var S=JSON.parse(localStorage.getItem('__S')||'null')||{stage:{31:6,4:5,3:8},rate:{},entries:[]};
var save=function(){localStorage.setItem('__S',JSON.stringify(S))};
var PR=[{id:31,name:'Osu Spa website',client_name:'Osu Spa',status:'active',owner_id:'u1',owner_name:'Monad',due_on:inDays(9)},
 {id:4,name:'Abina Community Farm',client_name:'Abina',status:'active',owner_id:'u1',owner_name:'Monad',due_on:null},
 {id:3,name:'MOZLYT',client_name:'MOZLYT',status:'active',owner_id:'u1',owner_name:'Monad',due_on:null}];
var list=function(){return PR.map(function(p){return Object.assign({stage:S.stage[p.id],plan:'Network',starts_on:inDays(-20),updated_at:new Date().toISOString(),my_role:'manage',open_tasks:p.id===31?3:1,overdue_tasks:0,done_tasks:2,sort_due:p.due_on},p)})};
var get=function(id){var p=list().filter(function(x){return x.id===id})[0];var r=S.rate[id];return {project:Object.assign({description:null,created_at:new Date().toISOString(),client_id:'c'+id,bill_rate_cents:r?r[0]:null,bill_currency:r?r[1]:'GHS'},p),my_role:'manage',can_stage:true,can_rate:!STAFF,
 tasks:[{id:51,title:'Build the booking page',status:'in_progress',priority:'high',due_on:inDays(3),assignee:'s1',assignee_name:'Esi Owusu',assigned_by:'u1',reviewer:'u1',reviewer_name:'Monad',can_open:true}],history:[]}};
var days=function(){return [0,1,2,3,4,5,6].map(function(i){var d=addD(mon,i),wk=i<5,off=i===1;return {day:d,capacity:wk&&!off?480:0,planned:i===0?300:i===2?180:0,task_planned:i===0?120:0,reserved:i===0?180:0,leave:off?1:0}})};
var board=function(){return {week_start:mon,people:[{id:'s1',name:'Esi Owusu',me:STAFF,can_plan:true,can_set_capacity:!STAFF,daily_minutes:480,work_days:[1,2,3,4,5],days:days(),
 items:[{id:7,day:mon,minutes:120,kind:'task',work_item_id:51,title:'Build the booking page',task_status:'in_progress',project_name:'Osu Spa website'},{id:8,day:addD(mon,2),minutes:180,kind:'task',work_item_id:51,title:'Build the booking page',task_status:'in_progress',project_name:'Osu Spa website'}],
 commitments:[{id:'job-9-'+mon,kind:'job',field_job_id:9,day:mon,minutes:180,title:'Install booking tablet at Osu Spa',starts_at:at(mon,9),ends_at:at(mon,12)},{id:'leave-2-'+addD(mon,1),kind:'leave',day:addD(mon,1),minutes:0,title:'On leave'}],
 open_tasks:[{id:51,title:'Build the booking page',due_on:inDays(3),status:'in_progress',priority:'high',project_name:'Osu Spa website',planned:true}]}]}};
var week=function(){return {week_start:mon,person:ME,person_name:'Esi Owusu',sheet:{id:1,status:'draft'},can_edit:true,can_decide:false,entries:S.entries,
 tasks:[{id:51,title:'Build the booking page',project_name:'Osu Spa website',status:'in_progress'}],
 jobs:[{id:9,title:'Install booking tablet at Osu Spa',project_name:'Osu Spa website',status:'scheduled'}],
 tickets:[{id:12,subject:'Cannot log in to the portal',project_name:'Abina Community Farm',status:'open'}],history:[]}};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:20,title:'Software Developer',level:5,blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='pt_list')return R(list()); if(n==='pt_choices')return R({can_create:!STAFF,clients:[],people:[{id:'s1',name:'Esi Owusu'}]});
  if(n==='pt_get')return R(get(a.pid));
  if(n==='pt_set_stage'){S.stage[a.pid]=a.stage_;save();return R(a.stage_)}
  if(n==='pt_set_rate'){if(STAFF)return E('Only the owner sets a project\\'s billing rate.');S.rate[a.pid]=[a.rate_cents,a.currency_];save();return R(null)}
  if(n==='pl_board')return R(board());
  if(n==='ts_week')return R(week()); if(n==='ts_queue')return R([]);
  if(n==='ts_log'){var t=a.job_?'Site job: Install booking tablet at Osu Spa':a.ticket_?'Ticket: Cannot log in to the portal':a.task?'Build the booking page':null;var pn=a.job_||a.task?'Osu Spa website':a.ticket_?'Abina Community Farm':null;
    S.entries.push({id:S.entries.length+1,entry_date:a.day_,minutes:a.minutes_,work_item_id:a.task,field_job_id:a.job_,ticket_id:a.ticket_,task_title:t,project_id:pn?1:null,project_name:pn,billable:!!pn&&a.billable_!==false,note:a.note_});save();return R(S.entries.length)}
  if(n==='ts_report'){if(STAFF)return E('Not permitted.');return R({from:a.from_,to:a.to_,total_minutes:1500,billable_minutes:1200,by_project:[{project_id:31,name:'Osu Spa website',minutes:900,billable_minutes:840},{project_id:4,name:'Abina Community Farm',minutes:360,billable_minutes:360},{project_id:null,name:'Internal work',minutes:240,billable_minutes:0}],
    by_person:[{profile_id:'s1',name:'Esi Owusu',minutes:1500,billable_minutes:1200}],
    to_bill:[{project_id:4,name:'Abina Community Farm',client:'Abina',minutes:360,rate_cents:null,currency:'GHS',amount_cents:null},{project_id:31,name:'Osu Spa website',client:'Osu Spa',minutes:840,rate_cents:15000,currency:'GHS',amount_cents:210000}]})}
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF){var d=[{id:ME,name:'Esi Owusu',role:'staff',email:WHO+'@lytmoz.com'}];
   var p=new Proxy(function(){},{get:function(tt,k){if(k==='then')return function(a2,b2){return Promise.resolve({data:d,error:null}).then(a2,b2)};if(k==='single'||k==='maybeSingle')return function(){return {then:function(a2,b2){return Promise.resolve({data:d[0],error:null}).then(a2,b2)}}};return function(){return p}},apply:function(){return p}});return p}
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8779);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8779') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8779/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const TX = (id) => (document.getElementById(id) || {}).innerText || '';
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false); await wait(900); return f; };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const mine = (errs) => errs.filter(x => /projects-app|planning-app|timesheets-app/.test(x));

// ================= owner =================
let { pg, errs } = await open('owner');
await pg.evaluate(() => localStorage.removeItem('__S'));
await go(pg, 'pt'); await tap(pg, '#pt-root [data-pt-start="open"]');
let t = await pg.evaluate(TX, 'pt-root');
ok('owner: board cards show the client stage', t.includes('Client stage: 6. Review') && t.includes('Client stage: 8. Monthly care'), t.slice(0, 600));
ok('owner: filter is one dropdown, no tab row', await pg.evaluate(() => !!document.querySelector('#pt-root select[data-pt-fsel]') && !document.querySelector('#pt-root [role=tab][data-pt-f]')));
ok('owner: no sideways scroll on the board', await noSide(pg));
await shot(pg, '1-owner-projects-board');
await tap(pg, '#pt-root [data-pt-open="4"]'); t = await pg.evaluate(TX, 'pt-root');
ok('owner: project page has stage dropdown, rate, client updates button', await pg.evaluate(() => !!document.querySelector('#pt-root select[data-pt-stage]')) && t.includes('Billing rate') && t.includes('Client updates & invoices'), t.slice(0, 800));
await pg.select('#pt-root select[data-pt-stage]', '6'); await wait(1200); t = await pg.evaluate(TX, 'pt-root');
ok('owner: stage change saved through pt_set_stage', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pt_set_stage' && x[1].stage_ === 6)) && t.includes('Client stage set to 6. Review.'), t.slice(0, 500));
await tap(pg, '#pt-root [data-pt-rate]'); await wait(500);
await pg.type('input[name=rate]', '150');
await shot(pg, '2-owner-set-rate');
await pg.evaluate(() => { var b = [].slice.call(document.querySelectorAll('button')).filter(function (x) { return /^\s*Save rate\s*$/.test(x.textContent) && x.offsetParent; })[0]; if (b) b.click(); }); await wait(1200);
t = await pg.evaluate(TX, 'pt-root');
ok('owner: rate saved and shown', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pt_set_rate' && x[1].rate_cents === 15000)) && /GH₵ 150 an hour/.test(t), t.slice(0, 900));
await pg.evaluate(() => window.scrollTo(0, 0)); await shot(pg, '3-owner-project-stage-and-rate');
await go(pg, 'pl'); t = await pg.evaluate(TX, 'pl-root');
ok('owner: Planning shows the site job and the day off', t.includes('Install booking tablet at Osu Spa') && t.includes('Site job · 3h') && t.includes('On leave') && t.includes('Off'), t.slice(0, 900));
await pg.evaluate(() => { document.querySelectorAll('[data-pl-strip]').forEach(function (x) { x.scrollLeft = 0; }); var c = document.querySelector('#pl-root .card.stack'); if (c) c.scrollIntoView(); }); await wait(300);
await shot(pg, '4-owner-planning-site-job-and-leave');
await go(pg, 'ts'); await tap(pg, '#ts-root [data-ts-tab="report"]'); await wait(600); t = await pg.evaluate(TX, 'ts-root');
ok('owner: hours to bill with amount and a project with no rate', t.includes('Hours to bill') && /GH₵ 2,100.00/.test(t) && t.includes('No rate yet') && t.includes('Nothing is invoiced or sent'), t.slice(0, 900));
await shot(pg, '5-owner-hours-to-bill', true);
ok('owner: no page errors', !mine(errs).length, mine(errs).join(' | '));
await pg.close();

// ================= staff =================
({ pg, errs } = await open('staff'));
await pg.evaluate(() => localStorage.removeItem('__S'));
await tap(pg, '.hq-nav .nav-i.ts-staff'); await wait(800); t = await pg.evaluate(TX, 'ts-root');
const groups = await pg.evaluate(() => [].slice.call(document.querySelectorAll('#ts-form select[name=task] optgroup')).map(g => g.label));
ok('staff: log form lists tasks, site jobs and tickets', groups.join('|') === 'My tasks|My site jobs|My tickets', groups.join('|'));
await pg.select('#ts-form select[name=task]', 'j:9'); await pg.evaluate(() => { var f = document.getElementById('ts-form'); f.hours.value = '3'; });
await shot(pg, '6-staff-log-site-job');
await tap(pg, '#ts-form button[type=submit]'); await wait(900);
await pg.select('#ts-form select[name=task]', 'k:12'); await pg.evaluate(() => { var f = document.getElementById('ts-form'); f.hours.value = '0.5'; f.note.value = 'Reset the password'; });
await tap(pg, '#ts-form button[type=submit]'); await wait(900); t = await pg.evaluate(() => document.getElementById('ts-root').textContent);
const calls = await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'ts_log').map(x => x[1]));
ok('staff: site job and ticket sent as job_ and ticket_', calls.length === 2 && calls[0].job_ === 9 && calls[0].task === null && calls[1].ticket_ === 12, JSON.stringify(calls));
ok('staff: week shows both entries', t.includes('Site job: Install booking tablet at Osu Spa') && t.includes('Ticket: Cannot log in to the portal'), t.slice(0, 900));
ok('staff: no hours to bill for staff', !t.includes('Hours to bill'));
await shot(pg, '7-staff-week-with-job-and-ticket', true);
ok('staff: no page errors', !mine(errs).length, mine(errs).join(' | '));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
