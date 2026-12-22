import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),eq=read('../assets/equity-app.js'),esg=read('../assets/esg-app.js'),sql=read('../supabase/migrations/20261222050000_app38_39_equity_esg.sql');
// Load a screen script in a bare sandbox (no network, no DOM) and return what it puts on window.
function load(src,name){const ctx={document:{addEventListener(){},getElementById(){return null;}},Intl};ctx.window=ctx;ctx.window.LZ={sb:{},esc:String,ui:{for(){return {};}}};vm.runInNewContext(src,ctx);return ctx.window[name];}

test('Equity and ESG are built apps in the catalogue, each with its own panel, route and script',()=>{
 assert.ok(admin.includes("[38, 'Equity', 'pie', ['equity']"));assert.ok(admin.includes("[39, 'ESG', 'leaf', ['esg']"));
 for(const [k,root,g,src] of [['equity','eq-root','LZEquity','equity-app.js'],['esg','esg-root','LZEsg','esg-app.js']]){
  assert.ok(admin.includes('data-panel="'+k+'"'));assert.ok(admin.includes('id="'+root+'"'));assert.ok(admin.includes('assets/'+src));
  assert.ok(admin.includes("tab === '"+k+"' && window."+g));assert.ok(admin.includes('data-go="'+k+'"'));}
});
test('permissions are registered to apps 38 and 39 and every function checks them',()=>{
 for(const k of ["'equity.view'","'equity.manage'","'esg.view'","'esg.manage'"])assert.ok(sql.includes(k));
 assert.match(sql,/\('equity\.view','[^']+',38,'sensitive'\)/);assert.match(sql,/\('esg\.manage','[^']+',39,'normal'\)/);
 assert.ok(sql.includes('public.is_staff() and (public.is_admin() or case what'));
 for(const f of ['eq_context','eq_class_save','eq_holder_save','eq_record','esg_context','esg_metric_save','esg_goal_save','esg_goal_status','esg_entry_add']){
  const body=sql.slice(sql.indexOf('function public.'+f+'('));assert.match(body.slice(0,body.indexOf('end $$')),/public\.(eq|esg)_can\('(view|manage)'\)/,f);}
});
test('new tables have row-level security, are closed to direct access and are logged',()=>{
 for(const t of ['hq_eq_classes','hq_eq_holders','hq_eq_ledger','hq_esg_metrics','hq_esg_goals','hq_esg_entries']){
  assert.ok(sql.includes('alter table public.'+t+' enable row level security'),t);assert.ok(sql.includes('execute function public.log_activity()')&&sql.includes('on public.'+t+' for each row execute function public.log_activity()'),t);}
 assert.ok(sql.includes('revoke all on public.hq_eq_classes,public.hq_eq_holders,public.hq_eq_ledger from public,anon,authenticated'));
 assert.ok(sql.includes('revoke all on public.hq_esg_metrics,public.hq_esg_goals,public.hq_esg_entries from public,anon,authenticated'));
});
test('the share ledger and ESG entries are append-only',()=>{
 assert.ok(sql.includes('before update or delete on public.hq_eq_ledger'));assert.ok(sql.includes('before update or delete on public.hq_esg_entries'));
});
test('share changes respect authorized shares and balances, lock the class and go to the security trail',()=>{
 assert.ok(sql.includes("from public.hq_eq_classes where id=class_id_ for update"));
 assert.ok(sql.includes('public.eq_issued(class_id_)+shares_>c.authorized_shares'));assert.ok(sql.includes('if held<shares_ then'));
 assert.ok(sql.includes("effective_date_>current_date"));assert.ok(sql.includes("kind_='cancel' and char_length(btrim(coalesce(note_,'')))<3"));
 assert.ok(sql.includes("perform public.gov_log('equity.'||kind_,'allowed','warning'"));
 assert.ok(sql.includes('authorized_shares_<public.eq_issued(id_)'));
});
test('ESG corrections replace exactly one entry of the same metric, with a reason',()=>{
 assert.ok(sql.includes('supersedes bigint unique references public.hq_esg_entries(id)'));
 assert.ok(sql.includes('old.metric_id<>metric_id_'));assert.ok(sql.includes("Say why the entry is corrected."));
});
test('cap table: percentages of shares and of votes, sorted by size',()=>{
 const E=load(eq,'LZEquity');
 const t=E.capTable([{id:1,name:'A',kind:'person',holdings:[{class_id:1,shares:500}]},{id:2,name:'B',kind:'company',holdings:[{class_id:1,shares:450},{class_id:2,shares:200}]},{id:3,name:'C',kind:'person',holdings:[]}],
  [{id:1,votes_per_share:1},{id:2,votes_per_share:0}]);
 assert.equal(t.totalShares,1150);assert.equal(t.totalVotes,950);assert.equal(t.rows.map(r=>r.name).join(','),'B,A');
 assert.equal(t.rows[0].pct.toFixed(2),'56.52');assert.equal(t.rows[1].votePct.toFixed(2),'52.63');
 assert.equal(E.capTable([],[]).rows.length,0);
});
test('ESG progress: from baseline to target, either direction, and latest entry skips replaced ones',()=>{
 const G=load(esg,'LZEsg');
 assert.equal(G.progress({baseline:500,target:400},450,'lower'),50);
 assert.equal(G.progress({baseline:10,target:20},25,'higher'),100);
 assert.equal(G.progress({baseline:null,target:20},5,'higher'),25);
 assert.equal(G.progress({baseline:null,target:100},200,'lower'),50);
 assert.equal(G.progress({baseline:null,target:5},5,'none'),null);
 const l=G.latest([{id:1,metric_id:1,period_end:'2026-11-30',value:480,replaced:true},{id:2,metric_id:1,period_end:'2026-11-30',value:470,replaced:false},{id:3,metric_id:2,period_end:'2026-12-01',value:9}],1);
 assert.equal(l.id,2);
});
test('screens use the shared HQ dialogs and never the browser pop-ups',()=>{
 assert.ok(eq.includes("LZ.ui.for('Equity', 'pie')"));assert.ok(esg.includes("LZ.ui.for('ESG', 'leaf')"));
 for(const s of [eq,esg])assert.doesNotMatch(s,/(^|[^.\w])(prompt|alert|confirm)\s*\(/m);
 assert.ok(eq.includes('UI.confirm({title:what'));
});
