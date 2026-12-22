import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const V = require('../assets/creative-video-core.js');
const editor = read('assets/creative-video.js');
const scenes = read('assets/creative-scenes.js');
const app = read('assets/creative-app.js');
const html = read('admin.html');
const fn = read('supabase/functions/design-ai/index.ts');
const mig = read('supabase/migrations/20261222200000_app47_creative_video.sql');

const clips = () => [
  V.normClip({ id: 'a', type: 'video', path: 'm/a.mp4', dur: 12, in: 2, out: 8 }),
  V.normClip({ id: 'b', type: 'photo', path: 'm/b.jpg', len: 3 }),
  V.normClip({ id: 'c', type: 'title', text: 'Call us', len: 2 })
];

test('the timeline adds up clip lengths and finds the clip at any moment', () => {
  const c = clips();
  assert.equal(V.total(c), 11);
  assert.deepEqual(V.timeline(c).map((x) => [x.start, x.end]), [[0, 6], [6, 9], [9, 11]]);
  const a = V.at(c, 7.5);
  assert.equal(a.clip.id, 'b'); assert.equal(a.local, 1.5);
  const v = V.at(c, 1);
  assert.equal(v.clip.id, 'a'); assert.equal(v.src, 3, 'a trimmed video plays from its own start point');
  assert.equal(V.at(c, 11).clip.id, 'c', 'the last frame belongs to the last clip');
  assert.equal(V.at(c, 99).clip.id, 'c');
  assert.equal(V.at([], 1), null);
});

test('splitting cuts one clip in two without changing the length, and refuses cuts at the very ends', () => {
  const c = clips();
  const s = V.split(c, 0, 2.5);
  assert.equal(s.length, 4);
  assert.deepEqual([s[0].in, s[0].out, s[1].in, s[1].out], [2, 4.5, 4.5, 8]);
  assert.notEqual(s[0].id, s[1].id);
  assert.equal(V.total(s), V.total(c));
  const p = V.split(c, 1, 1);
  assert.deepEqual([p[1].len, p[2].len], [1, 2]);
  assert.equal(V.split(c, 0, 0.1), c);
  assert.equal(V.split(c, 0, 5.95), c);
  assert.deepEqual(V.move(c, 0, 1).map((x) => x.id), ['b', 'a', 'c']);
  assert.equal(V.move(c, 0, -1), c);
});

test('saved clips are kept within their own limits', () => {
  const v = V.normClip({ type: 'video', dur: 10, in: 9.9, out: 50, vol: 9, fit: 'stretch', motion: 'spin' });
  assert.ok(v.in <= v.out - V.MIN_CLIP && v.out <= 10);
  assert.equal(v.vol, 2); assert.equal(v.fit, 'cover'); assert.equal(v.motion, 'none');
  assert.equal(V.normClip({ type: 'photo', len: 500 }).len, 60);
  assert.equal(V.normClip({ type: 'nope' }).type, 'photo');
  assert.deepEqual(V.normClip({ type: 'board', icons: ['house', 'bomb', 'star', 'check', 'gift'] }).icons, ['house', 'star', 'check']);
  const d = V.normVideo({ format: 'huge', clips: new Array(60).fill({ type: 'title' }), cues: new Array(500).fill({ text: 'x' }), tracks: [{ kind: 'music' }, { kind: 'voice', path: 'm/x.mp3', dur: 4 }] });
  assert.equal(d.format, '9:16'); assert.equal(d.clips.length, V.MAX_CLIPS); assert.equal(d.cues.length, 400);
  assert.equal(d.tracks.length, 1, 'a sound without a file is dropped');
});

test('a slideshow gives every photo the same length and moves them gently', () => {
  const s = V.slideshow(['m/1.jpg', 'm/2.jpg', 'm/3.jpg'], 4);
  assert.equal(V.total(s), 12);
  assert.deepEqual(s.map((c) => c.motion), ['zoomin', 'left', 'zoomout']);
  assert.equal(s[0].fade, false); assert.equal(s[1].fade, true);
  const m0 = V.motionAt('zoomin', 0), m1 = V.motionAt('zoomin', 1);
  assert.ok(m0.s === 1 && m1.s > 1.1);
  for (const m of V.MOTIONS.map((x) => x[0])) for (const p of [0, 0.5, 1]) {
    const k = V.motionAt(m, p);
    assert.ok(k.s >= 1 && Math.abs(k.x) * 2 <= k.s - 1 + 1e-9, 'a moving photo never shows its edges: ' + m);
  }
});

test('fit and fill place pictures as expected', () => {
  assert.deepEqual(V.fitRect(1920, 1080, 720, 1280, 'contain'), { x: 0, y: 437.5, w: 720, h: 405 });
  const f = V.fitRect(1920, 1080, 720, 1280, 'cover');
  assert.equal(f.h, 1280); assert.ok(f.w > 720);
});

test('captions come in short pieces from Whisper words, with their times', () => {
  const words = 'Welcome to MOZLYT. Book a massage today and feel the difference this week'.split(' ').map((w, i) => ({ word: w, start: i * 0.4, end: i * 0.4 + 0.35 }));
  const cues = V.cuesFromWhisper({ segments: [{ start: 0, end: 6, text: '', words }] }, 60);
  assert.equal(cues[0].text, 'Welcome to MOZLYT.', 'a sentence end closes a caption');
  assert.equal(cues[0].start, 60, 'the piece offset is added');
  for (const c of cues) { assert.ok(c.text.length <= 32 + 12); assert.ok(c.end - c.start <= 2.7); assert.ok(c.end > c.start); }
  assert.equal(cues.map((c) => c.text).join(' '), words.map((w) => w.word).join(' '), 'no word is lost');
  const plain = V.cuesFromWhisper({ segments: [{ start: 2, end: 6, text: 'Hello there everyone, welcome to the new MOZLYT shop in Accra' }] }, 0);
  assert.ok(plain.length >= 2 && plain[0].start === 2 && Math.abs(plain[plain.length - 1].end - 6) < 0.02);
  assert.equal(V.cueAt(cues, cues[1].start + 0.01), cues[1]);
});

test('subtitles download as a proper .srt file', () => {
  const srt = V.srt([{ start: 0, end: 1.5, text: 'Hello' }, { start: 61.25, end: 3725.9996, text: 'Bye' }, { start: 5, end: 6, text: '' }]);
  assert.equal(srt, '1\n00:00:00,000 --> 00:00:01,500\nHello\n\n2\n00:01:01,250 --> 01:02:06,000\nBye\n');
  assert.equal(V.clock(75), '1:15');
});

test('music goes quieter while a voice speaks, and can repeat to the end', () => {
  const tracks = [V.normTrack({ kind: 'voice', path: 'm/v.mp3', start: 2, dur: 3 }), V.normTrack({ kind: 'music', path: 'm/m.mp3', dur: 20, loop: true })];
  assert.equal(V.musicGain(tracks, 1, 0.6, true), 0.6);
  assert.ok(Math.abs(V.musicGain(tracks, 3, 0.6, true) - 0.18) < 1e-9);
  assert.equal(V.musicGain(tracks, 3, 0.6, false), 0.6);
  assert.deepEqual(V.trackSpan(tracks[1], 45), { start: 0, end: 45 });
  assert.deepEqual(V.trackSpan(V.normTrack({ kind: 'voice', path: 'x', start: 40, dur: 10 }), 45), { start: 40, end: 45 });
});

test('sound for captions is 16 kHz mono WAV in pieces of a minute', () => {
  const src = new Float32Array(48000).map((_, i) => Math.sin(i / 10));
  const r = V.resample(src, 48000, 16000);
  assert.equal(r.length, 16000);
  const w = V.wav16(r, 16000);
  assert.equal(w.length, 44 + 32000);
  assert.equal(String.fromCharCode(...w.slice(0, 4)), 'RIFF');
  assert.equal(new DataView(w.buffer).getUint32(24, true), 16000);
  assert.deepEqual(V.chunks(16000 * 130, 16000, 60).map((c) => (c[1] - c[0]) / 16000), [60, 60, 10]);
  assert.equal(V.loudEnough(new Float32Array(16000)), false, 'silence is not sent');
  assert.equal(V.loudEnough(r), true);
  const b64 = Buffer.from(V.wav16(new Float32Array(16000 * 60), 16000)).toString('base64');
  assert.ok(b64.length < 3_000_000, 'a minute fits under the server limit');
});

test('drama and whiteboard scenes become one timeline with voices, words, captions and music', () => {
  const d = { scenes: [{ place: 'Office', image: 'm/p.jpg', line: 'Long week?', narration: 'Ama had a long week at work.', audio: 'm/a.mp3', audioDur: 5 },
    { place: 'Spa', line: 'Relax', narration: 'Then she found MOZLYT.' }], music: 'm/m.mp3', musicDur: 60, format: '4:5' };
  const t = V.fromScenes('drama', d);
  assert.deepEqual(t.clips.map((c) => c.type), ['photo', 'title'], 'a scene without a picture shows its place on a card');
  assert.equal(t.format, '4:5');
  assert.equal(t.texts.length, 2);
  assert.equal(t.tracks.filter((x) => x.kind === 'voice').length, 1);
  assert.ok(t.tracks.find((x) => x.kind === 'music').loop);
  assert.ok(t.cues.length >= 2 && t.cues[0].start >= 0.3);
  assert.equal(V.sceneLength(d.scenes[0]), 5.8, 'a scene lasts as long as its voice, with a breath');
  assert.ok(V.sceneLength({ narration: '' }) === 3 && V.sceneLength({ narration: 'word '.repeat(200) }) === 20);
  const w = V.fromScenes('whiteboard', { scenes: [{ heading: 'Step 1', icons: ['laptop', 'check'], narration: 'First we talk.' }], captions: false });
  assert.equal(w.clips[0].type, 'board'); assert.deepEqual(w.clips[0].icons, ['laptop', 'check']);
  assert.equal(w.cues.length, 0);
  assert.deepEqual(V.paths(d).sort(), ['m/a.mp3', 'm/m.mp3', 'm/p.jpg']);
});

test('whiteboard drawings are drawn stroke by stroke and finish', () => {
  for (const [name] of V.ICON_NAMES) {
    const strokes = V.ICONS[name];
    assert.ok(Array.isArray(strokes) && strokes.length, name);
    for (const s of strokes) for (const p of s) assert.ok(p[0] >= -1 && p[0] <= 101 && p[1] >= -1 && p[1] <= 101, name + ' stays in its box');
    assert.equal(V.drawn(strokes, 0).strokes.length, 0);
    const half = V.drawn(strokes, 0.5);
    assert.ok(half.pen, name + ' shows the marker halfway');
    const all = V.drawn(strokes, 1);
    assert.equal(all.strokes.length, strokes.length); assert.equal(all.pen, null);
  }
  const plan = V.boardPlan(V.normClip({ type: 'board', len: 10, icons: ['house', 'star'] }), 3.5);
  assert.equal(plan.heading, 1); assert.ok(plan.icons[0].p > 0 && plan.icons[0].p <= 1); assert.equal(plan.icons[1].p, 0);
  assert.equal(V.boardPlan(V.normClip({ type: 'board', len: 10, icons: ['house'] }), 8).done, true);
});

test('words on the video wrap to the frame', () => {
  assert.deepEqual(V.wrapLines('Book your massage at MOZLYT today', 12, (s) => s.length), ['Book your', 'massage at', 'MOZLYT today']);
  const x = V.normText({ text: 'Hi', start: 5, end: 2, pos: 'side', style: 'odd', size: 99 });
  assert.ok(x.end > x.start); assert.equal(x.pos, 'middle'); assert.equal(x.style, 'bold'); assert.equal(x.size, 14);
  assert.equal(V.textsAt([x], x.start).length, 1);
});

test('records MP4 with sound first, so WhatsApp and Instagram take it', () => {
  assert.match(V.AV_MIMES[0], /^video\/mp4/);
  assert.ok(V.AV_MIMES.some((m) => /webm/.test(m)), 'WebM when a phone cannot make MP4');
  assert.deepEqual(Object.keys(V.FORMATS).sort(), ['16:9', '1:1', '4:5', '9:16']);
  assert.ok(V.VOICES.length >= 10 && V.VOICES.every((v) => /^[a-z]+$/.test(v[0])));
});

test('the video tools are switched on in the Creative House menu, and the paid ones stay off', () => {
  for (const k of ['video', 'captions', 'slides', 'vo', 'music', 'resize', 'drama', 'board', 'aiscript']) {
    assert.match(app, new RegExp("\\['" + k + "', '[^']+', '[^']+', 'new:(video|drama|whiteboard)"), k + ' opens a tool');
  }
  assert.match(app, /\['aivoice', '[^']+', '[^']+', 'view:ai:voice'\]/, 'AI voice opens AI Create on its voice tab (round 4)');
  for (const k of ['aivideo', 'avatar', 'aimusic', 'upscale']) assert.match(app, new RegExp("\\['" + k + "', '[^']+', '[^']+', 'paid'\\]"), k + ' stays a paid tool, off');
  assert.match(app, /LZCreativeVideo\.open\(p, helpers\(\)/); assert.match(app, /LZCreativeScenes\.open\(p, helpers\(\)/);
  assert.match(app, /function closeEditors\(\)/);
  const order = ['creative-core.js', 'creative-photo-core.js', 'creative-photo.js', 'creative-video-core.js', 'creative-video.js', 'creative-scenes.js', 'creative-app.js'].map((f) => html.indexOf('assets/' + f));
  assert.ok(order.every((i) => i > 0) && order.every((i, j) => j === 0 || i > order[j - 1]), 'scripts load in order');
});

test('the editors never post, publish or pay, and keep files in the private bucket', () => {
  for (const src of [editor, scenes]) {
    assert.doesNotMatch(src, /graph\.facebook|api\.instagram|tiktok\.com|tiktokapis|youtube\.com\/upload|stripe|paystack/i);
    assert.doesNotMatch(src, /getPublicUrl|\.from\('(?!hq-design)/);
    assert.doesNotMatch(src, /\beval\(|new Function\(|innerHTML\s*=\s*[^;]*\b(d\.|s\.)(narration|line|heading|text)\b(?![^;]*esc)/);
    assert.match(src, /Nothing here posts, publishes or spends money/);
  }
  assert.match(editor, /Nothing is posted from here/);
  assert.match(editor, /you have the right to use/);
  assert.doesNotMatch(editor + scenes, /localStorage|sessionStorage/);
});

test('AI voice and captions run on the free Cloudflare allowance, with team limits', () => {
  assert.match(fn, /export const TTS = "@cf\/deepgram\/aura-1"/);
  assert.match(fn, /export const STT = "@cf\/openai\/whisper-large-v3-turbo"/);
  assert.match(fn, /VOICE_DAILY_LETTERS = 3000/); assert.match(fn, /CAPTION_DAILY_SECONDS = 1800/);
  assert.match(fn, /action === "voice" \|\| action === "captions"/);
  assert.match(fn, /audio\.length > 3_000_000/);
  assert.match(fn, /kind: "audio", mime: "audio\/mpeg"/);
  assert.match(fn, /integration_secret", \{ provider_: "cloudflare_ai" \}/);
  assert.doesNotMatch(fn, /aura-2|elevenlabs|lyria|seedance|pixverse|vidu/i, 'no paid partner models');
  // 3,000 letters of Aura-1 and 30 minutes of Whisper stay well inside 10,000 free neurons a day
  assert.ok(3 * 1363.64 + 30 * 46.63 < 6000);
});

test('the server tidies text for the voice and keeps only what captions need from Whisper', async () => {
  const src = fn.match(/export function voiceText[\s\S]*?\n}\n/)[0].replace('(t: unknown)', '(t)').replace('export ', '');
  const voiceText = new Function(src + 'return voiceText;')();
  assert.equal(voiceText('**Book** now at https://x.y/z\n\n  today!'), 'Book now at today!');
  assert.equal(voiceText('a'.repeat(1500)).length, 1000);
  const cw = fn.match(/export function cleanWhisper[\s\S]*?\n}\n/)[0].replace(/: any/g, '').replace('export ', '');
  const cleanWhisper = new Function(cw + 'return cleanWhisper;')();
  const r = cleanWhisper({ text: 'Hi', segments: [{ start: '1', end: 2, text: ' Hi ', avg_logprob: -0.1, words: [{ word: ' Hi', start: 1, end: 1.4 }, { word: '' }] }] });
  assert.deepEqual(r, { text: 'Hi', segments: [{ start: 1, end: 2, text: 'Hi', words: [{ word: 'Hi', start: 1, end: 1.4 }] }] });
});

test('the database update is additive and keeps approvals for videos only', () => {
  assert.doesNotMatch(mig, /drop table|drop function|delete from|truncate/i);
  assert.match(mig, /'design_voice','design_captions'/);
  assert.match(mig, /kind in \('house','drama','whiteboard','video'\) or status = 'draft'/);
  assert.match(mig, /t->>'path' from jsonb_array_elements\(case when jsonb_typeof\(data_->'tracks'\)/);
  assert.match(mig, /revoke all on function public\.st_check_data\(text,jsonb\) from authenticated/);
  assert.equal((mig.match(/security definer set search_path=''/g) || []).length, 4);
});
