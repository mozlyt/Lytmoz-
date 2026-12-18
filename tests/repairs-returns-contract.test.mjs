import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/repairs-returns-app.js'),sql=mig('_app65_repairs_returns.sql');
test('App 65 has its own catalogue panel, route, script and permission-gated navigation',()=>{assert.ok(admin.includes("[65, 'Repairs & Returns'"));assert.ok(admin.includes('data-panel="repairsreturns"'));assert.ok(admin.includes('assets/repairs-returns-app.js'));assert.ok(admin.includes('LZRepairsReturns.open(sub)'));assert.ok(admin.includes('repairs.view'));});
test('case records distinguish returns from repairs and validate warranty and product identifiers',()=>{assert.ok(sql.includes("case_type in ('return','repair')"));assert.ok(sql.includes("warranty_status in ('unknown','in_warranty','out_of_warranty')"));assert.ok(sql.includes('product_code text not null'));});
test('return authorization decisions require reviewer permission',()=>{assert.ok(sql.includes("c.status='requested' and next_status_ in ('approved','rejected')"));assert.ok(sql.includes("public.has_permission('repairs.review')"));});
test('repair workflow enforces diagnosis, parts, repair, quality and hand-back transitions',()=>{for(const x of ["'diagnosing'","'awaiting_parts'","'in_repair'","'quality_check'","'ready'","'returned'"])assert.ok(sql.includes(x));assert.ok(sql.includes('if not allowed then raise exception'));});
test('case history is append-only and direct table access is revoked',()=>{assert.ok(sql.includes('before update or delete on public.hq_repairs_events'));assert.ok(sql.includes('enable row level security'));assert.ok(sql.includes('revoke all on public.hq_repairs_cases'));});
test('UI tracks returns and repairs separately and avoids duplicate inventory, finance and delivery execution',()=>{assert.ok(app.includes("['returns','Returns']"));assert.ok(app.includes("['repairs','Repairs']"));assert.ok(app.includes('does not issue refunds'));assert.ok(app.includes('does not replace Maintenance'));});
test('UI uses the shared inline interaction pattern without native dialogs',()=>{assert.ok(app.includes("LZ.ui.for('Repairs & Returns', 'wrench')"));assert.doesNotMatch(app,/\b(prompt|alert|confirm)\s*\(/);});

test('Wave 4: a case can be handed to someone with Repairs access, who is notified',()=>{assert.ok(sql.includes('rr_case_assign'));assert.ok(sql.includes("has_permission_for(handler_,'repairs.manage')"));assert.ok(sql.includes("'repairsreturns','normal'"));assert.ok(app.includes('rr-assign'));});

test('Wave 4: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app65_repairs_returns.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
