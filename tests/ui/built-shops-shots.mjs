// Phone pictures and checks of the Register shop fix and the Built by Lytmoz shop connection (31 Dec 2026), with
// stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/built-shops-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const BASE = fs.readFileSync(ROOT + '/tests/ui/owner-stub.js', 'utf8') + '\n' + fs.readFileSync(ROOT + '/tests/ui/websites-stub.js', 'utf8');
const EXTRA = `(function(){var oc=window.supabase.createClient; window.__CALLS=[];
var FP='9c1f4e7a2b6d83e05f1a9c2d7e4b60a18f3c5d29e7b14a06c8d2f59e3a1b7c40', HOOK='4be82c0d9a7f13e6b5c2d48f0a9e1c37d6b25f84e0c19a7d3f6b28e5c04a9d17';
var DB={project_url:'https://abcdefghijklmnopqrst.supabase.co',public_key:'sb_publishable_Rk3x9Qw2Zp7LmN4vB8sT',owner_email:'ama@amabakes.com',lytmoz_developer:true,plan:'free',repo_url:'https://github.com/lytmoz-sites/site-ama-bakes',check_state:'working',last_check_at:'2026-12-31T21:40:00Z',updated_at:'2026-12-31T21:38:00Z',updated_by:'Mensah Augustus'};
var STEPS=[{key:'email',label:"Client's email",done:true},{key:'repo',label:'GitHub repository',done:true},{key:'cloudflare',label:'Cloudflare address',done:true},{key:'supabase',label:"Client's Supabase, Lytmoz as Developer",done:true},{key:'ai',label:'AI coding',done:false}];
var SHOP={owner:true,ready:true,missing:null,connected:false,business:null,name:null,enabled:false,hook_set:false,door_fingerprint:null,parts:[]};
var SHOPS=[];
function ok(v){return Promise.resolve({data:JSON.parse(JSON.stringify(v)),error:null})} function err(m){return Promise.resolve({data:null,error:{message:m}})}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c);
 c.rpc=function(n,a){window.__CALLS.push([n,a]);
  if(n==='pf_clientdb_get')return ok({can_manage:true,mode:'create',kind:'website',status:'planning',db:DB,steps:STEPS});
  if(n==='pf_shop_get')return ok(SHOP);
  if(n==='pf_shop_connect'){SHOP.connected=true;SHOP.business='site_1';SHOP.name='Ama Bakes';SHOP.door_fingerprint=FP;SHOP.parts=[{label:'Customer orders',kind:'orders'},{label:'Bookings',kind:'bookings'}];return ok(SHOP);}
  if(n==='pf_shop_hook'){if(!/^[0-9a-f]{64}$/.test(a.fingerprint_))return err('Paste the 64-letter answer');SHOP.hook_set=true;return ok(SHOP);}
  if(n==='pf_shop_switch'){SHOP.enabled=!!a.on_;return ok(SHOP);}
  if(n==='pf_choices')return ok({clients:[{id:'c1',name:'Ama Bakes'},{id:'c2',name:'Kofi Tours'}],projects:[]});
  if(n==='pf_who')return ok({owner:true,view:true,websites:true,marketplaces:true});
  if(n==='pf_list'&&a.kind_==='marketplace')return ok([]);
  if(n==='ec_shop_list')return ok(SHOPS);
  if(n==='ec_shop_register'){var f=a.f;if(a.pid!==null)return err('Platform not found.');if(!/^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$/.test(f.slug))return err('The shop link name needs 3 to 40 small letters, numbers or dashes, like ama-fashion.');
   SHOPS.push({id:1,name:f.name,slug:f.slug,domain:f.domain,catalog_provider:f.catalog_provider,status:'pending_verification',dns_name:'_lytmoz-shop-verification.'+f.domain,dns_value:'lytmoz-shop-verification=0b6e2a8c-1f4d-4e3a-9c7b-5d2e8f1a6b30',history:[]});return ok({id:1,status:'pending_verification'});}
  return or(n,a)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8776);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
pg.on('request', rq => { const u = rq.url();
  if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA });
  if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
  if (!u.startsWith('http://localhost:8776') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
  rq.continue(); });
await pg.goto('http://localhost:8776/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3500);
const tab = async (k) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, k); await wait(2000); };
const click = async (sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(900); };
const text = (sel) => pg.evaluate((s) => (document.querySelector(s) || {}).innerText || '', sel);
const noSide = () => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = async (sel, name) => { await pg.evaluate((s) => { var e = document.querySelector(s); if (e) { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -90); } }, sel); await wait(400); await pg.screenshot({ path: OUT + '/' + name }); };
// confirm dialogs (UI.confirm) are pressed through their action button
const confirmYes = async () => { await wait(400); await pg.evaluate(() => { var d = [...document.querySelectorAll('dialog[open] button, .dlg button, [role="dialog"] button')].filter(b => !/cancel|keep|no\b/i.test(b.textContent)); if (d.length) d[d.length - 1].click(); }); await wait(900); };

// ---------- 1. eCommerce: Register a shop ----------
await tab('ec'); await click('#ec-root [data-ec-form="new-shop"]');
let t = await text('#ec-register-shop');
ok('form says what it is for and points Lytmoz-built shops to Website Builder', t.includes('Shopify or WooCommerce') && t.includes('Connect shop to HQ') && t.includes('does not bring orders into HQ'), t.slice(0, 500));
ok('form has a client list', await pg.evaluate(() => [...document.querySelectorAll('#ec-register-shop select[name=client] option')].map(o => o.textContent).join('|') === 'Lytmoz itself (no client)|Ama Bakes|Kofi Tours'));
await pg.evaluate(() => { var f = document.getElementById('ec-register-shop'); f.name.value = 'Ama Fashion'; f.name.dispatchEvent(new Event('input', { bubbles: true })); f.domain.value = 'https://shop.amafashion.com/products'; f.client.value = 'c1'; });
ok('link name fills in from the shop name', await pg.evaluate(() => document.getElementById('ec-register-shop').slug.value === 'ama-fashion'));
ok('no sideways scroll (form)', await noSide());
await shot('#ec-register-shop', '1-register-shop-form.png');
await click('#ec-register-shop button[type=submit]');
const reg = await pg.evaluate(() => (window.__CALLS.filter(c => c[0] === 'ec_shop_register').pop() || [])[1]);
ok('form sends no marketplace, the client, a short link name and the bare domain', reg && reg.pid === null && reg.f.client_id === 'c1' && reg.f.slug === 'ama-fashion' && reg.f.domain === 'shop.amafashion.com', JSON.stringify(reg));
t = await text('#ec-root');
ok('shop registered, waiting for its DNS proof', t.includes('Shop registered') && t.includes('Awaiting verification') && t.includes('_lytmoz-shop-verification.shop.amafashion.com'), t.slice(0, 600));
await shot('#ec-root', '2-shop-registered.png');
// the owner's exact entry from the screenshot: a web address in the link name is cleaned, not sent as it is
await click('#ec-root [data-ec-form="new-shop"]');
await pg.evaluate(() => { var f = document.getElementById('ec-register-shop'); f.name.value = 'Mozlyt'; f.slug.value = 'https://mozlyt.com/gh/shop.html'; f.slug.dispatchEvent(new Event('input', { bubbles: true })); f.domain.value = 'mozlyt.com'; });
await click('#ec-register-shop button[type=submit]');
const reg2 = await pg.evaluate(() => (window.__CALLS.filter(c => c[0] === 'ec_shop_register').pop() || [])[1]);
ok('a pasted web address in the link name is turned into a short name', reg2 && reg2.f.slug === 'mozlyt-com-gh-shop-html' && reg2.pid === null, JSON.stringify(reg2));

// ---------- 2. Website Builder: the client database card, Built by Lytmoz shop ----------
await tab('wb'); await pg.evaluate(() => window.LZWebsites.open(1)); await wait(2500);
t = await text('#wb-clientdb');
ok('card shows the shop section with Connect shop to HQ', t.includes('Built by Lytmoz shop') && t.includes('Connect shop to HQ') && t.includes('Sales') && t.includes('Appointments'), t.slice(0, 900));
ok('no sideways scroll (card)', await noSide());
await shot('#wb-clientdb [data-wbc-shop-connect]', '3-card-connect-shop.png');
await click('#wb-clientdb [data-wbc-shop-connect]'); await pg.screenshot({ path: OUT + '/4-connect-confirm.png' }); await confirmYes();
t = await text('#wb-clientdb');
ok('after connecting: 3 steps with the kit, the one line and a place for the answer', t.includes('Lytmoz shop kit') && t.includes("select public.lytmoz_connect('site_1', '9c1f4e7a") && t.includes('/functions/v1/biz-hook') && t.includes('Paste them here'), t.slice(0, 1200));
ok('the line holds only fingerprints, never a key', !/lytmoz-[0-9a-f]{20,}/.test(t) && !/sb_secret/.test(t));
await shot('#wb-clientdb ol[style*="padding-left"]', '5-card-three-steps.png');
await pg.evaluate(() => { var f = document.getElementById('wbc-hook'); f.fp.value = 'not-right'; }); await click('#wbc-hook button[type=submit]');
ok('a wrong answer is refused in the card', (await text('#wbc-msg')).includes('64 letters'));
await pg.evaluate((h) => { var f = document.getElementById('wbc-hook'); f.fp.value = h; }, '4be82c0d9a7f13e6b5c2d48f0a9e1c37d6b25f84e0c19a7d3f6b28e5c04a9d17'); await click('#wbc-hook button[type=submit]');
t = await text('#wb-clientdb');
ok('after the answer: Ready to switch on', t.includes('Ready to switch on') && t.includes('Switch on'), t.slice(0, 800));
await shot('#wb-clientdb [data-wbc-shop-on]', '6-card-ready-to-switch-on.png');
await click('#wb-clientdb [data-wbc-shop-on]');
t = await text('#wb-clientdb');
ok('switched on: orders come to HQ', t.includes('Orders come to HQ') && t.includes('Customer orders → Sales') && t.includes('Bookings → Appointments') && t.includes('Switch off'), t.slice(0, 800));
await shot('#wb-clientdb .pill.green', '7-card-switched-on.png');
ok('no page errors', errs.length === 0, errs.join(' | '));
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  :: ' + i));
console.log(R.filter(x => x[1]).length + '/' + R.length + ' passed');
await b.close(); srv.close();
