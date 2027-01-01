// Phone pictures of the Communication fixes (1 Jan 2027): Knowledge opens, Email & Inbox opens straight to the Inbox, and the
// bell counts unread email and alerts. Stand-in data only (no network, nothing saved anywhere).
// Usage: node tests/ui/comm-fixes-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = `(function(){var oc=window.supabase.createClient; window.__RPC=[];
var now=new Date().toISOString();
function cv(id,name,subj,prev,unread){return {id:id,mailbox:'support@lytmoz.com',alias_id:null,party:name.toLowerCase().replace(/ /g,'')+'@gmail.com',party_name:name,subject:subj,status:'open',msgs:unread?1:2,unread:unread,last_at:now,taken:false,mine:false,assigned_name:null,last_dir:'in',last_preview:prev}}
var convs=[cv(1,'Akosua Darko','Website for my bakery','Hello, I would like a simple website with prices and a WhatsApp button.',1),cv(2,'Kwame Owusu','Invoice question','Please can you resend the December invoice?',1),cv(3,'Efua Mensah','Thank you','The new shop page looks great.',0)];
var notes=[{id:1,title:'Payroll is ready to approve',body:'December payroll is waiting for your approval.',category:'operations',priority:'high',source_app:'Payroll',created_at:now,read_at:null,archived_at:null},{id:2,title:'New staff member joined',body:'Ama Mensah joined as Sales Representative.',category:'announcement',priority:'normal',source_app:'HQ',created_at:now,read_at:null,archived_at:null},{id:3,title:'Backup finished',body:'Nightly backup finished.',category:'system',priority:'normal',source_app:'Backup',created_at:now,read_at:now,archived_at:null}];
var kb={me:'o1',can_write:true,can_manage:true,categories:[{id:1,name:'Getting started',published:2},{id:2,name:'Clients',published:1}],articles:[
 {id:1,title:'Welcome to Lytmoz',excerpt:'Who we are, how we work and where to find things in HQ.',category_id:1,tags:['start'],status:'published',pinned:true,author:'o1',author_name:'Mensah Augustus',published_at:now,updated_at:now},
 {id:2,title:'How to answer a client email',excerpt:'Open the Inbox, take the conversation, reply from the company address.',category_id:2,tags:['email','clients'],status:'published',pinned:false,author:'o1',author_name:'Mensah Augustus',published_at:now,updated_at:now},
 {id:3,title:'Build your first site',excerpt:'Step by step in Website Builder.',category_id:1,tags:['web'],status:'draft',pinned:false,author:'o1',author_name:'Mensah Augustus',published_at:null,updated_at:now}]};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]);
  if(n==='mail_context')return Promise.resolve({data:{can:{read:true,owner:true,member:true,send:true,manage:true},route:'cloudflare',ready:true,domain:'lytmoz.com',domains:[{domain:'lytmoz.com',main:true}],aliases:[{id:1,address:'support@lytmoz.com',name:'Lytmoz Support',unread:2,is_default:true}],counts:{unread:2,inbox:3,failed:0},sent_today:4,day_limit:100,last_in:now},error:null});
  if(n==='mail_convs')return Promise.resolve({data:JSON.parse(JSON.stringify(convs)),error:null});
  if(n==='mail_conv_counts')return Promise.resolve({data:{open:3,waiting:0,mine:0,unread:2},error:null});
  if(n==='nc_context')return Promise.resolve({data:{can_manage:true,notifications:JSON.parse(JSON.stringify(notes)),events:[]},error:null});
  if(n==='kb_context')return Promise.resolve({data:JSON.parse(JSON.stringify(kb)),error:null});
  return or(n,a)};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8774);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
async function open(role, day) {
  const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 300))); await pg.setRequestInterception(true);
  pg.on('request', rq => { const u = rq.url();
    if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA });
    if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
    if (!u.startsWith('http://localhost:8774') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
    rq.continue(); });
  await pg.goto('http://localhost:8774/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3000);
  return { pg, errs };
}
const go = async (pg, key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1300); };
const tap = async (pg, sel) => { await pg.evaluate((s) => document.querySelector(s).click(), sel); await wait(800); };
const noSide = (pg) => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);


let { pg, errs } = await open('owner', '2027-01-01');
await wait(2500);
// 1. Knowledge opens from its app tile
await go(pg, 'kb'); await wait(1200);
let kbShown = await pg.evaluate(() => { var p = document.querySelector('[data-panel="kb"]'); return p && !p.hidden ? p.innerText : ''; });
ok('Knowledge opens when tapped', kbShown.includes('Welcome to Lytmoz'), kbShown.slice(0, 300));
ok('Knowledge: no sideways scroll', await noSide(pg));
await pg.evaluate(() => window.scrollTo(0, 0)); await wait(300);
await pg.screenshot({ path: OUT + '/1-knowledge-opens.png' });
const kr = await pg.evaluate(() => { var r = document.querySelector('#kb-root [role="toolbar"]'); return r ? { h: r.getBoundingClientRect().height, sel: !!r.querySelector('select[data-kb-catsel]') } : null; });
ok('Knowledge: categories are a dropdown on one line', kr && kr.sel && kr.h < 70, JSON.stringify(kr));
await pg.evaluate(() => { var x = document.querySelector('#kb-root select[data-kb-catsel]'); x.value = 'mine'; x.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(500);
ok('Knowledge: picking My drafts shows only drafts', await pg.evaluate(() => { var t = document.getElementById('kb-root').innerText; return t.includes('Build your first site') && !t.includes('How to answer a client email'); }));
await pg.evaluate(() => { var x = document.querySelector('#kb-root select[data-kb-catsel]'); x.value = 'all'; x.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(500);
// 2. Email & Inbox opens straight to the Inbox
await go(pg, 'mail'); await wait(1500);
let mt = await pg.evaluate(() => (document.getElementById('mail-root') || {}).innerText || '');
ok('Email & Inbox opens on the Inbox', mt.includes('Akosua Darko') && mt.includes('Settings') && !mt.includes('Email settings'), mt.slice(0, 400));
ok('Inbox: no sideways scroll', await noSide(pg));
await pg.evaluate(() => window.scrollTo(0, 0)); await wait(300);
await pg.screenshot({ path: OUT + '/2-inbox-opens-first.png' });
const row = await pg.evaluate(() => { var r = document.querySelector('#mail-root [role="toolbar"]'); return r ? { h: r.getBoundingClientRect().height, sw: r.scrollWidth, cw: r.clientWidth, sel: !!r.querySelector('select[data-mail-show-pick]') } : null; });
ok('Inbox buttons sit on one line that scrolls sideways', row && row.h < 70 && row.sw > row.cw, JSON.stringify(row));
ok('Open, Waiting, Mine and Done is a dropdown', row && row.sel, JSON.stringify(row));
await pg.evaluate(() => { var r = document.querySelector('#mail-root [role="toolbar"]'); r.scrollLeft = r.scrollWidth; }); await wait(300);
await pg.screenshot({ path: OUT + '/2b-inbox-row-scrolled.png', clip: { x: 0, y: 250, width: 390, height: 300 } });
await pg.evaluate(() => { var x = document.querySelector('#mail-root select[data-mail-show-pick]'); x.value = 'mine'; x.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(700);
ok('picking Mine from the dropdown asks for Mine', await pg.evaluate(() => window.__RPC.some(function (r) { return r[0] === 'mail_convs' && r[1] && r[1].show_ === 'mine'; })));
await pg.evaluate(() => { var x = document.querySelector('#mail-root select[data-mail-show-pick]'); x.value = 'open'; x.dispatchEvent(new Event('change', { bubbles: true })); }); await wait(700);
// 3. Settings holds the rest, with a way back
await tap(pg, '#mail-root [data-mail-home]'); await wait(800);
mt = await pg.evaluate(() => (document.getElementById('mail-root') || {}).innerText || '');
ok('Settings page shows addresses and a way back to the Inbox', mt.includes('Email settings') && mt.includes('support@lytmoz.com') && /Inbox/.test(mt), mt.slice(0, 400));
await pg.evaluate(() => window.scrollTo(0, 0)); await wait(300);
await pg.screenshot({ path: OUT + '/3-email-settings.png' });
await tap(pg, '#mail-root .lzh-home-back'); await wait(800);
mt = await pg.evaluate(() => (document.getElementById('mail-root') || {}).innerText || '');
ok('Back goes to the Inbox', mt.includes('Akosua Darko'), mt.slice(0, 200));
// 4. Bell counts unread email (2) and unread alerts (2)
await pg.evaluate(() => window.LZHQ && LZHQ.badges()); await wait(500);
const n = await pg.evaluate(() => { var e = document.getElementById('bell-n'); return e && !e.hidden ? e.textContent : ''; });
ok('bell shows the unread total', +n >= 4, n);
await pg.evaluate(() => window.scrollTo(0, 0)); await tap(pg, '#bell'); await wait(600);
const dd = await pg.evaluate(() => (document.getElementById('dd') || {}).innerText || '');
ok('bell list names unread email and unread alerts', dd.includes('Unread email') && dd.includes('Unread alerts'), dd);
await pg.screenshot({ path: OUT + '/4-bell-with-counts.png' });
ok('page has no errors', !errs.length, errs.join(' | '));
await pg.close();
await b.close(); srv.close();
for (const [n, c, i] of R) console.log((c ? 'ok   ' : 'FAIL ') + n + (c ? '' : '  [' + String(i).slice(0, 400) + ']'));
console.log(R.filter(r => r[1]).length + '/' + R.length + ' passed');
