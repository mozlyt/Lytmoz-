// Phone pictures and checks of the Board room (28 Dec 2026), with stand-in data (no network, nothing saved anywhere).
// Owner: sees every seat and vote and puts a decision to the board. Chair: Board room in the menu, votes and closes.
// Member: votes, reads the Monthly report and Vision & objectives. Secretary: reads, does not vote. Plain staff: no Board room.
// Usage: node tests/ui/board-room-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = (who) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var WHO=${JSON.stringify(who)};
var ME={owner:'u1',chair:'c1',member:'m1',secretary:'k1',plain:'p1'}[WHO], STAFF=WHO!=='owner';
var SEAT={chair:'chair',member:'member',secretary:'secretary'}[WHO]||null;
var POS={chair:[4,'Board Chair',1],member:[20,'Board Member',1],secretary:[22,'Board Secretary',2],plain:[17,'Sales Representative',5]}[WHO];
var today=new Date().toISOString().slice(0,10), inDays=function(d){return new Date(Date.now()+d*864e5).toISOString().slice(0,10)}, ago=function(h){return new Date(Date.now()-h*3600000).toISOString()};
if(WHO==='owner')localStorage.removeItem('bd-test');
var S=JSON.parse(localStorage.getItem('bd-test')||'null')||{n:2,res:[
 {id:2,title:'Open a branch in Kumasi in March',body:'Rent is GH\\u20b53,500 a month. Kojo runs it.',status:'open',closes_on:inDays(5),proposed_by:'Ama Boateng',votes:{c1:'yes'},closed_at:null,close_note:null},
 {id:1,title:'Adopt the 2027 budget',body:'',status:'passed',closes_on:inDays(-10),proposed_by:'Ama Boateng',votes:{c1:'yes',m1:'yes'},closed_at:ago(240),close_note:null}]};
var save=function(){localStorage.setItem('bd-test',JSON.stringify(S))};
var ctx=function(){var vote=SEAT==='chair'||SEAT==='member';return {owner:WHO==='owner',seat:SEAT,can_propose:WHO==='owner'||SEAT==='chair',can_vote:vote,today:today,
 seats:[{position:'Board Chair',holders:['Ama Boateng']},{position:'Board Member',holders:['Kwame Ofori']},{position:'Board Secretary',holders:['Efua Mensah']}],
 resolutions:S.res.map(function(r){var v=r.votes,c=function(x){return Object.keys(v).filter(function(k){return v[k]===x}).length};
  return {id:r.id,title:r.title,body:r.body,status:r.status,closes_on:r.closes_on,closed_at:r.closed_at,close_note:r.close_note,proposed_by:r.proposed_by,yes:c('yes'),no:c('no'),abstain:c('abstain'),seats:2,mine:v[ME]||null}})}};
var report={month:new Date().toISOString().slice(0,8)+'01',generated_at:new Date().toISOString(),operations_now:{people:{staff:6,departments:4,vacant_positions:9},work:{active:12,overdue:2,waiting_review:3},money:{paid_this_month:1250000,unpaid:430000,overdue_invoices:1},clients:{new_requests:5,open_changes:2,payments_to_confirm:1},risk:{escalated_tasks:0,reported_chats:0,failed_services:0}},
 vision:{active:{title:'Lytmoz 2027',activated_at:ago(500)},changes_this_month:0},objectives:{total:3,by_status:{on_track:2,at_risk:1},without_accountable_person:0,updates_this_month:4,overdue:[]},decisions:{recorded_this_month:2,reversed_or_superseded_this_month:0,follow_ups_due_this_month:1,reviews_due:[]}};
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.auth.getUser=function(){return Promise.resolve({data:{user:{id:ME,email:WHO+'@lytmoz.com'}}})};
 c.auth.getSession=function(){return Promise.resolve({data:{session:{access_token:'x',user:{id:ME}}}})};
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})}, E=function(m){return Promise.resolve({data:null,error:{message:m}})};
  if(n==='my_org_role')return R(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return R({positions:[{id:POS[0],title:POS[1],level:POS[2],blocks:['duties','company','org'],reports_to:null}],permissions:[],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='owner_acting_status')return R(STAFF?{owner:false,acting:false}:{owner:true,acting:false,handovers:[]});
  if(n==='is_board')return R(!!SEAT||WHO==='owner');
  if(n==='bd_context')return SEAT||WHO==='owner'?R(ctx()):E('Only the owner and board seats can open the Board room.');
  if(n==='bd_vote'){if(SEAT!=='chair'&&SEAT!=='member')return E('Only the Board Chair and Board Members vote.');S.res.forEach(function(r){if(r.id===a.rid)r.votes[ME]=a.vote_});save();return R('ok')}
  if(n==='bd_propose'){if(WHO!=='owner'&&SEAT!=='chair')return E('Only the Board Chair or the owner puts a decision to the board.');S.n++;S.res.unshift({id:S.n,title:a.title_,body:a.body_,status:'open',closes_on:a.closes_on_,proposed_by:WHO==='owner'?'Mensah Augustus':'Ama Boateng',votes:{},closed_at:null,close_note:null});save();return R(S.n)}
  if(n==='bd_close'){S.res.forEach(function(r){if(r.id!==a.rid)return;var v=Object.values(r.votes),y=v.filter(function(x){return x==='yes'}).length,no=v.filter(function(x){return x==='no'}).length;
    r.closed_at=new Date().toISOString(); if(a.withdraw_){r.status='withdrawn';r.close_note=a.note_}else if(v.length*2>2&&y>no){r.status='passed'}else{r.status='failed';r.close_note=v.length*2>2?null:'Not enough of the board voted.'}});save();return R('ok')}
  if(n==='owner_monthly_report')return R(report);
  if(n==='bd_people')return R({c1:'Ama Boateng',s5:'Kojo Asante'});
  return or(n,a)};
 c.from=function(t){
  if(t==='profiles'&&STAFF)return q([{id:ME,name:{chair:'Ama Boateng',member:'Kwame Ofori',secretary:'Efua Mensah',plain:'Yaw Asante'}[WHO],role:'staff',email:WHO+'@lytmoz.com'}]);
  if(t==='owner_vision_versions')return q([{id:'v1',title:'Lytmoz 2027',vision:'The business system every African small business runs on.',mission:'Build, run and grow websites, apps and back offices for small businesses.',strategic_priorities:['Win 20 paying clients','Hire a Customer Service Rep','Open a second city']}]);
  if(t==='owner_vision_events')return q([{event_seq:1,vision_version_id:'v1',event_type:'activated'}]);
  if(t==='owner_objectives')return q([{id:'o1',title:'20 paying clients',target_date:inDays(90),accountable_profile_id:'c1'},{id:'o2',title:'Launch the gig menu in Nigeria',target_date:inDays(-3),accountable_profile_id:'s5'},{id:'o3',title:'Hire a Customer Service Rep',target_date:inDays(30),accountable_profile_id:null}]);
  if(t==='owner_objective_events')return q([{event_seq:1,objective_id:'o1',status:'on_track'},{event_seq:2,objective_id:'o2',status:'at_risk'}]);
  return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8772);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(who) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  await pg.evaluateOnNewDocument((w) => { window.__ROLE = w === 'owner' ? 'owner' : 'staff'; }, who);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(who) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8772') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8772/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2800);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false, await pg.evaluate(T)); await wait(900); return f; };
const tab = (pg, k) => tap(pg, '#bd-root [data-bd-tab="' + k + '"]');
const T = () => (document.getElementById('bd-root') || {}).innerText || '';
const shown = (pg) => pg.evaluate(() => { var s = document.querySelector('[data-panel="board"]'); return !!s && !s.hidden; });
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const accept = (pg, word) => pg.evaluate((w) => { var d = [...document.querySelectorAll('.lz-dlg button')].filter(x => x.textContent.trim() === w); if (d[0]) d[0].click(); return !!d[0]; }, word);
const vote = (pg, id, v) => tap(pg, '[data-bd-vote="' + v + '"][data-id="' + id + '"]');

// ================= the owner =================
let { pg, errs } = await open('owner');
await go(pg, 'board'); let t = await pg.evaluate(T);
ok('owner: Board room opens from the menu key board', await shown(pg));
ok('owner: overview says owner sees whole board', t.includes('You are the owner. You see the whole board and every vote.'), t.slice(0, 400));
ok('owner: lists the three seats with holders', ['Board Chair', 'Ama Boateng', 'Board Member', 'Kwame Ofori', 'Board Secretary', 'Efua Mensah'].every(x => t.includes(x)), t);
ok('owner: says what stays with the owner', t.includes('Signatures, paying money out and who sits on the board stay with the owner.'));
ok('owner: no sideways scroll', await noSide(pg));
await shot(pg, '01-owner-board-overview'); await shot(pg, '02-owner-board-overview-whole', true);
await tab(pg, 'votes'); t = await pg.evaluate(T);
ok('owner: does not get vote buttons', await pg.evaluate(() => !document.querySelector('[data-bd-vote]')));
ok('owner: can close and withdraw an open vote', await pg.evaluate(() => !!document.querySelector('[data-bd-close="2"]') && !!document.querySelector('[data-bd-withdraw="2"]')));
await tap(pg, '#bd-root [data-bd-new]');
await pg.evaluate(() => { var f = document.getElementById('bd-new'); f.title.value = 'Raise the website gig price to GH\u20b580'; f.body.value = 'From 1 February. Existing clients keep their price.'; });
await shot(pg, '03-owner-put-a-decision-to-the-board');
await tap(pg, '#bd-new button[type=submit]'); t = await pg.evaluate(T);
ok('owner: new decision is open for a vote', t.includes('Raise the website gig price to GH\u20b580') && /Voting open[\s\S]*Raise the website/.test(t), t.slice(0, 600));
ok('owner: bd_propose called with the title and a close date', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'bd_propose' && /Raise the website/.test(x[1].title_) && /^\d{4}-\d\d-\d\d$/.test(x[1].closes_on_))));
await shot(pg, '04-owner-votes-list');
ok('owner: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the Board Chair =================
({ pg, errs } = await open('chair'));
ok('chair: menu shows Board room', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.bd-staff'); return x && !x.hidden && getComputedStyle(x).display !== 'none'; }));
ok('chair: menu shows how many votes still need them', await pg.evaluate(() => { var n = document.querySelector('.hq-nav .nav-i.bd-staff .nb'); return n && !n.hidden && n.textContent === '1'; }));
await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.bd-staff').scrollIntoView({ block: 'center' })); await wait(200);
await shot(pg, '05-chair-menu');
await tap(pg, '.hq-nav .nav-i.bd-staff'); await wait(800); t = await pg.evaluate(T);
ok('chair: header shows name and seat', await pg.evaluate(() => document.getElementById('who').textContent === 'Ama Boateng · Board Chair'), await pg.evaluate(() => document.getElementById('who').textContent));
ok('chair: tapping it opens the Board room', await shown(pg) && t.includes('You are the Board Chair.'), t.slice(0, 300));
ok('chair: overview counts votes needing them', t.includes('2 decisions are open for a vote. 1 still need your vote.') || t.includes('still need your vote'), t.slice(0, 400));
await shot(pg, '06-chair-overview');
await tab(pg, 'votes'); t = await pg.evaluate(T);
ok('chair: sees their vote on the Kumasi decision and can vote on the new one', await pg.evaluate(() => !!document.querySelector('[data-bd-vote="yes"][data-id="2"][aria-pressed="true"]') && !!document.querySelector('[data-bd-vote="yes"][data-id="3"]')));
await vote(pg, 3, 'yes'); t = await pg.evaluate(T);
ok('chair: menu count goes away after voting', await pg.evaluate(() => document.querySelector('.hq-nav .nav-i.bd-staff .nb').hidden));
ok('chair: bd_vote called', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'bd_vote' && x[1].rid === 3 && x[1].vote_ === 'yes')));
await shot(pg, '07-chair-votes');
await tap(pg, '[data-bd-close="2"]'); await wait(400); await shot(pg, '08-chair-close-the-vote-confirm');
ok('chair: asks before closing', await accept(pg, 'Close the vote')); await wait(1000); t = await pg.evaluate(T);
ok('chair: closing with 1 of 2 votes does not pass', /Did not pass[\s\S]*Open a branch in Kumasi/.test(t) && t.includes('Not enough of the board voted.'), t.slice(0, 900));
ok('chair: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= a Board Member =================
({ pg, errs } = await open('member'));
await tap(pg, '.hq-nav .nav-i.bd-staff'); await wait(800);
await tab(pg, 'votes'); t = await pg.evaluate(T);
ok('member: cannot put a decision to the board', await pg.evaluate(() => !document.querySelector('[data-bd-new]') && !document.querySelector('[data-bd-close]')));
await vote(pg, 3, 'no'); t = await pg.evaluate(T);
ok('member: vote recorded, can change it until it closes', t.includes('Your vote: no. You can change it until it closes.'), t.slice(0, 900));
await shot(pg, '09-member-votes');
await tab(pg, 'report'); await wait(500); t = await pg.evaluate(T);
ok('member: reads the Monthly report', t.includes('Read only: the same report the owner sees') && /health/i.test(t) && t.includes('Active staff') && t.includes('Lytmoz 2027'), t.slice(0, 700));
ok('member: report has no Download or edit buttons', await pg.evaluate(() => !document.querySelector('#bd-root [data-own-rep-dl], #bd-root form')));
await shot(pg, '10-member-monthly-report'); await shot(pg, '11-member-monthly-report-whole', true);
await tab(pg, 'vision'); await wait(500); t = await pg.evaluate(T);
ok('member: reads the vision', t.includes('Lytmoz 2027') && t.includes('Win 20 paying clients'), t.slice(0, 600));
ok('member: reads objectives with status and who is accountable', t.includes('20 paying clients') && t.includes('On track') && t.includes('Ama Boateng') && t.includes('Late') && t.includes('Nobody accountable yet'), t);
ok('member: nothing to edit on Vision & objectives', await pg.evaluate(() => !document.querySelector('#bd-root input, #bd-root textarea, #bd-root form')));
await shot(pg, '12-member-vision-objectives', true);
ok('member: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= the Board Secretary =================
({ pg, errs } = await open('secretary'));
await tap(pg, '.hq-nav .nav-i.bd-staff'); await wait(800); t = await pg.evaluate(T);
ok('secretary: told they keep the record and do not vote', t.includes('You keep the board\u2019s record; you do not vote.'), t.slice(0, 300));
await tab(pg, 'votes');
ok('secretary: no vote, propose or close buttons', await pg.evaluate(() => !document.querySelector('[data-bd-vote], [data-bd-new], [data-bd-close]')));
await shot(pg, '13-secretary-votes');
ok('secretary: no page errors', !errs.length, errs.join(' | '));
await pg.close();

// ================= ordinary staff =================
({ pg, errs } = await open('plain'));
ok('plain staff: no Board room in the menu', await pg.evaluate(() => { var x = document.querySelector('.hq-nav .nav-i.bd-staff'); return !x || x.hidden || getComputedStyle(x).display === 'none'; }));
ok('plain staff: no page errors', !errs.length, errs.join(' | '));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
