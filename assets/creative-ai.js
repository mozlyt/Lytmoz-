// Creative House AI Create (App 47, round 4): describe a picture or type words for a voice, and the free Cloudflare
// Workers AI allowance makes it (FLUX-1 schnell pictures, Deepgram Aura-1 voices) through design-ai, inside the team's
// daily limits. Everything the team makes appears in one feed, from where it goes into the photo editor, a video, a
// download or a new prompt. AI video, talking avatars, AI music and upscaling need a paid AI service and stay off.
// Files stay in the private hq-design bucket. Nothing here posts, publishes or spends money.
(function () {
  if (!window.LZWordsCore) return;
  var W = window.LZWordsCore, H = null, S = null;
  var TABS = [['picture', 'Picture'], ['voice', 'Voice'], ['script', 'Script'], ['edit', 'Edit photo'], ['paid', 'Video · paid']];
  var FILTERS = [['all', 'All'], ['picture', 'Pictures'], ['voice', 'Voices'], ['mine', 'Mine']];
  var $ = function (id) { return document.getElementById(id); };
  function esc(s) { return H.esc(s); }

  function style() {
    if ($('ca-style')) return;
    var css = '.ca-box{background:#fff;border:1px solid var(--ch-line);border-radius:18px;padding:12px;margin:10px 0}' +
      '.ca-box textarea{min-height:84px;resize:vertical}.ca-go{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-top:8px}' +
      '.ca-feed{display:grid;grid-template-columns:1fr 1fr;gap:8px}.ca-it{position:relative;border-radius:16px;overflow:hidden;background:#e9dfd2;aspect-ratio:1/1;border:0;padding:0;cursor:pointer;font:inherit;text-align:left}' +
      '.ca-it img{width:100%;height:100%;object-fit:cover;display:block}.ca-it .cap{position:absolute;left:8px;right:8px;bottom:8px;background:rgba(20,15,10,.62);color:#fff;border-radius:10px;padding:4px 8px;font-size:11.5px;line-height:1.3;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}' +
      '.ca-it.v{background:linear-gradient(135deg,#2b1f35,#7a4f8f);color:#fff;display:flex;flex-direction:column;justify-content:center;align-items:center;gap:6px;padding:10px}' +
      '.ca-it.v .big{font-size:30px}.ca-it.v small{font-size:11.5px;opacity:.9;text-align:center;display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden}' +
      '.ca-sel{outline:3px solid var(--ch-cu);outline-offset:2px}.ca-sheet{background:#fff;border:1px solid var(--ch-line);border-radius:18px;padding:12px;margin:10px 0}' +
      '.ca-sheet img{width:100%;border-radius:12px;display:block;margin-bottom:8px}.ca-paid{display:grid;grid-template-columns:1fr 1fr;gap:8px}' +
      '.ca-paid div{background:#fff;border:1px dashed #d8c9b8;border-radius:14px;padding:10px;font-size:12.5px;color:var(--ch-muted)}.ca-paid b{display:block;color:var(--ch-ink);font-size:13px;margin-bottom:3px}' +
      '.ca-wait{display:inline-block;width:14px;height:14px;border-radius:50%;border:2px solid #e6d3bf;border-top-color:var(--ch-cu);animation:caspin 1s linear infinite;vertical-align:-2px;margin-right:6px}@keyframes caspin{to{transform:rotate(360deg)}}';
    var s = document.createElement('style'); s.id = 'ca-style'; s.textContent = css; document.head.appendChild(s);
  }

  // ---------- open ----------
  function open(helpers, tab, prefill) {
    H = helpers; style();
    S = { tab: tab || 'picture', feed: null, filter: 'all', error: null, busy: null, sel: null, style: 'photo', count: 1,
      prompt: prefill && prefill.prompt || '', voice: 'asteria', words: prefill && prefill.words || '', audio: null };
    paint();
    return load();
  }
  function close() { stopAudio(); S = null; }
  function load() {
    return H.rpc('studio_ai_feed').then(function (d) { if (!S) return; S.feed = d; S.error = null; paint(); return H.signed(d.items.map(function (i) { return i.path; }).slice(0, 60)).then(fillPics); },
      function (e) { if (!S) return; S.error = /schema cache|PGRST202|Could not find the function/i.test(e && e.message || '') ? 'AI Create needs its database update before it can be used.' : (e && e.message || 'AI Create could not load.'); paint(); });
  }
  function eng() { return S.feed && S.feed.engines || {}; }
  function canUse() { return !!(S.feed && S.feed.can_use); }

  // ---------- screen ----------
  function paint() {
    if (!S) return;
    H.root().innerHTML = H.wrap(
      '<div class="ch-top"><button type="button" class="ch-btn" data-ch="back" aria-label="Back">‹</button><h3>AI Create</h3></div>' +
      '<div class="ch-tabs" role="tablist">' + TABS.map(function (t) { return '<button type="button" class="ch-chip" data-ca-tab="' + t[0] + '" aria-pressed="' + (S.tab === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>' +
      (S.error ? '<p class="ch-muted" style="margin-top:10px">' + esc(S.error) + '</p>' : panel() + feed()));
    fillPics();
  }
  function notConnected() {
    var owner = S.feed && S.feed.owner;
    return '<p class="ch-muted" style="margin:0 0 6px">The free AI is not connected yet. ' + (owner ? 'Add the Cloudflare Workers AI token and Account ID in Design Studio → AI settings (both free).' : 'Ask the owner to connect Cloudflare Workers AI (free).') + '</p>' +
      (owner ? '<button type="button" class="ch-btn" data-ch-go="design">Open Design Studio</button>' : '');
  }
  function busyRow() { return S.busy ? '<p class="ch-muted" style="margin:8px 0 0"><span class="ca-wait"></span>' + esc(S.busy) + '</p>' : ''; }
  function panel() {
    if (!S.feed) return '<p class="ch-muted" style="margin-top:10px">Loading…</p>';
    var e = eng(), left = W.left(e), on = !!e.cloudflare, ro = !canUse();
    if (S.tab === 'picture') {
      return '<div class="ca-box">' + (on ? '' : notConnected()) +
        '<label for="ca-prompt">Describe it</label><textarea id="ca-prompt" data-ca-d="prompt" maxlength="560" placeholder="' + esc(W.IDEAS[0]) + '"' + (ro ? ' disabled' : '') + '>' + esc(S.prompt) + '</textarea>' +
        '<div class="ch-tabs" style="margin-top:6px">' + W.IDEAS.map(function (x, i) { return '<button type="button" class="ch-chip" data-ca-idea="' + i + '">' + esc(x.split(',')[0]) + '</button>'; }).join('') + '</div>' +
        '<label>Look</label><div class="ch-tabs">' + W.STYLES.map(function (s) { return '<button type="button" class="ch-chip" data-ca-style="' + s[0] + '" aria-pressed="' + (S.style === s[0]) + '">' + esc(s[1]) + '</button>'; }).join('') +
        '<button type="button" class="ch-chip" data-ca-style="" aria-pressed="' + (!S.style) + '">Just my words</button></div>' +
        '<label>How many</label><div class="ch-tabs">' + [1, 2, 4].map(function (n) { return '<button type="button" class="ch-chip" data-ca-count="' + n + '" aria-pressed="' + (S.count === n) + '">' + n + (n === 1 ? ' picture' : ' pictures') + '</button>'; }).join('') + '</div>' +
        '<div class="ca-go"><button type="button" class="ch-btn p" data-ca="make-pic"' + (!on || ro || S.busy ? ' disabled' : '') + '>Create · free</button>' +
        '<span class="ch-muted">' + (on ? left.pictures + ' of ' + (e.image_cap || 0) + ' free pictures left today for the team' : '') + '</span></div>' +
        '<p class="ch-muted" style="margin:6px 0 0">Pictures come out square. Crop them for a story or a post in the photo editor. Never show AI pictures as real photos of a real property or product.</p>' + busyRow() + '</div>' +
        '<div class="ch-sec"><b>Camera moves for AI video</b><small>needs paid AI</small></div><div class="ch-tabs">' + ['Crane up', 'Orbit', 'Dolly in', 'Drone fly'].map(function (m) { return '<button type="button" class="ch-chip" data-ca="paid" style="opacity:.6">' + m + '</button>'; }).join('') + '</div>';
    }
    if (S.tab === 'voice') {
      return '<div class="ca-box">' + (on ? '' : notConnected()) +
        '<label for="ca-words">What should the voice say?</label><textarea id="ca-words" data-ca-d="words" maxlength="1000" placeholder="Welcome to Mozlyt. Book your massage today and feel the difference."' + (ro ? ' disabled' : '') + '>' + esc(S.words) + '</textarea>' +
        '<p class="ch-muted" style="margin:4px 0 0" id="ca-count">' + S.words.length + ' of 1,000 letters</p>' +
        '<label>Voice</label><div class="ch-tabs" style="flex-wrap:wrap">' + W.VOICES.map(function (v) { return '<button type="button" class="ch-chip" data-ca-voice="' + v[0] + '" aria-pressed="' + (S.voice === v[0]) + '">' + esc(v[1]) + ' · ' + esc(v[2]) + '</button>'; }).join('') + '</div>' +
        '<div class="ca-go"><button type="button" class="ch-btn p" data-ca="make-voice"' + (!on || ro || S.busy ? ' disabled' : '') + '>Make the voice · free</button>' +
        '<span class="ch-muted">' + (on ? left.letters.toLocaleString('en') + ' of ' + (+e.voice_letters || 0).toLocaleString('en') + ' free letters left today' : '') + '</span></div>' +
        '<p class="ch-muted" style="margin:6px 0 0">The voices speak English. For Twi or Pidgin, record your own voice in the video editor.</p>' + busyRow() + '</div>';
    }
    if (S.tab === 'script') {
      return '<div class="ca-box"><p style="margin:0 0 8px">AI writes the script, then the scenes become a video with pictures, voices and captions.</p>' +
        '<div class="ch-row"><button type="button" class="ch-btn p" data-ch-tool="drama">🎬 Drama script</button><button type="button" class="ch-btn" data-ch-tool="board">✏️ Whiteboard script</button>' +
        '<button type="button" class="ch-btn" data-ch-tool="blog">📰 Blog article</button><button type="button" class="ch-btn" data-ch-tool="camp">📣 Campaign plan</button></div>' +
        (e.text ? '' : '<p class="ch-muted" style="margin:8px 0 0">Writing needs a text AI. ' + (S.feed.owner ? 'Add a free Gemini key in Creative Hub → AI &amp; Integrations.' : 'Ask the owner to add a free Gemini key.') + '</p>') + '</div>';
    }
    if (S.tab === 'edit') {
      return '<div class="ca-box"><p style="margin:0 0 8px">Change a photo you already have: crop, light, colour, filters, retouch, and cut the product out of its background. It runs on this phone for free.</p>' +
        '<div class="ch-row"><button type="button" class="ch-btn p" data-ch-tool="photo">Open the photo editor</button><button type="button" class="ch-btn" data-ch-tool="cut">Cut-out</button><button type="button" class="ch-btn" data-ch-tool="mock">Mockups</button></div>' +
        '<p class="ch-muted" style="margin:8px 0 0">To use an AI picture, tap it in the feed below and choose "Edit in the photo editor".</p></div>';
    }
    return '<div class="ca-box"><p style="margin:0 0 8px">These need a paid AI service, so they are off. The owner can decide later whether they are worth paying for.</p><div class="ca-paid">' +
      W.PAID.map(function (p) { return '<div><b>' + esc(p[1]) + '</b>' + esc(p[2]) + '</div>'; }).join('') + '</div>' +
      '<p class="ch-muted" style="margin:8px 0 0">Free instead: make a picture here, then move it with the photo slideshow or the house video maker.</p></div>';
  }
  function feed() {
    if (!S.feed) return '';
    var items = W.feedFilter(S.feed.items, S.filter), e = eng();
    var today = (+e.images_today || 0);
    return '<div class="ch-sec"><b>Your feed</b><small>Today · ' + today + ' of ' + (e.image_cap || 0) + ' free pictures used</small></div>' +
      '<div class="ch-tabs" style="margin-bottom:8px">' + FILTERS.map(function (f) { return '<button type="button" class="ch-chip" data-ca-filter="' + f[0] + '" aria-pressed="' + (S.filter === f[0]) + '">' + f[1] + '</button>'; }).join('') + '</div>' +
      (S.sel ? sheet() : '') +
      (items.length ? '<div class="ca-feed">' + items.map(tile).join('') + '</div>' : '<p class="ch-muted">Nothing here yet. What the team makes with AI appears here.</p>');
  }
  function tile(i) {
    var t = W.feedText(i), sel = S.sel === i.path ? ' ca-sel' : '';
    if (i.kind === 'voice') return '<button type="button" class="ca-it v' + sel + '" data-ca-item="' + esc(i.path) + '"><span class="big" aria-hidden="true">🔊</span><b>' + esc(W.voiceName(t.voice)) + '</b><small>' + esc(t.text) + '</small></button>';
    return '<button type="button" class="ca-it' + sel + '" data-ca-item="' + esc(i.path) + '" data-ca-pic="' + esc(i.path) + '"><span class="cap">' + esc(t.text) + '</span></button>';
  }
  function item(path) { return (S.feed && S.feed.items || []).filter(function (i) { return i.path === path; })[0]; }
  function sheet() {
    var i = item(S.sel); if (!i) return '';
    var t = W.feedText(i), u = H.url(i.path), ro = !canUse();
    return '<div class="ca-sheet" id="ca-sheet">' +
      (i.kind === 'voice' ? '<audio controls src="' + esc(u) + '" style="width:100%;margin-bottom:8px"></audio><p style="margin:0 0 6px">' + esc(t.text) + '</p>' :
        (u ? '<img alt="" src="' + esc(u) + '">' : '') + '<p style="margin:0 0 6px;font-size:13px">' + esc(t.text) + '</p>') +
      '<p class="ch-muted" style="margin:0 0 8px">' + (i.kind === 'voice' ? 'Voice ' + esc(W.voiceName(t.voice)) + ' · ' : '') + esc(i.by || '') + ' · ' + esc(new Date(i.created_at).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })) + '</p>' +
      '<div class="ch-row">' +
      (ro ? '' : i.kind === 'voice' ? '<button type="button" class="ch-btn p" data-ca="use-video">Use in a video</button><button type="button" class="ch-btn" data-ca="again-voice">Use these words again</button>'
        : '<button type="button" class="ch-btn p" data-ca="use-photo">Edit in the photo editor</button><button type="button" class="ch-btn" data-ca="use-video">Use in a video</button><button type="button" class="ch-btn" data-ca="again-pic">Use this prompt again</button>') +
      '<button type="button" class="ch-btn" data-ca="download">Download</button>' +
      (!ro && (i.mine || (S.feed && S.feed.owner)) ? '<button type="button" class="ch-btn" data-ca="hide">Take out of the feed</button>' : '') +
      '<button type="button" class="ch-btn" data-ca="close-sheet">Close</button></div></div>';
  }
  function fillPics() {
    if (!S) return;
    document.querySelectorAll('#creative-root [data-ca-pic]').forEach(function (el) {
      if (el.querySelector('img')) return;
      var u = H.url(el.dataset.caPic); if (!u) return;
      var im = document.createElement('img'); im.alt = ''; im.loading = 'lazy'; im.src = u; el.insertBefore(im, el.firstChild);
    });
  }

  // ---------- making ----------
  function setBusy(t) { S.busy = t; paint(); }
  function makePictures() {
    var prompt = W.stylePrompt(S.prompt, S.style);
    if (S.prompt.trim().length < 3) return H.toast('fail', 'Describe the picture first.');
    var n = S.count, made = 0, k = 0;
    var next = function () {
      if (!S || k >= n) return Promise.resolve();
      k++; setBusy(n > 1 ? 'Making picture ' + k + ' of ' + n + '…' : 'Making the picture… about 10 seconds');
      return H.callAI({ action: 'image', prompt: prompt }).then(function () { made++; return next(); });
    };
    return next().catch(function (e) { H.toast('fail', e); }).then(function () {
      if (!S) return;
      S.busy = null; S.filter = 'all';
      if (made) H.toast('ok', made === 1 ? 'Picture made. It is at the top of the feed.' : made + ' pictures made. They are at the top of the feed.');
      return load();
    });
  }
  function makeVoice() {
    var text = S.words.trim();
    if (text.length < 2) return H.toast('fail', 'Type what the voice should say.');
    setBusy('Making the voice…');
    return H.callAI({ action: 'voice', text: text, voice: S.voice }).then(function (r) {
      if (!S) return; S.busy = null; S.filter = 'all'; S.sel = r.path; H.toast('ok', 'Voice made. ' + (+r.left || 0).toLocaleString('en') + ' free letters left today.');
      return load();
    }).catch(function (e) { if (S) { S.busy = null; paint(); } H.toast('fail', e); });
  }
  function stopAudio() { if (S && S.audio) { try { S.audio.pause(); } catch (e) {} S.audio = null; } }
  function duration(url) {
    return new Promise(function (res) {
      var a = new Audio(); a.preload = 'metadata';
      a.onloadedmetadata = function () { res(isFinite(a.duration) ? Math.round(a.duration * 100) / 100 : 5); };
      a.onerror = function () { res(5); }; a.src = url;
      setTimeout(function () { res(5); }, 8000);
    });
  }
  function useIn(kind) {
    var i = item(S.sel); if (!i) return;
    var t = W.feedText(i), name = (t.text || 'AI').split(/[,.]/)[0].slice(0, 60) || 'AI';
    if (kind === 'photo') return H.newFrom('photo', name, { photo: i.path, original: i.path }, 'adjust');
    if (i.kind === 'voice') {
      return duration(H.url(i.path)).then(function (dur) {
        return H.newFrom('video', 'Video with ' + W.voiceName(t.voice) + "'s voice", { format: '9:16', clips: [{ type: 'title', text: t.text.slice(0, 80), len: Math.max(3, Math.ceil(dur)) }],
          tracks: [{ kind: 'voice', path: i.path, name: 'AI voice · ' + W.voiceName(t.voice), start: 0, dur: dur }] }, 'sound');
      });
    }
    return H.newFrom('video', name, { format: '9:16', clips: [{ type: 'photo', path: i.path, len: 4, fit: 'cover', motion: 'zoomin' }] }, 'clips');
  }
  function download() {
    var i = item(S.sel); if (!i) return;
    var u = H.url(i.path); if (!u) return H.toast('fail', 'The file could not be opened. Try again.');
    return fetch(u).then(function (r) { if (!r.ok) throw new Error('The file could not be opened.'); return r.blob(); }).then(function (b) {
      var a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = 'ai-' + (i.kind === 'voice' ? 'voice' : 'picture') + '-' + i.path.slice(2, 10) + (i.kind === 'voice' ? '.mp3' : '.jpg');
      document.body.appendChild(a); a.click(); setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
    }).catch(function (e) { H.toast('fail', e); });
  }
  function hide() {
    var i = item(S.sel); if (!i) return;
    return H.rpc('studio_ai_hide', { path_: i.path, hidden_: true }).then(function () { S.sel = null; H.toast('ok', 'Taken out of the feed. Designs and videos that use it keep it.'); return load(); }).catch(function (e) { H.toast('fail', e); });
  }

  // ---------- events ----------
  function inRoot(t) { return S && t.closest && t.closest('#creative-root'); }
  document.addEventListener('click', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var b = t.closest('[data-ca],[data-ca-tab],[data-ca-style],[data-ca-count],[data-ca-voice],[data-ca-filter],[data-ca-item],[data-ca-idea]'); if (!b || b.disabled) return;
    if (b.dataset.caTab) { S.tab = b.dataset.caTab; return paint(); }
    if (b.hasAttribute('data-ca-style')) { S.style = b.dataset.caStyle; return paint(); }
    if (b.dataset.caCount) { S.count = +b.dataset.caCount; return paint(); }
    if (b.dataset.caVoice) { S.voice = b.dataset.caVoice; return paint(); }
    if (b.dataset.caFilter) { S.filter = b.dataset.caFilter; return paint(); }
    if (b.dataset.caIdea) { S.prompt = W.IDEAS[+b.dataset.caIdea] || ''; return paint(); }
    if (b.dataset.caItem) { S.sel = S.sel === b.dataset.caItem ? null : b.dataset.caItem; paint(); var sh = $('ca-sheet'); if (sh && sh.scrollIntoView) sh.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); return; }
    switch (b.dataset.ca) {
      case 'make-pic': return makePictures();
      case 'make-voice': return makeVoice();
      case 'paid': return H.toast('ok', 'AI video needs a paid AI service, so it is off. The owner can decide to switch it on later.');
      case 'use-photo': return useIn('photo');
      case 'use-video': return useIn('video');
      case 'again-pic': { var i = item(S.sel); S.prompt = i ? String(i.note || '').slice(0, 560) : S.prompt; S.style = ''; S.tab = 'picture'; S.sel = null; paint(); var p = $('ca-prompt'); if (p) p.focus(); return; }
      case 'again-voice': { var v = item(S.sel), x = W.feedText(v); S.words = x.text; S.voice = x.voice || S.voice; S.tab = 'voice'; S.sel = null; return paint(); }
      case 'download': return download();
      case 'hide': return hide();
      case 'close-sheet': S.sel = null; return paint();
    }
  });
  document.addEventListener('input', function (ev) {
    var t = ev.target; if (!inRoot(t) || !t.dataset.caD) return;
    S[t.dataset.caD] = t.value;
    if (t.dataset.caD === 'words') { var c = $('ca-count'); if (c) c.textContent = t.value.length + ' of 1,000 letters'; }
  });

  window.LZCreativeAI = { open: open, close: close, paint: paint, _state: function () { return S; } };
})();
