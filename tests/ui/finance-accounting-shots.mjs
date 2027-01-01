// Phone pictures and checks of the Finance & Accounting fixes (1 Jan 2027), with stand-in data (no network, nothing saved anywhere).
// Owner: Invoicing home and All invoices (overdue, ageing, hours to bill, new invoice), Accounting profit and loss and money book,
// Expenses with a receipt, project and "paid from my own pocket", To pay back, Budgets actual vs budget, Fixed Assets with a Fleet vehicle.
// Usage: node tests/ui/finance-accounting-shots.mjs <repo root> <output folder>   (needs puppeteer-core and @sparticuz/chromium)
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
import puppeteer from 'puppeteer-core'; import chromium from '@sparticuz/chromium';
const ROOT = process.argv[2], OUT = process.argv[3]; fs.mkdirSync(OUT, { recursive: true });
const UI = ROOT + '/tests/ui/';
const BASE = ['owner-stub.js', 'approvals-stub.js'].map(f => fs.readFileSync(UI + f, 'utf8')).join('\n');
const EXTRA = `(function(){var oc=window.supabase.createClient; window.__RPC=[]; window.__INS=[]; window.__UP=[];
var iso=function(d){return d.toISOString().slice(0,10)}, inDays=function(n){var d=new Date();d.setDate(d.getDate()+n);return iso(d)};
var mon=new Date().toISOString().slice(0,7), now=new Date().toISOString();
var PROJ=[{id:31,name:'Osu Spa website',client_id:'c1'},{id:4,name:'Abina Community Farm',client_id:'c2'},{id:3,name:'MOZLYT',client_id:'c3'}];
var PROF=[{id:'u1',name:'Mensah Augustus',role:'admin',email:'x@lytmoz.com'},{id:'c1',name:'Akua Sarpong',company:'Osu Spa',phone:'0244000000',email:'akua@osuspa.test',role:'client'},{id:'c2',name:'Tunde Bello',company:'Abina',role:'client'},{id:'c3',name:'MOZLYT',company:'MOZLYT',role:'client'}];
var INV=[{id:12,project_id:31,description:'Booking page',amount_cents:150000,paid_cents:0,currency:'GHS',status:'due',due_on:inDays(-45),created_at:inDays(-60)+'T10:00:00Z'},
 {id:11,project_id:4,description:'Website deposit',amount_cents:300000,paid_cents:100000,currency:'GHS',status:'due',due_on:inDays(-9),created_at:inDays(-30)+'T10:00:00Z'},
 {id:10,project_id:3,description:'Monthly care',amount_cents:50000,paid_cents:0,currency:'GHS',status:'due',due_on:inDays(6),created_at:inDays(-3)+'T10:00:00Z'},
 {id:9,project_id:31,description:'Logo and brand kit',amount_cents:80000,paid_cents:80000,currency:'GHS',status:'paid',due_on:inDays(-70),created_at:inDays(-80)+'T10:00:00Z'},
 {id:8,project_id:4,description:'Set-up (cancelled)',amount_cents:20000,paid_cents:0,currency:'USD',status:'void',due_on:null,created_at:inDays(-90)+'T10:00:00Z'}];
var EXP=[{id:41,day:inDays(-1),category:'Transport',amount:45,note:'Taxi to Osu',ownership:'business',status:'approved',by:'Esi Owusu',recorded_by:'s3',project_id:31,project_name:'Osu Spa website',out_of_pocket:true,paid_back_at:null,receipt_path:'s3/r1.jpg',can_attach:false,can_decide:false,at:now},
 {id:42,day:inDays(-2),category:'Fuel',amount:200,note:'GT-1234-24 · fuel',ownership:'business',status:'pending',by:'Mensah Augustus',recorded_by:'u1',out_of_pocket:false,receipt_path:null,can_attach:true,can_decide:true,at:now},
 {id:43,day:inDays(-3),category:'Printing',amount:350,note:'Flyers',ownership:'business',status:'approved',by:'Esi Owusu',recorded_by:'s3',out_of_pocket:true,paid_back_at:null,receipt_path:null,can_attach:false,can_decide:false,at:now}];
var SM={me:'u1',month:mon,from:mon+'-01',to:inDays(0),today:inDays(0),can:{stock:true,stock_view:true,sell:true,sales:true,exp:true,exp_approve:true,money:true,owner:true},
 settings:{daily_target:5,split:[{name:'Reinvestment',share:40},{name:'Personal income',share:30},{name:'Business reserve',share:20},{name:'Unallocated profit',share:10}],daily_expenses:[{cat:'Transport',label:'Transport',amount:10}],approve_over:200},
 products:[],sellers:[],moves:[],counts:[],sales:[],debts:[],customers:[],my_money:{},handins:[],savings:[],expenses:EXP,
 exp_projects:PROJ.map(function(p){return {id:p.id,name:p.name}}),
 to_pay_back:[{id:41,day:inDays(-1),category:'Transport',amount:45,note:'Taxi to Osu',recorded_by:'s3',by:'Esi Owusu',receipt_path:'s3/r1.jpg'},{id:43,day:inDays(-3),category:'Printing',amount:350,note:'Flyers',recorded_by:'s3',by:'Esi Owusu',receipt_path:null}],
 money:{started:true,started_at:inDays(-20)+'T08:00:00Z',start_amount:1000,stock_money:1000,general_money:-245,cash_in_hand:755,parts:{stock_capital:0,general_capital:0,handed_in:0,own_sales:900,debts_received:0,stock_bought:0,business_expenses:245,savings_held:0},
  revenue:900,cost:500,gross:400,expenses:595,profit:2605,client_income:3000,client_income_other:{USD:500},client_owed:3500,client_owed_other:{},refunds:200,refunds_other:{},to_pay_back:395,wear:1000,profit_after_wear:1605,
  split:[{name:'Reinvestment',share:40,amount:1042},{name:'Personal income',share:30,amount:781.5},{name:'Business reserve',share:20,amount:521},{name:'Unallocated profit',share:10,amount:260.5}],customers_owe:0,with_sellers:0,to_collect:0,stock_value:0},
 funds:[],events:[{at:now,app:'Expenses',kind:'expense_paid_back',details:{amount:45},actor:'Mensah Augustus'}]};
var BOOK={month:mon,from:mon+'-01',to:inDays(0),lines:[{day:inDays(0),dir:'in',what:'Client payment',category:'Client payments',amount:3000,currency:'GHS',source:'Invoicing',note:'LZ-0009 · Logo and brand kit',ref:'p1'},
 {day:inDays(0),dir:'in',what:'Client payment',category:'Client payments',amount:500,currency:'USD',source:'Invoicing',note:'LZ-0008 · Set-up',ref:'p2'},
 {day:inDays(0),dir:'in',what:'Shop sale',category:'Shop sales',amount:900,currency:'GHS',source:'Point of Sale',note:'Massage gun × 2',ref:'s1'},
 {day:inDays(-1),dir:'out',what:'Expense',category:'Transport',amount:45,currency:'GHS',source:'Expenses',note:'Taxi to Osu · Osu Spa website · to pay back',ref:'e41'},
 {day:inDays(-2),dir:'out',what:'Refund to a client',category:'Refunds',amount:200,currency:'GHS',source:'Invoicing',note:'LZ-0009 · Logo dropped',ref:'r1'},
 {day:inDays(-3),dir:'out',what:'Expense',category:'Printing',amount:350,currency:'GHS',source:'Expenses',note:'Flyers · to pay back',ref:'e43'}],
 pnl:{shop_sales:900,client_payments:3000,refunds:200,income:3700,cost_of_goods:500,gross:3200,expenses:595,by_category:[{category:'Printing',amount:350},{category:'Fuel',amount:200},{category:'Transport',amount:45}],profit:2605,wear:1000,profit_after_wear:1605,other_currencies:{client_payments:{USD:500},refunds:{}}}};
var PLAN={id:5,title:'January plan',period_start:mon+'-01',target_profit:3000,currency:'GHS',status:'approved',created_by:'u1',expenses:[{label:'Transport',amount:50},{label:'Fuel',amount:180},{label:'Rent',amount:1500}]};
var BC={can_manage:true,can_review:true,me:'u1',sole_reviewer:true,can_actuals:true,categories:['Transport','Fuel','Printing'],plans:[PLAN],events:[]};
var BA={plan_id:5,title:'January plan',status:'approved',from:mon+'-01',to:mon+'-28',days_in:31,days_gone:new Date().getDate(),when:'current',
 lines:[{label:'Transport',budget:50,actual:45,used:90,state:'near'},{label:'Fuel',budget:180,actual:200,used:111,state:'over'},{label:'Rent',budget:1500,actual:0,used:0,state:'ok'}],
 not_planned:[{category:'Printing',actual:350}],budget_total:1730,actual_total:595,target_profit:3000,actual_profit:2605};
var FA={can_manage:true,can_dispose:true,wear_month:1000,
 assets:[{id:1,reference:'A-001',name:'Delivery van',category:'Vehicles',tag:'',serial_number:'',currency:'GHS',acquisition_date:inDays(-60),acquisition_cost:60000,salvage_value:12000,useful_life_months:48,depreciation_method:'straight_line',location:'Amasaman',custodian:'Kofi Boateng',status:'active',vehicle_id:1,vehicle:'GT-1234-24 · Toyota Hiace'},
  {id:2,reference:'A-002',name:'Office laptop',category:'IT equipment',tag:'',serial_number:'',currency:'GHS',acquisition_date:inDays(-200),acquisition_cost:9000,salvage_value:0,useful_life_months:36,depreciation_method:'straight_line',location:'Office',custodian:'Esi Owusu',status:'active',vehicle_id:null,vehicle:null}],
 vehicles:[{id:1,plate:'GT-1234-24',make_model:'Toyota Hiace',asset:'A-001'},{id:2,plate:'GR-55-23',make_model:'Honda motorbike',asset:null}],events:[{reference:'A-001',event_type:'vehicle_linked',note:'Linked to Fleet vehicle GT-1234-24.',created_at:now}]};
var TS={from:mon+'-01',to:inDays(0),total_minutes:1500,billable_minutes:1200,by_project:[],by_person:[],to_bill:[{project_id:31,name:'Osu Spa website',client:'Osu Spa',minutes:840,rate_cents:15000,currency:'GHS',amount_cents:210000},{project_id:4,name:'Abina Community Farm',client:'Abina',minutes:360,rate_cents:null,currency:'GHS',amount_cents:null}]};
var q=function(data){var p=new Proxy(function(){},{get:function(t,k){if(k==='then')return function(a,b){return Promise.resolve({data:data,error:null,count:Array.isArray(data)?data.length:0}).then(a,b)};if(k==='single'||k==='maybeSingle')return function(){return q(Array.isArray(data)?(data[0]||null):data)};return function(){return p}},apply:function(){return p}});return p};
window.supabase.createClient=function(){var c=oc.apply(this,arguments),or=c.rpc.bind(c),of=c.from.bind(c);
 c.rpc=function(n,a){window.__RPC.push([n,a]); var R=function(d){return Promise.resolve({data:d,error:null})};
  if(n==='sm_context')return R(SM); if(n==='acc_book')return R(BOOK); if(n==='budget_context')return R(BC); if(n==='budget_actuals')return R(BA);
  if(n==='fa_context')return R(FA); if(n==='ts_report')return R(TS);
  if(n==='exp_add'||n==='exp_pay_back'||n==='exp_attach_receipt'||n==='fa_link_vehicle')return R(99);
  return or(n,a)};
 c.from=function(t){
  if(t==='invoices')return {select:function(){return q(INV)},insert:function(row){window.__INS.push(row);return q(null)}};
  if(t==='projects')return q(PROJ); if(t==='billing_adjustments')return q([]); if(t==='profiles')return q(PROF);
  if(t==='payments')return q([{id:3,invoice_id:11,client_id:'c2',method:'momo',amount_cents:100000,currency:'GHS',status:'confirmed',created_at:now,invoices:{id:11,description:'Website deposit',amount_cents:300000,paid_cents:100000,currency:'GHS'}}]);
  return of(t)};
 c.storage={from:function(){return {upload:function(p){window.__UP.push(p);return Promise.resolve({data:{path:p},error:null})},createSignedUrl:function(){return Promise.resolve({data:{signedUrl:'about:blank'},error:null})},createSignedUrls:function(){return Promise.resolve({data:[],error:null})}}}};
 return c};})();`;
const MIME = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.json': 'application/json', '.webmanifest': 'application/json', '.woff2': 'font/woff2' };
const srv = http.createServer((q, r) => { const f = path.join(ROOT, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { if (e) { r.writeHead(404); r.end(); } else { r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(d); } }); }).listen(8781);
const b = await puppeteer.launch({ executablePath: await chromium.executablePath(), args: [...chromium.args, '--no-sandbox'], headless: true });
const R = []; const ok = (n, c, i = '') => R.push([n, !!c, i]); const wait = (ms) => new Promise(r => setTimeout(r, ms));
const pg = await b.newPage(); await pg.setBypassServiceWorker(true); await pg.setViewport({ width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
const errs = []; pg.on('pageerror', e => errs.push(String(e.stack || e).slice(0, 400))); await pg.setRequestInterception(true);
await pg.evaluateOnNewDocument(() => { window.__ROLE = 'owner'; });
pg.on('request', rq => { const u = rq.url();
  if (/supabase\.js/.test(u)) return rq.respond({ contentType: 'application/javascript', body: BASE + EXTRA });
  if (/supabase\.co/.test(u)) return rq.respond({ contentType: 'application/json', body: '{}' });
  if (!u.startsWith('http://localhost:8781') && !u.startsWith('data:') && !u.startsWith('about:')) return rq.abort();
  rq.continue(); });
await pg.goto('http://localhost:8781/admin.html', { waitUntil: 'domcontentloaded' }); await wait(3200);
const go = async (key) => { await pg.evaluate((k) => { var x = document.createElement('button'); x.dataset.go = k; x.hidden = true; document.body.appendChild(x); x.click(); x.remove(); }, key); await wait(1500); };
const txt = (sel) => pg.evaluate((s) => (document.querySelector(s) || {}).innerText || '', sel);
const all = (sel) => pg.evaluate((s) => ((document.querySelector(s) || {}).textContent || '').replace(/\s+/g, ' '), sel); // includes folded table details
const tap = async (sel) => { const f = await pg.evaluate((s) => { var x = document.querySelector(s); if (x) x.click(); return !!x; }, sel); if (!f) ok('found ' + sel, false); await wait(1000); return f; };
const noSide = () => pg.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1);
const shot = (n, full) => pg.screenshot({ path: OUT + '/' + n + '.png', fullPage: !!full });
const top = () => pg.evaluate(() => window.scrollTo(0, 0));
const dlg = () => pg.evaluate(() => { var d = [].slice.call(document.querySelectorAll('.lz-dlg-wrap:not(.lz-pick-wrap) .lz-dlg')).pop(); return d ? d.textContent.replace(/\s+/g, ' ') : ''; });
const closeDlg = async () => { await pg.keyboard.press('Escape'); await wait(600); await pg.evaluate(() => document.querySelectorAll('.lz-dlg-wrap').forEach(function (w) { w.remove(); })); };

// 1 the menu: Accounting has the money screens, Invoicing has the billing screens
const menu = await pg.evaluate(() => { var o = {}; document.querySelectorAll('[data-go]').forEach(function (x) { o[x.dataset.go] = 1; }); return o; });
const depts = await pg.evaluate(() => document.documentElement.innerHTML.includes("'billx:inv', 'billx:bal', 'billx:adj', 'pos:debts'"));
ok('menu: Invoicing holds All invoices, balances, adjustments and shop debts', depts);

// 2 Invoicing home
await go('payments'); let t = await txt('[data-panel="payments"]');
ok('Invoicing home: New invoice and All invoices', t.includes('New invoice') && t.includes('All invoices'), t.slice(0, 600));
await top(); await shot('1-invoicing-home');

// 3 All invoices
await go('billx:inv'); t = await txt('#bx-view');
ok('All invoices: ageing tiles', t.includes('Not late yet') && t.includes('1 to 30 days late') && t.includes('Over 60 days late'), t.slice(0, 500));
ok('All invoices: overdue first with days late', /LZ-0012[\s\S]*4[56] days late/.test(t) && t.indexOf('LZ-0012') < t.indexOf('LZ-0010'), t.slice(0, 900));
ok('All invoices: paid and cancelled shown', t.includes('Paid') && t.includes('Cancelled'));
ok('All invoices: tabs are one sideways row', await pg.evaluate(() => !!document.querySelector('#bx-view nav.own-tabs [data-bx-tab="inv"][aria-current="page"]')));
ok('All invoices: hours to bill from Timesheets', t.includes('Hours to bill this month') && t.includes('Make invoice') && t.includes('no rate set on the project yet'), t.slice(-600));
ok('All invoices: no sideways page scroll', await noSide());
await top(); await shot('2-all-invoices', true);
await pg.select('#bx-view select[data-bx-show]', 'late'); await wait(700); t = await txt('#bx-view');
ok('All invoices: Overdue filter keeps the two late ones', t.includes('LZ-0012') && t.includes('LZ-0011') && !t.includes('LZ-0010 ·'), t.slice(0, 900));
await pg.select('#bx-view select[data-bx-show]', 'all'); await wait(700);
await pg.evaluate(() => document.querySelectorAll('.lz-pick-wrap').forEach(function (w) { w.remove(); }));
await tap('#bx-view [data-bx-new][data-bx-project="31"]'); t = await dlg();
ok('New invoice from hours: project, description and amount filled', t.includes('New invoice') && t.includes('No email or message is sent') && await pg.evaluate(() => { var f = document.querySelector('.lz-dlg-wrap [name=amount]'); return f && f.value === '2100.00'; }), t.slice(0, 500));
await shot('3-new-invoice-from-hours');
await pg.evaluate(() => { var b = [].slice.call(document.querySelectorAll('button')).filter(function (x) { return /^\s*Add invoice\s*$/.test(x.textContent) && x.offsetParent; })[0]; if (b) b.click(); }); await wait(1200);
const ins = await pg.evaluate(() => window.__INS);
ok('New invoice: added on project 31 for GH₵2,100', ins.length === 1 && ins[0].project_id === 31 && ins[0].amount_cents === 210000 && ins[0].currency === 'GHS', JSON.stringify(ins));

// 4 Accounting
await go('money'); t = await txt('[data-panel="money"]');
ok('Accounting home: Money book start card', t.includes('Money book') && t.includes('Profit this month'), t.slice(0, 600));
await tap('#money-root [data-sm-tab="profit"]'); await wait(900); t = await txt('#money-root');
ok('Profit & loss: statement lines', t.includes('Refunds to clients') && t.includes('Gross profit') && t.includes('Expense: Printing') && t.includes('Wear and tear of fixed assets (estimate)') && t.includes('Profit after wear and tear'), t.slice(0, 1200));
ok('Profit & loss: USD listed, not converted', t.includes('USD 500'), t.slice(0, 1400));
ok('Profit & loss: print button', t.includes('Print or save as PDF'));
ok('Accounting: no sideways page scroll', await noSide());
await top(); await shot('4-profit-and-loss', true);
await tap('#money-root [data-sm-tab="book"]'); await wait(700); t = await txt('#money-root');
ok('Money book: money in and out with sources', t.includes('Money in') && t.includes('Money out') && t.includes('Shop sale') && t.includes('Refund to a client') && t.includes('to pay back'), t.slice(0, 1200));
await top(); await shot('5-money-book', true);

// 5 Expenses
await go('expenses'); await tap('#exp-root [data-sm-act="expense"]'); t = await dlg();
ok('Record an expense: who paid, project and receipt photo', t.includes('Who paid') && t.includes('For a project') && t.includes('Receipt photo'), t.slice(0, 800));
ok('Record an expense: receipt is a file picker for photos and PDFs', await pg.evaluate(() => { var f = document.querySelector('input[type=file][name=receipt]'); return !!f && f.accept === 'image/*,application/pdf'; }));
ok('Record an expense: category suggestions', await pg.evaluate(() => { var i = document.querySelector('input[name=category]'); var l = i && i.list; return !!l && [].slice.call(l.options).some(function (o) { return o.value === 'Fuel'; }); }));
await pg.type('.lz-dlg-wrap input[name=category]', 'Transport'); await pg.type('.lz-dlg-wrap input[name=amount]', '45');
await pg.select('.lz-dlg-wrap select[name=paid]', 'pocket'); await pg.select('.lz-dlg-wrap select[name=project]', '31');
await pg.evaluate(() => document.querySelectorAll('.lz-pick-wrap').forEach(function (w) { w.remove(); }));
await shot('6-record-expense-dialog');
const fh = await pg.$('.lz-dlg-wrap input[type=file][name=receipt]'); fs.writeFileSync('/tmp/receipt.jpg', Buffer.from([0xff, 0xd8, 0xff, 0xd9])); await fh.uploadFile('/tmp/receipt.jpg'); await wait(300);
await pg.evaluate(() => { var b = [].slice.call(document.querySelectorAll('.lz-dlg-wrap button')).filter(function (x) { return /Save expense/.test(x.textContent); })[0]; if (b) b.click(); }); await wait(1800);
const saveErr = await dlg();
const ea = await pg.evaluate(() => window.__RPC.filter(x => x[0] === 'exp_add').map(x => x[1])), up = await pg.evaluate(() => window.__UP);
ok('Record an expense: receipt uploaded into own folder, then saved with project and pocket', up.length === 1 && /^u1\/\d+-[a-z0-9]+\.jpg$/.test(up[0]) && ea.length === 1 && ea[0].receipt_ === up[0] && ea[0].project_ === 31 && ea[0].out_of_pocket_ === true, JSON.stringify([up, ea, saveErr.slice(0, 400)]));
await closeDlg();
await tap('#exp-root [data-sm-tab="all"]'); t = await all('#exp-root');
ok('Expenses list: receipt buttons and To pay back pill', t.includes('See receipt') && t.includes('Add receipt') && t.includes('To pay back'), t.slice(0, 1200));
await top(); await shot('7-expenses-list', true);
await tap('#exp-root [data-sm-tab="payback"]'); t = await txt('#exp-root');
ok('To pay back: list with Mark paid back', t.includes('Still to pay back') && t.includes('GH₵395.00') && t.includes('Mark paid back') && t.includes('does not send money'), t.slice(0, 900));
await top(); await shot('8-to-pay-back', true);
await tap('#exp-root [data-sm-act="exp-payback"][data-id="41"]'); t = await dlg();
ok('Mark paid back: says HQ only records it', t.includes('Mark GH₵45.00 paid back to Esi Owusu?') && t.includes('HQ only records this'), t.slice(0, 500));
await shot('9-mark-paid-back');
await closeDlg();

// 6 Budgets
await go('budget'); await tap('#budget-root [data-btab="actual"]'); await wait(900); t = await txt('#budget-root');
ok('Actual vs budget: lines with near and over', t.includes('Near the limit · 90%') && t.includes('Over · 111%') && t.includes('Spent but not in this budget') && t.includes('Printing'), t.slice(0, 1400));
ok('Actual vs budget: warning line', t.includes('2 lines are near or over budget: Transport, Fuel.'), t.slice(0, 900));
ok('Budgets: tab row is one sideways row', await pg.evaluate(() => !!document.querySelector('#budget-root nav.own-tabs [data-btab="actual"]')));
await top(); await shot('10-actual-vs-budget', true);
await tap('#budget-root [data-btab="profit"]'); t = await txt('#budget-root');
ok('Budgets: illustrative example gone, categories suggested', !t.includes('Regression example') && await pg.evaluate(() => !!document.querySelector('#budget-root datalist#bp-cats option[value="Fuel"]')));

// 7 Fixed Assets
await go('fixedassets'); await wait(700); t = await all('#fa-root');
ok('Fixed Assets: wear and tear this month and the van\'s plate', t.includes('Wear and tear this month') && t.includes('Fleet vehicle: GT-1234-24 · Toyota Hiace'), t.slice(0, 1400));
ok('Fixed Assets: link form offers the free motorbike, not the van already linked', await pg.evaluate(() => { var s = document.querySelector('form.fa-vehicle[data-asset="2"] select'); if (!s) return false; var o = [].slice.call(s.options); return o.some(function (x) { return /GR-55-23/.test(x.text) && !x.disabled; }) && o.some(function (x) { return /GT-1234-24/.test(x.text) && x.disabled; }); }));
ok('Fixed Assets: tabs are one sideways row', await pg.evaluate(() => !!document.querySelector('#fa-root nav.own-tabs [data-fa-tab="register"]')));
await pg.evaluate(() => { document.querySelectorAll('#fa-root details').forEach(function (d) { if (!d.querySelector('#fa-new')) d.open = true; }); document.querySelectorAll('#fa-root [aria-expanded="false"]').forEach(function (x) { if (!x.closest('details') || !x.closest('details').querySelector('#fa-new')) x.click(); }); }); await wait(600);
await pg.evaluate(() => { var c = document.querySelector('form.fa-vehicle'); if (c) (c.closest('article') || c).scrollIntoView(); window.scrollBy(0, -140); }); await wait(300);
await shot('11-fixed-assets-vehicle');

const mine = errs.filter(x => /stock-money|budgets-app|fixed-assets|lz-ui|admin\.html/.test(x));
ok('no page errors from the changed files', !mine.length, mine.join(' | '));
for (const [n, c, i] of R) console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : '  -> ' + String(i).slice(0, 700)));
console.log(R.filter(x => x[1]).length + '/' + R.length);
await b.close(); srv.close();
