import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/proposals/app23-independent-shop-market-source.sql', import.meta.url), 'utf8');
const registrySql = readFileSync(new URL('../supabase/proposals/app23-independent-shop-registry.sql', import.meta.url), 'utf8');
const verifySql = readFileSync(new URL('../supabase/proposals/app23-independent-shop-verification.sql', import.meta.url), 'utf8');
const ui = readFileSync(new URL('../assets/ecommerce-app.js', import.meta.url), 'utf8');
const edge = readFileSync(new URL('../supabase/functions/commerce-shop-verify/index.ts', import.meta.url), 'utf8');
const dns = readFileSync(new URL('../supabase/functions/commerce-shop-verify/dns.ts', import.meta.url), 'utf8');

test('verified independent shops can become catalogue sources without Website Builder records', () => {
  assert.match(sql, /commerce_shop_id bigint/);
  assert.match(sql, /kind in \('shop', 'registered_shop', 'connected', 'manual'\)/);
  assert.match(sql, /cs\.status <> 'verified'/);
  assert.match(sql, /cs\.client_id is distinct from p\.client_id/);
  assert.match(sql, /cs\.organization_id is distinct from p\.organization_id/);
  assert.match(sql, /'site', 'https:\/\/' \|\| cs\.domain/);
  assert.match(sql, /registered_shops/);
});

test('registered shops are scoped to the marketplace client and organization', () => {
  assert.match(sql, /cs\.client_id is distinct from p\.client_id/);
  assert.match(sql, /cs\.organization_id is distinct from p\.organization_id/);
  assert.match(sql, /cs\.client_id is not distinct from p\.client_id/);
  assert.match(sql, /cs\.organization_id is not distinct from p\.organization_id/);
});

test('market sync reuses the existing public Shopify and WooCommerce reader', () => {
  assert.match(sql, /'kind', 'shop', 'type', cs\.catalog_provider/);
  assert.match(sql, /'site', 'https:\/\/' \|\| cs\.domain/);
  assert.match(ui, /kind: 'registered_shop'/);
});

test('the interface registers shops independently and shows DNS proof instructions', () => {
  assert.match(ui, /ec_shop_register/);
  assert.match(ui, /This is separate from Website Builder/);
  assert.match(ui, /dns_name/);
  assert.match(ui, /data-ec-verify/);
});

test('domain verification checks a fixed DNS-over-HTTPS resolver for the exact TXT value', () => {
  assert.match(verifySql, /_lytmoz-shop-verification\./);
  assert.match(verifySql, /grant execute on function public\.ec_shop_mark_verified\(bigint, uuid\) to service_role/);
  assert.match(edge, /https:\/\/cloudflare-dns\.com\/dns-query/);
  assert.match(dns, /Number\(answer\?\.type\) === 16/);
  assert.match(edge, /ec_shop_mark_verified/);
  assert.doesNotMatch(edge, /fetch\(.*challenge\.domain/);
});

test('the public client cannot directly mark a shop verified', () => {
  assert.match(verifySql, /revoke all on function public\.ec_shop_verification_info\(bigint\), public\.ec_shop_mark_verified\(bigint, uuid\), public\.ec_shop_list\(\) from public, anon, authenticated/);
  assert.match(verifySql, /grant execute on function public\.ec_shop_verification_info\(bigint\), public\.ec_shop_list\(\) to authenticated/);
});

test('shop registration derives tenant ownership from the selected marketplace', () => {
  assert.ok(registrySql.includes('ec_shop_register(pid bigint, f jsonb)'));
  assert.ok(registrySql.includes('public.mk_lock(pid)'));
  assert.ok(registrySql.includes('p.client_id, p.organization_id, cp, endpoint'));
  assert.ok(!registrySql.includes("nullif(f->>'client_id'"));
  assert.ok(!registrySql.includes("nullif(f->>'organization_id'"));
  // 31 Dec 2026: the form on the All marketplaces page sends no marketplace (ec_shop_register then takes the client
  // picked in the form); inside a marketplace it still sends that marketplace, whose client and organization win.
  assert.ok(ui.includes("rpc('ec_shop_register', { pid: S.view === 'detail' ? S.id : null"));
});

test('global shop registry is owner-only and staff use the marketplace-scoped result', () => {
  assert.ok(verifySql.includes("if not public.is_admin() then raise exception 'Use the marketplace-scoped shop list.'"));
  assert.ok(ui.includes("S.who && S.who.owner) tasks.push(rpc('ec_shop_list'"));
  assert.ok(ui.includes("var shopPanel = (S.who && S.who.owner)"));
  assert.ok(!ui.includes("S.who && S.who.marketplaces) tasks.push(rpc('ec_shop_list'"));
});
