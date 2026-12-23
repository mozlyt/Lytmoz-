import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261222070000_ai_studio_gemini.sql');
const fn = read('supabase/functions/ai-build/index.ts');
const js = read('assets/studio.js');
const html = read('admin.html');

test('Gemini is added without removing the existing providers', () => {
  assert.match(sql, /integrations_provider_check[\s\S]*'anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare'/);
  assert.match(sql, /ai_settings_default_provider_check[\s\S]*'anthropic', 'openai', 'gemini'/);
  assert.match(sql, /ai_builds_provider_check[\s\S]*'anthropic', 'openai', 'gemini'/);
  assert.match(sql, /add column if not exists gemini_model text not null default 'gemini-3\.8-flash'/);
  assert.doesNotMatch(sql, /drop table|drop column|delete from|truncate/i);
});

test('the Gemini key keeps the owner-only, authenticator and Vault rules', () => {
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner can connect services'/);
  assert.match(sql, /perform public\.owner_step_up\(\);/);
  assert.match(sql, /vault\.create_secret\(k,/);
  assert.match(sql, /right\(k, 4\)/);
  assert.match(sql, /provider in \('anthropic', 'openai', 'gemini'\) and secret_id is not null/);
  assert.doesNotMatch(js + html, /integration_secret|decrypted_secret/);
  assert.match(js, /type="password" name="key" autocomplete="new-password"/);
});

test('the server calls Gemini with the key in a header, keeps nothing at Google and parses usage', () => {
  assert.match(fn, /generativelanguage\.googleapis\.com\/v1beta\/interactions/);
  assert.match(fn, /"x-goog-api-key": key/);
  assert.match(fn, /store: false/);
  assert.match(fn, /total_input_tokens/);
  assert.match(fn, /total_thought_tokens/);
  assert.match(fn, /d\.status === "incomplete"/);
  assert.match(fn, /generativelanguage\.googleapis\.com\/v1beta\/models/);
  assert.doesNotMatch(fn, /[?&]key=/);
  assert.match(fn, /AI_PROVIDERS\.includes\(provider\)/);
});

test('AI & Integrations offers Gemini, its model and its prices', () => {
  assert.match(js, /key: 'gemini', name: 'Google Gemini'/);
  assert.match(js, /https:\/\/aistudio\.google\.com\/api-keys/);
  assert.match(js, /gemini: 'Gemini'/);
  assert.match(js, /gemini_model: f\.gm\.value\.trim\(\)/);
  assert.match(js, /gemini_in_cents: c\(f\.gin\.value\), gemini_out_cents: c\(f\.gout\.value\)/);
  assert.match(html, /assets\/studio\.js\?v=11/);
});
