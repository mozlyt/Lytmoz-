// Creative House words and AI Create, the parts that are only rules and text (App 47, round 4). The blog writer, the
// campaign planner and AI Create keep their work as plain objects; everything here shapes those objects, turns them
// into what the Blog app and the Social Media calendar accept, and makes safe HTML from an article's Markdown. It runs
// without a browser so it is tested in node; the screens live in creative-words.js and creative-ai.js.
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.LZWordsCore = api;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  var MAX_POSTS = 40;
  var LENGTHS = [['400', 'Short (400 words)'], ['800', 'Medium (800 words)'], ['1200', 'Long (1,200 words)']];
  var TONES = ['friendly and confident', 'warm and caring', 'bold and exciting', 'calm and professional', 'playful'];
  var LANGUAGES = ['English', 'Pidgin English', 'Twi', 'French'];
  // Where a post can go. WhatsApp has no channel in the Social Media app, so its posts stay in the plan.
  var PLATFORMS = ['Instagram', 'Facebook', 'TikTok', 'WhatsApp', 'LinkedIn', 'X', 'YouTube'];
  var SOCIAL_PLATFORMS = ['Facebook', 'Instagram', 'LinkedIn', 'TikTok', 'YouTube', 'X', 'Pinterest', 'Other'];
  var FORMATS = ['image', 'video', 'carousel', 'story', 'text'];
  var FORMAT_NAMES = { image: 'Picture', video: 'Video', carousel: 'Carousel', story: 'Story', text: 'Text only' };
  var DAYS = [3, 7, 14];
  var HOURS = [['8', '8 AM'], ['12', '12 noon'], ['17', '5 PM'], ['19', '7 PM'], ['20', '8 PM']];
  // AI picture styles: words added after what the person describes. FLUX makes square pictures; the photo editor crops.
  var STYLES = [
    ['photo', 'Photo-real', 'realistic photograph, natural light, sharp focus, high detail'],
    ['product', 'Product shot', 'professional product photography, clean studio backdrop, soft shadows'],
    ['cinema', 'Cinematic', 'cinematic film still, dramatic light, shallow depth of field'],
    ['render', '3D render', 'architectural 3D render, clean lines, soft global illumination'],
    ['poster', 'Flat poster', 'flat vector illustration, bold simple shapes, poster style'],
    ['paint', 'Painting', 'warm painterly illustration, visible brush strokes']
  ];
  var IDEAS = ['Modern 2-storey villa in East Legon at sunset, warm lights in the windows, palm trees, wide shot',
    'Calm spa room with soft towels, candles and green plants, morning light',
    'A massage gun on a wooden table next to a folded towel, top view',
    'Event poster background with gold and deep purple light, no people, no text'];
  // Deepgram Aura-1 voices on Cloudflare (English), named as in the video editor.
  var VOICES = [['asteria', 'Asteria', 'warm woman'], ['luna', 'Luna', 'calm woman'], ['athena', 'Athena', 'clear woman'], ['hera', 'Hera', 'mature woman'],
    ['stella', 'Stella', 'bright woman'], ['orion', 'Orion', 'steady man'], ['arcas', 'Arcas', 'deep man'], ['orpheus', 'Orpheus', 'smooth man'],
    ['angus', 'Angus', 'lively man'], ['helios', 'Helios', 'bright man'], ['perseus', 'Perseus', 'firm man'], ['zeus', 'Zeus', 'strong man']];
  var PAID = [['video', 'AI video', 'Turns a picture or words into moving video.'], ['avatar', 'Talking avatar', 'A person on screen who says your words.'],
    ['music', 'AI music', 'A new song or jingle from a description.'], ['upscale', 'Upscale', 'Makes a small picture large and sharp.']];

  function str(v, n) { return String(v == null ? '' : v).trim().slice(0, n); }
  function clamp(v, a, b) { v = +v; if (!isFinite(v)) v = a; return Math.max(a, Math.min(b, v)); }

  // ---------- blog ----------
  // The web address part the Blog app accepts: small letters, numbers and single dashes, 3 to 80 characters.
  function slug(title) {
    var s = String(title || '').toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '')
      .replace(/&/g, ' and ').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
    if (s.length > 80) s = s.slice(0, 80).replace(/-[^-]*$/, '') || s.slice(0, 80);
    s = s.replace(/-+$/, '');
    if (s.length < 3) s = (s ? s + '-' : '') + 'article';
    return s;
  }
  function words(text) { var t = String(text || '').replace(/[#*_>`\[\]()-]/g, ' ').trim(); return t ? t.split(/\s+/).length : 0; }
  function readMinutes(text) { return Math.max(1, Math.round(words(text) / 200)); }
  // What the AI wrote, kept to what the Blog app takes: a title of 3 to 160 letters and a summary of at most 300.
  function blogFrom(r, fallbackTitle) {
    r = r || {};
    var title = str(r.title, 160) || str(fallbackTitle, 160);
    var body = str(r.body, 50000);
    var excerpt = str(r.excerpt, 300);
    if (!excerpt && body) excerpt = str(plain(body).split(/(?<=[.!?])\s/)[0], 300);
    return { title: title, excerpt: excerpt, body: body, tags: (Array.isArray(r.tags) ? r.tags : []).slice(0, 8).map(function (t) { return str(t, 40); }).filter(Boolean) };
  }
  // What the Blog app's blog_post_save needs, with the checks it makes, so the person sees the problem before sending.
  function blogPayload(d, id) {
    var title = str(d.title, 160), s = slug(d.slug || d.title), body = String(d.body || '').trim(), excerpt = str(d.excerpt, 300);
    var problem = title.length < 3 ? 'Give the article a title (at least 3 letters).' : !body ? 'Write the article first.' : body.length > 50000 ? 'The article is longer than 50,000 characters.' : '';
    return { problem: problem, args: { id_: id || null, title_: title, slug_: s, excerpt_: excerpt, body_: body, category_id_: d.category_id ? Number(d.category_id) : null } };
  }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  // Markdown to HTML for the preview: headings, bold, italics, lists, quotes and links (https only). Everything is
  // escaped first, so nothing the AI writes can become a script or a tag.
  function inline(t) {
    return t.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>').replace(/(^|[\s(])\*([^*\s][^*]*)\*/g, '$1<em>$2</em>')
      .replace(/\[([^\]]+)\]\((https:\/\/[^\s)"]+)\)/g, '<a href="$2" target="_blank" rel="noopener nofollow">$1</a>');
  }
  function md(text) {
    var out = [], list = null, para = [];
    function flush() { if (para.length) { out.push('<p>' + inline(para.join(' ')) + '</p>'); para = []; } if (list) { out.push('</' + list + '>'); list = null; } }
    esc(text).split(/\r?\n/).forEach(function (line) {
      var l = line.trim(), m;
      if (!l) return flush();
      if ((m = /^(#{1,4})\s+(.+)$/.exec(l))) { flush(); var n = Math.min(4, m[1].length + 1); out.push('<h' + n + '>' + inline(m[2]) + '</h' + n + '>'); return; }
      if ((m = /^(?:[-*•])\s+(.+)$/.exec(l)) || (m = /^\d+[.)]\s+(.+)$/.exec(l))) {
        var want = /^\d/.test(l) ? 'ol' : 'ul';
        if (para.length) { out.push('<p>' + inline(para.join(' ')) + '</p>'); para = []; }
        if (list !== want) { if (list) out.push('</' + list + '>'); out.push('<' + want + '>'); list = want; }
        out.push('<li>' + inline(m[1]) + '</li>'); return;
      }
      if ((m = /^&gt;\s?(.+)$/.exec(l))) { flush(); out.push('<blockquote>' + inline(m[1]) + '</blockquote>'); return; }
      if (list) { out.push('</' + list + '>'); list = null; }
      para.push(l);
    });
    flush();
    return out.join('');
  }
  function plain(text) { return String(text || '').replace(/^#{1,6}\s+/gm, '').replace(/\*\*([^*]+)\*\*/g, '$1').replace(/\*([^*]+)\*/g, '$1').replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').replace(/^\s*[-*•]\s+/gm, '• ').trim(); }

  // ---------- campaign ----------
  function uid() { return Math.random().toString(36).slice(2, 9); }
  function normPost(p, i) {
    p = p || {};
    var plat = PLATFORMS.filter(function (x) { return x.toLowerCase() === String(p.platform || '').toLowerCase().trim(); })[0] || matchPlatform(p.platform) || 'Instagram';
    return { id: str(p.id, 12) || uid(), day: clamp(Math.round(p.day || i + 1), 1, 60), platform: plat,
      format: FORMATS.indexOf(p.format) >= 0 ? p.format : 'image', headline: str(p.headline, 100), caption: str(p.caption, 2000),
      hashtags: str(p.hashtags, 300), picture: str(p.picture, 400), image: str(p.image, 80) || null, sm_id: p.sm_id ? Number(p.sm_id) : null };
  }
  function matchPlatform(v) {
    var t = String(v || '').toLowerCase();
    if (/insta|ig\b/.test(t)) return 'Instagram'; if (/face|fb\b|meta/.test(t)) return 'Facebook'; if (/tik/.test(t)) return 'TikTok';
    if (/whats|wa\b/.test(t)) return 'WhatsApp'; if (/linked/.test(t)) return 'LinkedIn'; if (/twitter|^x$/.test(t)) return 'X'; if (/you ?tube|yt\b/.test(t)) return 'YouTube';
    return '';
  }
  function plan(r) {
    r = r || {};
    return { title: str(r.title, 120), posts: (Array.isArray(r.posts) ? r.posts : []).slice(0, MAX_POSTS).map(normPost).sort(function (a, b) { return a.day - b.day; }) };
  }
  // The date of a post: the first day of the campaign plus (day - 1), at the chosen hour, Accra time (GMT all year).
  function postDate(start, day, hour) {
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(start || ''));
    if (!m) return null;
    var d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3] + (Math.max(1, +day || 1) - 1), clamp(Math.round(hour || 0), 0, 23), 0, 0));
    return isNaN(d) ? null : d;
  }
  function dayLabel(start, day) {
    var d = postDate(start, day, 12);
    return d ? d.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' }) : 'Day ' + day;
  }
  function postText(p) { return [p.headline, p.caption, p.hashtags].filter(function (x) { return x && String(x).trim(); }).join('\n\n'); }
  // The registered Social Media channel for a platform: the first active one, otherwise the first paused one.
  function channelFor(platform, channels) {
    var list = (channels || []).filter(function (c) { return c.platform === platform; });
    return list.filter(function (c) { return c.status === 'active'; })[0] || list[0] || null;
  }
  // What social_media_post_save needs for one post. Posts always go in as drafts; nobody publishes from here.
  function socialArgs(p, channel, start, hour) {
    var when = postDate(start, p.day, hour);
    var fmt = p.format === 'text' ? 'text' : p.format;
    return { post_id_: p.sm_id || null, title_: str(p.headline || (p.caption || '').split('\n')[0], 180), channel_id_: channel.id,
      body_: str(postText(p), 10000), format_: fmt, scheduled_for_: when ? when.toISOString() : null, status_: 'draft',
      notes_: str('From Creative House' + (p.picture ? '. Picture idea: ' + p.picture : ''), 2000) };
  }
  // Splits a plan into posts that can go to the calendar and those that cannot (no channel, or WhatsApp).
  function socialSplit(posts, channels) {
    var go = [], skip = {};
    (posts || []).forEach(function (p) {
      var c = p.platform === 'WhatsApp' ? null : channelFor(p.platform, channels);
      if (c && String(postText(p)).trim()) go.push({ post: p, channel: c }); else skip[p.platform] = (skip[p.platform] || 0) + 1;
    });
    return { go: go, skip: skip };
  }
  // The whole plan as plain text, to copy or download.
  function planText(d) {
    var head = (d.title || 'Campaign') + (d.start ? '\nStarts ' + dayLabel(d.start, 1) : '');
    return head + '\n\n' + (d.posts || []).map(function (p) {
      return (d.start ? dayLabel(d.start, p.day) : 'Day ' + p.day) + ' · ' + p.platform + ' · ' + (FORMAT_NAMES[p.format] || p.format) + '\n' + postText(p) + (p.picture ? '\nPicture: ' + p.picture : '');
    }).join('\n\n---\n\n');
  }
  function csvCell(v) { var s = String(v == null ? '' : v); return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; }
  function planCsv(d) {
    var rows = [['Day', 'Date', 'Platform', 'Format', 'Headline', 'Caption', 'Hashtags', 'Picture idea']];
    (d.posts || []).forEach(function (p) { rows.push([p.day, d.start ? dayLabel(d.start, p.day) : '', p.platform, FORMAT_NAMES[p.format] || p.format, p.headline, p.caption, p.hashtags, p.picture]); });
    return rows.map(function (r) { return r.map(csvCell).join(','); }).join('\r\n');
  }
  // What the AI is asked for a campaign: the facts the team gave, with the platforms and the length.
  function campaignAsk(d) {
    return ['What we are promoting: ' + str(d.about, 2500), d.offer ? 'Offer (only this, nothing else): ' + str(d.offer, 400) : '', d.audience ? 'Who it is for: ' + str(d.audience, 300) : '',
      d.contact ? 'How to reach us: ' + str(d.contact, 200) : ''].filter(Boolean).join('\n');
  }
  function blogAsk(d) {
    return ['Topic: ' + str(d.topic, 400), d.facts ? 'Facts to use (only these): ' + str(d.facts, 2500) : '', d.audience ? 'Readers: ' + str(d.audience, 300) : '',
      d.cta ? 'End with this call to action: ' + str(d.cta, 300) : ''].filter(Boolean).join('\n');
  }

  // ---------- AI Create ----------
  function stylePrompt(text, style) {
    var t = str(text, 600), s = STYLES.filter(function (x) { return x[0] === style; })[0];
    if (!s) return t;
    var full = t.replace(/[.\s]+$/, '') + ', ' + s[2];
    return full.length <= 600 ? full : t;
  }
  // How much of today's free allowance is left, from studio_ai_feed's engines.
  function left(e) {
    e = e || {};
    return { pictures: Math.max(0, (+e.image_cap || 0) - (+e.images_today || 0)), letters: Math.max(0, (+e.voice_letters || 0) - (+e.voice_used || 0)),
      minutes: Math.max(0, Math.floor(((+e.caption_seconds || 0) - (+e.captions_used || 0)) / 60)) };
  }
  // A feed item's note: the prompt of a picture, or the words of a voice ("AI voice (luna): Hello").
  function feedText(item) {
    var n = String(item && item.note || '');
    var m = /^AI voice \(([a-z]+)\):\s*([\s\S]*)$/.exec(n);
    return m ? { voice: m[1], text: m[2] } : { voice: '', text: n };
  }
  function voiceName(key) { var v = VOICES.filter(function (x) { return x[0] === key; })[0]; return v ? v[1] : key; }
  function feedFilter(items, f) { return (items || []).filter(function (i) { return f === 'all' || (f === 'mine' ? i.mine : i.kind === f); }); }

  return { MAX_POSTS: MAX_POSTS, LENGTHS: LENGTHS, TONES: TONES, LANGUAGES: LANGUAGES, PLATFORMS: PLATFORMS, SOCIAL_PLATFORMS: SOCIAL_PLATFORMS,
    FORMATS: FORMATS, FORMAT_NAMES: FORMAT_NAMES, DAYS: DAYS, HOURS: HOURS, STYLES: STYLES, IDEAS: IDEAS, VOICES: VOICES, PAID: PAID,
    slug: slug, words: words, readMinutes: readMinutes, blogFrom: blogFrom, blogPayload: blogPayload, esc: esc, md: md, plain: plain,
    uid: uid, normPost: normPost, matchPlatform: matchPlatform, plan: plan, postDate: postDate, dayLabel: dayLabel, postText: postText,
    channelFor: channelFor, socialArgs: socialArgs, socialSplit: socialSplit, planText: planText, planCsv: planCsv, campaignAsk: campaignAsk, blogAsk: blogAsk,
    stylePrompt: stylePrompt, left: left, feedText: feedText, voiceName: voiceName, feedFilter: feedFilter };
});
