import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const dir = 'supabase/templates/auth/';
const names = ['recovery', 'reauthentication', 'magic_link', 'confirmation', 'invite', 'email_change'];
const tpl = Object.fromEntries(names.map((n) => [n, read(dir + n + '.html')]));
const admin = read('admin.html');
const portal = read('portal.html');

test('every Supabase auth email has a branded template', () => {
  const files = readdirSync(new URL('../' + dir, import.meta.url)).filter((f) => f.endsWith('.html')).sort();
  assert.deepEqual(files, names.map((n) => n + '.html').sort());
  for (const [n, h] of Object.entries(tpl)) {
    assert.match(h, />LYTMOZ</, n);
    assert.doesNotMatch(h, /supabase/i, n + ' must not mention Supabase');
    assert.match(h, /Didn’t|Not expecting/, n + ' says what to do if you did not ask');
    assert.match(h, /info@lytmoz\.com/, n);
  }
});

test('links and codes come only from Supabase template variables', () => {
  for (const [n, h] of Object.entries(tpl)) {
    const hrefs = [...h.matchAll(/href="([^"]*)"/g)].map((m) => m[1]);
    for (const href of hrefs) assert.equal(href, '{{ .ConfirmationURL }}', n + ' has a typed-in link: ' + href);
    assert.doesNotMatch(h, /<img|src=|https?:\/\//i, n + ' must not load or link anything typed in');
    const vars = [...h.matchAll(/{{\s*([^}]*?)\s*}}/g)].map((m) => m[1]);
    for (const v of vars) assert.match(v, /^\.(Token|ConfirmationURL|Email|NewEmail)$/, n + ' uses unknown variable ' + v);
  }
});

test('the reset email carries the code, the link and the recovery steps', () => {
  const h = tpl.recovery;
  assert.match(h, /{{ \.Token }}/);
  assert.match(h, /{{ \.ConfirmationURL }}/);
  assert.match(h, /I have a reset code/);
  assert.match(h, /Forgot password\?/);
  assert.match(tpl.reauthentication, /{{ \.Token }}/);
  assert.match(tpl.email_change, /{{ \.NewEmail }}/);
});

test('HQ accepts a typed reset code and then asks for a new password', () => {
  assert.match(admin, /<button id="have-code"[^>]*>I have a reset code<\/button>/);
  assert.match(admin, /<form id="code-form"[^>]*hidden>[\s\S]*autocomplete="one-time-code"[\s\S]*<\/form>/);
  assert.match(admin, /sb\.auth\.verifyOtp\(\{ email: email, token: token, type: 'recovery' \}\)\.then\(check\)/);
  assert.match(admin, /\.then\(function \(\) \{ f\.reset\(\); LZ\.setMsg\(\$\('code-msg'\), ''\); showNewPw\(\); \}\)/);
  assert.match(admin, /function showNewPw\(\) \{[^}]*\$\('code-form'\)\.hidden = true;[^}]*\$\('newpw-form'\)\.hidden = false;/);
  // the existing link flow is kept
  assert.match(admin, /resetPasswordForEmail\(email, \{ redirectTo: location\.origin \+ location\.pathname \}\)/);
  assert.match(admin, /if \(ev === 'PASSWORD_RECOVERY'\) showNewPw\(\);/);
});

test('the client portal accepts a typed reset code too', () => {
  assert.match(portal, /<form id="code-form" class="stack" data-pane="code" hidden>/);
  assert.match(portal, /<button id="have-code"[^>]*>I have a reset code<\/button>/);
  assert.match(portal, /sb\.auth\.verifyOtp\(\{ email: email, token: token, type: 'recovery' \}\)\.then\(check\)/);
  assert.match(portal, /which === 'code' \? 'Enter your reset code\.'/);
  assert.match(portal, /if \(ev === 'PASSWORD_RECOVERY'\) \{/);
  assert.match(portal, /resetPasswordForEmail\(email, \{ redirectTo: HOME \+ '#reset' \}\)/);
});
