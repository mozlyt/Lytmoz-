// Creative House video engine, the parts that are only arithmetic (App 47, round 3). The video editor, the drama
// studio and the whiteboard all describe a video the same way: a list of clips on one timeline (videos, photos, title
// cards and whiteboard scenes), words on top, captions, and sound (music, voice-over, AI voice). Everything here is
// plain maths on that description, so it is tested without a browser; drawing and recording live in creative-video.js.
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.LZVideoCore = api;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  // The shapes a video can take, and the size it is recorded at (720 on the short side keeps phones smooth).
  var FORMATS = { '9:16': [720, 1280], '1:1': [720, 720], '4:5': [720, 900], '16:9': [1280, 720] };
  var FORMAT_NAMES = [['9:16', 'Reels & Status'], ['1:1', 'Square post'], ['4:5', 'Feed post'], ['16:9', 'YouTube']];
  var FITS = [['cover', 'Fill'], ['contain', 'Fit whole']];
  var BACKS = [['blur', 'Blurred'], ['#000000', 'Black'], ['#ffffff', 'White'], ['#F4EFE7', 'Cream'], ['#1B1714', 'Ink']];
  var MOTIONS = [['zoomin', 'Zoom in'], ['zoomout', 'Zoom out'], ['left', 'Slide left'], ['right', 'Slide right'], ['none', 'Still']];
  var TEXT_STYLES = [['bold', 'Bold'], ['box', 'Box'], ['neon', 'Copper'], ['soft', 'Soft']];
  var CAPTION_STYLES = [['clean', 'Clean'], ['box', 'Box'], ['yellow', 'Yellow'], ['pop', 'Word pop']];
  var POSITIONS = [['top', 'Top'], ['middle', 'Middle'], ['bottom', 'Bottom']];
  // How a title card lays out its words (26 Dec 2026, for the video templates).
  var TITLE_LOOKS = [['plain', 'Centred'], ['big', 'Huge'], ['bar', 'Side bar'], ['frame', 'Frame']];
  // AI voices (Cloudflare Workers AI, Deepgram Aura). Names are the voice's own; the words say how it sounds.
  var VOICES = [['asteria', 'Asteria · warm woman'], ['luna', 'Luna · calm woman'], ['athena', 'Athena · clear woman'], ['hera', 'Hera · mature woman'],
    ['stella', 'Stella · bright woman'], ['orion', 'Orion · steady man'], ['arcas', 'Arcas · deep man'], ['orpheus', 'Orpheus · smooth man'],
    ['angus', 'Angus · lively man'], ['helios', 'Helios · bright man'], ['perseus', 'Perseus · firm man'], ['zeus', 'Zeus · strong man']];
  // Recording with sound: MP4 first, because WhatsApp and Instagram take it everywhere.
  var AV_MIMES = ['video/mp4;codecs=avc1.42E01E,mp4a.40.2', 'video/mp4;codecs=avc1,mp4a.40.2', 'video/mp4', 'video/webm;codecs=vp9,opus', 'video/webm;codecs=vp8,opus', 'video/webm'];
  var MAX_CLIPS = 40, MAX_TEXTS = 30, MAX_TRACKS = 12, MAX_CUES = 400, MAX_SECONDS = 600;
  var PHOTO_SECONDS = 3, TITLE_SECONDS = 3, MIN_CLIP = 0.3;

  function num(v, d) { v = +v; return isFinite(v) ? v : d; }
  function clamp(v, a, b) { return Math.min(b, Math.max(a, v)); }
  function round2(v) { return Math.round(v * 100) / 100; }
  function uid() { return Math.random().toString(36).slice(2, 10); }
  function pick(list, v, d) { for (var i = 0; i < list.length; i++) if (list[i][0] === v) return v; return d; }

  // ---------- clips ----------
  // A clip's length on the timeline. Videos play from "in" to "out"; photos, titles and board scenes have a length.
  function clipLength(c) {
    if (!c) return 0;
    if (c.type === 'video') return Math.max(MIN_CLIP, num(c.out, 0) - num(c.in, 0));
    return clamp(num(c.len, c.type === 'title' ? TITLE_SECONDS : PHOTO_SECONDS), MIN_CLIP, 60);
  }
  // Keeps a clip within its own limits, so a saved project can never ask for something impossible.
  function normClip(c) {
    c = c || {};
    var o = { id: String(c.id || uid()).slice(0, 12), type: ['video', 'photo', 'title', 'board'].indexOf(c.type) >= 0 ? c.type : 'photo' };
    if (c.path) o.path = String(c.path);
    // an empty photo place from a template, waiting for the person's own photo or video
    if (!o.path && o.type === 'photo' && c.slot) o.slot = String(c.slot).slice(0, 40);
    if (c.name) o.name = String(c.name).slice(0, 80);
    if (o.type === 'video') {
      var dur = Math.max(MIN_CLIP, num(c.dur, 0) || num(c.out, 0) || MIN_CLIP);
      o.dur = round2(dur);
      o.in = round2(clamp(num(c.in, 0), 0, dur - MIN_CLIP));
      o.out = round2(clamp(num(c.out, dur), o.in + MIN_CLIP, dur));
      o.vol = clamp(num(c.vol, 1), 0, 2); o.mute = !!c.mute;
    } else {
      o.len = round2(clamp(num(c.len, o.type === 'title' ? TITLE_SECONDS : PHOTO_SECONDS), MIN_CLIP, 60));
    }
    o.fit = pick(FITS, c.fit, 'cover');
    o.motion = pick(MOTIONS, c.motion, o.type === 'photo' ? 'zoomin' : 'none');
    o.fade = !!c.fade;
    if (o.type === 'title') o.look = pick(TITLE_LOOKS, c.look, 'plain');
    if (o.type === 'title' || o.type === 'board') { o.text = String(c.text || '').slice(0, 160); o.sub = String(c.sub || '').slice(0, 200); o.bg = /^#[0-9a-f]{6}$/i.test(c.bg) ? c.bg : (o.type === 'board' ? '#ffffff' : '#1B1714'); }
    if (o.type === 'board') o.icons = (Array.isArray(c.icons) ? c.icons : []).map(String).filter(function (i) { return ICONS[i]; }).slice(0, 3);
    return o;
  }
  function timeline(clips) {
    var t = 0, out = [];
    (clips || []).forEach(function (c, i) { var len = clipLength(c); out.push({ clip: c, index: i, start: t, end: t + len }); t += len; });
    return out;
  }
  function total(clips) { var tl = timeline(clips); return tl.length ? tl[tl.length - 1].end : 0; }
  // Which clip shows at time t, and how far into it. The last frame belongs to the last clip.
  function at(clips, t) {
    var tl = timeline(clips);
    if (!tl.length) return null;
    t = clamp(t, 0, tl[tl.length - 1].end);
    for (var i = 0; i < tl.length; i++) if (t < tl[i].end || i === tl.length - 1) {
      var local = t - tl[i].start;
      return { clip: tl[i].clip, index: i, start: tl[i].start, end: tl[i].end, local: local, src: tl[i].clip.type === 'video' ? num(tl[i].clip.in, 0) + local : local };
    }
    return null;
  }
  // Cuts one clip in two at a point inside it. Too close to an end: nothing changes.
  function split(clips, index, local) {
    var c = clips[index]; if (!c) return clips;
    var len = clipLength(c);
    if (local < MIN_CLIP || local > len - MIN_CLIP) return clips;
    var a = JSON.parse(JSON.stringify(c)), b = JSON.parse(JSON.stringify(c));
    b.id = uid();
    if (c.type === 'video') { a.out = round2(num(c.in, 0) + local); b.in = a.out; }
    else { a.len = round2(local); b.len = round2(len - local); }
    var out = clips.slice(); out.splice(index, 1, a, b);
    return out;
  }
  function move(clips, index, dir) {
    var j = index + dir; if (j < 0 || j >= clips.length || index < 0 || index >= clips.length) return clips;
    var out = clips.slice(), x = out[index]; out[index] = out[j]; out[j] = x; return out;
  }
  // A photo slideshow: every photo gets the same length and an alternating gentle movement.
  function slideshow(paths, seconds) {
    var m = ['zoomin', 'left', 'zoomout', 'right'];
    return (paths || []).slice(0, MAX_CLIPS).map(function (p, i) { return normClip({ type: 'photo', path: p, len: seconds || PHOTO_SECONDS, motion: m[i % m.length], fade: i > 0 }); });
  }
  // How a photo moves while it shows (p runs 0 to 1 over the clip).
  function motionAt(motion, p) {
    p = clamp(p, 0, 1);
    var e = p * p * (3 - 2 * p);
    switch (motion) {
      case 'zoomin': return { s: 1 + 0.12 * e, x: 0, y: 0 };
      case 'zoomout': return { s: 1.12 - 0.12 * e, x: 0, y: 0 };
      case 'left': return { s: 1.12, x: 0.05 - 0.1 * e, y: 0 };
      case 'right': return { s: 1.12, x: -0.05 + 0.1 * e, y: 0 };
      default: return { s: 1, x: 0, y: 0 };
    }
  }
  // Where a picture of sw × sh goes in a frame of dw × dh: filling it (cover) or whole inside it (contain).
  function fitRect(sw, sh, dw, dh, fit) {
    var k = fit === 'contain' ? Math.min(dw / sw, dh / sh) : Math.max(dw / sw, dh / sh);
    var w = sw * k, h = sh * k;
    return { x: (dw - w) / 2, y: (dh - h) / 2, w: w, h: h };
  }
  // Fade between clips: the first and last 0.35 s of a clip that asks for it.
  function fadeAt(clip, local) {
    if (!clip || !clip.fade) return 1;
    var len = clipLength(clip), f = 0.35;
    return clamp(Math.min(local / f, (len - local) / f + 1), 0, 1);
  }

  // ---------- words on the video ----------
  function normText(x) {
    x = x || {};
    var s = clamp(num(x.start, 0), 0, MAX_SECONDS), e = clamp(num(x.end, s + 3), s + MIN_CLIP, MAX_SECONDS);
    return { id: String(x.id || uid()).slice(0, 12), text: String(x.text || '').slice(0, 160), start: round2(s), end: round2(e),
      pos: pick(POSITIONS, x.pos, 'middle'), style: pick(TEXT_STYLES, x.style, 'bold'), size: clamp(Math.round(num(x.size, 7)), 4, 14) };
  }
  function textsAt(texts, t) { return (texts || []).filter(function (x) { return x.text && t >= x.start && t < x.end; }); }
  // Breaks words into lines that fit a width, measuring with the given function (pixels, or letters in tests).
  function wrapLines(text, maxW, measure) {
    var words = String(text || '').split(/\s+/).filter(Boolean), lines = [], cur = '';
    words.forEach(function (w) {
      var t = cur ? cur + ' ' + w : w;
      if (!cur || measure(t) <= maxW) cur = t; else { lines.push(cur); cur = w; }
    });
    if (cur) lines.push(cur);
    return lines;
  }

  // ---------- captions ----------
  // Whisper gives words with times; captions show a few words at a time, never more than ~2.6 s or 32 letters.
  function cuesFromWords(words, offset, maxChars, maxDur) {
    maxChars = maxChars || 32; maxDur = maxDur || 2.6; offset = offset || 0;
    var cues = [], cur = null;
    (words || []).forEach(function (w) {
      var text = String(w.word || w.text || '').trim(); if (!text) return;
      var s = num(w.start, NaN), e = num(w.end, NaN); if (!isFinite(s) || !isFinite(e)) return;
      s += offset; e = Math.max(e + offset, s + 0.05);
      var endsSentence = /[.!?]$/.test(text);
      if (cur && ((cur.text + ' ' + text).length > maxChars || e - cur.start > maxDur || s - cur.end > 0.8)) { cues.push(cur); cur = null; }
      if (!cur) cur = { start: round2(s), end: round2(e), text: text, words: [] };
      else { cur.text += ' ' + text; cur.end = round2(e); }
      cur.words.push({ w: text, s: round2(s), e: round2(e) });
      if (endsSentence) { cues.push(cur); cur = null; }
    });
    if (cur) cues.push(cur);
    return cues;
  }
  // Segments without word times (or text typed for a scene): spread the words evenly over the time given.
  function cuesFromText(text, start, end, maxChars) {
    maxChars = maxChars || 32;
    var parts = wrapLines(text, maxChars, function (s) { return s.length; });
    if (!parts.length) return [];
    var letters = parts.reduce(function (a, p) { return a + p.length; }, 0), t = start, out = [];
    parts.forEach(function (p) {
      var len = (end - start) * (p.length / letters);
      out.push({ start: round2(t), end: round2(t + len), text: p });
      t += len;
    });
    return out;
  }
  function cuesFromWhisper(result, offset) {
    var segs = (result && result.segments) || [], words = [];
    segs.forEach(function (s) { if (Array.isArray(s.words) && s.words.length) words = words.concat(s.words); });
    if (words.length) return cuesFromWords(words, offset);
    var out = [];
    segs.forEach(function (s) { out = out.concat(cuesFromText(s.text, num(s.start, 0) + (offset || 0), num(s.end, 0) + (offset || 0))); });
    return out;
  }
  function normCue(c) {
    c = c || {};
    var s = clamp(num(c.start, 0), 0, MAX_SECONDS), e = clamp(num(c.end, s + 1), s + 0.1, MAX_SECONDS);
    var o = { start: round2(s), end: round2(e), text: String(c.text || '').replace(/\s+/g, ' ').trim().slice(0, 120) };
    if (Array.isArray(c.words)) o.words = c.words.slice(0, 30).map(function (w) { return { w: String(w.w || '').slice(0, 40), s: round2(num(w.s, s)), e: round2(num(w.e, e)) }; });
    return o;
  }
  function cueAt(cues, t) { for (var i = 0; i < (cues || []).length; i++) if (t >= cues[i].start && t < cues[i].end) return cues[i]; return null; }
  function stamp(t, sep) {
    t = Math.max(0, t); var h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = Math.floor(t) % 60, ms = Math.round((t - Math.floor(t)) * 1000);
    if (ms === 1000) { ms = 0; s += 1; }
    var p = function (n, w) { n = String(n); while (n.length < w) n = '0' + n; return n; };
    return p(h, 2) + ':' + p(m, 2) + ':' + p(s, 2) + sep + p(ms, 3);
  }
  // Subtitles file for YouTube and Facebook.
  function srt(cues) {
    return (cues || []).filter(function (c) { return c.text; }).map(function (c, i) { return (i + 1) + '\n' + stamp(c.start, ',') + ' --> ' + stamp(c.end, ',') + '\n' + c.text + '\n'; }).join('\n');
  }
  function clock(t) { t = Math.max(0, t || 0); var m = Math.floor(t / 60), s = Math.floor(t % 60); return m + ':' + (s < 10 ? '0' : '') + s; }

  // ---------- sound ----------
  function normTrack(x) {
    x = x || {};
    var dur = Math.max(0.1, num(x.dur, 1));
    return { id: String(x.id || uid()).slice(0, 12), kind: ['music', 'voice'].indexOf(x.kind) >= 0 ? x.kind : 'voice', path: String(x.path || ''),
      name: String(x.name || '').slice(0, 80), start: round2(clamp(num(x.start, 0), 0, MAX_SECONDS)), dur: round2(dur),
      in: round2(clamp(num(x.in, 0), 0, Math.max(0, dur - 0.1))), vol: clamp(num(x.vol, x.kind === 'music' ? 0.6 : 1), 0, 2),
      loop: x.kind === 'music' && !!x.loop };
  }
  // How long a track plays on the timeline (music can loop to the end of the video).
  function trackSpan(tr, videoLen) {
    var once = Math.max(0, tr.dur - tr.in);
    var end = tr.loop ? videoLen : Math.min(videoLen, tr.start + once);
    return { start: tr.start, end: Math.max(tr.start, end) };
  }
  // Music goes quieter while someone speaks (a voice track, or a video clip's own sound when ducking is on).
  function musicGain(tracks, t, base, duck) {
    if (!duck) return base;
    var speaking = (tracks || []).some(function (tr) { return tr.kind === 'voice' && t >= tr.start && t < tr.start + (tr.dur - tr.in); });
    return speaking ? base * 0.3 : base;
  }

  // Sound for captions: 16 kHz, one channel, 16-bit WAV, in pieces of at most a minute (Whisper's sweet spot).
  function resample(samples, fromRate, toRate) {
    if (fromRate === toRate) return samples;
    var ratio = fromRate / toRate, n = Math.floor(samples.length / ratio), out = new Float32Array(n);
    for (var i = 0; i < n; i++) {
      var a = Math.floor(i * ratio), b = Math.min(samples.length, Math.floor((i + 1) * ratio)), sum = 0;
      if (b <= a) { out[i] = samples[a] || 0; continue; }
      for (var j = a; j < b; j++) sum += samples[j];
      out[i] = sum / (b - a);
    }
    return out;
  }
  function wav16(samples, rate) {
    var n = samples.length, buf = new ArrayBuffer(44 + n * 2), v = new DataView(buf);
    var w = function (o, s) { for (var i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
    w(0, 'RIFF'); v.setUint32(4, 36 + n * 2, true); w(8, 'WAVE'); w(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
    v.setUint32(24, rate, true); v.setUint32(28, rate * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true); w(36, 'data'); v.setUint32(40, n * 2, true);
    for (var i = 0; i < n; i++) { var s = clamp(samples[i], -1, 1); v.setInt16(44 + i * 2, s < 0 ? s * 0x8000 : s * 0x7fff, true); }
    return new Uint8Array(buf);
  }
  function chunks(length, rate, seconds) {
    var size = Math.round(rate * (seconds || 60)), out = [];
    for (var a = 0; a < length; a += size) out.push([a, Math.min(length, a + size)]);
    return out;
  }
  // Is there anyone speaking in this stretch of sound at all? (Saves the free allowance on music-only videos.)
  function loudEnough(samples) {
    var sum = 0, n = 0;
    for (var i = 0; i < samples.length; i += 16) { sum += samples[i] * samples[i]; n++; }
    return n > 0 && Math.sqrt(sum / n) > 0.004;
  }

  // ---------- drama and whiteboard scenes ----------
  // About 2.6 words a second of speech, plus a breath; at least 3 s and at most 20 s a scene.
  function sceneLength(s) {
    if (s && num(s.len, 0) > 0) return clamp(num(s.len, 0), 2, 30);
    var spoken = s && num(s.audioDur, 0) > 0 ? num(s.audioDur, 0) + 0.8 : 0;
    var words = String((s && (s.narration || s.line)) || '').split(/\s+/).filter(Boolean).length;
    return round2(clamp(Math.max(spoken, words / 2.6 + 1.2, 3), 3, 20));
  }
  // A drama or whiteboard project becomes an ordinary timeline, so one player records all three kinds.
  function fromScenes(kind, d) {
    d = d || {};
    var clips = [], texts = [], tracks = [], cues = [], t = 0;
    (d.scenes || []).slice(0, MAX_CLIPS).forEach(function (s, i) {
      var len = sceneLength(s);
      if (kind === 'whiteboard') clips.push(normClip({ type: 'board', len: len, text: s.heading, icons: s.icons, bg: d.board || '#ffffff', fade: i > 0 }));
      else if (s.image) clips.push(normClip({ type: 'photo', path: s.image, len: len, motion: ['zoomin', 'left', 'zoomout', 'right'][i % 4], fade: i > 0 }));
      else clips.push(normClip({ type: 'title', len: len, text: s.place || '', sub: '', bg: '#1B1714', fade: i > 0 }));
      if (kind !== 'whiteboard' && s.line) texts.push(normText({ text: s.line, start: t + 0.3, end: t + len - 0.2, pos: 'top', style: d.textStyle || 'box', size: 6 }));
      if (s.audio) tracks.push(normTrack({ kind: 'voice', path: s.audio, start: t + 0.3, dur: num(s.audioDur, len), name: 'Scene ' + (i + 1) }));
      if (d.captions !== false && s.narration) cues = cues.concat(cuesFromText(s.narration, t + 0.3, t + Math.max(1, (num(s.audioDur, 0) || len - 0.8) + 0.3)));
      t += len;
    });
    if (d.music) tracks.push(normTrack({ kind: 'music', path: d.music, start: 0, dur: num(d.musicDur, t), vol: num(d.musicVol, 0.5), loop: true, name: 'Music' }));
    return { clips: clips, texts: texts, tracks: tracks, cues: cues, format: FORMATS[d.format] ? d.format : '9:16', back: 'blur', capStyle: d.capStyle || 'clean', duck: true };
  }

  // ---------- the whole project ----------
  function normVideo(d) {
    d = d || {};
    return {
      format: FORMATS[d.format] ? d.format : '9:16',
      back: pick(BACKS, d.back, 'blur'),
      clips: (Array.isArray(d.clips) ? d.clips : []).slice(0, MAX_CLIPS).map(normClip),
      texts: (Array.isArray(d.texts) ? d.texts : []).slice(0, MAX_TEXTS).map(normText),
      tracks: (Array.isArray(d.tracks) ? d.tracks : []).filter(function (x) { return x && x.path; }).slice(0, MAX_TRACKS).map(normTrack),
      cues: (Array.isArray(d.cues) ? d.cues : []).slice(0, MAX_CUES).map(normCue),
      capStyle: pick(CAPTION_STYLES, d.capStyle, 'clean'), capPos: pick(POSITIONS, d.capPos, 'bottom'), captions: d.captions !== false,
      duck: d.duck !== false, caption: String(d.caption || '').slice(0, 2200)
    };
  }
  // Every stored file a project names (checked again by the database before it saves).
  function paths(d) {
    var out = [];
    (d.clips || []).forEach(function (c) { if (c.path) out.push(c.path); });
    (d.tracks || []).forEach(function (t) { if (t.path) out.push(t.path); });
    (d.scenes || []).forEach(function (s) { if (s.image) out.push(s.image); if (s.audio) out.push(s.audio); });
    if (d.music) out.push(d.music);
    return out.filter(function (p, i) { return out.indexOf(p) === i; });
  }

  // ---------- whiteboard drawings ----------
  // Simple line drawings in a 100 × 100 box, drawn stroke by stroke like a hand with a marker.
  function arc(cx, cy, r, a0, a1, n) { var o = []; n = n || 18; for (var i = 0; i <= n; i++) { var a = (a0 + (a1 - a0) * i / n) * Math.PI / 180; o.push([round2(cx + r * Math.cos(a)), round2(cy + r * Math.sin(a))]); } return o; }
  function box(x, y, w, h) { return [[x, y], [x + w, y], [x + w, y + h], [x, y + h], [x, y]]; }
  var ICONS = {
    house: [[[15, 50], [50, 18], [85, 50]], box(24, 47, 52, 40), box(43, 62, 14, 25), box(30, 55, 9, 9), box(61, 55, 9, 9)],
    phone: [box(32, 10, 36, 80), [[44, 17], [56, 17]], arc(50, 81, 3.5, 0, 360, 12)],
    shop: [[[15, 40], [22, 18], [78, 18], [85, 40], [15, 40]], box(20, 40, 60, 46), box(30, 56, 16, 30), box(54, 52, 18, 16)],
    person: [arc(50, 24, 12, 0, 360), [[50, 36], [50, 64]], [[30, 48], [50, 42], [70, 48]], [[50, 64], [36, 88]], [[50, 64], [64, 88]]],
    people: [arc(34, 30, 10, 0, 360), [[20, 80], [22, 52], [34, 44], [46, 52], [48, 80]], arc(68, 34, 9, 0, 360), [[56, 80], [57, 56], [68, 48], [79, 56], [80, 80]]],
    money: [box(12, 30, 76, 42), arc(50, 51, 11, 0, 360), [[50, 43], [50, 59]], [[20, 38], [26, 38]], [[74, 64], [80, 64]]],
    clock: [arc(50, 50, 36, 0, 360, 28), [[50, 50], [50, 26]], [[50, 50], [66, 58]]],
    check: [[[18, 52], [40, 74], [84, 26]]],
    cross: [[[22, 22], [78, 78]], [[78, 22], [22, 78]]],
    arrow: [[[12, 50], [84, 50]], [[64, 30], [86, 50], [64, 70]]],
    star: [[[50, 10], [61, 38], [90, 38], [66, 56], [75, 86], [50, 68], [25, 86], [34, 56], [10, 38], [39, 38], [50, 10]]],
    chart: [[[14, 12], [14, 86], [88, 86]], box(24, 60, 12, 26), box(44, 44, 12, 42), box(64, 26, 12, 60), [[22, 50], [44, 34], [62, 20], [80, 12]]],
    globe: [arc(50, 50, 36, 0, 360, 28), [[14, 50], [86, 50]], arc(50, 50, 16, -90, 90, 14).concat(arc(50, 50, 16, 90, 270, 14)), [[22, 30], [78, 30]], [[22, 70], [78, 70]]],
    heart: [[[50, 84], [18, 50]].concat(arc(32, 36, 17, 140, 320, 12)).concat(arc(66, 36, 17, 220, 400, 12)).concat([[82, 50], [50, 84]])],
    idea: [arc(50, 40, 24, 135, 405, 24), [[38, 60], [38, 72], [62, 72], [62, 60]], [[40, 80], [60, 80]], [[44, 87], [56, 87]], [[50, 28], [44, 40], [56, 40], [50, 52]]],
    chat: [[[14, 18], [86, 18], [86, 64], [44, 64], [28, 82], [30, 64], [14, 64], [14, 18]], [[28, 34], [72, 34]], [[28, 48], [60, 48]]],
    laptop: [box(22, 20, 56, 40), [[10, 74], [90, 74], [82, 62], [18, 62], [10, 74]]],
    calendar: [box(16, 20, 68, 64), [[16, 36], [84, 36]], [[32, 12], [32, 26]], [[68, 12], [68, 26]], [[28, 50], [36, 50]], [[46, 50], [54, 50]], [[64, 50], [72, 50]], [[28, 66], [36, 66]], [[46, 66], [54, 66]]],
    location: [[[50, 88], [28, 52]].concat(arc(50, 36, 24, 150, 390, 22)).concat([[72, 52], [50, 88]]), arc(50, 36, 9, 0, 360, 14)],
    gift: [box(16, 40, 68, 46), box(12, 28, 76, 12), [[50, 28], [50, 86]], arc(40, 22, 8, 0, 300, 12), arc(60, 22, 8, 240, 540, 12)]
  };
  var ICON_NAMES = [['house', 'House'], ['phone', 'Phone'], ['shop', 'Shop'], ['person', 'Person'], ['people', 'People'], ['money', 'Money'], ['clock', 'Clock'],
    ['check', 'Tick'], ['cross', 'Cross'], ['arrow', 'Arrow'], ['star', 'Star'], ['chart', 'Chart'], ['globe', 'Globe'], ['heart', 'Heart'], ['idea', 'Idea'],
    ['chat', 'Chat'], ['laptop', 'Laptop'], ['calendar', 'Calendar'], ['location', 'Location'], ['gift', 'Gift']];
  function strokeLength(s) { var l = 0; for (var i = 1; i < s.length; i++) l += Math.hypot(s[i][0] - s[i - 1][0], s[i][1] - s[i - 1][1]); return l; }
  // The part of a drawing done after a share p (0 to 1) of the drawing time; the pen is at the last point.
  function drawn(strokes, p) {
    var lens = strokes.map(strokeLength), all = lens.reduce(function (a, b) { return a + b; }, 0), left = clamp(p, 0, 1) * all, out = [], pen = null;
    for (var i = 0; i < strokes.length && left > 0; i++) {
      var s = strokes[i];
      if (left >= lens[i]) { out.push(s); left -= lens[i]; pen = s[s.length - 1]; continue; }
      var part = [s[0]];
      for (var j = 1; j < s.length; j++) {
        var d = Math.hypot(s[j][0] - s[j - 1][0], s[j][1] - s[j - 1][1]);
        if (left >= d) { part.push(s[j]); left -= d; continue; }
        var k = d ? left / d : 0, q = [s[j - 1][0] + (s[j][0] - s[j - 1][0]) * k, s[j - 1][1] + (s[j][1] - s[j - 1][1]) * k];
        part.push(q); pen = q; left = 0; break;
      }
      out.push(part); if (left > 0) pen = part[part.length - 1];
      left = 0;
    }
    return { strokes: out, pen: p >= 1 ? null : pen };
  }
  // A board scene: the heading is written first, then each drawing; the last 30% stays still.
  function boardPlan(clip, local) {
    var len = clipLength(clip), work = len * 0.7, p = clamp(local / work, 0, 1), icons = clip.icons || [];
    var parts = 1 + icons.length, each = 1 / parts;
    return { heading: clamp(p / each, 0, 1), icons: icons.map(function (n, i) { return { name: n, p: clamp((p - each * (i + 1)) / each, 0, 1) }; }), done: p >= 1 };
  }

  return { FORMATS: FORMATS, FORMAT_NAMES: FORMAT_NAMES, FITS: FITS, BACKS: BACKS, MOTIONS: MOTIONS, TEXT_STYLES: TEXT_STYLES, CAPTION_STYLES: CAPTION_STYLES,
    POSITIONS: POSITIONS, TITLE_LOOKS: TITLE_LOOKS, VOICES: VOICES, AV_MIMES: AV_MIMES, ICONS: ICONS, ICON_NAMES: ICON_NAMES,
    MAX_CLIPS: MAX_CLIPS, MAX_TEXTS: MAX_TEXTS, MAX_TRACKS: MAX_TRACKS, MAX_SECONDS: MAX_SECONDS, PHOTO_SECONDS: PHOTO_SECONDS, MIN_CLIP: MIN_CLIP,
    uid: uid, clipLength: clipLength, normClip: normClip, timeline: timeline, total: total, at: at, split: split, move: move, slideshow: slideshow,
    motionAt: motionAt, fitRect: fitRect, fadeAt: fadeAt, normText: normText, textsAt: textsAt, wrapLines: wrapLines,
    cuesFromWords: cuesFromWords, cuesFromText: cuesFromText, cuesFromWhisper: cuesFromWhisper, normCue: normCue, cueAt: cueAt, srt: srt, clock: clock,
    normTrack: normTrack, trackSpan: trackSpan, musicGain: musicGain, resample: resample, wav16: wav16, chunks: chunks, loudEnough: loudEnough,
    sceneLength: sceneLength, fromScenes: fromScenes, normVideo: normVideo, paths: paths, drawn: drawn, boardPlan: boardPlan };
});
