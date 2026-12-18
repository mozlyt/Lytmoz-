import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/product-lifecycle-app.js'),sql=mig('_app64_product_lifecycle.sql');
test('App 64 is registered in the catalogue with its own panel, script, route and permissions',()=>{assert.ok(admin.includes("[64, 'Product Lifecycle (PLM)'"));assert.ok(admin.includes('data-panel="plm"'));assert.ok(admin.includes('assets/product-lifecycle-app.js'));assert.ok(admin.includes('LZPLM.open(sub)'));assert.ok(admin.includes('plm.view'));});
test('product identity and revision records enforce uniqueness and bounded fields',()=>{assert.ok(sql.includes('product_code text not null unique'));assert.ok(sql.includes('unique(product_id,revision)'));assert.ok(sql.includes('revision text not null'));assert.ok(sql.includes('specification jsonb'));});
test('BOM lines are version-scoped, validated and editable only in draft revisions',()=>{assert.ok(sql.includes('unique(version_id,line_no)'));assert.ok(sql.includes('quantity numeric(16,4) not null check(quantity>0'));assert.ok(sql.includes("v_status is distinct from 'draft'"));assert.ok(sql.includes('plm_bom_line_save'));});
test('engineering changes require a draft target and match the current source revision',()=>{assert.ok(sql.includes('plm_change_submit'));assert.ok(sql.includes('from_version_id_ is distinct from current_id'));assert.ok(sql.includes("status='draft' for update"));});
test('engineering change review blocks self-approval and only approved changes can be implemented',()=>{assert.ok(sql.includes('c.submitted_by=auth.uid()'));assert.ok(sql.includes('Only an approved change can be implemented.'));assert.ok(sql.includes('plm_change_review'));assert.ok(sql.includes('plm_change_implement'));});
test('product lifecycle history is append-only and tables are not directly exposed',()=>{assert.ok(sql.includes('before update or delete on public.hq_plm_events'));assert.ok(sql.includes('enable row level security'));assert.ok(sql.includes('revoke all on public.hq_plm_products'));});
test('PLM is separated from stock, warehouse and production execution',()=>{assert.ok(app.includes('does not manage on-hand stock'));assert.ok(app.includes('warehouse movements, purchasing or production execution'));});
test('PLM workspace uses inline interactions rather than native browser dialogs',()=>{assert.doesNotMatch(app,/\b(prompt|alert|confirm)\s*\(/);});

test('Wave 4: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app64_product_lifecycle.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
