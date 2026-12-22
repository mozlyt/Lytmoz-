// Creative House round 4 (App 47): the blog writer, the campaign planner and AI Create.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const W = require('../assets/creative-words-core.js');
const words = read('assets/creative-words.js');
const ai = read('assets/creative-ai.js');
const app = read('assets/creative-app.js');
const html = read('admin.html');
const mig = read('supabase/migrations/20261222210000_app47_creative_words.sql');
const fn = read('supabase/functions/design-ai/index.ts');

test('a blog title becomes a web address part the Blog app accepts', () => {
  const ok = /^[a-z0-9]+(-[a-z0-9]+)*$/;
  for (const t of ['How to Get Your Business Online in Accra & Kumasi!', 'Hi', '  ', 'Café crème — 2026', 'x'.repeat(200), '5 ways a website helps']) {
    const s = W.slug(t);
    assert.match(s, ok, t); assert.ok(s.length >= 3 && s.length <= 80, t + ' -> ' + s);
  }
  assert.equal(W.slug('How to Get Your Business Online in Accra & Kumasi!'), 'how-to-get-your-business-online-in-accra-and-kumasi');
  assert.equal(W.slug('Café crème'), 'cafe-creme');
});

test('the blog draft is checked the way the Blog app checks it', () => {
  assert.equal(W.blogPayload({ title: 'Hi', body: 'x' }).problem, 'Give the article a title (at least 3 letters).');
  assert.equal(W.blogPayload({ title: 'A good title', body: '  ' }).problem, 'Write the article first.');
  const p = W.blogPayload({ title: 'A good title', excerpt: 'e'.repeat(400), body: 'Body', category_id: '4' }, 12);
  assert.equal(p.problem, '');
  assert.deepEqual(Object.keys(p.args), ['id_', 'title_', 'slug_', 'excerpt_', 'body_', 'category_id_']);
  assert.equal(p.args.id_, 12); assert.equal(p.args.category_id_, 4); assert.equal(p.args.excerpt_.length, 300); assert.equal(p.args.slug_, 'a-good-title');
  const b = W.blogFrom({ title: '', body: 'First sentence here. Second one.', tags: ['a', 'b'] }, 'Fallback title');
  assert.equal(b.title, 'Fallback title'); assert.equal(b.excerpt, 'First sentence here.');
});

test('the article preview escapes everything and only links to https', () => {
  const h = W.md('## Heading\n\nSome **bold** <script>alert(1)</script> <img src=x onerror=alert(1)>\n- one\n- two\n\n1. a\n2. b\n> quote\n[ok](https://lytmoz.com) [bad](javascript:alert(1)) [http](http://x.com)');
  assert.doesNotMatch(h, /<script|<img|onerror=alert\(1\)>/);
  assert.match(h, /&lt;script&gt;/);
  assert.match(h, /<h3>Heading<\/h3>/); assert.match(h, /<strong>bold<\/strong>/);
  assert.match(h, /<ul><li>one<\/li><li>two<\/li><\/ul><ol><li>a<\/li><li>b<\/li><\/ol>/);
  assert.match(h, /<blockquote>quote<\/blockquote>/);
  assert.match(h, /<a href="https:\/\/lytmoz\.com" target="_blank" rel="noopener nofollow">ok<\/a>/);
  assert.doesNotMatch(h, /href="javascript|href="http:/);
  assert.equal(W.words('## Two words'), 2); assert.equal(W.readMinutes('word '.repeat(900)), 5);
});

test('a campaign plan is cleaned, sorted and limited', () => {
  const pl = W.plan({ title: 'Xmas', posts: [{ day: 3, platform: 'insta', format: 'reel', caption: 'c' }, { day: 1, platform: 'Facebook', format: 'video', headline: 'h' }, { day: 2, platform: 'twitter' }, { day: 9, platform: 'whatsapp status' }] });
  assert.deepEqual(pl.posts.map((p) => [p.day, p.platform, p.format]), [[1, 'Facebook', 'video'], [2, 'X', 'image'], [3, 'Instagram', 'image'], [9, 'WhatsApp', 'image']]);
  const many = W.plan({ posts: Array.from({ length: 60 }, (_, i) => ({ day: i + 1 })) });
  assert.equal(many.posts.length, W.MAX_POSTS);
  assert.ok(pl.posts.every((p) => p.id && p.image === null && p.sm_id === null));
});

test('posts land on the right day and hour, Accra time', () => {
  assert.equal(W.postDate('2026-12-24', 1, 19).toISOString(), '2026-12-24T19:00:00.000Z');
  assert.equal(W.postDate('2026-12-30', 4, 8).toISOString(), '2027-01-02T08:00:00.000Z');
  assert.equal(W.postDate('bad', 1, 8), null);
  assert.equal(W.dayLabel('2026-12-24', 3), 'Sat 26 Dec');
  assert.equal(W.dayLabel('', 3), 'Day 3');
});

test('posts go to the Social Media calendar only as drafts, on registered channels, never WhatsApp', () => {
  const chans = [{ id: 7, platform: 'Instagram', status: 'paused', channel_name: 'IG old' }, { id: 8, platform: 'Instagram', status: 'active', channel_name: 'IG' }, { id: 9, platform: 'Facebook', status: 'active', channel_name: 'FB' }];
  assert.equal(W.channelFor('Instagram', chans).id, 8);
  assert.equal(W.channelFor('TikTok', chans), null);
  const posts = W.plan({ posts: [{ day: 1, platform: 'Instagram', caption: 'a', headline: 'H' }, { day: 2, platform: 'WhatsApp', caption: 'b' }, { day: 3, platform: 'TikTok', caption: 'c' }, { day: 4, platform: 'Facebook', caption: '' }] }).posts;
  const s = W.socialSplit(posts, chans);
  assert.deepEqual(s.go.map((g) => [g.post.platform, g.channel.id]), [['Instagram', 8]]);
  assert.deepEqual(s.skip, { WhatsApp: 1, TikTok: 1, Facebook: 1 });
  const a = W.socialArgs({ ...posts[0], hashtags: '#x', sm_id: 55 }, chans[1], '2026-12-24', 19);
  assert.deepEqual(Object.keys(a), ['post_id_', 'title_', 'channel_id_', 'body_', 'format_', 'scheduled_for_', 'status_', 'notes_']);
  assert.equal(a.status_, 'draft'); assert.equal(a.post_id_, 55); assert.equal(a.channel_id_, 8);
  assert.equal(a.scheduled_for_, '2026-12-24T19:00:00.000Z'); assert.equal(a.body_, 'H\n\na\n\n#x');
  assert.ok(W.FORMATS.every((f) => ['text', 'image', 'video', 'carousel', 'story', 'link'].includes(f)), 'every format is one Social Media accepts');
  assert.ok(W.PLATFORMS.filter((p) => p !== 'WhatsApp').every((p) => W.SOCIAL_PLATFORMS.includes(p)));
});

test('a plan can be copied or downloaded as a table', () => {
  const d = { title: 'Xmas', start: '2026-12-24', posts: W.plan({ posts: [{ day: 1, platform: 'Instagram', headline: 'Hi, "you"', caption: 'line1\nline2' }] }).posts };
  assert.match(W.planText(d), /^Xmas\nStarts Thu 24 Dec\n\nThu 24 Dec · Instagram · Picture\nHi, "you"\n\nline1\nline2/);
  const csv = W.planCsv(d).split('\r\n');
  assert.equal(csv[0], 'Day,Date,Platform,Format,Headline,Caption,Hashtags,Picture idea');
  assert.equal(csv[1], '1,Thu 24 Dec,Instagram,Picture,"Hi, ""you""","line1\nline2",,');
});

test('AI Create: styles, what is left today, and the feed', () => {
  assert.equal(W.stylePrompt('A villa.', 'photo'), 'A villa, realistic photograph, natural light, sharp focus, high detail');
  assert.equal(W.stylePrompt('A villa', ''), 'A villa');
  assert.equal(W.stylePrompt('x'.repeat(590), 'photo').length, 590, 'a style never pushes the prompt past 600 letters');
  assert.deepEqual(W.left({ image_cap: 160, images_today: 12, voice_letters: 3000, voice_used: 2500, caption_seconds: 1800, captions_used: 1900 }), { pictures: 148, letters: 500, minutes: 0 });
  assert.deepEqual(W.feedText({ note: 'AI voice (luna): Hello there' }), { voice: 'luna', text: 'Hello there' });
  assert.deepEqual(W.feedText({ note: 'A villa at sunset' }), { voice: '', text: 'A villa at sunset' });
  const items = [{ kind: 'picture', mine: true }, { kind: 'voice', mine: false }];
  assert.equal(W.feedFilter(items, 'voice').length, 1); assert.equal(W.feedFilter(items, 'mine').length, 1); assert.equal(W.feedFilter(items, 'all').length, 2);
  const fnVoices = fn.match(/VOICES = \[([^\]]+)\]/)[1];
  for (const v of W.VOICES) assert.ok(fnVoices.includes('"' + v[0] + '"'), v[0] + ' is a voice design-ai accepts');
});

test('round 4 is wired into Creative House and loads in order', () => {
  assert.match(app, /\['blog', '[^']+', '[^']+', 'new:blog'\]/); assert.match(app, /\['camp', '[^']+', '[^']+', 'new:campaign'\]/);
  assert.match(app, /\['aipic', '[^']+', '[^']+', 'view:ai'\]/);
  for (const k of ['aivideo', 'avatar', 'aimusic', 'upscale']) assert.match(app, new RegExp("\\['" + k + "', '[^']+', '[^']+', 'paid'\\]"), k + ' stays a paid tool, off');
  assert.match(app, /LZCreativeWords\.open\(p, helpers\(\)/); assert.match(app, /LZCreativeAI\.open\(helpers\(\)/);
  assert.match(app, /LZCreativeWords\.close\(\)/); assert.match(app, /LZCreativeAI\.close\(\)/);
  const order = ['creative-scenes.js', 'creative-words-core.js', 'creative-words.js', 'creative-ai.js', 'creative-app.js'].map((f) => html.indexOf('assets/' + f));
  assert.ok(order.every((i) => i > 0) && order.every((i, j) => j === 0 || i > order[j - 1]), 'scripts load in order');
  assert.ok(html.indexOf('assets/design-core.js') < html.indexOf('assets/creative-words.js'), 'the claims check is loaded first');
});

test('the words tools only make drafts and never post, publish or pay', () => {
  for (const src of [words, ai]) {
    assert.doesNotMatch(src, /graph\.facebook|api\.instagram|tiktokapis|youtube\.com\/upload|stripe|paystack|blog_post_move|blog_publish/i);
    assert.doesNotMatch(src, /getPublicUrl|\.from\('(?!hq-design)/);
    assert.doesNotMatch(src, /\beval\(|new Function\(/);
    assert.match(src, /Nothing here posts, publishes or spends money/);
  }
  assert.match(words, /status_: 'draft'|socialArgs/); assert.match(read('assets/creative-words-core.js'), /status_: 'draft'/);
  assert.doesNotMatch(read('assets/creative-words-core.js'), /status_: '(review|approved|scheduled|published)'/);
  assert.match(words, /rpc\('blog_post_save'/); assert.match(words, /rpc\('social_media_post_save'/);
  assert.match(words, /claims\(/, 'posts and articles are checked for health claims');
  assert.match(ai, /rpc\('studio_ai_feed'\)/); assert.match(ai, /'studio_ai_hide'/);
  assert.match(ai, /action: 'image'/); assert.match(ai, /action: 'voice'/);
});

test('the round 4 database update is additive and locked down', () => {
  assert.doesNotMatch(mig, /drop table|delete from|truncate/i);
  assert.match(mig, /add column if not exists feed_hidden_at/);
  assert.match(mig, /array\['scenes','clips','tracks','texts','characters','posts'\]/);
  assert.match(mig, /q->>'image'/); assert.match(mig, /data_->>'cover'/);
  for (const f of ['studio_ai_feed', 'studio_ai_hide', 'st_check_data']) assert.match(mig, new RegExp('function public\\.' + f + '\\([^)]*\\)[^$]*security definer set search_path=\'\''));
  assert.match(mig, /revoke all on function public\.st_check_data\(text,jsonb\), public\.studio_ai_feed\(\), public\.studio_ai_hide\(text,boolean\) from public, anon/);
  assert.match(mig, /grant execute on function public\.studio_ai_feed\(\), public\.studio_ai_hide\(text,boolean\) to authenticated/);
  assert.match(mig, /ds_can\('view'\)/); assert.match(mig, /ds_can\('use'\)/);
  assert.match(mig, /least\(coalesce\(\(select s\.image_daily_cap from public\.design_settings s where s\.id=1\),0\),160\)/, 'the feed shows the same cap design-ai enforces');
  assert.match(fn, /VOICE_DAILY_LETTERS = 3000/); assert.match(mig, /'voice_letters', 3000/);
  assert.match(fn, /CAPTION_DAILY_SECONDS = 1800/); assert.match(mig, /'caption_seconds', 1800/);
});
