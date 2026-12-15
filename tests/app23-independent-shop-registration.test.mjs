import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/proposals/app23-independent-shop-registry.sql', import.meta.url), 'utf8');
const doc = readFileSync(new URL('../docs/apps/app23-independent-shop-registration.md', import.meta.url), 'utf8');

test('commerce shop registration is a separate entity, not a website platform', () => {
  assert.match(sql, /create table public\.commerce_shops/);
  assert.doesNotMatch(sql, /references public\.platforms\s*\(/i);
  assert.match(sql, /website_builder_linked', false/);
});

test('a commerce shop and website may share a domain', () => {
  assert.match(sql, /commerce_shops_domain_key[\s\S]*?on public\.commerce_shops \(lower\(domain\)\)/);
  assert.doesNotMatch(sql, /references public\\.platforms\\s*\\(/i);
  assert.match(doc, /may intentionally share the same domain/);
});

test('registration never implies verified ownership or publication', () => {
  assert.match(sql, /default 'pending_verification'/);
  assert.match(sql, /Registration never implies domain ownership/);
  assert.match(doc, /Domain verification \(DNS\/HTTP challenge\)/);
});

test('shop history is append-only and registration/listing RPCs are permission gated', () => {
  assert.match(sql, /commerce_shop_events_no_update/);
  assert.match(sql, /pf_manager\('marketplace'\)/);
  assert.match(sql, /pf_viewer\(\)/);
  assert.match(sql, /grant execute on function public\.ec_shop_register\(jsonb\), public\.ec_shop_list\(\) to authenticated/);
});
