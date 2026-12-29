// Phone pictures and checks of the CEO desk (29 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// CEO: CEO desk in the menu, overview, company report, objectives with a progress update, departments, weekly report, board
// results. Owner: opens the CEO desk from the Executive Office key, cannot update or write. Board Chair: reads the CEO reports
// in the Board room. Plain staff: no CEO desk.
// Usage: node tests/ui/ceo-desk-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',ceo:'x1',chair:'c1',plain:'p1'}[WHO], STAFF=WHO!=='owner', CEO=WHO==='ceo';
var POS={ceo:[1,'CEO',2],chair:[19,'Board Chair',1],plain:[17,'Sales Representative',5]}[WHO];
var today=new Date().toISOString().slice(0,10), inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
var mon=(function(){var d=new Date();var k=(d.getDay()+6)%7;d.setDate(d.getDate()-k);return d.toISOString().slice(0,10)})();
if(WHO==='ceo')localStorage.removeItem('ceo-test');
var S=JSON.parse(localStorage.getItem('ceo-test')||'null')||{reports:[{week_of:inDays(-7-((new Date().getDay()+6)%7)),author:'Kwesi Mensah',wins:'Signed Ama Bakery for a website gig.',problems:'Two logo jobs are late.',next_week:'Pitch to Chafas Institute.',help:'',updated_at:ago(170)}],ev:[
 {event_seq:1,objective_id:'o1',status:'on_track',note:'Five clients signed so far.',actor_id:'x1',created_at:ago(200)},{event_seq:2,objective_id:'o2',status:'at_risk',note:null,actor_id:'u1',created_at:ago(300)},
 {event_seq:3,objective_id:'o4',status:'completed',note:'Done in November.',actor_id:'u1',created_at:ago(900)}],week:null};
var save=function(){localStorage.setItem('ceo-test',JSON.stringify(S))};
var report={month:today.slice(0,8)+'01',generated_at:new Date().toISOString(),operations_now:{people:{staff:6,departments:4,vacant_positions:9},work:{active:12,overdue:2,waiting_review:3},money:{paid_this_month:{GHS:1250000},unpaid:{GHS:430000},overdue_invoices:1},clients:{new_requests:5,open_changes:2,payments_to_confirm:1},risk:{escalated_tasks:0,reported_chats:0,failed_services:0}},
 vision:{active:{title:'Lytmoz 2027',activated_at:ago(500)},changes_this_month:0},objectives:{total:4,by_status:{on_track:1,at_risk:1,not_started:1,completed:1},without_accountable_person:1,updates_this_month:2,overdue:[]},decisions:{recorded_this_month:2,reversed_or_superseded_this_month:0,follow_ups_due_this_month:1,reviews_due:[]}};
var ctx=function(){return {owner:WHO==='owner',ceo:CEO,today:today,week_of:mon,holders:['Kwesi Mensah'],this_week:S.week,board_open:1,
 board:[{id:1,title:'Adopt the 2027 budget',status:'passed',yes:2,no:0,abstain:0,seats:2,closed_at:ago(240),close_note:null},{id:3,title:'Raise the website gig price to GH\\u20b580',status:'failed',yes:1,no:0,abstain:0,seats:2,closed_at:ago(30),close_note:'Not enough of the board voted.'}]}};
function q(data,cb){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){var v=cb?cb():data;return Promise.resolve({data:v,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:POS[0],title:POS[1],level:POS[2],blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='is_ceo')return R(CEO);
  if(n==='is_board')return R(WHO==='chair'||WHO==='owner');
  if(n==='bd_context')return WHO==='chair'||WHO==='owner'?R({owner:WHO==='owner',seat:WHO==='chair'?'chair':null,can_propose:true,can_vote:WHO==='chair',today:today,seats:[],resolutions:[]}):E('no');
  if(n==='ceo_context')return CEO||WHO==='owner'?R(ctx()):E('The CEO desk is for the CEO and the owner.');
  if(n==='ceo_departments')return R([{id:1,name:'Business Development',head:'Ama Boateng',people:3,open:6,late:2,review:1},{id:2,name:'Creative',head:null,people:2,open:4,late:0,review:2},{id:3,name:'Finance',head:'Yaw Asante',people:1,open:0,late:0,review:0}]);
  if(n==='ceo_people')return R({x1:'Kwesi Mensah',u1:'Mensah Augustus',s5:'Kojo Asante'});
  if(n==='ceo_reports')return R((S.week?[Object.assign({week_of:mon,author:'Kwesi Mensah'},S.week)]:[]).concat(S.reports));
  if(n==='ceo_objective_update'){if(!CEO)return E('Only the CEO updates progress on the objectives.');S.ev.push({event_seq:S.ev.length+1,objective_id:a.oid,status:a.status_,note:a.note_,actor_id:ME,created_at:new Date().toISOString()});save();return R('n1')}
  if(n==='ceo_report_save'){if(!CEO)return E('Only the CEO writes the weekly report.');S.week={wins:a.wins_,problems:a.problems_,next_week:a.next_week_,help:a.help_,updated_at:new Date().toISOString()};save();return R(mon)}
  if(n==='owner_monthly_report')return R(report);
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF)return q([{id:ME,name:{ceo:'Kwesi Mensah',chair:'Ama Boateng',plain:'Yaw Asante'}[WHO],role:'staff',email:WHO+'@lytmoz.com'}]);
  if(t==='owner_vision_versions')return q([{id:'v1',title:'Lytmoz 2027',vision:'The business system every African small business runs on.',mission:'Build, run and grow websites, apps and back offices for small businesses.',strategic_priorities:['Win 20 paying clients','Hire a Customer Service Rep']}]);
  if(t==='owner_vision_events')return q([{event_seq:1,vision_version_id:'v1',event_type:'activated'}]);
  if(t==='owner_objectives')return q([{id:'o1',title:'20 paying clients',target_date:inDays(90),accountable_profile_id:'x1'},{id:'o2',title:'Launch the gig menu in Nigeria',target_date:inDays(-3),accountable_profile_id:'s5'},{id:'o3',title:'Hire a Customer Service Rep',target_date:inDays(30),accountable_profile_id:null},{id:'o4',title:'New website live',target_date:inDays(-40),accountable_profile_id:'x1'}]);
  if(t==='owner_objective_events')return q(null,function(){return S.ev.slice()});
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8773);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8773') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8773/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(T)); await wait(900); return f; };
const tab = (pg, k) => tap(pg, '#ceo-root [data-ceo-tab="' + k + '"]');
const T = () => (document.getElementById('ceo-root') || {}).innerText || '';
const shown = (pg, p) => pg.evaluate((pp) => { var s = document.querySelector('[data-panel="' + pp + '"]'); return !!s && !s.hidden; }, p || 'ceo');
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });

// ================= the CEO =================
let { pg, errs } = await open('ceo');
ok('ceo: menu shows CEO desk', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.ceo-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
ok('ceo: header shows name and position', await pg.evaluate(() => document.getElementById('who').textContent === 'Kwesi Mensah · CEO'), await pg.evaluate(() => document.getElementById('who').textContent));
await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.ceo-staff').scrollIntoView({ block: 'center' })); await wait(200);
await shot(pg, '01-ceo-menu');
await tap(pg, '.hq-nav .nav-i.ceo-staff'); await wait(800); let t = await pg.evaluate(T);
ok('ceo: tapping it opens the CEO desk', await shown(pg) && t.includes('You are the CEO.'), t.slice(0, 300));
ok('ceo: overview shows figures', t.includes('Active tasks') && t.includes('12') && t.includes('Overdue'), t.slice(0, 600));
ok('ceo: overview asks for this week\u2019s report', t.includes('Not written yet. Write it by Friday evening.'), t);
ok('ceo: overview says what stays with the owner', t.includes('Paying money out, signatures and hiring leaders stay with the owner.'));
ok('ceo: no sideways scroll', await noSide(pg));
await shot(pg, '02-ceo-overview'); await shot(pg, '03-ceo-overview-whole', true);
await tab(pg, 'company'); await wait(400); t = await pg.evaluate(T);
ok('ceo: company report is the owner\u2019s report, read only', t.includes('Read only: this month') && /health/i.test(t) && t.includes('Paid this month'), t.slice(0, 500));
await shot(pg, '04-ceo-company-report');
await tab(pg, 'objectives'); await wait(500); t = await pg.evaluate(T);
ok('ceo: reads the vision', t.includes('Lytmoz 2027') && t.includes('Win 20 paying clients'));
ok('ceo: objectives with status, owner and last note', t.includes('20 paying clients') && t.includes('On track') && t.includes('Five clients signed so far.') && t.includes('Late') && t.includes('Nobody accountable yet'), t);
ok('ceo: a closed objective has no update button', await pg.evaluate(() => !document.querySelector('[data-ceo-edit="o4"]') && !!document.querySelector('[data-ceo-edit="o1"]')));
await tap(pg, '[data-ceo-edit="o2"]');
ok('ceo: update offers only on track, at risk, blocked', await pg.evaluate(() => [...document.querySelectorAll('[data-ceo-upd="o2"] select option')].map(o => o.value).join() === 'on_track,at_risk,blocked'));
await pg.evaluate(() => { var f = document.querySelector('[data-ceo-upd="o2"]'); f.status.value = 'blocked'; f.note.value = 'Waiting for a Nigerian payment option before we launch.'; f.scrollIntoView({ block: 'center' }); }); await wait(200);
await shot(pg, '05-ceo-update-progress');
await tap(pg, '[data-ceo-upd="o2"] button[type=submit]'); await wait(500); t = await pg.evaluate(T);
ok('ceo: update saved with the right values', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'ceo_objective_update' && x[1].oid === 'o2' && x[1].status_ === 'blocked' && /payment option/.test(x[1].note_))));
ok('ceo: objective shows the new note', t.includes('Waiting for a Nigerian payment option') && /Launch the gig menu in Nigeria\s*Late/.test(t), t);
await shot(pg, '06-ceo-objectives', true);
await tab(pg, 'depts'); await wait(400); t = await pg.evaluate(T);
ok('ceo: departments at a glance', t.includes('Business Development') && t.includes('2 late') && t.includes('Head: not appointed'), t);
await shot(pg, '07-ceo-departments');
await tab(pg, 'report'); await wait(400);
await pg.evaluate(() => { var f = document.getElementById('ceo-rep'); f.wins.value = 'Signed Kofi Shop for a shop gig.'; f.problems.value = 'The Nigeria launch is blocked on payments.'; f.next_week.value = 'Hire a Customer Service Rep.'; f.help.value = 'Your decision on a Nigerian payment provider.'; });
await shot(pg, '08-ceo-weekly-report-form', true);
await tap(pg, '#ceo-rep button[type=submit]'); await wait(500); t = await pg.evaluate(T);
ok('ceo: report saved', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'ceo_report_save' && /Kofi Shop/.test(x[1].wins_))) && t.includes('Saved. The owner and the board can read it now.'), t.slice(0, 600));
ok('ceo: earlier reports listed under the form', /earlier reports/i.test(t) && t.includes('Signed Ama Bakery'), t);
await tab(pg, 'home'); t = await pg.evaluate(T);
ok('ceo: overview says the report is written', t.includes('Written. Last saved'), t);
await tab(pg, 'board'); t = await pg.evaluate(T);
ok('ceo: board results with tallies, no vote buttons', t.includes('Adopt the 2027 budget') && t.includes('Passed') && t.includes('Did not pass') && t.includes('1 still open') && !(await pg.evaluate(() => !!document.querySelector('[data-bd-vote]'))), t);
await shot(pg, '09-ceo-board-results');
ok('ceo: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the owner =================
({ pg, errs } = await open('owner'));
await go(pg, 'ceo'); t = await pg.evaluate(T);
ok('owner: CEO desk opens from the Executive Office key', await shown(pg) && t.includes('You are the owner. You see the CEO desk as the CEO sees it.') && t.includes('CEO: Kwesi Mensah'), t.slice(0, 400));
await tab(pg, 'objectives'); await wait(400);
ok('owner: no progress buttons for the owner', await pg.evaluate(() => !document.querySelector('[data-ceo-edit]')));
await tab(pg, 'report'); t = await pg.evaluate(T);
ok('owner: reads the CEO\u2019s reports, no form', /the ceo\u2019s reports/i.test(t) && t.includes('Signed Kofi Shop') && !(await pg.evaluate(() => !!document.getElementById('ceo-rep'))), t.slice(0, 500));
await shot(pg, '10-owner-ceo-reports');
ok('owner: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the Board Chair =================
({ pg, errs } = await open('chair'));
ok('chair: no CEO desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.ceo-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.bd-staff').click()); await wait(900);
await pg.evaluate(() => document.querySelector('#bd-root [data-bd-tab="ceo"]').click()); await wait(900);
t = await pg.evaluate(() => document.getElementById('bd-root').innerText);
ok('chair: reads the CEO reports in the Board room', t.includes('CEO reports') && t.includes('Signed Kofi Shop') && t.includes('Your decision on a Nigerian payment provider.'), t.slice(0, 600));
await shot(pg, '11-chair-board-room-ceo-reports');
ok('chair: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= ordinary staff =================
({ pg, errs } = await open('plain'));
ok('plain staff: no CEO desk in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.ceo-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
ok('plain staff: no page errors', !errs.length, errs.join(' | '));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
