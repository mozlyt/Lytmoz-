// Phone pictures and checks of the Owner's desk (App 01), with stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/owner-desk-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
// The desk's three database calls, played by a small stand-in that keeps ticks and the note in the page.
const EXTRA = (asOf, empty) => `(function(){var oc=window.supabase.createClient; window.__RPC=[];
var E=${empty ? 'true' : 'false'};
var desk={day:'2026-12-27',as_of:'${asOf}',morning:'2026-12-27T00:00:00+00:00',ticks:[],note:'',
 last_note:E?null:{day:'2026-12-26',note:'Call the Kumasi franchise about their stock order'},
 approvals:E?0:2,bell:E?{unread:0,urgent:0}:{unread:5,urgent:1},
 sales:E?{open:0,overdue:0}:{open:3,overdue:1},bookings:E?{open:0,overdue:0}:{open:1,overdue:1},
 chats:E?{open:0,overdue:0}:{open:1,overdue:0},franchise:E?{open:0,overdue:0}:{open:2,overdue:0},
 mail:E?{open:0,open_nobody:0,unread:0,handed:0}:{open:4,open_nobody:2,unread:3,handed:1},
 evening:E?{since_morning:0,unread:0}:{since_morning:7,unread:3}};
window.__DESK=desk;
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='mail_context')return Promise.resolve({data:{can:{read:true,owner:true,member:true},ready:true,domain:'lytmoz.com',domains:[{domain:'lytmoz.com',main:true}],aliases:[],counts:{}},error:null});
  if(n==='owner_desk')return Promise.resolve({data:JSON.parse(JSON.stringify(desk)),error:null});
  if(n==='owner_desk_tick'){if(a.on_){if(desk.ticks.indexOf(a.step_)<0)desk.ticks.push(a.step_)}else desk.ticks=desk.ticks.filter(function(k){return k!==a.step_});return Promise.resolve({data:desk.ticks.slice().sort(),error:null})}
  if(n==='owner_desk_note'){desk.note=String(a.note_||'').trim();return Promise.resolve({data:desk.note,error:null})}
  return or(n,a)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8769);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(asOf, empty) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
  const ai = [];
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(asOf, empty) });
    if (/functions\/v1\/ai-build/.test(u)) { ai.push(rq.postData()); return rq.respond({ status: 503, contentType: 'application/json', body: '{"error":"(test copy: no AI is called)"}' }); }
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8769') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8769/admin.html', { waitUntil: 'domcontentloaded' }); await wait(2500);
  return { pg, errs, ai };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const T = () => (document.getElementById('owner-view') || {}).innerText || '';
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);

// ---- morning, with work waiting ----
let { pg, errs, ai } = await open('2026-12-27T08:05:00+00:00', false);
await go(pg, 'owner'); let t = await pg.evaluate(T);
ok('Owner app opens on the desk', await pg.evaluate(() => { var x = document.querySelector('#owner-tabs [aria-current="page"]'); return x && /Owner\u2019s desk/.test(x.textContent) && x === document.querySelector('#owner-tabs .own-tab'); }));
ok('day and progress', /Sunday/.test(t) && /27/.test(t), t.slice(0, 200));
ok('0 of 7 steps', t.includes('0 of 7 steps done today'), t.slice(0, 300));
ok('yesterday\'s note on top', t.includes('Your note for today') && t.includes('Call the Kumasi franchise'), t.slice(0, 400));
ok('morning comes first before 5 PM', t.indexOf('Morning') < t.indexOf('Evening'));
ok('bell and approvals counts', t.includes('2 requests wait for your yes') && t.includes('5 unread alerts, 1 high priority'), t);
ok('sales counts', t.includes('3 orders waiting, 1 overdue') && t.includes('overdue 4 hours'), t);
ok('appointments counts', t.includes('1 booking waiting, 1 overdue') && t.includes('overdue 1 hour'), t);
ok('inbox counts', t.includes('4 open emails, 2 not taken') && t.includes('1 live chat waits') && t.includes('The AI handed 1 chat to a person'), t);
ok('franchise counts', t.includes('2 franchise requests waiting'), t);
ok('evening counts', t.includes('7 alerts today, 3 unread'), t);
ok('Ask AI button', t.includes('Ask AI: What needs me today?'));
ok('no sideways scroll', await noSide(pg));
ok('buttons are outlined, not filled', await pg.evaluate(() => [...document.querySelectorAll('.od-go,.od-ask')].every(x => { var s = getComputedStyle(x); return s.backgroundColor === 'rgba(0, 0, 0, 0)' && s.boxShadow !== 'none'; })));
await pg.screenshot({ path: OUT + '/1-desk-morning.png' });
await pg.screenshot({ path: OUT + '/2-desk-whole-page.png', fullPage: true });

await tap(pg, '[data-od-tick="bell"]'); await tap(pg, '[data-od-tick="sales"]'); t = await pg.evaluate(T);
ok('ticks saved and shown', t.includes('2 of 7 steps done today') && await pg.evaluate(() => document.querySelector('[data-od-tick="bell"]').getAttribute('aria-pressed') === 'true'), t.slice(0, 300));
ok('tick calls the database', await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'owner_desk_tick').length === 2));
await pg.evaluate(() => document.querySelector('[data-od-step="bookings"]').scrollIntoView({ block: 'center' })); await wait(300);
await pg.screenshot({ path: OUT + '/3-two-steps-ticked.png' });
await tap(pg, '[data-od-tick="sales"]'); t = await pg.evaluate(T);
ok('untick works', t.includes('1 of 7 steps done today'));

// each button opens the right app
for (const [sel, panel, name] of [['[data-od-step="sales"] [data-go="sl"]', 'sl', 'Sales'], ['[data-od-step="bookings"] [data-go="ap"]', 'ap', 'Appointments'], ['[data-od-step="inbox"] [data-go="mail:inbox"]', 'mail', 'Email & Inbox'], ['[data-od-step="franchise"] [data-go="partners:franchises"]', 'partners', 'Partners'], ['[data-od-step="bell"] [data-go="notifications"]', 'notifications', 'Notifications'], ['[data-od-step="bell"] [data-go="owner:approvals"]', 'owner', 'Approvals']]) {
  await go(pg, 'owner'); await tap(pg, sel); await wait(600);
  ok('tap opens ' + name, await pg.evaluate((p) => { var s = document.querySelector('[data-panel="' + p + '"]'); return s && !s.hidden; }, panel));
}
ok('Approvals tab after its button', await pg.evaluate(() => /Approvals/.test((document.querySelector('#owner-tabs [aria-current="page"]') || {}).textContent || '')));

// evening note
await go(pg, 'owner'); await pg.evaluate(() => { document.getElementById('od-note-t').value = 'Post the Christmas offer on Instagram'; }); await tap(pg, '#od-note button[type=submit]'); t = await pg.evaluate(T);
ok('note saved and step ticked', t.includes('It shows here tomorrow morning') && await pg.evaluate(() => window.__DESK.note === 'Post the Christmas offer on Instagram' && window.__DESK.ticks.indexOf('tomorrow') >= 0), t.slice(-500));
await pg.evaluate(() => document.getElementById('od-evening').scrollIntoView({ block: 'start' })); await wait(300);
await pg.screenshot({ path: OUT + '/4-evening-note.png' });

// Ask AI
await tap(pg, '[data-od-ask]'); await wait(900);
ok('Ask AI opens and asks "What needs me today?"', await pg.evaluate(() => { var p = document.getElementById('ai-panel'); return p && !p.hidden && /What needs me today\?/.test(p.innerText); }) && ai.some(x => /What needs me today\?/.test(x)));
await pg.evaluate(() => { document.getElementById('ai-new') && null; }); await pg.screenshot({ path: OUT + '/5-ask-ai-question-sent.png' });
await pg.evaluate(() => { localStorage.clear(); }); await pg.reload({ waitUntil: 'domcontentloaded' }); await wait(2500);
await pg.evaluate(() => document.getElementById('ai-fab').click()); await wait(700);
ok('owner sees the "What needs me today?" suggestion first', await pg.evaluate(() => { var x = document.querySelector('.ai-empty [data-ai-q]'); return x && x.dataset.aiQ === 'What needs me today?'; }));
await pg.screenshot({ path: OUT + '/6-ask-ai-suggestion.png' });
await pg.evaluate(() => document.getElementById('ai-close').click()); await wait(300);

// menu
await pg.evaluate(() => { var s = document.getElementById('side-open'); if (s) s.click(); var d = document.querySelector('[data-dm-dept="exec"]'); if (d && d.getAttribute('aria-expanded') !== 'true') d.click(); }); await wait(600);
ok('menu shows Owner\u2019s desk under Owner / Founder', await pg.evaluate(() => [...document.querySelectorAll('#dm-exec [data-go="owner:desk"]')].some(x => /Owner\u2019s desk/.test(x.textContent))));
await pg.screenshot({ path: OUT + '/7-menu.png' });
ok('no page errors (morning)', !errs.length, errs.join(' | '));
await pg.close();

// ---- evening, all clear ----
({ pg, errs } = await open('2026-12-27T19:10:00+00:00', true));
await go(pg, 'owner:desk'); t = await pg.evaluate(T);
ok('evening comes first after 5 PM', t.indexOf('Evening') < t.indexOf('Morning'), t.slice(0, 300));
ok('all clear lines', ['Nothing waits for your yes', 'No unread alerts', 'No orders waiting', 'No bookings waiting', 'No open emails', 'No live chats waiting', 'No franchise requests waiting', 'No alerts today'].every(x => t.includes(x)), t);
ok('no note banner when none', !t.includes('Your note for today'));
await pg.screenshot({ path: OUT + '/8-evening-all-clear.png' });
ok('no page errors (evening)', !errs.length, errs.join(' | '));
await pg.close();

for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 600)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
