// Phone pictures and checks of the Sales & Clients first three fixes (1 Jan 2027): Mark as won in CRM, the one Contacts list,
// and Subscriptions with states and owner buttons, with stand-in data (no network, nothing saved anywhere).
// Usage: NODE_PATH=<folder with puppeteer-core and @sparticuz/chromium> node tests/ui/sales-clients-shots.mjs <repo root> <output folder>
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { createRequire } from 'node:module';
const require = createRequire(process.env.TOOLS ? process.env.TOOLS + '/' : import.meta.url);
const puppeteer = require('puppeteer-core'); const chromium = require('@sparticuz/chromium');
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const BASE = fs.readFileSync(ROOT + '/tests/ui/owner-stub.js', 'utf8');
const EXTRA = (role) => `(function(){var oc=window.supabase.createClient; window.__RPC=[]; var STAFF=${role === 'staff'};
var GIG='GIG ORDER\\nGig: Shop gig \\u00b7 Standard\\nPlan: Monthly GH\\u20b5150\\nSetup fee: GH\\u20b5500\\nFirst payment: GH\\u20b5650\\nEmail: yaw@tettehshop.com';
var LEADS=[{lead_id:2,name:'Yaw Tetteh',whatsapp:'020 555 6666',website:null,message:GIG,created_at:'2027-01-01T08:12:00Z',stage:'qualified',source:'gig order',assigned_to:null,assigned_name:null,next_action:'Confirm the shop gig',next_action_at:'2027-01-01T12:00:00Z'},
 {lead_id:1,name:'Akosua Mensah',whatsapp:'024 111 2222',website:'akosuabakes.com',message:'I need a website for my bakery.',created_at:'2026-12-20T10:00:00Z',stage:'proposal_sent',source:'website',assigned_name:'Owner',next_action:null,next_action_at:null}];
var WINS=[];
var CONTACTS={manage:true,contacts:[
 {id:1,name:'Akosua Mensah',phone:'+233 24 111 2222',email:'akosua@bakes.com',business:'Akosua Bakes',portal:true,where:['client','lead','shop_customer'],stage:'proposal_sent',plans:1},
 {id:2,name:'Yaw Tetteh',phone:'020 555 6666',email:'yaw@tettehshop.com',business:'Tetteh Shop',portal:false,where:['lead','loyalty'],stage:'won',plans:1},
 {id:3,name:'Kwame Boateng',phone:'050 123 1234',email:'gh@mozlyt.com',business:null,portal:false,where:['partner','shop_customer'],stage:null,plans:0},
 {id:4,name:'Esi Walk-in',phone:'027 700 0111',email:null,business:null,portal:false,where:['shop_customer'],stage:null,plans:0},
 {id:5,name:'Abena Owusu',phone:'024 400 0999',email:'abena@owusu.com',business:'Owusu Pharmacy',portal:false,where:[],stage:null,plans:0}],
 businesses:[{id:1,name:'Akosua Bakes',since:'2026-12-02'},{id:2,name:'Owusu Pharmacy',since:'2026-12-28'},{id:3,name:'Tetteh Shop',since:'2027-01-01'}]};
var SUBS={manage:true,owner:!STAFF,clients:[{id:'c1',name:'Akosua Mensah'}],businesses:CONTACTS.businesses,subs:[
 {id:4,plan:'Website care \\u00b7 Basic',status:'active',state:'overdue',amount_cents:10000,currency:'GHS',interval:'month',renews_on:'2026-12-28',client:'Akosua Mensah',business:'Akosua Bakes',project:1,owed:10000},
 {id:3,plan:'Shop gig \\u00b7 Standard',status:'active',state:'due',amount_cents:15000,currency:'GHS',interval:'month',renews_on:'2027-01-05',client:null,business:'Tetteh Shop',project:null,owed:0},
 {id:2,plan:'Logo refresh',status:'active',state:'active',amount_cents:30000,currency:'GHS',interval:'year',renews_on:'2027-06-01',client:null,business:'Owusu Pharmacy',project:null,owed:0},
 {id:1,plan:'Social posts \\u00b7 Basic',status:'paused',state:'paused',amount_cents:5000,currency:'GHS',interval:'month',renews_on:'2027-01-20',client:null,business:'Owusu Pharmacy',project:null,owed:0}]};
function ok(d){return Promise.resolve({data:d,error:null})}
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='my_org_role')return ok(STAFF?'staff':'owner');
  if(n==='my_workspace'&&STAFF)return ok({positions:[{id:17,title:'Sales Representative',level:5,blocks:['duties','work','consult'],reports_to:null}],permissions:['consultations.manage','contacts.view','subs.view','subs.manage'],settings:{default_blocks:['duties','work']},departments:[],teams:[]});
  if(n==='crm_leads_list')return ok(LEADS);
  if(n==='crm_team')return ok([{profile_id:'u0',name:'Owner'}]);
  if(n==='crm_lead_wins')return ok(WINS);
  if(n==='crm_lead_notes')return ok(WINS.length?[{activity_type:'won',body:'Won: Shop gig \\u00b7 Standard for Tetteh Shop. The subscription started and renews on 1 Feb 2027.',actor_name:'Owner',created_at:'2027-01-01T15:40:00Z'}]:[{activity_type:'stage_changed',body:'Stage changed from new_prospect to qualified',actor_name:'Owner',created_at:'2027-01-01T09:00:00Z'}]);
  if(n==='crm_lead_win'){LEADS[0].stage='won';WINS=[{lead_id:2,subscription_id:3,plan:a.plan_,status:'active',amount_cents:a.amount_cents_,currency:a.currency_,interval:a.interval_,renews_on:a.renews_on_,business:a.business_}];return ok({subscription_id:3,business_id:3,contact_id:2});}
  if(n==='sx_contacts')return ok(STAFF?Object.assign({},CONTACTS,{manage:false}):CONTACTS);
  if(n==='sx_subs')return ok(SUBS);
  if(n==='sx_sub_set_status'||n==='sx_contact_save'||n==='sx_add_sub')return ok(1);
  if(n==='my_apps')return ok(STAFF?[18,45,21].map(function(x){return {app_no:x,level:x===45?'use':'manage',everyday:false}}):[]);
  return or(n,a)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8776);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA(role) });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8776') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8776/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1500); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(900); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const txt = (pg, sel) => pg.evaluate((s) => (document.querySelector(s) || {}).innerText || '', sel);
const top = async (pg, sel) => { await pg.evaluate((s) => { var e = document.querySelector(s); if (e) { e.scrollIntoView({ block: 'start' }); window.scrollBy(0, -70); } }, sel); await wait(300); };

// ---------- owner ----------
let { pg, errs } = await open('owner');
await go(pg, 'leads'); await tap(pg, '[data-crm-view="lead:2"]');
let t = await txt(pg, '[data-panel="leads"]');
ok('CRM stages are one dropdown, not a row of tabs', await pg.evaluate(() => !!document.getElementById('crm-stage') && !document.querySelector('[data-panel="leads"] .own-tabs') && document.getElementById('crm-stage').options.length === 10));
ok('an open lead offers Mark as won', t.includes('Mark as won'), t.slice(0, 600));
await tap(pg, '[data-crm-win="2"]');
const f = await pg.evaluate(() => { var x = document.querySelector('[data-crm-won="2"]'); return { b: x.business.value, p: x.plan.value, a: x.amount.value, per: x.per.value, r: x.renews.value, e: x.email.value }; });
ok('the form starts from the gig order', f.b === 'Yaw Tetteh' && f.p === 'Shop gig \u00b7 Standard' && f.a === '150' && f.per === 'month' && /^20\d\d-\d\d-\d\d$/.test(f.r) && f.e === 'yaw@tettehshop.com', JSON.stringify(f));
await pg.evaluate(() => { var x = document.querySelector('[data-crm-won="2"]'); x.business.value = 'Tetteh Shop'; x.renews.value = '2027-02-01'; }); await top(pg, '[data-crm-won="2"]');
ok('no sideways scroll (CRM)', await noSide(pg));
await pg.screenshot({ path: OUT + '/1-crm-mark-as-won.png' });
await tap(pg, '[data-crm-won="2"] button[type=submit]'); await wait(800);
ok('it sends the right plan', await pg.evaluate(() => window.__RPC.some(r => r[0] === 'crm_lead_win' && r[1].lead_id_ === 2 && r[1].business_ === 'Tetteh Shop' && r[1].amount_cents_ === 15000 && r[1].interval_ === 'month' && r[1].renews_on_ === '2027-02-01' && r[1].email_ === 'yaw@tettehshop.com')));
t = await txt(pg, '[data-panel="leads"]');
ok('the lead then shows what it became', t.includes('Won') && t.includes('Shop gig \u00b7 Standard for Tetteh Shop') && t.includes('Open in Subscriptions') && !t.includes('Mark as won'), t.slice(0, 900));
await top(pg, '[data-crm-card="2"]');
await pg.screenshot({ path: OUT + '/2-crm-won.png' });

await go(pg, 'sx:contacts'); t = await txt(pg, '[data-panel="sx"]');
ok('Contacts is one list with where each person appears', t.includes('Akosua Mensah') && t.includes('Client account') && t.includes('Shop customer') && t.includes('Partner') && t.includes('Lead: Proposal sent') && t.includes('Add a contact'), t.slice(0, 900));
ok('no sideways scroll (Contacts)', await noSide(pg));
await pg.screenshot({ path: OUT + '/3-contacts-one-list.png' });
await pg.evaluate(() => { var s = document.querySelector('#sx-root [data-sx-show]'); s.value = 'shop_customer'; s.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(300);
t = await txt(pg, '#sx-root');
ok('the Show dropdown narrows to shop customers', t.includes('Esi Walk-in') && t.includes('Kwame Boateng') && !t.includes('Yaw Tetteh'), t.slice(0, 500));

await go(pg, 'sx:subs'); t = await txt(pg, '[data-panel="sx"]');
ok('Subscriptions shows Overdue, Due soon, Paused with counts', t.includes('Overdue') && t.includes('Due soon') && t.includes('Paused') && t.includes('GH\u20b5100 unpaid'), t.slice(0, 900));
ok('the owner has Pause, Stop, Resume and Create invoice on the rows', t.includes('Pause') && t.includes('Stop') && t.includes('Resume') && t.includes('Create invoice') && t.includes('Prices & billing'));
ok('no sideways scroll (Subscriptions)', await noSide(pg));
await pg.screenshot({ path: OUT + '/4-subscriptions-owner.png' });
await tap(pg, '[data-sx-st="paused"][data-id="3"]');
t = await pg.evaluate(() => document.body.innerText);
ok('pausing asks first', t.includes('Pause Shop gig') && t.includes('No reminders go out while it is paused.'), t.slice(-600));
await pg.screenshot({ path: OUT + '/5-pause-asks-first.png' });
ok('owner page has no errors', !errs.length, errs.join(' | '));
await pg.close();

// ---------- staff: Sales Rep ----------
({ pg, errs } = await open('staff'));
await pg.evaluate(() => { var b = document.querySelector('.nav-i[data-tab="ws"][data-ws-tab="overview"]'); if (b) b.click(); }); await wait(3500);
await go(pg, 'sx:subs'); t = await txt(pg, '[data-panel="sx"]');
ok('staff see the same states but no owner buttons', t.includes('Overdue') && t.includes('Add a subscription') && !(await pg.evaluate(() => document.querySelectorAll('#sx-root [data-sx-st],#sx-root [data-sx-bill]').length)) && !t.includes('Create invoice') && !t.includes('Prices & billing'), t.slice(0, 700));
await go(pg, 'sx:contacts'); t = await txt(pg, '[data-panel="sx"]');
ok('Contacts with Use only has no Add buttons', t.includes('Akosua Mensah') && !t.includes('Add a contact'));
ok('staff page has no errors', !errs.length, errs.join(' | '));
await pg.close();

await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 500) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
