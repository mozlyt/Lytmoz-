// Creative House drama studio and whiteboard (App 47, round 3). Both are videos told in scenes: an idea becomes a
// script (written with the connected text AI or by hand), each scene gets a picture or a drawing, words on screen
// and a voice (AI voice, or the team member's own), then the scenes are recorded into one video with music and
// captions by the shared player in creative-video.js. Pictures come from the free Cloudflare allowance or the phone.
// Files stay in the private hq-design bucket. Nothing here posts, publishes or spends money.
(function () {
  if (!window.LZVideoCore || !window.LZCreativeVideo) return;
  var VC = window.LZVideoCore, CV = window.LZCreativeVideo, H = null, S = null;
  var TABS = [['story', 'Story'], ['scenes', 'Scenes'], ['look', 'Look & sound'], ['make', 'Make video']];
  var TONES = [['friendly and warm', 'Friendly'], ['funny and light', 'Funny'], ['serious and trustworthy', 'Serious'], ['exciting and bold', 'Exciting']];
  var COUNTS = [[4, '4 scenes'], [6, '6 scenes'], [8, '8 scenes']];
  var BOARDS = [['#ffffff', 'White board'], ['#F4EFE7', 'Cream paper']];
  var $ = function (id) { return document.getElementById(id); };

  function esc(s) { return H.esc(s); }
  function D() { return S.p.data; }
  function isBoard() { return S.p.kind === 'whiteboard'; }
  function chips(name, list, val, attr) {
    return '<div class="ch-tabs">' + list.map(function (x) { return '<button type="button" class="ch-chip" ' + (attr || 'data-cs-set') + '="' + name + '" data-v="' + esc(x[0]) + '" aria-pressed="' + (String(val) === String(x[0])) + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>';
  }
  function norm(d) {
    d = d || {};
    d.scenes = Array.isArray(d.scenes) ? d.scenes.slice(0, 40) : [];
    d.characters = Array.isArray(d.characters) ? d.characters.slice(0, 4) : [];
    d.format = VC.FORMATS[d.format] ? d.format : '9:16';
    d.voice = d.voice || (isBoard() ? 'orion' : 'asteria');
    d.tone = d.tone || TONES[0][0]; d.count = +d.count || 6;
    d.capStyle = d.capStyle || 'box'; d.captions = d.captions !== false;
    d.textStyle = d.textStyle || 'box'; d.board = d.board || '#ffffff'; d.musicVol = d.musicVol == null ? 0.35 : +d.musicVol;
    return d;
  }
  function open(p, helpers, tab) {
    H = helpers; CV.init(helpers); close();
    S = { p: p, tab: tab || (p.data && p.data.scenes && p.data.scenes.length ? 'scenes' : 'story'), player: null, busy: null, rec: -1, host: null };
    p.data = norm(p.data || {});
    S.host = { p: p, out: {}, player: null, repaint: function () { paintPanel(); }, save: function (q) { return save(q); },
      about: function () { var d = D(); return (isBoard() ? 'A whiteboard explainer video' : 'A short drama video') + ' called "' + p.title + '". ' + (d.idea || '') + ' Scenes: ' + d.scenes.map(function (s) { return s.heading || s.line || s.narration; }).join(' / ').slice(0, 800); } };
    CV.attach(S.host);
    paint();
  }
  function close() {
    if (!S) return;
    if (S.rec >= 0) CV.micCancel();
    if (S.player) S.player.destroy();
    CV.detach(S.host); S = null;
  }
  function save(quiet) { return H.save(quiet); }
  function paint() {
    if (!S) return;
    var p = S.p, ro = !p.can_edit;
    H.root().innerHTML = H.wrap(
      '<div class="ch-top"><button type="button" class="ch-btn" data-ch="back" aria-label="Back">‹</button><h3>' + esc(p.title) + '</h3>' + (ro ? '' : '<button type="button" class="ch-btn" data-cs="save">Save</button>') + '</div>' +
      '<p class="ch-muted" style="margin:-4px 2px 8px">' + (isBoard() ? 'Whiteboard' : 'Drama') + ' · ' + esc(H.BRAND[p.brand] || '') + '</p>' +
      '<div class="ch-tabs" role="tablist">' + TABS.map(function (t, i) { return '<button type="button" class="ch-chip" data-cs-tab="' + t[0] + '" aria-pressed="' + (S.tab === t[0]) + '">' + (i + 1) + '. ' + t[1] + '</button>'; }).join('') + '</div>' +
      '<div id="cs-panel" style="margin-top:10px"></div>' +
      '<input type="file" id="cs-photo" accept="image/png,image/jpeg,image/webp" hidden data-cs-file="photo">' +
      '<input type="file" id="cs-music" accept="audio/mpeg,audio/mp4,audio/x-m4a,audio/aac,audio/ogg,.mp3,.m4a" hidden data-cs-file="music">');
    paintPanel();
  }
  function busyNote() { return S.busy ? '<p class="ch-muted"><span class="cv-rec" style="background:#D9956A"></span>' + esc(S.busy) + '</p>' : ''; }
  function paintPanel() {
    var el = $('cs-panel'); if (!el || !S) return;
    if (S.tab !== 'make' && S.player) { S.player.pause(); }
    el.innerHTML = S.tab === 'story' ? storyPanel() : S.tab === 'look' ? lookPanel() : S.tab === 'make' ? makePanel() : scenesPanel();
    if (S.tab === 'make') startPlayer();
    var need = [];
    D().scenes.forEach(function (s) { if (s.image && !H.url(s.image)) need.push(s.image); if (s.audio && !H.url(s.audio)) need.push(s.audio); });
    if (S.p.video_path && !H.url(S.p.video_path)) need.push(S.p.video_path);
    if (need.length) H.signed(need).then(function () { if (S && S.tab !== 'make') paintPanel(); else if (S) { var o = $('cs-out'); if (o) o.innerHTML = CV.outCard(S.host); } });
  }

  // ---------- 1. story ----------
  function storyPanel() {
    var d = D(), ro = !S.p.can_edit, b = isBoard();
    var h = '<div class="ch-card"><h4><span class="ch-n">1</span>' + (b ? 'What should it explain?' : 'What is the story about?') + '</h4>' +
      '<textarea rows="4" data-cs-d="idea" placeholder="' + (b ? 'For example: How a business gets a website and app from Lytmoz in 4 easy steps' : 'For example: A tired office worker discovers a MOZLYT massage after a long week') + '"' + (ro ? ' disabled' : '') + '>' + esc(d.idea || '') + '</textarea>' +
      '<p class="ch-muted" style="margin:6px 0 0">Add the facts it may use: the product, the offer, the phone number. The AI never invents prices or claims.</p>' +
      '<label>Tone</label>' + chips('tone', TONES, d.tone) + '<label>Length</label>' + chips('count', COUNTS, d.count) +
      (ro ? '' : '<div class="ch-row" style="margin-top:10px"><button type="button" class="ch-btn p" data-cs="write"' + (S.busy ? ' disabled' : '') + '>Write the script with AI</button><button type="button" class="ch-btn" data-cs="add-scene">Write it myself</button></div>') + busyNote() + '</div>';
    if (!b && d.characters.length) {
      h += '<div class="ch-card"><h4>Characters</h4><p class="ch-muted" style="margin:0 0 6px">Their look is added to every AI picture, so they look the same in each scene.</p>' +
        d.characters.map(function (c, i) { return '<input data-cs-char="' + i + '" data-k="name" value="' + esc(c.name) + '" placeholder="Name" style="margin-top:6px"' + (ro ? ' disabled' : '') + '><textarea rows="2" data-cs-char="' + i + '" data-k="look" placeholder="How they look" style="margin-top:4px"' + (ro ? ' disabled' : '') + '>' + esc(c.look) + '</textarea>'; }).join('') + '</div>';
    }
    return h;
  }
  // ---------- 2. scenes ----------
  function scenesPanel() {
    var d = D(), ro = !S.p.can_edit, b = isBoard();
    var missing = d.scenes.filter(function (s) { return s.narration && !s.audio; }).length;
    var h = '<div class="ch-card"><h4><span class="ch-n">2</span>Scenes</h4><p class="ch-muted" style="margin:0">' + d.scenes.length + ' scene' + (d.scenes.length === 1 ? '' : 's') + ' · about ' + VC.clock(d.scenes.reduce(function (a, s) { return a + VC.sceneLength(s); }, 0)) + '.</p>' +
      (ro ? '' : '<div class="ch-row" style="margin-top:8px">' + (missing ? '<button type="button" class="ch-btn p" data-cs="all-voices"' + (S.busy ? ' disabled' : '') + '>Make all ' + missing + ' voices</button>' : '') +
        (!b && d.scenes.some(function (s) { return !s.image && s.picture; }) ? '<button type="button" class="ch-btn" data-cs="all-pics"' + (S.busy ? ' disabled' : '') + '>Make the missing pictures</button>' : '') + '</div>') + busyNote() + '</div>';
    h += d.scenes.map(function (s, i) { return sceneCard(s, i, ro, b); }).join('');
    if (!ro && d.scenes.length < 40) h += '<button type="button" class="ch-btn" data-cs="add-scene">+ Add a scene</button>';
    return h;
  }
  function sceneCard(s, i, ro, b) {
    var dis = ro ? ' disabled' : '', h = '<div class="ch-card"><h4><span class="ch-n">' + (i + 1) + '</span>Scene ' + (i + 1) + ' · ' + VC.sceneLength(s).toFixed(1) + ' s</h4>';
    if (b) {
      h += '<label>Heading written on the board</label><input data-cs-s="' + i + '" data-k="heading" value="' + esc(s.heading || '') + '" maxlength="80"' + dis + '>' +
        '<label>Drawings (up to 3)</label><div class="ch-tabs" style="flex-wrap:wrap">' + VC.ICON_NAMES.map(function (n) { var on = (s.icons || []).indexOf(n[0]) >= 0; return '<button type="button" class="ch-chip" data-cs-icon="' + i + '" data-v="' + n[0] + '" aria-pressed="' + on + '"' + dis + '>' + esc(n[1]) + '</button>'; }).join('') + '</div>';
    } else {
      var u = s.image && H.url(s.image);
      h += '<div style="display:flex;gap:10px;align-items:flex-start"><div style="width:86px;height:122px;border-radius:10px;background:#efe6da center/cover;flex:none;display:grid;place-items:center;font-size:26px' + (u ? ';background-image:url(&quot;' + esc(u) + '&quot;)' : '') + '">' + (u ? '' : '🎬') + '</div>' +
        '<div style="flex:1;min-width:0"><label style="margin-top:0">Place</label><input data-cs-s="' + i + '" data-k="place" value="' + esc(s.place || '') + '"' + dis + '>' +
        (ro ? '' : '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn" data-cs="photo" data-i="' + i + '">Photo</button><button type="button" class="ch-btn" data-cs="ai-pic" data-i="' + i + '">AI picture</button>' + (s.image ? '<button type="button" class="ch-btn" data-cs="no-pic" data-i="' + i + '" aria-label="Remove the picture">✕</button>' : '') + '</div>') + '</div></div>' +
        '<label>What the AI picture shows</label><textarea rows="2" data-cs-s="' + i + '" data-k="picture" placeholder="A woman at her desk at night, tired, city lights behind"' + dis + '>' + esc(s.picture || '') + '</textarea>' +
        '<label>Words on screen</label><input data-cs-s="' + i + '" data-k="line" value="' + esc(s.line || '') + '" maxlength="140"' + dis + '>';
    }
    var au = s.audio && H.url(s.audio);
    h += '<label>What the voice says</label><textarea rows="2" data-cs-s="' + i + '" data-k="narration"' + dis + '>' + esc(s.narration || '') + '</textarea>' +
      (au ? '<audio controls preload="none" src="' + esc(au) + '" style="width:100%;margin-top:6px"></audio>' : '') +
      (ro ? '' : '<div class="ch-row" style="margin-top:8px">' +
        (S.rec === i ? '<button type="button" class="ch-btn rec" data-cs="rec-stop" data-i="' + i + '"><span class="cv-rec" style="background:#fff"></span>Stop</button>' :
          '<button type="button" class="ch-btn" data-cs="voice" data-i="' + i + '">' + (s.audio ? 'New AI voice' : 'AI voice') + '</button><button type="button" class="ch-btn" data-cs="rec" data-i="' + i + '">🎙️ Record</button>') +
        (s.audio ? '<button type="button" class="ch-btn" data-cs="no-voice" data-i="' + i + '">No voice</button>' : '') + '</div>' +
        '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn" data-cs="up" data-i="' + i + '" aria-label="Move scene up">↑</button><button type="button" class="ch-btn" data-cs="down" data-i="' + i + '" aria-label="Move scene down">↓</button><button type="button" class="ch-btn" data-cs="del" data-i="' + i + '">Delete scene</button></div>');
    return h + '</div>';
  }
  // ---------- 3. look and sound ----------
  function lookPanel() {
    var d = D(), b = isBoard(), mu = d.music;
    return '<div class="ch-card"><h4><span class="ch-n">3</span>Look</h4><label>Shape</label>' + chips('format', VC.FORMAT_NAMES.map(function (f) { return [f[0], f[0] + ' · ' + f[1]]; }), d.format) +
      (b ? '<label>Board</label>' + chips('board', BOARDS, d.board) : '<label>Words on screen</label>' + chips('textStyle', VC.TEXT_STYLES, d.textStyle)) +
      '<label>Captions from what the voice says</label>' + chips('captions', [['1', 'On'], ['0', 'Off']], d.captions ? '1' : '0') + chips('capStyle', VC.CAPTION_STYLES, d.capStyle) + '</div>' +
      '<div class="ch-card"><h4>Voice for new AI voices</h4>' + chips('voice', VC.VOICES, d.voice) + '<p class="ch-muted" style="margin:6px 0 0">English voices from the free Cloudflare allowance (about 3,000 letters a day for the whole team).</p></div>' +
      '<div class="ch-card"><h4>Music</h4>' + (mu ? '<p class="ch-muted">Music added. It repeats to the end and goes quieter while the voice speaks.</p>' +
        '<label class="cv-sl"><span>Volume</span><input type="range" data-cs-vol min="0" max="1" step="0.05" value="' + d.musicVol + '"><span id="cs-v-vol">' + Math.round(d.musicVol * 100) + '%</span></label>' : '') +
      '<div class="ch-row"><button type="button" class="ch-btn" data-cs="music">' + (mu ? 'Change the music' : '🎵 Add music') + '</button>' + (mu ? '<button type="button" class="ch-btn" data-cs="no-music">Remove</button>' : '') + '</div>' +
      '<p class="ch-muted" style="margin:6px 0 0">Use music you have the right to use.</p>' + busyNote() + '</div>';
  }
  // ---------- 4. make ----------
  function makePanel() {
    var f = VC.FORMATS[D().format];
    return '<div class="cv-stage"><canvas id="cs-cv" width="' + f[0] + '" height="' + f[1] + '" aria-label="Video preview"></canvas><span class="cv-tag" id="cs-tag">Loading…</span></div>' +
      '<div class="cv-ctl"><button type="button" class="cv-play" data-cs="play" id="cs-play" aria-label="Play">▶</button><input type="range" id="cs-seek" min="0" max="1000" value="0" aria-label="Position"><span class="cv-time" id="cs-time">0:00</span></div>' +
      '<div id="cs-out" style="margin-top:10px"></div>';
  }
  function startPlayer() {
    var cv = $('cs-cv'); if (!cv) return;
    if (!S.player) S.player = new CV.Player(cv); else { S.player.pause(); S.player.cv = cv; }
    S.host.player = S.player;
    S.player.onTime = showTime;
    var o = $('cs-out'); if (o) o.innerHTML = CV.outCard(S.host);
    var tag = $('cs-tag');
    S.player.load(VC.fromScenes(S.p.kind, D()), function (n, all) { if (tag) tag.textContent = 'Loading ' + n + ' of ' + all + '…'; }).then(function (fails) {
      if (!S) return;
      if (tag) { tag.hidden = !fails; tag.textContent = fails ? fails + ' file' + (fails > 1 ? 's' : '') + ' could not be opened' : ''; }
      showTime(S.player.t); var o2 = $('cs-out'); if (o2) o2.innerHTML = CV.outCard(S.host);
    });
  }
  function showTime(t) {
    if (!S || !S.player) return;
    var len = S.player.length(), el = $('cs-time'), sk = $('cs-seek'), pl = $('cs-play');
    if (el) el.textContent = VC.clock(t) + ' / ' + VC.clock(len);
    if (sk && document.activeElement !== sk) sk.value = len ? Math.round(t / len * 1000) : 0;
    if (pl) pl.textContent = S.player.playing ? '❚❚' : '▶';
  }

  // ---------- actions ----------
  function setBusy(t) { S.busy = t; paintPanel(); }
  function write(btn) {
    var d = D();
    if (String(d.idea || '').trim().length < 5) return H.toast('fail', 'Say what it is about first.');
    var go = function () {
      setBusy('Writing the script…');
      var about = 'Title: ' + S.p.title + '\nIdea: ' + d.idea + (S.p.brand ? '\nBrand: ' + (H.BRAND[S.p.brand] || S.p.brand) : '');
      return H.callAI({ action: 'script', about: about, scenes: d.count, tone: d.tone, style: isBoard() ? 'whiteboard' : '' }).then(function (r) {
        var x = r.result || {};
        d.scenes = (x.scenes || []).map(function (s) { return isBoard() ? { heading: s.heading, icons: (s.icons || []).filter(function (i) { return VC.ICONS[i]; }).slice(0, 3), narration: s.narration } : { place: s.place, picture: s.picture, line: s.line, narration: s.narration }; });
        if (!isBoard()) d.characters = x.characters || [];
        S.busy = null; S.tab = 'scenes'; paint();
        H.toast('ok', 'Script written. Read it, fix any facts, then make the pictures and voices.');
        return save(true);
      }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
    };
    if (!d.scenes.length) return go();
    return H.confirm({ title: 'Write a new script?', body: 'The scenes you have now are replaced.', ok: 'Write a new one' }).then(function (yes) { if (yes) return go(); });
  }
  function picPrompt(s) {
    var d = D(), who = (d.characters || []).filter(function (c) { return c.name && c.look && ((s.picture || '') + (s.line || '') + (s.narration || '')).indexOf(c.name) >= 0; }).map(function (c) { return c.name + ': ' + c.look; }).join('; ');
    var shape = d.format === '16:9' ? 'wide landscape' : 'tall portrait';
    return (String(s.picture || s.place || '') + (who ? '. ' + who : '') + '. Cinematic photo, natural light, ' + shape + ' framing, in Ghana, West Africa. No text, no words, no letters, no logos.').slice(0, 600);
  }
  function aiPic(i) {
    var s = D().scenes[i]; if (!s) return Promise.resolve();
    if (!String(s.picture || s.place || '').trim()) { H.toast('fail', 'Say what the picture shows first.'); return Promise.resolve(); }
    return H.callAI({ action: 'image', prompt: picPrompt(s) }).then(function (r) { s.image = r.path; return H.signed([r.path]); });
  }
  function voice(i) {
    var d = D(), s = d.scenes[i]; if (!s) return Promise.resolve();
    var tx = String(s.narration || '').trim(); if (tx.length < 2) { H.toast('fail', 'Write what the voice says first.'); return Promise.resolve(); }
    return CV.aiVoice(tx.slice(0, 1000), d.voice).then(function (r) { s.audio = r.path; s.audioDur = Math.round(r.dur * 100) / 100; return H.signed([r.path]); });
  }
  function eachMissing(test, job, word) {
    var d = D(), list = []; d.scenes.forEach(function (s, i) { if (test(s)) list.push(i); });
    var n = 0;
    return list.reduce(function (pr, i) { return pr.then(function () { n++; S.busy = 'Making ' + word + ' ' + n + ' of ' + list.length + '…'; paintPanel(); return job(i); }); }, Promise.resolve())
      .then(function () { S.busy = null; paintPanel(); return save(true); }).then(function () { H.toast('ok', 'Done.'); })
      .catch(function (e) { if (S) { S.busy = null; paintPanel(); save(true).catch(function () {}); } H.toast('fail', e); });
  }
  function act(name, btn) {
    var d = D(), i = +(btn.dataset.i || 0), s = d.scenes[i];
    switch (name) {
      case 'save': return save().catch(function (e) { H.toast('fail', e); });
      case 'write': return write(btn);
      case 'add-scene': d.scenes.push(isBoard() ? { heading: '', icons: [], narration: '' } : { place: '', picture: '', line: '', narration: '' }); S.tab = 'scenes'; return paint();
      case 'up': case 'down': { var j = i + (name === 'up' ? -1 : 1); if (j < 0 || j >= d.scenes.length) return; var x = d.scenes[i]; d.scenes[i] = d.scenes[j]; d.scenes[j] = x; return paintPanel(); }
      case 'del': return H.confirm({ title: 'Delete scene ' + (i + 1) + '?', ok: 'Delete' }).then(function (yes) { if (yes) { d.scenes.splice(i, 1); paintPanel(); } });
      case 'photo': S.photoFor = i; return $('cs-photo').click();
      case 'ai-pic': btn.disabled = true; btn.textContent = 'Making…'; return aiPic(i).then(function () { paintPanel(); return save(true); }).catch(function (e) { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'AI picture'; } H.toast('fail', e); });
      case 'no-pic': if (s) { delete s.image; paintPanel(); } return;
      case 'all-pics': return eachMissing(function (x) { return !x.image && x.picture; }, aiPic, 'picture');
      case 'voice': btn.disabled = true; btn.textContent = 'Making…'; return voice(i).then(function () { paintPanel(); return save(true); }).catch(function (e) { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'AI voice'; } H.toast('fail', e); });
      case 'all-voices': return eachMissing(function (x) { return x.narration && !x.audio; }, voice, 'voice');
      case 'no-voice': if (s) { delete s.audio; delete s.audioDur; paintPanel(); } return;
      case 'rec': if (S.rec >= 0) return; return CV.micStart().then(function () { S.rec = i; paintPanel(); }).catch(function (e) { H.toast('fail', e); });
      case 'rec-stop': { var at = S.rec; S.rec = -1; setBusy('Saving your voice…');
        return CV.micStop().then(function (r) { return CV.keepVoice(r).then(function (path) { var sc = d.scenes[at]; if (sc) { sc.audio = path; sc.audioDur = Math.round(r.dur * 100) / 100; } return H.signed([path]); }); })
          .then(function () { S.busy = null; paintPanel(); return save(true); }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); }); }
      case 'music': return $('cs-music').click();
      case 'no-music': delete d.music; delete d.musicDur; return paintPanel();
      case 'play': { var pl = S.player; if (!pl) return; if (pl.playing) { pl.pause(); showTime(pl.t); } else pl.play().then(function () { showTime(pl.t); }).catch(function (e) { H.toast('fail', e); }); return; }
    }
  }
  function shrink(file) {
    return createImageBitmap(file).then(function (img) {
      var k = Math.min(1, 2000 / Math.max(img.width, img.height));
      if (k >= 1 && file.size < 4e6) return file;
      var c = document.createElement('canvas'); c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
      c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
      return new Promise(function (res, rej) { c.toBlob(function (b) { b ? res(b) : rej(new Error('The photo could not be read.')); }, 'image/jpeg', 0.9); });
    });
  }

  // ---------- events ----------
  function inRoot(t) { return S && t.closest && t.closest('#creative-root'); }
  document.addEventListener('click', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var b = t.closest('[data-cs],[data-cs-tab],[data-cs-set],[data-cs-icon]'); if (!b || b.disabled) return;
    var d = D();
    if (b.dataset.csTab) { S.tab = b.dataset.csTab; return paint(); }
    if (b.dataset.csIcon != null && b.dataset.csIcon !== '') {
      var sc = d.scenes[+b.dataset.csIcon]; if (!sc) return; sc.icons = sc.icons || [];
      var k = sc.icons.indexOf(b.dataset.v);
      if (k >= 0) sc.icons.splice(k, 1); else if (sc.icons.length < 3) sc.icons.push(b.dataset.v); else return H.toast('ok', 'Up to 3 drawings a scene.');
      return paintPanel();
    }
    if (b.dataset.csSet) {
      var key = b.dataset.csSet, v = b.dataset.v;
      d[key] = key === 'count' ? +v : key === 'captions' ? v === '1' : v;
      if (key === 'format' && S.player) { S.player.destroy(); S.player = null; }
      return paintPanel();
    }
    if (b.dataset.cs) return act(b.dataset.cs, b);
  });
  document.addEventListener('input', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var d = D();
    if (t.dataset.csD) { d[t.dataset.csD] = t.value; return; }
    if (t.dataset.csS != null && t.dataset.csS !== '') { var s = d.scenes[+t.dataset.csS]; if (s) s[t.dataset.k] = t.value; return; }
    if (t.dataset.csChar != null && t.dataset.csChar !== '') { var c = d.characters[+t.dataset.csChar]; if (c) c[t.dataset.k] = t.value; return; }
    if (t.hasAttribute('data-cs-vol')) { d.musicVol = +t.value; var o = $('cs-v-vol'); if (o) o.textContent = Math.round(d.musicVol * 100) + '%'; return; }
    if (t.id === 'cs-seek' && S.player) S.player.seek(S.player.length() * (+t.value) / 1000);
  });
  document.addEventListener('change', function (ev) {
    var t = ev.target; if (!inRoot(t) || !t.dataset.csFile) return;
    var f = t.files && t.files[0], kind = t.dataset.csFile, d = D(); t.value = '';
    if (!f) return;
    if (kind === 'photo') {
      var i = S.photoFor; if (!/^image\/(png|jpeg|webp)$/.test(f.type)) return H.toast('fail', 'Use a PNG, JPG or WebP photo.');
      setBusy('Adding the photo…');
      return shrink(f).then(function (b) { return H.upload('photo', b); }).then(function (path) { if (d.scenes[i]) d.scenes[i].image = path; return H.signed([path]); })
        .then(function () { S.busy = null; paintPanel(); return save(true); }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
    }
    if (kind === 'music') {
      var type = (f.type || '').toLowerCase(), b = /x-m4a|m4a|aac/.test(type) || (!type && /\.m4a$/i.test(f.name)) ? new Blob([f], { type: 'audio/mp4' }) : type === 'audio/mp3' ? new Blob([f], { type: 'audio/mpeg' }) : f;
      if (!/^audio\/(mpeg|mp4|ogg|webm)$/.test(b.type)) return H.toast('fail', 'Use an MP3 or M4A music file.');
      if (b.size > 52428800) return H.toast('fail', 'This file is over 50 MB.');
      setBusy('Adding the music…');
      return H.upload('audio', b).then(function (path) { CV.blobs[path] = b; return CV.bufferOf(path).then(function (buf) { d.music = path; d.musicDur = Math.round(buf.duration * 100) / 100; }); })
        .then(function () { S.busy = null; paintPanel(); return save(true); }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
    }
  });

  window.LZCreativeScenes = { open: open, close: close, paint: paint, _state: function () { return S; } };
})();
