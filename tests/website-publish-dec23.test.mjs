// Website Builder real publishing (23 Dec 2026): the approved website goes on its own Cloudflare Pages project.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const r = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = r('supabase/migrations/20261223130000_hq_site_publish.sql');
const fn = r('supabase/functions/site-publish/index.ts');
const pub = r('supabase/functions/site-publish/publish.ts');
const ui = r('assets/site-publish.js');
const wb = r('assets/websites-app.js');
const admin = r('admin.html');
const site = r('site/index.html');

test('publishing runs as the person and saves with the service role only', () => {
  assert.match(sql, /function public\.pf_deploy_ticket[\s\S]*?public\.pf_lock\(pid\)/);
  assert.match(sql, /grant execute on function public\.pf_deploy_record\(bigint,boolean,text,text,text\) to service_role/);
  assert.match(sql, /revoke all on function public\.pf_deploy_record\(bigint,boolean,text,text,text\) from authenticated/);
  assert.match(sql, /revoke all on public\.platform_deploys from anon, authenticated/);
  assert.ok(fn.includes('asUser.rpc("pf_deploy_ticket"') && fn.includes('admin.rpc("pf_deploy_record"') && fn.includes('integration_secret'));
});

test('paused or unpublished websites show a not-available page, and one publish runs at a time', () => {
  assert.match(sql, /k := 'offline'/);
  assert.match(sql, /It is already being published/);
  assert.match(sql, /'deployed','deploy_failed','taken_offline'/);
});

test('Cloudflare Direct Upload follows the documented format', () => {
  assert.ok(pub.includes('/upload-token') && pub.includes('/pages/assets/check-missing') && pub.includes('/pages/assets/upload') && pub.includes('/pages/assets/upsert-hashes'));
  assert.ok(pub.includes('form.append("manifest", JSON.stringify(manifest))'));
  assert.ok(pub.includes('form.append("_headers", new Blob('));
  assert.ok(pub.includes('production_branch: "main"'));
});

test('Website Builder publishes to the own address and keeps Cloudflare in step', () => {
  assert.ok(wb.includes('window.LZPublish.slot(p)') && wb.includes('window.LZPublish.sync(pid)') && wb.includes('window.LZPublish.sync(wbS)'));
  assert.ok(admin.includes('assets/site-publish.js?v=2') && admin.includes('assets/websites-app.js?v=10'));
  assert.ok(ui.includes("'/functions/v1/site-publish'") && ui.includes('Cloudflare Pages: Edit'));
});

test('the old lytmoz.com/site link sends visitors to the own address', () => {
  assert.match(sql, /'home', \(select case when dm\.host is not null/);
  assert.ok(site.includes('location.replace(r.data.home'));
  assert.ok(site.includes('/^https:\\/\\/[a-z0-9.-]+$/.test(r.data.home)'));
});
