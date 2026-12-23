import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),wa=read('../assets/whatsapp-app.js'),st=read('../assets/hq-studio-app.js');
const sql=read('../supabase/migrations/20261222080000_app41_52_whatsapp_studio.sql');
const fn=name=>{const i=sql.indexOf('function public.'+name+'(');assert.ok(i>0,name);return sql.slice(i,sql.indexOf('$$;',sql.indexOf('$$',i)+2));};
// load a screen script with just enough of LZ to reach its pure helpers
function load(src,name){const w={LZ:{sb:{},esc:String,ui:{for:()=>({})},cfg:{}}};const ctx={window:w,document:{addEventListener(){}},console};vm.runInNewContext(src,ctx);return w[name];}

test('WhatsApp and Studio are built apps with their own panel, route, script and staff menu entry',()=>{
 assert.ok(admin.includes("[41, 'WhatsApp', 'phone', ['whatsapp']"));assert.ok(admin.includes("[52, 'Business overview', 'blocks', ['hqstudio']"));
 assert.ok(admin.includes('id="whatsapp-root"'));assert.ok(admin.includes('id="hqstudio-root"'));
 assert.ok(admin.includes('assets/whatsapp-app.js?v=1'));assert.ok(admin.includes('assets/hq-studio-app.js?v=1'));
 assert.ok(admin.includes("tab === 'whatsapp' && window.LZWhatsApp"));assert.ok(admin.includes("tab === 'hqstudio' && window.LZHqStudio"));
 assert.ok(admin.includes("if (hasPerm('whatsapp.log')) html ="));assert.ok(admin.includes("if (hasPerm('studio.view')) html ="));
 assert.ok(admin.includes("tab === 'studio' && window.LZStudio"),'AI Studio keeps its own route');
});
test('WhatsApp opens a free wa.me chat and never uses a paid service',()=>{
 const W=load(wa,'LZWhatsApp');
 assert.equal(W.digits('+233 53 872 9743'),'233538729743');assert.equal(W.digits('053 872 9743'),'233538729743');
 assert.equal(W.link('0538729743','Hello there'),'https://wa.me/233538729743?text=Hello%20there');
 assert.equal(W.link('233538729743',''),'https://wa.me/233538729743');assert.equal(W.link('12345','x'),'');
 assert.ok(!/graph\.facebook|whatsapp\/v\d|cloud api|messages\.send/i.test(wa+sql),'no WhatsApp Business API');
 assert.ok(wa.includes("rpc('whatsapp_log_add'"));assert.ok(wa.includes('LZChatWith(S.client)'));
});
test('the WhatsApp log is kept: closed table, guarded rows, checked functions',()=>{
 assert.ok(sql.includes('alter table public.hq_whatsapp_log enable row level security'));
 assert.ok(sql.includes('revoke all on public.hq_whatsapp_log from public,anon,authenticated'));
 assert.ok(sql.includes('hq_whatsapp_log_guard before update or delete'));
 assert.ok(fn('wa_can').includes("a.app_no=41 and a.is_enabled"));assert.ok(fn('wa_can').includes("has_permission('whatsapp.log')"));
 for(const f of ['whatsapp_context','whatsapp_log_add','whatsapp_log_void'])assert.ok(fn(f).includes('if not public.wa_can() then raise exception'),f);
 assert.ok(fn('whatsapp_log_void').includes("gov_log('whatsapp_log.voided'"));
});
test('Studio only reads: it asks a business for summary and list, never anything else',()=>{
 const S=load(st,'LZHqStudio');
 assert.equal(S.reads.join(','),'summary,list');
 assert.equal(S.readable('summary'),true);assert.equal(S.readable('list'),true);
 for(const a of ['set','decide','reply','open','update'])assert.equal(S.readable(a),false,a);
 const calls=[...st.matchAll(/read\([^)]*,'([a-z_]+)'\)/g)].map(m=>m[1]);
 assert.ok(calls.length>=2);assert.ok(calls.every(a=>a==='summary'||a==='list'),calls.join());
 assert.ok(!/door_url|rest\/v1\/rpc/.test(st),'never reaches a business database directly');
 const c=fn('studio_context');assert.ok(c.includes('if not public.st_can() then raise exception'));
 assert.ok(!/\b(insert|update|delete)\b/i.test(c));assert.ok(c.includes('public.bz_can(b.key,p.part)'));
 assert.ok(fn('st_can').includes("a.app_no=52 and a.is_enabled"));assert.ok(fn('st_can').includes("has_permission('studio.view')"));
});
test('function access is closed to visitors',()=>{
 assert.match(sql,/from public,anon;\s*grant execute/);
 assert.ok(sql.includes("revoke all on function public.hq_whatsapp_log_guard() from public,anon,authenticated"));
});
