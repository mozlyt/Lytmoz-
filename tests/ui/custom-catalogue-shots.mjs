// Phone pictures and checks of custom product lists in eCommerce (1 Jan 2027), with
// stand-in data (no network, nothing saved anywhere).
// Usage: node tests/ui/custom-catalogue-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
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
var MK={platform:{id:7,name:'Ama Market',status:'draft',link:'ama-market',settings:{currency:'GHS'}},manager:true,owner:true,items:[],categories:[],history:[],
 sources:[{id:2,kind:'connected',label:'MOZLYT Ghana products',business:'mozlyt',fn:'get_country_catalog',items:24,item_kind:'product',last_sync_at:'2027-01-01T07:00:00Z',last_sync_ok:true}],shops:[],
 registered_shops:[{id:5,name:'Ama Wellness',domain:'amawellness.com',catalog_provider:'custom',status:'verified'},{id:6,name:'Kofi Style',domain:'kofistyle.com',catalog_provider:'shopify',status:'verified'},{id:8,name:'New Shop',domain:'newshop.com',catalog_provider:'custom',status:'pending_verification'}],
 businesses:[{key:'mozlyt',name:'MOZLYT'},{key:'site_1',name:'Ama Bakes'}]};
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
  if(n==='pf_list'&&a.kind_==='marketplace')return ok([{id:7,kind:'marketplace',name:'Ama Market',status:'draft',link:'ama-market',client:'Ama Bakes',created_at:'2027-01-01T08:00:00Z'}]);
  if(n==='mk_get')return ok(MK);
  if(n==='mk_source_add'){MK.sources.push({id:3,kind:'registered_shop',label:'Ama Wellness',site:'amawellness.com',items:0,item_kind:'product',last_sync_at:null});return ok({id:3});}
  if(n==='ec_shop_list')return ok(SHOPS);
  if(n==='ec_shop_register'){var f=a.f;if(a.pid!==null)return err('Platform not found.');if(!/^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$/.test(f.slug))return err('The shop link name needs 3 to 40 small letters, numbers or dashes, like ama-fashion.');
   SHOPS.push({id:1,name:f.name,slug:f.slug,domain:f.domain,catalog_provider:f.catalog_provider,status:'pending_verification',dns_name:'_lytmoz-shop-verification.'+f.domain,dns_value:'lytmoz-shop-verification=0b6e2a8c-1f4d-4e3a-9c7b-5d2e8f1a6b30',history:[]});return ok({id:1,status:'pending_verification'});}
  return or(n,a)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8777);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
pg.on('request', rq => { const u = rq.url();
  if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA });
  if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
  if (!u.startsWith('http://localhost:8777') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
  rq.continue(); });
await pg.goto('http://localhost:8777/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3500);
const tab = async (k) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, k); await wait(2000); };
const click = async (sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(900); };
const text = (sel) => pg.evaluate((s) => (document.querySelector(s) || {}).innerText || '', sel);
const noSide = () => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = async (sel, name) => { await pg.evaluate((s) => { var e = document.querySelector(s); if (e) { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -90); } }, sel); await wait(400); await pg.screenshot({ path: OUT + '/' + name }); };
// confirm dialogs (UI.confirm) are pressed through their action button
const confirmYes = async () => { await wait(400); await pg.evaluate(() => { var d = [...document.querySelectorAll('dialog[open] button, .dlg button, [role="dialog"] button')].filter(b => !/cancel|keep|no\b/i.test(b.textContent)); if (d.length) d[d.length - 1].click(); }); await wait(900); };


// ---------- 1. Register an outside shop with a custom product list ----------
await tab('ec'); await click('#ec-root [data-ec-form="new-shop"]');
ok('the link field is hidden until Custom is chosen', await pg.evaluate(() => document.querySelector('#ec-register-shop [data-ec-feed]').hidden));
ok('Catalogue type offers a custom product list', await pg.evaluate(() => [...document.querySelectorAll('#ec-register-shop select[name=catalog_provider] option')].map(o => o.textContent).join('|') === 'Shopify public catalogue|WooCommerce public catalogue|Custom product list (a link)'));
await pg.evaluate(() => { var f = document.getElementById('ec-register-shop'); f.name.value = 'Ama Wellness'; f.name.dispatchEvent(new Event('input', { bubbles: true })); f.domain.value = 'amawellness.com'; f.client.value = 'c1';
  f.catalog_provider.value = 'custom'; f.catalog_provider.dispatchEvent(new Event('change', { bubbles: true })); f.catalog_url.value = ' https://amawellness.com/products.json '; });
ok('choosing Custom shows the Product list link field', await pg.evaluate(() => !document.querySelector('#ec-register-shop [data-ec-feed]').hidden));
ok('the field says where the list must be and what it can hold', (await text('#ec-register-shop [data-ec-feed]')).includes("shop's own website") && (await text('#ec-register-shop [data-ec-feed]')).includes('Google and Facebook'));
ok('no sideways scroll (form)', await noSide());
await shot('#ec-register-shop select[name=catalog_provider]', '1-register-custom-list.png');
await click('#ec-register-shop button[type=submit]');
const reg = await pg.evaluate(() => (window.__CALLS.filter(c => c[0] === 'ec_shop_register').pop() || [])[1]);
ok('the shop is sent with the link, trimmed', reg && reg.pid === null && reg.f.catalog_provider === 'custom' && reg.f.catalog_url === 'https://amawellness.com/products.json', JSON.stringify(reg));
ok('the shop list names the type in plain words', (await text('#ec-root')).includes('amawellness.com · Custom product list'), (await text('#ec-root')).slice(0, 600));
await shot('#ec-root', '2-registered-custom-shop.png');
// Shopify still sends no link
await click('#ec-root [data-ec-form="new-shop"]');
await pg.evaluate(() => { var f = document.getElementById('ec-register-shop'); f.name.value = 'Kofi Style'; f.name.dispatchEvent(new Event('input', { bubbles: true })); f.domain.value = 'kofistyle.com'; });
await click('#ec-register-shop button[type=submit]');
const reg2 = await pg.evaluate(() => (window.__CALLS.filter(c => c[0] === 'ec_shop_register').pop() || [])[1]);
ok('a Shopify shop still sends no link', reg2 && reg2.f.catalog_provider === 'shopify' && reg2.f.catalog_url === null, JSON.stringify(reg2));

// ---------- 2. Add the verified custom shop to a marketplace ----------
await click('#ec-root [data-ec-open="7"]'); await wait(800);
await click('#ec-root [data-ec-tab="sources"]');
ok('verified custom and Shopify shops can be added; the unverified one is left out', await pg.evaluate(() => [...document.querySelectorAll('#ec-registered-shop select[name=shop] option')].map(o => o.textContent).join('|') === 'Ama Wellness · amawellness.com · Custom product list|Kofi Style · kofistyle.com · Shopify'));
ok('it still says one shop needs its domain proven', (await text('#ec-root')).includes('1 registered shop(s) still need domain verification'));
ok('no sideways scroll (sources)', await noSide());
await shot('#ec-registered-shop', '3-add-custom-shop-to-marketplace.png');

// ---------- 3. A Lytmoz-built shop fills in the shop kit's catalogue ----------
await pg.evaluate(() => { var f = document.getElementById('ec-conn'); f.business.value = 'site_1'; f.business.dispatchEvent(new Event('change', { bubbles: true })); });
const conn = await pg.evaluate(() => { var f = document.getElementById('ec-conn'); return { label: f.label.value, fn: f.fn.value, id: f.map_id.value, name: f.map_name.value, price: f.map_price.value, status: f.map_status.value, hidden: f.hidden.value }; });
ok('choosing a Lytmoz-built shop fills in shop_catalogue and its fields', conn.fn === 'shop_catalogue' && conn.label === 'Ama Bakes products' && conn.id === 'id' && conn.price === 'price' && conn.hidden === 'hidden, out_of_stock', JSON.stringify(conn));
await pg.evaluate(() => { var f = document.getElementById('ec-conn'); f.label.value = ''; f.fn.value = ''; f.business.value = 'mozlyt'; f.business.dispatchEvent(new Event('change', { bubbles: true })); });
ok('MOZLYT is left for the owner to fill in as before', await pg.evaluate(() => document.getElementById('ec-conn').fn.value === ''));
await pg.evaluate(() => { var f = document.getElementById('ec-conn'); f.business.value = 'site_1'; f.business.dispatchEvent(new Event('change', { bubbles: true })); });
await shot('#ec-conn', '4-built-shop-catalogue-filled.png');

ok('no page errors', errs.length === 0, errs.join(' | '));
await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : ' :: ' + i));
console.log(R.filter(x => x[1]).length + '/' + R.length + ' passed'); process.exit(R.every(x => x[1]) ? 0 : 1);
