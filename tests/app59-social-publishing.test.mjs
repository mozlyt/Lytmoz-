// Posting to a Facebook Page and Instagram from Social Media (26 Dec 2026).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227060000_app59_social_publishing.sql');
const app = read('../assets/social-media-app.js');
const fn = read('../supabase/functions/social-publish/index.ts');
const meta = read('../supabase/functions/social-publish/meta.ts');
const body = (name) => { const i = sql.indexOf('function public.' + name + '('); assert.ok(i > 0, name); return sql.slice(i, sql.indexOf('end $$;', i)); };

test('only the owner can post, schedule, take back, connect or disconnect', () => {
  for (const f of ['social_publish', 'social_cancel', 'social_disconnect', 'social_connect_ticket']) assert.match(body(f), /if not public\.is_admin\(\) then raise exception/, f);
  assert.match(body('social_connect_ticket'), /owner_step_up\(\)/);
  assert.match(body('social_disconnect'), /owner_step_up\(\)/);
});
test('keys stay in the Vault and never reach the browser', () => {
  assert.match(sql, /revoke all on public\.social_media_connections from public, anon, authenticated/);
  assert.match(sql, /grant execute on function public\.social_connect_save[^;]*to service_role;/);
  const ctx = body('social_media_context');
  assert.doesNotMatch(ctx, /token_secret|decrypted|vault/i);
  assert.match(sql, /public\.social_connection\(bigint\), public\.social_connection_note\(bigint,text\),\s*public\.social_hook\(\), public\.social_claim\(int\)/);
  const authGrant = sql.match(/grant execute on function ([^;]*) to authenticated;/)[1];
  for (const f of ['social_connect_save', 'social_connection(', 'social_claim', 'social_done', 'social_hook', 'social_kick']) assert.ok(!authGrant.includes(f), f);
  assert.doesNotMatch(app, /token_secret|k\.token\b|connection\.token/);
  assert.match(fn, /never sent back to the browser/);
});
test('what goes out is what the owner saw, and a waiting post cannot be changed', () => {
  assert.match(body('social_publish'), /publish_text = p\.body, publish_picture = pic/);
  assert.match(body('social_claim'), /p\.publish_text, p\.publish_picture/);
  assert.match(body('social_media_post_save'), /old_pub in \('queued','posting'\) then raise exception/);
  assert.match(body('social_media_post_save'), /old_pub = 'posted' then raise exception/);
});
test('a post that may have gone out is never tried again by itself', () => {
  assert.match(body('social_claim'), /set publish_status = 'failed',[\s\S]*where publish_status = 'posting'/);
  assert.match(body('social_claim'), /for update of p skip locked/);
  assert.match(body('social_done'), /publish_status = 'posting' for update/);
  assert.match(meta, /UNSURE/);
  assert.match(body('social_done'), /publish_attempts < 3/);
});
test('Instagram rules are checked before anything is queued', () => {
  const p = body('social_publish');
  assert.match(p, /Instagram needs a picture/);
  assert.match(p, /2200/);
  assert.match(p, /tags > 30/);
  assert.match(p, /0\.795/);
  assert.match(p, /interval '60 days'/);
  assert.match(p, /daily_limit/);
});
test('the job only works when a post is due, and the function checks its secret', () => {
  assert.match(sql, /cron\.schedule\('social-posts', '\*\/5 \* \* \* \*', 'select public\.social_tick\(\)'\)/);
  assert.match(fn, /same\(req\.headers\.get\("x-social-hook"\)/);
  assert.match(fn, /asUser\.rpc\("social_connect_ticket"/);
  assert.match(sql, /'x-social-hook', hook/);
});
test('the screen asks before anything goes public', () => {
  assert.match(app, /This goes public on '\+esc\(c\.platform\)\+' now/);
  assert.match(app, /Yes, post it now/);
  assert.match(app, /Yes, schedule it/);
  assert.match(app, /data-sm-post-now/);
  assert.match(app, /rpc\('social_publish'/);
  assert.match(app, /rpc\('social_cancel'/);
  assert.match(app, /Extend Access Token/);
  assert.doesNotMatch(app, /window\.confirm|alert\(/);
});
// Needs Node 22.6+ to read TypeScript; CI runs Node 20, so it is skipped there and run by hand: node --experimental-strip-types tests/edge/social_publish_test.mjs
const [maj, min] = process.versions.node.split('.').map(Number);
test('the pretend Graph API checks pass', { skip: maj < 22 || (maj === 22 && min < 6) }, () => {
  const out = execFileSync(process.execPath, ['--experimental-strip-types', '--no-warnings', new URL('./edge/social_publish_test.mjs', import.meta.url).pathname], { encoding: 'utf8' });
  assert.match(out, / 0 failed/);
});
