// Contact forms on published websites (23 Dec 2026): visitors' forms reach HQ's Website Builder.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const r = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = r('supabase/migrations/20261223140000_hq_site_forms.sql');
const js = r('assets/site-forms.js');
const pub = r('supabase/functions/site-publish/publish.ts');
const fn = r('supabase/functions/site-publish/index.ts');
const site = r('site/index.html');
const ui = r('assets/site-publish.js');

test('visitors can only add a message; reading needs Website Builder access', () => {
  assert.match(sql, /revoke all on public\.platform_form_entries from anon, authenticated/);
  assert.match(sql, /grant execute on function public\.site_form_submit\(text,text,jsonb,text,text\) to anon, authenticated/);
  assert.match(sql, /revoke all on function public\.pf_form_entries\(bigint,int\), public\.pf_form_mark\(bigint,boolean\) from anon/);
  assert.match(sql, /function public\.pf_form_entries[\s\S]*?pf_manager/);
  assert.match(sql, /function public\.pf_form_mark[\s\S]*?pf_manager/);
});

test('spam is held back: trap field, a limit per hour, repeats from one address', () => {
  assert.match(sql, /hp_[\s\S]*?return true; end if; -- the trap field/);
  assert.match(sql, />= 60 then/);
  assert.match(sql, /interval '10 minutes'\) >= 3 then/);
  assert.match(sql, /status = 'live'/);
  assert.ok(js.includes("name = '_lz_hp'") || js.includes("i.name = '_lz_hp'"));
});

test('the script leaves forms that send elsewhere alone and never sends passwords or files', () => {
  assert.ok(js.includes("['submit', 'button', 'reset', 'file', 'password', 'image']"));
  assert.ok(js.includes("return !a || a === '#'"));
  assert.ok(js.includes('/rest/v1/rpc/site_form_submit'));
});

test('published pages and the lytmoz.com viewer load the forms script', () => {
  assert.ok(pub.includes('export function withForms') && pub.includes('https://lytmoz.com/assets/site-forms.js?v=1'));
  assert.ok(fn.includes('siteFiles(String(t.html || ""), String(t.slug || ""))'));
  assert.match(sql, /'slug', p\.slug,/);
  assert.ok(site.includes('allow-forms') && site.includes('assets/site-forms.js?v=1'));
});

test('Website Builder shows the messages', () => {
  assert.ok(ui.includes("sb.rpc('pf_form_entries'") && ui.includes("sb.rpc('pf_form_mark'") && ui.includes('Messages from the website'));
});
