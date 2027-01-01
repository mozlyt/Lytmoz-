// Phone pictures and checks of Sales > Quotes and the client's quote page (1 Jan 2027), with stand-in data
// (no network, nothing saved anywhere).
// Usage: TOOLS=<folder with puppeteer-core and @sparticuz/chromium> node tests/ui/sales-quotes-shots.mjs <repo root> <output folder>
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { createRequire } from 'node:module';
const require = createRequire(process.env.TOOLS ? process.env.TOOLS + '/' : import.meta.url);
const puppeteer = require('puppeteer-core'); const chromium = require('@sparticuz/chromium');
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const BASE = fs.readFileSync(ROOT + '/tests/ui/owner-stub.js', 'utf8');
const TOK = 'ab'.repeat(32);
const DATA = `var TOK='${TOK}';
var L1=[{name:'Online shop and orders \\u00b7 Standard',kind:'month',qty:1,price_cents:35000,gig:'shop'},{name:'Setup fee',kind:'once',qty:1,price_cents:50000}];
var Q=[{id:3,number:'Q-2027-0003',business:'Tetteh Shop',person:'Yaw Tetteh',phone:'020 555 6666',email:'yaw@tettehshop.com',title:'Online shop and orders',currency:'GHS',lines:L1,discount_pct:0,subtotal_cents:85000,total_cents:85000,valid_until:'2027-01-15',note:'Includes Mobile Money checkout and 20 products loaded for you.',state:'sent',token:TOK,lead_id:2,created_by:'Owner',plans:0,events:[{kind:'sent',body:'Sent. The client link works until 15 Jan 2027.',by:'Owner',at:'2027-01-01T16:10:00Z'},{kind:'created',body:'Quote made.',by:'Owner',at:'2027-01-01T16:02:00Z'}]},
 {id:2,number:'Q-2027-0002',business:'Owusu Pharmacy',person:'Abena Owusu',phone:'024 400 0999',email:null,title:'Social posts',currency:'GHS',lines:[{name:'Social posts \\u00b7 Standard',kind:'month',qty:1,price_cents:40000}],discount_pct:15,subtotal_cents:40000,total_cents:34000,valid_until:'2027-01-14',note:null,state:'awaiting_ok',token:null,lead_id:null,created_by:'Kofi (Sales Rep)',plans:0,events:[{kind:'asked_ok',body:'Discount above 10%: waiting for the owner\\u2019s OK in Approvals.',by:'Kofi (Sales Rep)',at:'2027-01-01T15:00:00Z'}]},
 {id:1,number:'Q-2027-0001',business:'Akosua Bakes',person:'Akosua Mensah',phone:'024 111 2222',email:'akosua@bakes.com',title:'Website care',currency:'GHS',lines:[{name:'Website on a plan \\u00b7 Basic',kind:'month',qty:1,price_cents:20000}],discount_pct:0,subtotal_cents:20000,total_cents:20000,valid_until:'2027-01-10',note:null,state:'accepted',answered_at:'2026-12-31T11:00:00Z',answered_name:'Akosua Mensah',token:'cd'.repeat(32),lead_id:1,created_by:'Owner',plans:1,events:[]}];`;
const EXTRA = (role) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var STAFF=${role === 'staff'}; ${DATA}
var LEADS=[{lead_id:2,name:'Yaw Tetteh',whatsapp:'020 555 6666',website:null,message:'GIG ORDER\\nGig: Online shop and orders \\u00b7 Standard\\nPlan: Monthly GH\\u20b5350\\nEmail: yaw@tettehshop.com',created_at:'2027-01-01T08:12:00Z',stage:'qualified',source:'gig order',assigned_to:null,assigned_name:null,next_action:null,next_action_at:null}];
function ok(d){return Promise.resolve({data:d,error:null})}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return ok(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return ok({positions:[{id:17,title:'Sales Representative',level:5,blocks:['duties','work','consult'],reports_to:null}],permissions:['consultations.manage','orders.manage'],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='my_apps')return ok(STAFF?[18,19].map(function(x){return {app_no:x,level:'manage',everyday:false}}):[]);
  if(n==='crm_leads_list')return ok(LEADS);
  if(n==='crm_team')return ok([{profile_id:'u0',name:'Owner'}]);
  if(n==='crm_lead_wins')return ok([]);
  if(n==='crm_lead_notes')return ok([]);
  if(n==='sq_list')return ok({owner:!STAFF,limit:10,can_accept:!STAFF,quotes:Q});
  if(n==='sq_save'){var nq={id:9,number:'Q-2027-0004',business:a.business_,person:a.person_,phone:a.phone_,email:a.email_,title:a.title_,currency:a.currency_,lines:a.lines_,discount_pct:a.discount_pct_,
    subtotal_cents:a.lines_.reduce(function(s,l){return s+l.qty*l.price_cents},0),valid_until:a.valid_until_,note:a.note_,state:'draft',token:null,lead_id:a.lead_id_,created_by:STAFF?'Kofi (Sales Rep)':'Owner',plans:0,events:[{kind:'created',body:'Quote made.',by:'Owner',at:'2027-01-01T18:00:00Z'}]};
    nq.total_cents=Math.round(nq.subtotal_cents*(1-nq.discount_pct/100));Q.unshift(nq);return ok(9);}
  if(n==='sq_send'){var q=Q.filter(function(x){return x.id===a.id_})[0];var wait=STAFF&&q.discount_pct>10;q.state=wait?'awaiting_ok':'sent';if(!wait)q.token='ef'.repeat(32);return ok({state:q.state});}
  if(n==='sq_mark'||n==='sq_copy')return ok(1);
  if(n==='sq_public'){var p=Q.filter(function(x){return x.token===a.token_})[0];return ok(p||null);}
  if(n==='sq_public_answer'){var p2=Q.filter(function(x){return x.token===a.token_})[0];p2.state=a.accept_?'accepted':'declined';p2.answered_name=a.name_;p2.answered_at='2027-01-01T18:30:00Z';return ok(p2);}
  return or(n,a)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2', '.ico': 'image/x-icon' };
const srv = http.createServer((q, r) => { let f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); if (f.endsWith('/')) f += 'index.html'; fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8777);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role, url = '/admin.html') {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8777') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8777' + url, { waitUntil: 'domcontentloaded' }); await wait(url === '/admin.html' ? 4500 : 1500);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1500); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(900); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const txt = (pg, sel) => pg.evaluate((s) => (document.querySelector(s) || {}).innerText || '', sel);
const top = async (pg, sel) => { await pg.evaluate((s) => { var e = document.querySelector(s); if (e) { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); } }, sel); await wait(300); };
const pick = async (pg, sel, v) => { await pg.evaluate((s, v) => { var x = document.querySelector(s); x.value = v; x.dispatchEvent(new Event('change', { bubbles: true })); }, sel, v); await wait(400); };
const setv = async (pg, sel, v) => { await pg.evaluate((s, v) => { var x = document.querySelector(s); x.value = v; x.dispatchEvent(new Event('change', { bubbles: true })); }, sel, v); await wait(400); };

// ---------- owner ----------
let { pg, errs } = await open('owner');
await go(pg, 'sl:quotes'); let t = await txt(pg, '[data-panel="sl"]');
ok('Sales has an Orders | Quotes row and Quotes opens', t.includes('Orders') && t.includes('Quotes') && await pg.evaluate(() => !document.getElementById('sq-root').hidden && document.getElementById('sl-root').hidden), t.slice(0, 300));
ok('the list shows each quote with its state', t.includes('Tetteh Shop') && t.includes('Sent') && t.includes('Waiting for your OK') && t.includes('Accepted') && t.includes('GH\u20b5850'), t.slice(0, 900));
ok('no sideways scroll (list)', await noSide(pg));
await pg.screenshot({ path: OUT + '/1-quotes-list.png' });

await tap(pg, '[data-sq-open="3"]'); t = await txt(pg, '#sq-root');
ok('a sent quote shows its link, Copy link and Share on WhatsApp', t.includes('Client link') && t.includes('Copy link') && t.includes('Share on WhatsApp') && t.includes('Mark accepted') && t.includes('Take back') && await pg.evaluate((k) => document.querySelector('[data-sq-linkbox]').value.endsWith('/quote/?t=' + k), TOK));
ok('the WhatsApp button only opens WhatsApp with the text (staff send it)', await pg.evaluate(() => { var a = [...document.querySelectorAll('#sq-root a')].find(x => /WhatsApp/.test(x.textContent)); return a && a.href.startsWith('https://wa.me/233205556666?text=') && decodeURIComponent(a.href).includes('/quote/?t='); }));
ok('no sideways scroll (one quote)', await noSide(pg));
await pg.screenshot({ path: OUT + '/2-sent-quote.png' });

await go(pg, 'sl'); ok('Orders still opens in Sales', await pg.evaluate(() => !document.getElementById('sl-root').hidden && document.getElementById('sq-root').hidden));
await go(pg, 'leads'); await tap(pg, '[data-crm-view="lead:2"]');
ok('a CRM lead offers Make a quote', (await txt(pg, '[data-panel="leads"]')).includes('Make a quote'));
await tap(pg, '[data-crm-quote="2"]'); await wait(900);
let f = await pg.evaluate(() => { var x = document.querySelector('[data-sq-form]'); return x && { b: x.business.value, p: x.person.value, ph: x.phone.value, e: x.email.value, t: x.title.value }; });
ok('Make a quote opens Sales > Quotes filled from the lead', f && f.b === 'Yaw Tetteh' && f.ph === '020 555 6666' && f.e === 'yaw@tettehshop.com' && f.t === 'Online shop and orders \u00b7 Standard', JSON.stringify(f));
await pg.evaluate(() => { var x = document.querySelector('[data-sq-form]'); x.business.value = 'Tetteh Shop'; x.title.value = 'Online shop and orders'; });
await pick(pg, '[data-sq-gig]', 'shop:1');
ok('picking a gig adds its line and the setup fee', await pg.evaluate(() => document.querySelectorAll('[data-sq-line]').length === 2 && document.querySelector('[data-sq-line="0"] [data-k="price"]').value === '650' && document.querySelector('[data-sq-line="1"] [data-k="name"]').value === 'Setup fee'));
await setv(pg, '[data-sq-form] [name=discount]', '5');
t = await txt(pg, '[data-sq-form]');
ok('the totals work out the discount', t.includes('GH\u20b51,150') && t.includes('Discount 5%') && t.includes('GH\u20b557.50') && t.includes('GH\u20b51,092.50'), t.slice(-400));
ok('the owner gets no OK warning', !t.includes('waits for') && !t.includes('only after the owner'));
ok('no sideways scroll (editor)', await noSide(pg));
await top(pg, '[data-sq-line="1"]');
await pg.screenshot({ path: OUT + '/3-new-quote-from-lead.png' });
await tap(pg, '[data-sq-then="send"]'); await wait(900);
ok('Save and send saves then sends', await pg.evaluate(() => { var s = window.__RPC.find(r => r[0] === 'sq_save'); return s && s[1].lead_id_ === 2 && s[1].discount_pct_ === 5 && s[1].lines_.length === 2 && s[1].lines_[0].price_cents === 65000 && s[1].lines_[0].kind === 'month' && s[1].lines_[1].kind === 'once' && window.__RPC.some(r => r[0] === 'sq_send' && r[1].id_ === 9); }));
ok('it then shows the sent quote with its link', (await txt(pg, '#sq-root')).includes('Sent. Copy the link'));
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- staff: Sales Rep ----------
({ pg, errs } = await open('staff'));
await pg.evaluate(() => { var b = document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]'); if (b) b.click(); }); await wait(3000);
await go(pg, 'sl:quotes'); await tap(pg, '[data-sq-new]');
await pg.evaluate(() => { var x = document.querySelector('[data-sq-form]'); x.business.value = 'Owusu Pharmacy'; x.title.value = 'Social posts'; });
await pick(pg, '[data-sq-gig]', 'google:1');
await setv(pg, '[data-sq-form] [name=discount]', '15');
t = await txt(pg, '[data-sq-form]');
ok('staff see that a discount above 10% waits for the owner', t.includes('above 10%') && t.includes('Approvals'), t.slice(-500));
await top(pg, '[data-sq-form] [name=discount]');
await pg.screenshot({ path: OUT + '/4-staff-big-discount.png' });
await tap(pg, '[data-sq-back]'); await tap(pg, '[data-sq-open="3"]');
t = await txt(pg, '#sq-root');
ok('staff without Subscriptions cannot mark accepted', !t.includes('Mark accepted') && t.includes('Mark declined'));
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- the client's page ----------
({ pg, errs } = await open('owner', '/quote/?t=' + TOK));
t = await txt(pg, 'main');
ok('the client sees the lines, total, date and an Accept button', t.includes('Online shop and orders') && t.includes('GH\u20b5850.00') && t.includes('15 January 2027') && t.includes('Accept quote') && t.includes('Decline') && t.includes('Nothing is paid on this page'), t.slice(0, 900));
ok('it links the gig terms', await pg.evaluate(() => !!document.querySelector('a[href="/terms/"]')));
ok('no sideways scroll (client page)', await noSide(pg));
await pg.screenshot({ path: OUT + '/5-client-page.png', fullPage: true });
await tap(pg, 'button:not(.ghost)');
ok('accepting needs a name', (await txt(pg, 'main')).includes('Write your full name'));
await pg.type('#nm', 'Yaw Tetteh'); await tap(pg, 'button:not(.ghost)'); await wait(500);
t = await txt(pg, 'main');
ok('after accepting the page says so', t.includes('Accepted by Yaw Tetteh') && !t.includes('Accept quote'), t.slice(0, 900));
await pg.screenshot({ path: OUT + '/6-client-accepted.png' });
ok('client page has no errors', !errs.length, errs.join(' | '));
await pg.close();
({ pg, errs } = await open('owner', '/quote/?t=nope'));
ok('a broken link says so', (await txt(pg, 'main')).includes('This link is not complete'));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 500) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
