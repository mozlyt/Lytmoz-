import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/shipping-delivery-app.js'),sql=mig('_app66_shipping_delivery.sql');
test('App 66 has a dedicated HQ panel, script, route and permission-gated navigation',()=>{assert.ok(admin.includes('[66, \'Shipping & Delivery\''));assert.ok(admin.includes('data-panel="shippingdelivery"'));assert.ok(admin.includes('assets/shipping-delivery-app.js'));assert.ok(admin.includes('LZShippingDelivery.open(sub)'));assert.ok(admin.includes('deliveries.view'));});
test('dispatch records validate recipient, pickup, destination, rider and optional order reference',()=>{assert.ok(sql.includes('recipient_contact text not null'));assert.ok(sql.includes('pickup_address text not null'));assert.ok(sql.includes('delivery_address text not null'));assert.ok(sql.includes('rider_name text not null'));});
test('delivery lifecycle uses controlled status transitions',()=>{for(const s of ['queued','assigned','picked_up','in_transit','delivered','failed','returned','cancelled'])assert.ok(sql.includes("'"+s+"'"));assert.ok(sql.includes('if not allowed then raise exception'));});
test('tracking history is append-only and direct table access is revoked',()=>{assert.ok(sql.includes('before update or delete on public.hq_delivery_events'));assert.ok(sql.includes('enable row level security'));assert.ok(sql.includes('revoke all on public.hq_delivery_jobs'));});
test('dispatch management requires staff (owner included) and the existing deliveries permission',()=>{assert.ok(sql.includes("public.has_permission('deliveries.manage')"));assert.ok(sql.includes('public.is_staff()'));assert.ok(!sql.includes("'delivery.manage'"));});
test('Shipping & Delivery remains separate from sales, inventory and invoicing execution',()=>{assert.ok(app.includes('does not create an order'));assert.ok(app.includes('inventory movements'));assert.ok(app.includes('delivery charges'));});
test('workspace uses the shared UI helper and avoids native browser dialogs',()=>{assert.ok(app.includes("LZ.ui.for('Shipping & Delivery', 'truck')"));assert.doesNotMatch(app,/\b(prompt|alert|confirm)\s*\(/);});

test('Wave 4: a job can be handed to someone with Shipping access, who is notified; My Day shows it',()=>{assert.ok(sql.includes('sd_job_assign'));assert.ok(sql.includes("has_permission_for(handler_,'deliveries.manage')"));assert.ok(sql.includes("'link', 'shippingdelivery'"));assert.ok(app.includes('sd-assign'));});

test('Wave 4: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app66_shipping_delivery.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
