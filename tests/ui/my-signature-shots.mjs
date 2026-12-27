// Saved signatures ("My signature", 27 Dec 2026): phone checks and pictures with stand-in people (no network, nothing saved).
// Needs puppeteer-core and @sparticuz/chromium. Usage: node tests/ui/my-signature-shots.mjs <repo> <out-folder>
// The "photo" is made here: a scribbled signature in blue pen on off-white paper, with uneven light, a shadow, specks,
// a dark table edge along one side and a slight tilt, saved as a JPEG, so the clean-up is tested on a messy picture.
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = path.resolve(process.argv[2]), OUT = path.resolve(process.argv[3]); fs.mkdirSync(OUT, { recursive: true });
const rd = (f) => fs.readFileSync(path.join(ROOT, 'tests/ui', f), 'utf8');
// The owner's settings screens first read the website settings; this test stands in an empty set.
const SITE = "(function(){var o=window.supabase.createClient;window.supabase.createClient=function(){var c=o.apply(this,arguments),of=c.from.bind(c);c.from=function(t){if(t!=='site_settings'&&t!=='site_versions')return of(t);var data=t==='site_settings'?{id:1,draft:null,published:{}}:[];var q={select:function(){return q},eq:function(){return q},order:function(){return q},limit:function(){return q},single:function(){return q},then:function(a,b){return Promise.resolve({data:data,error:null}).then(a,b)}};return q;};return c;};})();";
const ADMIN = rd('owner-stub.js') + '\n' + rd('gs-stub.js') + '\n' + rd('documents-stub.js'), PORTAL = rd('client-stub.js') + '\n' + rd('documents-stub.js');
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8769);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const wait = (ms) => new Promise(r => setTimeout(r, ms));
const R = []; const ok = (n, c, i = '') => { R.push([n, !!c]); console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : ' :: ' + String(i).slice(0, 300))); };
const phone = { width: 412, height: 915, deviceScaleFactor: 2, isMobile: true, hasTouch: true };

// ---- the test photo
const PHOTO = path.join(OUT, '..', 'signature-photo-test.jpg');
{ const pg = await b.newPage(); await pg.setViewport({ width: 400, height: 300 });
  const data = await pg.evaluate(() => { const c = document.createElement('canvas'); c.width = 1600; c.height = 1200; const x = c.getContext('2d');
    const g = x.createLinearGradient(0, 0, 1600, 1200); g.addColorStop(0, '#F3EFE6'); g.addColorStop(1, '#B9B2A6'); x.fillStyle = g; x.fillRect(0, 0, 1600, 1200);
    x.fillStyle = 'rgba(40,30,20,.18)'; x.beginPath(); x.ellipse(1250, 950, 420, 260, 0.3, 0, 7); x.fill();          // a hand's shadow
    x.fillStyle = '#3B2A1E'; x.fillRect(0, 1080, 1600, 120);                                                     // the table below the page
    let s = 7; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 260; i++) { x.fillStyle = 'rgba(60,50,40,' + (0.2 + rnd() * 0.5) + ')'; x.fillRect(rnd() * 1600, rnd() * 1050, 2, 2); } // specks
    x.translate(800, 560); x.rotate(-0.06); x.translate(-800, -560);
    x.strokeStyle = '#1C2C6B'; x.lineCap = 'round'; x.lineJoin = 'round';
    const pen = (w, pts) => { x.lineWidth = w; x.beginPath(); x.moveTo(pts[0], pts[1]); for (let i = 2; i < pts.length; i += 6) x.bezierCurveTo(pts[i], pts[i + 1], pts[i + 2], pts[i + 3], pts[i + 4], pts[i + 5]); x.stroke(); };
    pen(7, [330, 700, 300, 420, 420, 330, 470, 470, 520, 640, 380, 760, 420, 600, 520, 520, 600, 560, 640, 600, 600, 700, 560, 650]);
    pen(6, [560, 650, 640, 560, 700, 520, 720, 600, 740, 680, 700, 700, 760, 600, 800, 540, 860, 560, 880, 640, 840, 700, 900, 620]);
    pen(6, [900, 620, 960, 520, 1000, 500, 1020, 580, 1040, 660, 1000, 690, 1060, 610, 1120, 540, 1180, 560, 1200, 640, 1160, 690, 1260, 600]);
    pen(5, [280, 780, 600, 740, 900, 760, 1150, 720, 1250, 710, 1300, 700, 1330, 690]);
    x.fillStyle = '#1C2C6B'; x.beginPath(); x.arc(1290, 470, 9, 0, 7); x.fill();
    return c.toDataURL('image/jpeg', 0.82); });
  fs.writeFileSync(PHOTO, Buffer.from(data.split(',')[1], 'base64')); await pg.close(); }

async function open(url, stub, init) {
  const pg = await b.newPage(); await pg.setViewport(phone); const errs = []; pg.on('pageerror', e => errs.push(String(e)));
  pg.on('dialog', d => { errs.push('browser pop-up: ' + d.message()); d.dismiss(); });
  await pg.setBypassServiceWorker(true); await pg.setCacheEnabled(false); await pg.setRequestInterception(true);
  if (init) await pg.evaluateOnNewDocument(init);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js|supabase@|supabase-js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: stub });
    if (/supabase\.co|formsubmit/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8769')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8769/' + url, { waitUntil: 'domcontentloaded' }); await wait(2500);
  return { pg, errs };
}
const GO = (k) => { const x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); };
const card = (pg, root) => pg.evaluate((r) => { const c = document.querySelector(r + ' .sg-mine'); return c ? c.innerText : ''; }, root);
const shotDlg = async (pg, f) => { await pg.screenshot({ path: OUT + '/' + f }); };

// ================================================================ owner, in the Sign app: no saved signature yet
let { pg, errs } = await open('admin.html', ADMIN);
await pg.evaluate(GO, 'sign'); await wait(1500);
let t = await card(pg, '[data-panel="sign"]');
ok('Sign app: the To sign tab shows My signature with Draw it and Use a photo', /My signature/.test(t) && /Draw it/.test(t) && /Use a photo/.test(t), t);
ok('Sign app: it says only the person can use it', /Only you can see and use your saved signature/.test(t), t);
await pg.evaluate(() => document.querySelector('[data-panel="sign"] .sg-mine').scrollIntoView({ block: 'center' })); await wait(300);
await shotDlg(pg, '01-sign-app-my-signature-empty.png');

// photo
await pg.evaluate(() => document.querySelector('[data-panel="sign"] [data-sgc="photo"]').click()); await wait(500);
t = await pg.evaluate(() => (document.querySelector('.sg-mine-dlg') || {}).innerText || '');
ok('Use a photo opens My signature on the photo tab with tips and both buttons', /Take a photo/.test(t) && /Choose a picture/.test(t) && /plain white paper/.test(t) && /photo stays on this phone/.test(t), t);
ok('Take a photo asks for the back camera, Choose a picture does not', await pg.evaluate(() => { let caps = []; const o = HTMLInputElement.prototype.click; HTMLInputElement.prototype.click = function () { caps.push(this.getAttribute('capture')); }; document.querySelector('[data-sgm-cam]').click(); document.querySelector('[data-sgm-pick]').click(); HTMLInputElement.prototype.click = o; document.querySelectorAll('input[type=file]').forEach(i => i.remove()); return caps[0] === 'environment' && caps[1] === null; }));
await shotDlg(pg, '02-photo-tips.png');
await pg.evaluate(() => document.querySelector('.sg-mine-dlg form').requestSubmit()); await wait(200);
ok('Saving before a photo is refused in plain words', /Take or choose a photo/.test(await pg.evaluate(() => document.querySelector('.sg-mine-dlg .lz-dlg-err').textContent)));
let [fc] = await Promise.all([pg.waitForFileChooser(), pg.click('[data-sgm-pick]')]); await fc.accept([PHOTO]); await wait(2500);
const prev = await pg.evaluate(() => { const p = document.querySelector('[data-sgm-preview] path'); return p ? p.getAttribute('d') : ''; });
ok('The photo becomes a drawing: same pattern and limit as a hand-drawn signature', /^M[0-9 .,MLmlz-]+$/.test(prev) && prev.length > 200 && prev.length <= 29000, prev.length);
const bounds = await pg.evaluate(() => { const b = document.querySelector('[data-sgm-preview] path').getBBox(); return [b.x, b.y, b.width, b.height]; });
ok('The signature is cropped and fills the box (table edge, shadow and specks left out)', bounds[2] > 450 && bounds[3] > 100 && bounds[1] > 5 && bounds[1] + bounds[3] < 195, bounds.map(Math.round).join(','));
console.log('path length', prev.length, 'bounds', bounds.map(Math.round));
await pg.evaluate(() => document.querySelector('[data-sgm-preview]').scrollIntoView({ block: 'center' })); await wait(200);
await shotDlg(pg, '03-photo-cleaned-up.png');
// slider
await pg.evaluate(() => { const i = document.querySelector('[data-sgm-ink]'); i.value = 100; i.dispatchEvent(new Event('input')); }); await wait(500);
const bolder = await pg.evaluate(() => document.querySelector('[data-sgm-preview] path').getAttribute('d').length);
await pg.evaluate(() => { const i = document.querySelector('[data-sgm-ink]'); i.value = 50; i.dispatchEvent(new Event('input')); }); await wait(500);
ok('The ink slider changes the drawing', bolder !== prev.length, bolder + ' vs ' + prev.length);
await pg.evaluate(() => document.querySelector('.sg-mine-dlg form').requestSubmit()); await wait(800);
const saved = await pg.evaluate(() => window.__MYSIG);
ok('Save my signature keeps only the drawing, marked as made from a photo', saved && saved.source === 'photo' && saved.signature === prev, JSON.stringify(saved || {}).slice(0, 120));
ok('No photo is uploaded anywhere', await pg.evaluate(() => !(window.__STORE || []).some(x => x[0] === 'upload')));
t = await card(pg, '[data-panel="sign"]');
ok('The card now shows the saved signature, with Draw a new one, Use a photo instead and Remove', /made from a photo/.test(t) && /Draw a new one/.test(t) && /Remove/.test(t), t);
await pg.evaluate(() => document.querySelector('[data-panel="sign"] .sg-mine').scrollIntoView({ block: 'center' })); await wait(300);
await shotDlg(pg, '04-sign-app-my-signature-saved.png');
ok('owner page: no errors', !errs.length, errs.join(' | '));
const OWNER_SIG = saved.signature;
await pg.close();

// ================================================================ owner account screen (same card)
({ pg, errs } = await open('admin.html', ADMIN + '\n' + SITE, 'window.__MYSIG=' + JSON.stringify(saved) + ';'));
await pg.evaluate(() => document.getElementById('me-btn').click()); await wait(400);
await pg.evaluate(() => document.querySelector('.dd-i[data-go="set:account"]').click()); await wait(4000);
t = await pg.evaluate(() => { const c = document.querySelector('#set-view .sg-mine'); return c ? c.innerText : ''; });
ok('Owner: My account shows My signature under name and password', /My signature/.test(t) && /made from a photo/.test(t), t || await pg.evaluate(() => document.body.innerText.slice(0, 300)));
if (t) { await pg.evaluate(() => document.querySelector('#set-view .sg-mine').scrollIntoView({ block: 'center' })); await wait(300); await shotDlg(pg, '05-owner-my-account.png'); }
ok('owner account page: no errors', !errs.length, errs.join(' | '));
await pg.close();

// ================================================================ a director (staff) asked to sign, with a saved signature
const DIRECTOR_SIG = 'M60 140 L90 60 L120 140 L150 70 L180 140 L210 90 L260 120 L320 80 L380 120 L460 90 L540 110';
({ pg, errs } = await open('admin.html', ADMIN, "window.__ROLE='staff';window.__PERMS=[];window.__DCROLE='staff';window.__MYSIG=" + JSON.stringify({ signature: DIRECTOR_SIG, source: 'drawn', updated_at: '2026-12-20T10:00:00Z' }) + ';'));
await pg.evaluate(() => document.querySelector('.ws-b[data-go="sign"]').click()); await wait(1500);
await pg.evaluate(() => { const r = [...document.querySelectorAll('[data-panel="sign"] .lzf-row')].find(x => x.querySelector('summary').textContent.includes('SG-0004')); r.open = true; r.querySelector('[data-sg-act="sign"]').click(); }); await wait(1200);
t = await pg.evaluate(() => document.querySelector('.sg-pad').innerText);
ok('Pad: offers Use my saved signature, with a small preview', /Use my saved signature/.test(t) && await pg.evaluate(() => !!document.querySelector('.sg-use .sg-use-sig path')), t);
ok('Pad: no "keep it" box when one is already saved', await pg.evaluate(() => document.querySelector('[data-sg-keep]').hidden));
await pg.evaluate(() => document.querySelector('[data-sg-saved]').scrollIntoView({ block: 'center' })); await wait(200);
await shotDlg(pg, '06-pad-use-saved-button.png');
await pg.evaluate(() => document.querySelector('[data-sg-use]').click()); await wait(300);
ok('One tap puts the saved signature in the box', /saved signature is in the box/.test(await pg.evaluate(() => document.querySelector('[data-sg-saved]').innerText)));
const inked = await pg.evaluate(() => { const c = document.querySelector('[data-sg-canvas]'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i] > 0) n++; return n; });
ok('The box shows the signature', inked > 500, inked);
await pg.evaluate(() => document.querySelector('.sg-pad form').requestSubmit()); await wait(200);
ok('Still needs the document opened first', /Open the document first/.test(await pg.evaluate(() => document.querySelector('.sg-pad .lz-dlg-err').textContent)));
const pops = []; b.on('targetcreated', t2 => pops.push(t2));
await pg.evaluate(() => document.querySelector('[data-sg-open]').click()); await wait(1200);
await pg.type('.sg-pad input[name="name"]', 'Kwesi Staff');
await pg.evaluate(() => document.querySelector('.sg-pad form').requestSubmit()); await wait(200);
ok('Still needs I agree', /I agree/.test(await pg.evaluate(() => document.querySelector('.sg-pad .lz-dlg-err').textContent)));
await pg.evaluate(() => { const c = document.querySelector('.sg-pad input[name="agree"]'); c.checked = true; });
await pg.evaluate(() => document.querySelector('[data-sg-canvas]').scrollIntoView({ block: 'center' })); await wait(200);
await shotDlg(pg, '07-pad-saved-signature-in-box.png');
await pg.evaluate(() => document.querySelector('.sg-pad form').requestSubmit()); await wait(900);
let call = await pg.evaluate(() => (window.__RPC || []).filter(x => x[0] === 'sg_sign').pop());
ok('Sign sends a copy of the saved signature with the typed name and the fingerprint', call && call[1].signature_ === DIRECTOR_SIG && call[1].typed_name_ === 'Kwesi Staff' && /^[0-9a-f]{64}$/.test(call[1].hash_seen_), JSON.stringify(call));
ok('The pad closed after signing', await pg.evaluate(() => !document.querySelector('.sg-pad')));
ok('The director never sees anyone else\'s signature: only their own was asked for', await pg.evaluate(() => (window.__RPC || []).filter(x => /^sg_my_signature/.test(x[0])).every(x => !x[1] || !Object.keys(x[1]).some(k => /profile|user|person/.test(k)))));
ok('director page: no errors', !errs.length, errs.join(' | '));
// Drawing over it goes back to drawing by hand
await pg.evaluate(() => { const r = [...document.querySelectorAll('[data-panel="sign"] .lzf-row')].find(x => x.querySelector('summary').textContent.includes('SG-0004')); if (r) { r.open = true; const bt = r.querySelector('[data-sg-act="sign"]'); if (bt) bt.click(); } }); await wait(1200);
if (await pg.evaluate(() => !!document.querySelector('.sg-pad'))) {
  await pg.evaluate(() => document.querySelector('[data-sg-use]').click()); await wait(200);
  await pg.evaluate(() => document.querySelector('[data-sg-clear]').click()); await wait(200);
  ok('Clear goes back to drawing by hand, and the saved button comes back', await pg.evaluate(() => !!document.querySelector('[data-sg-use]')));
}
await pg.close();

// ================================================================ staff My Profile: draw it
({ pg, errs } = await open('admin.html', ADMIN, "window.__ROLE='staff';window.__PERMS=[];window.__DCROLE='staff';"));
await pg.evaluate(() => { const nb = document.querySelector('.nav-i[data-tab="ws"]'); if (nb) { nb.dataset.wsTab = 'profile'; nb.click(); nb.dataset.wsTab = 'overview'; } }); await wait(1500);
t = await pg.evaluate(() => { const c = document.querySelector('#ws-view .sg-mine'); return c ? c.innerText : ''; });
ok('Staff My Profile shows My signature', /My signature/.test(t) && /Draw it/.test(t), t || await pg.evaluate(() => (document.getElementById('ws-view') || document.body).innerText.slice(0, 300)));
if (t) {
  await pg.evaluate(() => document.querySelector('#ws-view .sg-mine').scrollIntoView({ block: 'center' })); await wait(300); await shotDlg(pg, '08-staff-my-profile.png');
  await pg.evaluate(() => document.querySelector('#ws-view [data-sgc="draw"]').click()); await wait(500);
  const box = await pg.evaluate(() => { const r = document.querySelector('[data-sgm-canvas]').getBoundingClientRect(); return [r.left, r.top, r.width, r.height]; });
  const [x, y, w, h] = box; await pg.mouse.move(x + w * 0.1, y + h * 0.6); await pg.mouse.down();
  for (let i = 1; i < 30; i++) await pg.mouse.move(x + w * (0.1 + i * 0.027), y + h * (0.6 - 0.35 * Math.sin(i / 2)));
  await pg.mouse.up(); await wait(200);
  await shotDlg(pg, '09-draw-it.png');
  await pg.evaluate(() => document.querySelector('.sg-mine-dlg form').requestSubmit()); await wait(800);
  const s2 = await pg.evaluate(() => window.__MYSIG);
  ok('Draw it saves a hand-drawn signature', s2 && s2.source === 'drawn' && /^M\d+ \d+( L\d+ \d+)+/.test(s2.signature), JSON.stringify(s2 || {}).slice(0, 100));
  // remove
  await pg.waitForSelector('#ws-view [data-sgc="remove"]', { timeout: 5000 }); await pg.evaluate(() => document.querySelector('#ws-view [data-sgc="remove"]').click()); await wait(500);
  t = await pg.evaluate(() => (document.querySelector('.lz-dlg') || {}).innerText || '');
  ok('Remove asks first and says signed documents keep their signature', /Remove your saved signature/.test(t) && /already signed keep/.test(t), t);
  await shotDlg(pg, '10-remove-asks-first.png');
  await pg.evaluate(() => document.querySelector('.lz-dlg [data-lz-ok]').click()); await wait(800);
  ok('After Remove the saved signature is gone', await pg.evaluate(() => !window.__MYSIG) && /Draw it/.test(await pg.evaluate(() => document.querySelector('#ws-view .sg-mine').innerText)));
}
ok('staff profile page: no errors', !errs.length, errs.join(' | '));
await pg.close();

// ================================================================ pad with no saved signature: offer to keep it
({ pg, errs } = await open('admin.html', ADMIN, "window.__ROLE='staff';window.__PERMS=[];window.__DCROLE='staff';"));
await pg.evaluate(() => document.querySelector('.ws-b[data-go="sign"]').click()); await wait(1500);
await pg.evaluate(() => { const r = [...document.querySelectorAll('[data-panel="sign"] .lzf-row')].find(x => x.querySelector('summary').textContent.includes('SG-0004')); r.open = true; r.querySelector('[data-sg-act="sign"]').click(); }); await wait(1200);
ok('Pad without a saved signature: no Use button, and an unticked "Also keep this" box', await pg.evaluate(() => !document.querySelector('[data-sg-use]') && !document.querySelector('[data-sg-keep]').hidden && !document.querySelector('[name="keep"]').checked));
await pg.evaluate(() => document.querySelector('[data-sg-open]').click()); await wait(1000);
await pg.type('.sg-pad input[name="name"]', 'Kwesi Staff');
{ const box = await pg.evaluate(() => { const r = document.querySelector('[data-sg-canvas]').getBoundingClientRect(); return [r.left, r.top, r.width, r.height]; });
  const [x, y, w, h] = box; await pg.mouse.move(x + w * 0.1, y + h * 0.6); await pg.mouse.down(); for (let i = 1; i < 25; i++) await pg.mouse.move(x + w * (0.1 + i * 0.03), y + h * (0.6 - 0.3 * ((i % 6) / 6))); await pg.mouse.up(); }
await pg.evaluate(() => { document.querySelector('.sg-pad input[name="agree"]').checked = true; document.querySelector('.sg-pad input[name="keep"]').checked = true; });
await pg.evaluate(() => document.querySelector('[data-sg-keep]').scrollIntoView({ block: 'center' })); await wait(200);
await shotDlg(pg, '11-pad-keep-for-next-time.png');
await pg.evaluate(() => document.querySelector('.sg-pad form').requestSubmit()); await wait(1200);
call = await pg.evaluate(() => (window.__RPC || []).filter(x => x[0] === 'sg_sign').pop());
const kept = await pg.evaluate(() => window.__MYSIG);
ok('Ticking "Also keep this" saves the same drawing after signing', kept && kept.source === 'drawn' && call && kept.signature === call[1].signature_, JSON.stringify(kept || {}).slice(0, 100));
ok('keep page: no errors', !errs.length, errs.join(' | '));
await pg.close();

// ================================================================ client portal: My profile
({ pg, errs } = await open('portal.html#profile', PORTAL, "window.__DCROLE='client';"));
await pg.evaluate(() => { const x = document.querySelector('[data-go="profile"]'); if (x) x.click(); }); await wait(1200);
t = await pg.evaluate(() => { const c = document.querySelector('#sg-mine .sg-mine'); return c ? c.innerText : ''; });
ok('Client portal: My profile shows My signature', /My signature/.test(t) && /Use a photo/.test(t), t);
if (t) { await pg.evaluate(() => document.querySelector('#sg-mine').scrollIntoView({ block: 'center' })); await wait(300); await shotDlg(pg, '12-client-portal-my-profile.png'); }
ok('portal page: no errors', !errs.length, errs.join(' | '));
await pg.close();

console.log(R.filter(x => x[1]).length + '/' + R.length + ' passed');
await b.close(); srv.close();
