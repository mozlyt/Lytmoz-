import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/backup-app.js'),sql=read('../supabase/migrations/20261222050200_app76_backup_recovery.sql');
const fn=name=>{const i=sql.indexOf('function public.'+name+'(');assert.ok(i>0,name);return sql.slice(i,sql.indexOf('$$;',sql.indexOf('$$',i)+2));};

test('Backup & Recovery is a built app with its own panel, route and script, and no staff menu entry',()=>{
 assert.ok(admin.includes("[76, 'Backup & Recovery', 'db', ['backup']"));assert.ok(admin.includes('data-panel="backup"'));assert.ok(admin.includes('id="bk-root"'));
 assert.ok(admin.includes('assets/backup-app.js'));assert.ok(admin.includes("tab === 'backup' && window.LZBackup"));
 assert.ok(!admin.includes('data-go="backup">'),'owner-only: not added to the staff menu');
});
test('only three apps are still planned: WhatsApp, Studio and Email & Inbox',()=>{
 const planned=[...admin.matchAll(/\[(\d+), '([^']+)', '[a-z-]+', \[\]/g)].map(m=>m[2]);
 assert.deepEqual(planned.sort(),['Email & Inbox','Studio','WhatsApp']);
});
test('every Backup function is for the owner only',()=>{
 for(const f of ['bk_context','bk_create','bk_download','bk_remove','bk_restore_preview','bk_restore'])assert.ok(fn(f).includes("if auth.uid() is null or not public.is_admin() then raise exception 'Backup & Recovery is for the owner.'"),f);
 assert.ok(sql.includes('revoke all on public.hq_backups,public.hq_backup_events from public,anon,authenticated'));
 assert.ok(sql.includes('alter table public.hq_backups enable row level security'));assert.ok(sql.includes('before update or delete on public.hq_backup_events'));
});
test('a backup leaves secret-looking columns out and is capped at five stored copies',()=>{
 assert.ok(fn('bk_secret_column').includes('(token|secret|secret_id|password|passcode|p256dh|auth_key|endpoint|private_key|api_key)$'));
 const c=fn('bk_create');assert.ok(c.includes('to_jsonb(x) - $1'));assert.ok(c.includes(">=5 then raise exception"));assert.ok(c.includes('pg_advisory_xact_lock'));assert.ok(c.includes("sha256(convert_to(body::text,'UTF8'))"));
});
test('a restore needs the typed confirmation, only adds missing rows and never touches access tables',()=>{
 const r=fn('bk_restore');
 assert.ok(r.includes("coalesce(confirm_,'') is distinct from 'RESTORE '||coalesce(table_,'')"));
 assert.ok(r.includes('where not exists (select 1 from public.%1$I t where t.id=r.id) on conflict do nothing'));
 assert.doesNotMatch(r,/\b(update|delete)\s+(from\s+)?public\.%/i);
 assert.ok(r.includes('public.bk_restorable(table_)'));
 const ok=fn('bk_restorable');for(const t of ["'profiles'","'staff'","'permission_grants'","'positions'","'position_assignments'","'organization_members'","'activity_logs'"])assert.ok(ok.includes(t),t);
 assert.ok(ok.includes("t !~ '^(gov_|owner_|hq_push_)'"));assert.ok(ok.includes('public.bk_secret_column(a.attname)'));
 assert.ok(fn('bk_restore_preview').includes("'confirm_text','RESTORE '||table_"));
});
test('every step is kept in the backup history and the security log',()=>{
 for(const e of ["'backup.create'","'backup.download'","'backup.remove'","'backup.restore'"])assert.ok(sql.includes(e),e);
 for(const e of ["'created'","'downloaded'","'removed'","'restore_previewed'","'restored'","'restore_failed'"])assert.ok(sql.includes('values(out_id,'+e)||sql.includes('values(id_,'+e),e);
});
test('the screen confirms by typing before removing or restoring, and names the file by date',()=>{
 assert.ok(app.includes("typeToConfirm:'REMOVE'"));assert.ok(app.includes('typeToConfirm:pv.confirm_text'));
 assert.ok(app.includes("LZ.ui.for('Backup & Recovery', 'db')"));assert.doesNotMatch(app,/(^|[^.\w])(prompt|alert|confirm)\s*\(/m);
 const ctx={document:{addEventListener(){},getElementById(){return null;}},Date,URL,Blob:function(){}};ctx.window=ctx;ctx.window.LZ={sb:{},esc:String,ui:{for(){return {};}}};vm.runInNewContext(app,ctx);
 assert.equal(ctx.window.LZBackup.fileName('2026-12-22T04:15:00Z'),'lytmoz-backup-20261222-0415.json');
});
