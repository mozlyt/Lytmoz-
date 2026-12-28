import test from 'node:test';
import assert from 'node:assert';
import { readFileSync } from 'node:fs';

const admin = readFileSync('admin.html', 'utf8');
const js = readFileSync('assets/video-call.js', 'utf8');
const sql = readFileSync('supabase/migrations/20261228190000_video_calls.sql', 'utf8');
const studio = readFileSync('assets/studio.js', 'utf8');
const meet = readFileSync('assets/meetings-app.js', 'utf8');
const plan = readFileSync('assets/weekly-planning.js', 'utf8');

test('the call screen loads before the meeting screens that show its button', () => {
  assert.ok(admin.includes('<script src="assets/video-call.js?v=1"></script><script src="assets/weekly-planning.js?v=2"></script><script src="assets/meetings-app.js?v=3"></script>'));
  assert.ok(js.includes('window.LZVideoCall = {'));
  assert.ok(!/window\.LZPlanning|data-pl-/.test(js), 'does not take the Planning app names');
});

test('the browser never holds the Cloudflare secret and only talks to the video-call function', () => {
  assert.ok(!/rtc\.live\.cloudflare\.com/.test(js));
  assert.ok(js.includes("/functions/v1/video-call"));
  assert.ok(js.includes("stun:stun.cloudflare.com:3478"));
});

test('joining is checked first, low camera quality keeps data small, and every control is there', () => {
  assert.ok(js.indexOf("rpc('vc_ticket'") < js.indexOf('getUserMedia({'), 'the invite check comes before the camera');
  assert.ok(/frameRate: \{ max: 15 \}/.test(js) && /width: \{ ideal: 640 \}/.test(js));
  for (const b of ['data-vc="mic"', 'data-vc="cam"', 'data-vc="flip"', 'data-vc="leave"']) assert.ok(js.includes(b), b);
  assert.ok(js.includes('replaceTrack') && js.includes("rpc('vc_leave'") && js.includes("rpc('vc_beat'"));
});

test('the button shows only around the meeting time; the outside link stays as the backup', () => {
  assert.ok(/15 \* 60000/.test(js) && /2 \* 3600000/.test(js));
  assert.ok(meet.includes('LZVideoCall.button(m)') && meet.includes('Backup video link'));
  assert.ok(plan.includes('LZVideoCall.button(') && plan.includes('Backup video link'));
});

test('the owner connects it in AI & Integrations and tests it against the video-call function', () => {
  assert.ok(studio.includes("key: 'cloudflare_calls'") && studio.includes("ref: 'App ID'"));
  assert.ok(studio.includes("f.dataset.p === 'cloudflare_calls' ? callsFn({ action: 'test' })"));
  assert.ok(studio.includes("sb.rpc('vc_resume_month', { on_: true })") && studio.includes('UIs.confirm({ title: \'Switch video calls back on this month?\''));
});

test('the database keeps the free limits and closes its tables', () => {
  assert.ok(/warn_gb int not null default 700/.test(sql) && /stop_gb int not null default 900/.test(sql));
  for (const t of ['hq_call_settings', 'hq_call_sessions', 'hq_call_presence', 'hq_call_months']) {
    assert.ok(new RegExp('alter table public\\.' + t + ' enable row level security').test(sql), t + ' RLS');
  }
  assert.ok(/grant execute on function public\.vc_session_add\(text, bigint, uuid\), public\.vc_session_owner\(text\), public\.vc_key_status\(boolean, text\), public\.vc_tidy\(\) to service_role/.test(sql));
  assert.ok(!/vc_session_add[^;]*to authenticated/.test(sql));
  assert.ok(/'cloudflare_calls'/.test(sql));
});
