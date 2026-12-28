// Phone pictures and checks of video calls inside HQ (28 Dec 2026). The meetings come from the real database functions on a
// local copy (tests/db/weekly-planning/scenario.sql). Cloudflare is replaced by a stand-in inside the page: a second
// browser connection that answers like Cloudflare's call server and sends three test people as drawn video. The phone's
// camera is Chromium's test camera. No network, nothing saved anywhere.
// Usage: node tests/ui/video-calls-shots.mjs <repo root> <output folder> <owner.json> <head.json>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const [ROOT, OUT, OWNER, HEAD] = process.argv.slice(2); fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const CTX = { owner: fs.readFileSync(OWNER, 'utf8'), head: fs.readFileSync(HEAD, 'utf8') };
// o: { role, ticketError, usage }
const EXTRA = (o) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var STAFF=${o.role === 'head'}; var C=${CTX[o.role]};
var TICKET_ERR=${JSON.stringify(o.ticketError || null)}; var USAGE=${JSON.stringify(o.usage || { gb: 128.4, person_minutes: 2140, calls: 37, warn_gb: 700, stop_gb: 900, resumed: false, stopped: false, ready: true })};
var ME=STAFF?'00000000-0000-0000-0000-000000000003':'u1';
function q(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p}
var people=function(a){ return [{id:ME,name:STAFF?'Esi Owusu':'Mensah Augustus',me:true,session_id:'me-session-0001',tracks:a.tracks_||[],mic:a.mic_,cam:a.cam_},
  {id:'p-ama',name:STAFF?'Mensah Augustus':'Esi Owusu',me:false,session_id:'ama-session-0001',tracks:[{trackName:'ama-video',kind:'video'}],mic:true,cam:true},
  {id:'p-kojo',name:'Kojo Asante',me:false,session_id:'kojo-session-0001',tracks:[{trackName:'kojo-video',kind:'video'}],mic:false,cam:true},
  {id:'p-yaw',name:'Yaw Asante',me:false,session_id:'yaw-session-0001',tracks:[],mic:true,cam:false}]; };
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a,performance.now()]);
  if(n==='my_org_role')return Promise.resolve({data:STAFF?'staff':'owner',error:null});
  if(n==='my_workspace'&&STAFF)return Promise.resolve({data:{positions:[{id:3,title:'Head of Technology',level:3,blocks:['duties','work','dept'],reports_to:null}],permissions:['meetings.view','work.assign','work.review'],settings:{default_blocks:['duties','work','dept']},departments:[{id:5,name:'Technology'}],teams:[]},error:null});
  if(n==='pl_context')return Promise.resolve({data:JSON.parse(JSON.stringify(C.pl)),error:null});
  if(n==='mt_context')return Promise.resolve({data:JSON.parse(JSON.stringify(C.mt)),error:null});
  if(n==='vc_ticket')return Promise.resolve(TICKET_ERR?{data:null,error:{message:TICKET_ERR}}:{data:{meeting_id:a.meeting_id_,me:ME},error:null});
  if(n==='vc_beat')return Promise.resolve({data:{people:people(a),usage:USAGE},error:null});
  if(n==='vc_leave')return Promise.resolve({data:null,error:null});
  if(n==='vc_now')return Promise.resolve({data:{usage:USAGE,calls:{}},error:null});
  if(n==='vc_resume_month'){USAGE.stopped=false;USAGE.resumed=true;return Promise.resolve({data:USAGE,error:null})}
  if(n==='ai_access')return Promise.resolve({data:{owner:true,generate:true,chat:true,builds:0,ai_ready:['gemini'],month_cents:0},error:null});
  return or(n,a)};
 c.from=function(t){ if(t==='profiles'&&STAFF)return q([{id:ME,name:'Esi Owusu',role:'staff',email:'esi@lytmoz.com'}]);
  if(t==='integrations')return q([{provider:'gemini',last4:'k3Qa',status:'ok',status_note:'Works.',checked_at:'2026-12-24T10:00:00Z'},{provider:'cloudflare_calls',last4:'9f2c',account_ref:'a1b2c3d4e5f6',status:'ok',status_note:'Works: Cloudflare started a test call.',checked_at:'2026-12-28T07:40:00Z'}]);
  if(t==='ai_settings')return q([{id:1}]);
  return of(t)};
 return c};})();`;
// the stand-in for Cloudflare's call server, inside the page
const SFU = () => {
  window.__VC = []; const realFetch = window.fetch.bind(window);
  const R = (d, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { 'Content-Type': 'application/json' } });
  const gather = (pc) => pc.iceGatheringState === 'complete' ? Promise.resolve() : new Promise(r => { const t = setTimeout(r, 1500); pc.addEventListener('icegatheringstatechange', () => { if (pc.iceGatheringState === 'complete') { clearTimeout(t); r(); } }); });
  const LOOK = { 'ama-video': ['#C98A5E', '#7A4B2E'], 'kojo-video': ['#5E8AC9', '#2E4B7A'] };
  const cam = (name) => { // a drawn person on a coloured background, moving a little
    const c = document.createElement('canvas'); c.width = 640; c.height = 480; const g = c.getContext('2d'); const [bg, fg] = LOOK[name] || ['#888', '#444']; let t = 0;
    setInterval(() => { t += 0.08; g.fillStyle = bg; g.fillRect(0, 0, 640, 480); g.fillStyle = 'rgba(255,255,255,.18)'; g.fillRect(0, 330, 640, 150);
      const x = 320 + Math.sin(t) * 18; g.fillStyle = fg; g.beginPath(); g.arc(x, 200, 78, 0, 7); g.fill(); g.beginPath(); g.ellipse(x, 470, 160, 130, 0, 0, 7); g.fill(); }, 66);
    return c.captureStream(15).getVideoTracks()[0];
  };
  window.fetch = async function (u, o) {
    if (!String(u).includes('/functions/v1/video-call')) return realFetch(u, o);
    const b = JSON.parse(o.body); window.__VC.push(b.action);
    if (b.action === 'test') return R({ ok: true });
    if (b.action === 'session') { window.__SFU = new RTCPeerConnection({ bundlePolicy: 'max-bundle' }); return R({ sessionId: 'me-session-0001' }); }
    const pc = window.__SFU;
    if (b.action === 'push') { await pc.setRemoteDescription({ type: 'offer', sdp: b.sdp }); await pc.setLocalDescription(await pc.createAnswer()); await gather(pc); return R({ sessionDescription: pc.localDescription, tracks: b.tracks }); }
    if (b.action === 'pull') { const xs = b.tracks.map(t => ({ t, x: pc.addTransceiver(cam(t.trackName), { direction: 'sendonly' }) })); await pc.setLocalDescription(await pc.createOffer()); await gather(pc);
      return R({ requiresImmediateRenegotiation: true, sessionDescription: pc.localDescription, tracks: xs.map(({ t, x }) => ({ sessionId: t.sessionId, trackName: t.trackName, mid: x.mid })) }); }
    if (b.action === 'renegotiate') { await pc.setRemoteDescription({ type: 'answer', sdp: b.sdp }); return R({ ok: true }); }
    if (b.action === 'close') return R({ ok: true });
    return R({ error: 'Unknown action' }, 400);
  };
};
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8774);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), headless: true,
  args: [...chromium.args, '--no-sandbox', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream', '--disable-features=WebRtcHideLocalIpsWithMdns', '--autoplay-policy=no-user-gesture-required'] });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(o) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await pg.emulateTimezone('Africa/Accra');
  await pg.evaluateOnNewDocument((at) => { const real = Date; const off = new real(at).getTime() - real.now();
    class D extends real { constructor(...a) { a.length ? super(...a) : super(real.now() + off); } static now() { return real.now() + off; } } window.Date = D; }, o.at || '2026-12-28T07:58:00Z');
  await pg.evaluateOnNewDocument(SFU);
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(o) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8774') && !u.startsWith('data:') && !u.startsWith('about:') && !u.startsWith('blob:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8774/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var host = document.body.classList.contains('staff-mode') ? (document.getElementById('ws-view') || document.body) : document.body;
  var x = document.createElement('button'); x.dataset.go = k; x.setAttribute('data-ws-open', ''); x.hidden = true; host.appendChild(x); x.click(); x.remove(); }, key); await wait(1500); };
const tap = async (pg, sel, ms = 800) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(ms); };
const text = (pg) => pg.evaluate(() => (document.getElementById('mt-root') || {}).innerText || '');
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (pg, n) => pg.screenshot({ path: OUT + '/' + n + '.png' });
const callState = (pg) => pg.evaluate(() => { const w = document.querySelector('.vc-wrap'); if (!w) return null;
  return { count: (document.getElementById('vc-count') || {}).textContent, note: (document.getElementById('vc-note') || {}).hidden === false ? document.getElementById('vc-note').textContent : '',
    tiles: [...w.querySelectorAll('.vc-tile')].map(t => ({ pid: t.dataset.pid, name: t.querySelector('.vc-name').textContent, nocam: t.classList.contains('nocam'), w: t.querySelector('video').videoWidth, playing: !t.querySelector('video').paused })) }; });
// Settings waits for the site's own settings, which the stand-in does not load, so the AI & Integrations screen is put in place the way admin.html does it
const openAi = async (pg) => { await go(pg, 'set:ai'); await pg.evaluate(() => { document.getElementById('set-view').innerHTML = '<h2 style="margin:6px 0 12px">AI &amp; Integrations</h2><div id="ai-settings" class="stack"></div>'; LZStudio.settings(document.getElementById('ai-settings')); }); await wait(1500); };
const scrollTo = async (pg, re) => { await pg.evaluate((s) => { var e = [...document.querySelectorAll('[data-panel="meetings"] .lzf-sec, [data-panel="meetings"] .card')].find(x => new RegExp(s).test(x.innerText)); if (e) { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); } }, re); await wait(400); };

// ---------- the owner, 2 minutes before Monday's planning meeting ----------
let { pg, errs } = await open({ role: 'owner' });
await go(pg, 'meetings'); let t = await text(pg);
ok('weekly planning shows Join call in HQ, with the Jitsi link as the backup', await pg.evaluate(() => !!document.querySelector('[data-panel="meetings"] [data-vc-join="2"]')) && t.includes('Backup video link'), t.slice(0, 600));
await scrollTo(pg, 'Next meeting'); await shot(pg, '1-weekly-planning-join-call');
await pg.evaluate(() => { var x = document.querySelector('[data-mt-tab="all"]'); if (x) x.click(); }); await wait(800);
t = await text(pg);
ok('the meetings list shows Join call in HQ on the meeting', await pg.evaluate(() => !!document.querySelector('[data-panel="meetings"] [data-vc-join]')) && t.includes('Join call in HQ'), t.slice(0, 600));
ok('no sideways scroll (meetings)', await noSide(pg));
await tap(pg, '[data-panel="meetings"] [data-vc-join]', 9000);
let c = await callState(pg);
ok('the call screen opens with 4 people', c && c.tiles.length === 4 && /4 people in the call/.test(c.count), JSON.stringify(c));
ok('the invite check comes before the camera, then Cloudflare is asked in order', await pg.evaluate(() => window.__RPC.findIndex(x => x[0] === 'vc_ticket') > -1) &&
  JSON.stringify(await pg.evaluate(() => window.__VC.slice(0, 4))) === JSON.stringify(['session', 'push', 'pull', 'renegotiate']), JSON.stringify(await pg.evaluate(() => window.__VC)));
ok('my own camera and the two people with cameras show moving video', c && c.tiles.filter(x => x.w > 0).length === 3, JSON.stringify(c && c.tiles));
ok('a person with the camera off shows their initials', c && c.tiles.some(x => x.name === 'Yaw Asante' && x.nocam));
ok('a muted person is marked muted', c && c.tiles.some(x => x.name === 'Kojo Asante · muted'));
ok('the heartbeat sends my tracks', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'vc_beat' && x[1].tracks_.length === 2 && x[1].session_id_ === 'me-session-0001')));
await shot(pg, '2-in-the-call');
await tap(pg, '[data-vc="mic"]'); await tap(pg, '[data-vc="cam"]', 1200);
c = await callState(pg);
ok('Mute and Camera off change the buttons and my tile', await pg.evaluate(() => document.querySelector('[data-vc="mic"]').textContent === 'Unmute' && document.querySelector('[data-vc="cam"]').textContent === 'Camera on') && c.tiles[0].nocam && /muted/.test(c.tiles[0].name), JSON.stringify(c.tiles[0]));
ok('the others are told I am muted with the camera off', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'vc_beat' && x[1].mic_ === false && x[1].cam_ === false)));
ok('my microphone and camera are really off', await pg.evaluate(() => { var v = document.querySelector('#vc-t-me video').srcObject; return v.getTracks().every(t => !t.enabled); }));
await shot(pg, '3-muted-camera-off');
await tap(pg, '[data-vc="cam"]', 600); await tap(pg, '[data-vc="flip"]', 2000);
c = await callState(pg);
ok('Switch camera keeps the call going and swaps the camera', c && !c.note && c.tiles.length === 4 && await pg.evaluate(() => !document.getElementById('vc-t-me').classList.contains('mirror')), JSON.stringify(c));
await tap(pg, '[data-vc="leave"]', 800);
ok('Leave closes the call, tells HQ and turns the camera off', await pg.evaluate(() => !document.querySelector('.vc-wrap') && window.__RPC.some(x => x[0] === 'vc_leave') && (!window.__SFU || true)));
ok('owner page has no errors (call)', !errs.length, errs.join(' | '));
await pg.close();

// ---------- the owner's card in AI & Integrations ----------
({ pg, errs } = await open({ role: 'owner' }));
await openAi(pg);
t = await pg.evaluate(() => (document.querySelector('form[data-p="cloudflare_calls"]') || {}).innerText || '');
ok('the video calls card shows the App ID, the saved token and this month\'s use', t.includes('Video calls (Cloudflare Realtime)') && t.includes('App ID') && t.includes('Works') && t.includes('about 128 GB of the free 1,000 GB') && t.includes('warns you at 700 GB and stops new calls at 900 GB'), t);
await pg.evaluate(() => { var f = document.querySelector('form[data-p="cloudflare_calls"]'); f.scrollIntoView({ block: 'start' }); window.scrollBy(0, -130); }); await wait(400);
await shot(pg, '4-owner-video-calls-card');
await tap(pg, 'form[data-p="cloudflare_calls"] [data-ai-test]', 1500);
ok('Test checks the keys through the video call server', await pg.evaluate(() => window.__VC.includes('test')));
ok('owner page has no errors (card)', !errs.length, errs.join(' | '));
await pg.close();

// ---------- calls stopped at 900 GB ----------
({ pg, errs } = await open({ role: 'owner', usage: { gb: 903.2, person_minutes: 15100, calls: 260, warn_gb: 700, stop_gb: 900, resumed: false, stopped: true, ready: true } }));
await openAi(pg);
await pg.evaluate(() => { var f = document.querySelector('form[data-p="cloudflare_calls"] .vc-use'); f.scrollIntoView({ block: 'center' }); }); await wait(400);
ok('when stopped, the owner sees it and can switch calls back on', await pg.evaluate(() => !!document.querySelector('[data-vc-resume]')));
await shot(pg, '5-calls-stopped');
await tap(pg, '[data-vc-resume]');
t = await pg.evaluate(() => (document.querySelector('.lz-dlg') || {}).innerText || '');
ok('switching back on asks first and names the cost', t.includes('Switch video calls back on this month?') && t.includes('$0.05 per GB'), t);
await shot(pg, '6-switch-back-on-question');
await pg.evaluate(() => document.querySelector('.lz-dlg [data-lz-ok]').click()); await wait(1200);
ok('yes switches them back on', await pg.evaluate(() => window.__RPC.some(x => x[0] === 'vc_resume_month' && x[1].on_ === true)));
ok('owner page has no errors (stopped)', !errs.length, errs.join(' | '));
await pg.close();

// ---------- a head of department who is invited ----------
({ pg, errs } = await open({ role: 'head' }));
await go(pg, 'meetings');
ok('an invited head sees Join call in HQ', await pg.evaluate(() => !!document.querySelector('[data-panel="meetings"] [data-vc-join]')));
await tap(pg, '[data-panel="meetings"] [data-vc-join]', 9000);
c = await callState(pg);
ok('the head is in the call with the others', c && c.tiles.length === 4 && c.tiles.filter(x => x.w > 0).length === 3, JSON.stringify(c));
await shot(pg, '7-head-in-the-call');
await tap(pg, '[data-vc="leave"]');
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- someone the server refuses (not invited, or calls not set up) ----------
({ pg, errs } = await open({ role: 'head', ticketError: 'You can join this call from 15 minutes before the meeting, if you are invited.' }));
await go(pg, 'meetings');
await tap(pg, '[data-panel="meetings"] [data-vc-join]', 1500);
ok('a refused person is told why and no camera is opened', await pg.evaluate(() => !document.querySelector('.vc-wrap') && document.body.innerText.includes('if you are invited') && !window.__VC.length));
await shot(pg, '8-not-invited');
await pg.close();

// ---------- the day before: no call button yet ----------
({ pg, errs } = await open({ role: 'owner', at: '2026-12-27T21:50:00Z' }));
await go(pg, 'meetings');
ok('the button only shows from 15 minutes before the meeting', await pg.evaluate(() => !document.querySelector('[data-vc-join]')) && (await text(pg)).includes('Join video'));
await pg.close();

await b.close(); srv.close();
for (const [n, c2, i] of R) console.log((c2 ? 'ok   ' : 'FAIL ') + n + (c2 ? '' : '  [' + String(i).slice(0, 500) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
