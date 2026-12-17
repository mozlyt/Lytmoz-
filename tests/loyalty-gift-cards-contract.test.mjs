import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readdirSync } from 'node:fs';
const mig=(suffix)=>{const d=new URL('../supabase/migrations/',import.meta.url);const f=readdirSync(d).filter(n=>n.endsWith(suffix));if(f.length!==1)throw new Error('expected one migration ending '+suffix+', found '+f.length);return readFileSync(new URL(f[0],d),'utf8');};

const read=p=>readFileSync(new URL(p,import.meta.url),'utf8');
const admin=read('../admin.html'),app=read('../assets/loyalty-gift-cards-app.js'),sql=mig('_app63_loyalty_gift_cards.sql');
test('App 63 has a dedicated HQ panel, script, route and permission-gated navigation',()=>{
 assert.ok(admin.includes("[63, 'Loyalty & Gift Cards'"));
 assert.ok(admin.includes('data-panel="loyalty"'));
 assert.ok(admin.includes('assets/loyalty-gift-cards-app.js'));
 assert.ok(admin.includes('LZLoyalty.open(sub)'));
 assert.ok(admin.includes('loyalty.view'));
});
test('loyalty members and rewards enforce bounded validated inputs',()=>{
 assert.ok(sql.includes("char_length(trim(name)) between 2 and 140"));
 assert.ok(sql.includes('points_required between 1 and 100000000'));
 assert.ok(sql.includes('loyalty_member_save'));
 assert.ok(sql.includes('loyalty_reward_save'));
});
test('points adjustments cannot create a negative balance and require a reason',()=>{
 assert.ok(sql.includes('current_points+points_<0'));
 assert.ok(sql.includes('points_=0'));
 assert.ok(sql.includes('loyalty_points_adjust'));
});
test('gift card redemption is ledger-based and cannot exceed current balance',()=>{
 assert.ok(sql.includes('loyalty_giftcard_redeem'));
 assert.ok(sql.includes('if amount_>bal then raise exception'));
 assert.ok(sql.includes("kind in ('issue','redeem','adjustment')"));
});
test('all ledger and event tables are protected and append-only',()=>{
 assert.ok(sql.includes('enable row level security'));
 assert.ok(sql.includes('revoke all on public.hq_loyalty_members'));
 assert.ok(sql.includes('before update or delete on public.hq_loyalty_points_ledger'));
 assert.ok(sql.includes('before update or delete on public.hq_giftcard_ledger'));
 assert.ok(sql.includes('before update or delete on public.hq_loyalty_events'));
});
test('RPCs require active staff and relevant permissions',()=>{
 assert.ok(sql.includes('public.is_staff()'));
 assert.ok(sql.includes('loyalty.manage'));
 assert.ok(sql.includes('loyalty.redeem'));
});
test('gift card interface does not collect payment or create public card codes',()=>{
 assert.ok(app.includes('does not collect payment or generate a redeemable public code'));
 assert.ok(app.includes('does not process customer payments'));
 assert.doesNotMatch(app,/\b(prompt|alert|confirm)\s*\(/);
 assert.doesNotMatch(app,/stripe|checkout|paymentIntent|access_token/i);
});

test('Wave 3: keys are registered to their app, the owner is admitted and anonymous visitors are refused',()=>{const q=mig('_app63_loyalty_gift_cards.sql');assert.match(q,/insert into public\.org_permissions\(key,description,app_no,sensitivity\)/);assert.doesNotMatch(q,/ap_active_staff/);assert.match(q,/from public, anon, authenticated;/);});
