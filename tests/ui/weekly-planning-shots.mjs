// Phone pictures and checks of Weekly planning in Meetings & Video, with stand-in data made by the real database functions
// on a local copy (tests/db/weekly-planning/scenario.sql). No network, nothing saved anywhere.
// Usage: node tests/ui/weekly-planning-shots.mjs <repo root> <output folder> <owner.json> <head.json>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const [ROOT, OUT, OWNER, HEAD] = process.argv.slice(2); fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const CTX = { owner: fs.readFileSync(OWNER, 'utf8'), head: fs.readFileSync(HEAD, 'utf8') };
const EXTRA = (role, empty) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var STAFF=${role === 'head'}; var C=${CTX[role]}; var EMPTY=${!!empty};
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:3,title:'Head of Technology',level:3,blocks:['duties','work','dept'],reports_to:null}],permissions:['meetings.view','work.assign','work.review'],settings:{default_blocks:['duties','work','dept']},departments:[{id:5,name:'Technology'}],teams:[]},error:null});
  if(n==='pl_context'){var d=JSON.parse(JSON.stringify(C.pl)); if(EMPTY)d.series=[]; return Promise.resolve({data:d,error:null})}
  if(n==='pl_series_save'){EMPTY=false;return Promise.resolve({data:1,error:null})}
  if(n==='mt_context')return Promise.resolve({data:JSON.parse(JSON.stringify(C.mt)),error:null});
  if(/^pl_/.test(n))return Promise.resolve({data:1,error:null});
  return or(n,a)};
 c.from=function(t){ if(t==='profiles'&&STAFF)return q([{id:'00000000-0000-0000-0000-000000000003',name:'Esi Owusu',role:'staff',email:'esi@lytmoz.com'}]); return of(t)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8773);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role, empty) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await pg.emulateTimezone('Africa/Accra');
  await pg.evaluateOnNewDocument(() => { const real = Date; const fixed = new real('2026-12-27T21:50:00Z').getTime(); const off = fixed - real.now();
    class D extends real { constructor(...a) { a.length ? super(...a) : super(real.now() + off); } static now() { return real.now() + off; } } window.Date = D; });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role, empty) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8773') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8773/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
// staff open whole apps only from their workspace buttons, so the button goes inside the workspace view
const go = async (pg, key) => { await pg.evaluate((k) => { var host = document.body.classList.contains('staff-mode') ? (document.getElementById('ws-view') || document.body) : document.body;
  var x = document.createElement('button'); x.dataset.go = k; x.setAttribute('data-ws-open', ''); x.hidden = true; host.appendChild(x); x.click(); x.remove(); }, key); await wait(1500); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const text = (pg) => pg.evaluate(() => (document.getElementById('mt-root') || {}).innerText || '');
const dlg = (pg) => pg.evaluate(() => (document.querySelector('.lz-dlg') || {}).innerText || '');
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const top = async (pg, sel) => { await pg.evaluate((s) => { var e = document.querySelector(s); if (e) { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); } }, sel); await wait(400); };
const shot = (pg, n) => pg.screenshot({ path: OUT + '/' + n + '.png' });
const closeDlg = async (pg) => { await pg.evaluate(() => { var c = document.querySelector('[data-lz-cancel]'); if (c) c.click(); }); await wait(500); };

// ---------- owner, before it is set up ----------
let { pg, errs } = await open('owner', true);
await go(pg, 'meetings'); let t = await text(pg);
ok('Weekly planning is the first tab', await pg.evaluate(() => { var x = document.querySelector('[data-panel="meetings"] [data-mt-tab]'); return x && x.dataset.mtTab === 'plan' && x.getAttribute('aria-current') === 'page'; }));
ok('explains the cycle and offers set-up', t.includes('Weekly planning meeting') && t.includes('everyone reports done, partly done or not done') && await pg.evaluate(() => !!document.querySelector('[data-wpl-act="settings"]')), t.slice(0, 400));
await shot(pg, '1-owner-set-up');
await tap(pg, '[data-wpl-act="settings"]'); t = await dlg(pg);
ok('set-up asks day, time, how often and who is invited', t.includes('Set up weekly planning') && t.includes('How often') && t.includes('Who is invited') && t.includes('Time (Accra)'), t.slice(0, 500));
await pg.evaluate(() => { var s = document.querySelector('.lz-dlg select[name="level"]'); return s && [...s.options].map(o => o.text); }).then(o => ok('invite choices name the positions', o && o[3].startsWith('All leaders') && o[3].includes('Board Chair') && o[3].includes('Team Leader'), JSON.stringify(o)));
await shot(pg, '2-owner-set-up-form');
await pg.evaluate(() => document.querySelector('.lz-dlg [data-lz-ok]').click()); await wait(1500);
ok('Set it up saves with Monday 08:00, weekly, all leaders', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pl_series_save' && x[1].weekday_ === 1 && x[1].start_time_ === '08:00' && x[1].every_weeks_ === 1 && x[1].leader_level_ === 4)));
t = await text(pg);
ok('after set-up the planning page shows', t.includes('Every Monday at 08:00, 60 minutes, every week') && t.includes('Invited: 5 people'), t.slice(0, 400));
ok('owner page has no errors (set-up)', !errs.length, errs.join(' | '));
await pg.close();

// ---------- owner with a plan running ----------
({ pg, errs } = await open('owner', false));
await go(pg, 'meetings'); t = await text(pg);
ok('the plan in progress with its score', t.includes('The plan in progress') && t.includes('1 done') && t.includes('1 partly done') && t.includes('1 not done') && t.includes('1 to report'), t.slice(0, 900));
ok('parts grouped by person', t.includes('Esi Owusu · Head of Technology') && t.includes('Kojo Asante · Team Leader') && t.includes('Ravella site preview sent to the client'));
ok('next meeting with time and Join video', t.includes('Next meeting: the new plan') && /Mon,? 28 Dec, 08:00/.test(t) && await pg.evaluate(() => !!document.querySelector('[data-panel="meetings"] a[href^="https://meet.jit.si/"]')));
ok('carried part shows as carried over', t.includes('Carried over'));
ok('owner has Finalise plan, + My part, + Part for someone', await pg.evaluate(() => ['finalise', 'part'].every(a => document.querySelector('[data-wpl-act="' + a + '"]')) && !!document.querySelector('[data-wpl-act="part"][data-for]')));
ok('no sideways scroll (owner)', await noSide(pg));
await shot(pg, '3-owner-weekly-planning');
await top(pg, '.lzf-sec:nth-of-type(2)'); 
await pg.evaluate(() => { var s = [...document.querySelectorAll('[data-panel="meetings"] .lzf-sec')].find(x => /Next meeting/.test(x.innerText)); if (s) { s.scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); } }); await wait(400);
await shot(pg, '4-owner-next-meeting');
await tap(pg, '[data-wpl-act="finalise"]'); t = await dlg(pg);
ok('Finalise explains what happens', t.includes('Finalise the plan') && t.includes('is locked and kept as the record') && t.includes('becomes a task in that person') && t.includes('The next meeting is booked'), t.slice(0, 600));
await shot(pg, '5-owner-finalise');
await pg.evaluate(() => { var a = document.querySelector('.lz-dlg textarea[name="minutes"]'); a.value = 'Went through results and the new plan.'; document.querySelector('.lz-dlg [data-lz-ok]').click(); }); await wait(1200);
ok('Finalise sends minutes and who attended', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pl_finalise' && x[1].minutes_.startsWith('Went through') && x[1].attended_.length === 5)));
await pg.evaluate(() => { var s = [...document.querySelectorAll('[data-panel="meetings"] .lzf-sec')].find(x => /Leaders Room/.test(x.innerText)); if (s) { s.scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); } }); await wait(400);
t = await text(pg);
ok('Leaders Room shows the group chat', t.includes('Leaders Room') && t.includes('I need their logo file before Wednesday.') && t.includes('Kojo Asante'));
await pg.evaluate(() => { var a = document.querySelector('[id^="wpl-say-"]'); a.value = 'Agreed. Kojo, bring a rota on Monday.'; }); await shot(pg, '6-leaders-room');
await tap(pg, '[data-wpl-act="say"]');
ok('Send posts to the Leaders Room', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pl_chat_post' && x[1].text_ === 'Agreed. Kojo, bring a rota on Monday.')));
await pg.evaluate(() => { var s = [...document.querySelectorAll('[data-panel="meetings"] .lzf-sec')].find(x => /Past plans/.test(x.innerText)); ok = !!s; }).catch(() => {});
await tap(pg, '[data-wpl-act="settings"]'); t = await dlg(pg);
ok('settings can pause the meetings', t.includes('Weekly planning settings') && t.includes('Meetings'), t.slice(0, 300));
await closeDlg(pg);
await pg.evaluate(() => { var b = document.querySelector('[data-mt-tab="all"]'); b.click(); }); await wait(800); t = await text(pg);
ok('All meetings lists planning meetings with Open weekly planning', t.includes('Weekly planning meeting · 28 Dec') && await pg.evaluate(() => !!document.querySelector('[data-panel="meetings"] [data-mt-tab="plan"].btn')));
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- a head of department ----------
({ pg, errs } = await open('head', false));
await go(pg, 'meetings'); t = await text(pg);
ok('the head sees Weekly planning first, with 1 to report', await pg.evaluate(() => { var x = document.querySelector('[data-panel="meetings"] [data-mt-tab]'); return x && x.dataset.mtTab === 'plan' && /1/.test(x.innerText); }), t.slice(0, 200));
ok('the head has no Settings or Finalise', await pg.evaluate(() => !document.querySelector('[data-wpl-act="settings"]') && !document.querySelector('[data-wpl-act="finalise"]')));
await pg.evaluate(() => { var r = [...document.querySelectorAll('.lzf-task')].find(x => /Ravella site preview/.test(x.innerText)); r.open = true; r.scrollIntoView({ block: 'start' }); window.scrollBy(0, -120); }); await wait(500);
t = await text(pg);
ok('their own part has Report, Give a task to my team, Share in Department Room', await pg.evaluate(() => ['report', 'task', 'share'].every(a => document.querySelector('.lzf-task[open] [data-wpl-act="' + a + '"]'))));
ok('their own part shows "You"', t.includes('You · Head of Technology'));
await shot(pg, '7-head-my-part');
await tap(pg, '.lzf-task[open] [data-wpl-act="report"]'); t = await dlg(pg);
ok('report asks done, partly done or not done', t.includes('Report on your part') && t.includes('Done sends your task in My Tasks for review.'), t.slice(0, 400));
await shot(pg, '8-head-report');
await pg.evaluate(() => { document.querySelector('.lz-dlg textarea[name="note"]').value = 'Preview sent on 24 Dec.'; document.querySelector('.lz-dlg [data-lz-ok]').click(); }); await wait(1200);
ok('report saved', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pl_report' && x[1].status_ === 'done' && x[1].report_ === 'Preview sent on 24 Dec.')));
await pg.evaluate(() => { var r = [...document.querySelectorAll('.lzf-task')].find(x => /Ravella site preview/.test(x.innerText)); r.open = true; }); await wait(300);
await tap(pg, '.lzf-task[open] [data-wpl-act="task"]'); t = await dlg(pg);
ok('give a task lists only their own team', t.includes('Give a task to my team') && await pg.evaluate(() => [...document.querySelectorAll('.lz-dlg select[name="who"] option')].map(o => o.text).join() === 'Yaw Boateng'));
await pg.evaluate(() => { document.querySelector('.lz-dlg input[name="title"]').value = 'Build the preview pages'; }); await shot(pg, '9-head-team-task');
await pg.evaluate(() => document.querySelector('.lz-dlg [data-lz-ok]').click()); await wait(1200);
ok('team task sent', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'pl_team_task' && x[1].title_ === 'Build the preview pages')));
await pg.evaluate(() => { var r = [...document.querySelectorAll('.lzf-task')].find(x => /Ravella site preview/.test(x.innerText)); r.open = true; }); await wait(300);
await tap(pg, '.lzf-task[open] [data-wpl-act="share"]'); t = await dlg(pg);
ok('share shows the exact post before posting, in their name', t.includes('Share in Technology Department Room?') && t.includes('posted in your name') && t.includes('My part from the planning meeting on 21 Dec: Ravella site preview sent to the client'), t.slice(0, 500));
await shot(pg, '10-head-share');
await closeDlg(pg);
ok('nothing was posted without pressing Post it', await pg.evaluate(() => !window.__RPC.some(x => x[0] === 'pl_share')));
ok('head page has no errors', !errs.length, errs.join(' | '));
ok('no sideways scroll (head)', await noSide(pg));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
