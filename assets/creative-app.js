// Creative House (part of App 47 Creative Hub): one home for every content tool. Round 1 has the home and its tool
// groups, the full tools menu, projects, approvals, and the house video maker: an architect's plan goes to Claude,
// Claude's animation code is pasted here, runs in a locked-down frame and is recorded into a video for clients.
// Round 2 adds the photo editor (assets/creative-photo.js): crop, light and colour, filters, retouch, cut-out, mockups.
// Round 3 adds the video editor (assets/creative-video.js): timeline, trim, split, words, automatic captions, music,
// voice-over and AI voice, every shape; and the drama studio and whiteboard (assets/creative-scenes.js).
// Round 4 adds the blog writer and the campaign planner (assets/creative-words.js), which send drafts to HQ's Blog and
// Social Media apps, and AI Create (assets/creative-ai.js): free AI pictures and voices with the team's feed.
// Tools that come in later rounds are marked "Coming soon"; tools that would need a paid AI service are marked
// "Paid AI" and stay off. Files stay in the private hq-design bucket. Nothing here posts, publishes or spends money.
(function () {
  if (!window.LZ || !window.LZCreativeCore) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, CC = window.LZCreativeCore;
  var UI = LZ.ui && LZ.ui.for ? LZ.ui.for('Creative House', 'bolt') : null;
  var BUCKET = 'hq-design';
  var S = { list: null, error: null, view: 'home', brand: 'all', q: '', p: null, urls: {}, rec: null, frameOk: false };
  var $ = function (id) { return document.getElementById(id); };

  // ---------- the tools, grouped as on the home screen ----------
  // [key, name, emoji, where it goes: 'go:<hq tab>' | 'new:<kind>' | 'soon' | 'paid']
  var GROUPS = [
    ['Photo & design', 'Like Adobe', [['photo', 'Photo editor', '🖼️', 'new:photo'], ['layers', 'Layers & text', '🧩', 'go:design'], ['cut', 'Cut-out', '✂️', 'new:photo:cut'], ['heal', 'Retouch & heal', '🩹', 'new:photo:retouch'],
      ['post', 'Design templates', '🎨', 'go:design:ready'], ['webtpl', 'Website templates', '🌐', 'go:wb:templates'], ['logo', 'Logo maker', '🅻', 'soon'], ['mock', 'Mockups', '📱', 'new:photo:mockup'], ['print', 'Print & cards', '🖨️', 'go:design']]],
    ['Video', 'Like CapCut', [['video', 'Video editor', '🎞️', 'new:video'], ['vtpl', 'Video templates', '🎬', 'view:vtemplates'], ['captions', 'Auto captions', '💬', 'new:video:captions'], ['slides', 'Photo slideshow', '🖼️', 'new:video:add-photos'], ['vo', 'Voice-over', '🔊', 'new:video:sound'],
      ['music', 'Music & sound', '🎵', 'new:video:sound'], ['resize', 'Resize video', '↔️', 'new:video:shape'], ['drama', 'Drama studio', '🎬', 'new:drama'], ['board', 'Whiteboard', '✏️', 'new:whiteboard']]],
    ['AI Create', 'Like Higgsfield', [['aipic', 'AI picture', '🖼️', 'view:ai'], ['aiedit', 'AI photo edit', '🪄', 'soon'], ['aivoice', 'AI voice', '🗣️', 'view:ai:voice'], ['aiscript', 'AI script', '📝', 'new:drama'],
      ['aivideo', 'AI video', '🎥', 'paid'], ['avatar', 'Talking avatar', '🧑', 'paid'], ['aimusic', 'AI music', '🎶', 'paid'], ['upscale', 'Upscale', '🔍', 'paid']]],
    ['Real estate & 3D', '', [['house', 'House video', '🏠', 'new:house'], ['anim', 'Animation from code', '🧱', 'new:house'], ['listing', 'Listing pack', '📋', 'soon'], ['tour', 'Virtual tour', '🗺️', 'soon']]],
    ['Words & marketing', '', [['blog', 'Blog writer', '📰', 'new:blog'], ['camp', 'Campaign planner', '📣', 'new:campaign'], ['tags', 'Captions & tags', '#️⃣', 'go:design'], ['mail', 'Email & WhatsApp', '✉️', 'go:emailmarketing']]],
    ['Organise', '', [['cal', 'Content calendar', '📅', 'go:socialmedia'], ['lib', 'Library', '🗂️', 'view:projects'], ['kits', 'Brand kits', '⭐', 'go:design'], ['ok', 'Approvals', '✅', 'view:approvals']]]
  ];
  var KIND = { video: ['Video', '🎞️'], house: ['House video', '🏠'], drama: ['Drama', '🎬'], whiteboard: ['Whiteboard', '✏️'], blog: ['Blog', '📰'], campaign: ['Campaign', '📣'], photo: ['Photo', '🖼️'], voice: ['Voice', '🔊'] };
  var STATUS = { draft: ['Draft', ''], submitted: ['Waiting for approval', 'blue'], approved: ['Approved', 'green'], changes: ['Changes asked', 'red'] };
  var VIDEO_KINDS = ['house', 'drama', 'whiteboard', 'video'];
  var BRAND = {}; CC.BRANDS.forEach(function (b) { BRAND[b[0]] = b[1]; });

  // ---------- backend ----------
  function rpc(n, a) { return sb.rpc(n, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) {
    var m = e && e.message || String(e || 'Something went wrong.');
    if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Creative House needs its database update before it can be used.';
    return UI ? UI.friendly(e) : m;
  }
  function toast(kind, t) { if (UI) UI[kind](t); }
  function callAI(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/design-ai', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'The AI did not answer. Try again.'); return d; }); });
    });
  }
  function upload(kind, blob) {
    var mime = (blob.type || '').split(';')[0] || 'application/octet-stream';
    return rpc('design_media_start', { kind_: kind, mime_: mime, bytes_: blob.size }).then(function (path) {
      return sb.storage.from(BUCKET).upload(path, blob, { contentType: mime, upsert: false }).then(function (r) {
        if (r.error) throw r.error;
        return rpc('design_media_done', { path_: path });
      });
    });
  }
  function signed(paths) {
    var now = Date.now(), need = paths.filter(function (p, i) { return p && paths.indexOf(p) === i && (!S.urls[p] || S.urls[p].until < now); });
    if (!need.length) return Promise.resolve();
    return sb.storage.from(BUCKET).createSignedUrls(need, 3600).then(function (r) {
      (r.data || []).forEach(function (x) { if (x.signedUrl) S.urls[x.path] = { url: x.signedUrl, until: now + 50 * 60000 }; });
    }).catch(function () {});
  }
  function url(p) { return p && S.urls[p] ? S.urls[p].url : ''; }
  function load() { return rpc('studio_list').then(function (d) { S.list = d; S.error = null; }, function (e) { S.error = friendly(e); }); }

  // ---------- look ----------
  function style() {
    if ($('ch-style')) return;
    var css = '#creative-root{--ch-bg:#F4EFE7;--ch-card:#fff;--ch-ink:#1B1714;--ch-muted:#7C7268;--ch-line:#E6DDD1;--ch-cu:#D9956A;--ch-cu2:#9C5A2C}' +
      '#creative-root .ch{background:var(--ch-bg);color:var(--ch-ink);border-radius:22px;padding:14px 12px 18px;margin:0 -4px}' +
      '#creative-root .ch input,#creative-root .ch textarea,#creative-root .ch select{background:#fff;color:var(--ch-ink);border:1px solid var(--ch-line);border-radius:12px;padding:10px 12px;font:inherit;width:100%}' +
      '#creative-root .ch label{display:block;font-size:12.5px;color:var(--ch-muted);margin:8px 0 4px}' +
      '.ch-top{display:flex;gap:8px;align-items:center;margin-bottom:10px}.ch-top h3{flex:1;margin:0;font-size:19px}' +
      '.ch-tabs{display:flex;gap:6px;overflow-x:auto;padding-bottom:4px}.ch-chip{border:1px solid var(--ch-line);background:#fff;color:#4a423b;border-radius:999px;padding:7px 12px;font:inherit;font-size:12.5px;white-space:nowrap;cursor:pointer}' +
      '.ch-chip[aria-pressed="true"]{background:#f6e2d3;border-color:#e9b893;color:#6b3d1f;font-weight:700}' +
      '.ch-doors{display:grid;grid-template-columns:1fr 1fr;gap:8px;margin:10px 0}.ch-door{border:0;border-radius:18px;padding:13px;color:#fff;text-align:left;font:inherit;min-height:96px;cursor:pointer}' +
      '.ch-door b{display:block;font-size:14px;margin-bottom:4px}.ch-door small{font-size:11.5px;opacity:.88;line-height:1.35}' +
      '.ch-tpls{display:flex;gap:8px;overflow-x:auto;padding:2px 2px 6px;scroll-snap-type:x mandatory}.ch-tpl{flex:none;width:118px;scroll-snap-align:start;background:#fff;border:1px solid var(--ch-line);border-radius:14px;padding:6px;text-align:left;font:inherit;color:var(--ch-ink);cursor:pointer}' +
      '.ch-tgrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(118px,1fr));gap:8px;margin-top:8px}.ch-tgrid .ch-tpl{width:auto}.ch-tpl .cv{position:relative}.ch-tpl .cv i{position:absolute;right:5px;bottom:5px;background:rgba(0,0,0,.6);color:#fff;font-style:normal;font-size:10.5px;border-radius:6px;padding:1px 5px}' +
      '.ch-tpl .cv{height:124px;display:flex;align-items:center;justify-content:center;background:#efe6da;border-radius:10px;margin-bottom:5px}.ch-tpl canvas{max-width:100%;max-height:118px;border-radius:6px}.ch-tpl b{display:block;font-size:12px;line-height:1.25}.ch-tpl small{color:var(--ch-muted);font-size:11px}' +
      '.ch-sec{display:flex;justify-content:space-between;align-items:baseline;margin:14px 2px 6px}.ch-sec b{font-size:14.5px}.ch-sec small{color:var(--ch-muted);font-size:11.5px}' +
      '.ch-grid{display:grid;grid-template-columns:repeat(4,1fr);gap:7px}.ch-t{position:relative;background:#fff;border:1px solid var(--ch-line);border-radius:14px;padding:9px 3px 8px;text-align:center;font:inherit;font-size:11.5px;line-height:1.2;color:var(--ch-ink);min-height:76px;cursor:pointer}' +
      '.ch-t .e{font-size:21px;display:block;margin-bottom:4px}.ch-t .b{position:absolute;top:-6px;right:-3px;font-size:8.5px;font-weight:800;padding:3px 5px;border-radius:6px;background:#efe6da;color:#7C7268}.ch-t .b.p{background:#2a1a10;color:#ffcf9f}' +
      '.ch-t[data-soon]{opacity:.72}.ch-list{display:flex;flex-direction:column;gap:8px}.ch-item{display:flex;gap:10px;align-items:center;background:#fff;border:1px solid var(--ch-line);border-radius:14px;padding:9px;cursor:pointer;font:inherit;color:var(--ch-ink);text-align:left}' +
      '.ch-item .th{width:54px;height:54px;border-radius:10px;background:#efe6da center/cover;display:grid;place-items:center;font-size:22px;flex:none}.ch-item b{font-size:13.5px;display:block}.ch-item small{color:var(--ch-muted);font-size:11.5px}' +
      '.ch-card{background:#fff;border:1px solid var(--ch-line);border-radius:16px;padding:12px;margin-bottom:10px}.ch-card h4{margin:0 0 6px;font-size:14px;display:flex;gap:8px;align-items:center}' +
      '.ch-n{width:22px;height:22px;border-radius:50%;background:var(--ch-cu);color:#2a170a;display:inline-grid;place-items:center;font-size:12px;font-weight:800}' +
      '.ch-btn{display:inline-flex;align-items:center;justify-content:center;gap:6px;border-radius:999px;padding:10px 15px;font:inherit;font-weight:700;font-size:13px;border:1px solid var(--ch-line);background:#fff;color:var(--ch-ink);cursor:pointer}' +
      '.ch-btn.p{background:var(--ch-cu);border-color:var(--ch-cu);color:#2a170a}.ch-btn.rec{background:#c0392b;border-color:#c0392b;color:#fff}.ch-btn[disabled]{opacity:.5}' +
      '.ch-row{display:flex;gap:8px;flex-wrap:wrap;align-items:center}.ch-stage{position:relative;margin:8px auto;background:#111;border-radius:14px;overflow:hidden;max-width:100%}' +
      '.ch-stage iframe{border:0;width:100%;height:100%;display:block;background:#111}.ch-tag{position:absolute;top:8px;left:8px;background:rgba(0,0,0,.55);color:#fff;border-radius:999px;padding:4px 9px;font-size:11px}' +
      '.ch-bar{height:6px;background:#eadfd2;border-radius:9px;overflow:hidden;margin:8px 0}.ch-bar i{display:block;height:100%;background:var(--ch-cu);width:0}' +
      '.ch-muted{color:var(--ch-muted);font-size:12.5px}.ch-code{font-family:ui-monospace,Menlo,monospace;font-size:12px !important;min-height:120px}' +
      '.ch-pill{font-size:11px;padding:3px 8px;border-radius:999px;background:#efe6da;color:#6b5a4a}.ch-pill.green{background:#dff1e6;color:#1f6b42}.ch-pill.blue{background:#dfe9fb;color:#25508f}.ch-pill.red{background:#f8dfdc;color:#8f2f25}' +
      '.ch-video{width:100%;border-radius:12px;background:#000;display:block;max-height:70vh}.ch-menu .grp{background:#fff;border:1px solid var(--ch-line);border-radius:14px;padding:6px 12px;margin-bottom:8px}' +
      '.ch-menu h5{margin:8px 0 4px;color:var(--ch-cu2);font-size:12.5px}.ch-menu .r{display:flex;gap:10px;align-items:center;padding:8px 0;border-top:1px solid #f1ebe3;font-size:13px;cursor:pointer}.ch-menu .r:first-of-type{border-top:0}';
    var s = document.createElement('style'); s.id = 'ch-style'; s.textContent = css; document.head.appendChild(s);
  }
  function root() { return $('creative-root'); }
  function when(t) { try { return new Date(t).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }); } catch (e) { return ''; } }
  function pill(st) { var s = STATUS[st] || [st, '']; return '<span class="ch-pill ' + s[1] + '">' + esc(s[0]) + '</span>'; }
  function wrap(inner) { return '<div class="ch">' + inner + '</div>'; }
  function tabsRow() {
    var t = [['home', 'Studio'], ['projects', 'Projects'], ['approvals', 'Approvals'], ['menu', 'All tools']];
    return '<div class="ch-tabs" role="tablist">' + t.map(function (x) { return '<button type="button" class="ch-chip" data-ch-view="' + x[0] + '" aria-pressed="' + (S.view === x[0]) + '">' + x[1] + '</button>'; }).join('') + '</div>';
  }

  // ---------- open ----------
  function open(sub) {
    style();
    var r = root(); if (!r) return;
    closeEditors();
    r.innerHTML = '<p class="muted">Loading Creative House…</p>';
    var m = /^creative:(\d+)$/.exec(sub || '');
    load().then(function () {
      if (m && !S.error) return openProject(+m[1]);
      if (['editor', 'photo', 'video', 'scenes', 'words', 'ai'].indexOf(S.view) >= 0) S.view = 'home';
      paint();
    });
  }
  function paint() {
    var r = root(); if (!r) return;
    stopFrame();
    if (S.error) { r.innerHTML = wrap('<p class="ch-muted">' + esc(S.error) + '</p><button type="button" class="ch-btn" data-ch="retry">Try again</button>'); return; }
    if (S.view === 'editor' && S.p) return paintHouse();
    if (S.view === 'photo' && S.p && window.LZCreativePhoto) return window.LZCreativePhoto.paint();
    if (S.view === 'video' && S.p && window.LZCreativeVideo) return window.LZCreativeVideo.paint();
    if (S.view === 'scenes' && S.p && window.LZCreativeScenes) return window.LZCreativeScenes.paint();
    if (S.view === 'words' && S.p && window.LZCreativeWords) return window.LZCreativeWords.paint();
    if (S.view === 'ai' && window.LZCreativeAI) return window.LZCreativeAI.paint();
    r.innerHTML = wrap(S.view === 'vtemplates' ? vtemplates() : S.view === 'projects' ? projects() : S.view === 'approvals' ? approvals() : S.view === 'menu' ? menu() : home());
    drawTemplates();
    var covers = (S.list.projects || []).map(function (p) { return p.cover_path; }).filter(Boolean).slice(0, 60);
    signed(covers).then(function () {
      document.querySelectorAll('#creative-root [data-ch-cover]').forEach(function (el) { var u = url(el.dataset.chCover); if (u) { el.style.backgroundImage = 'url("' + u.replace(/"/g, '%22') + '")'; el.textContent = ''; } });
    });
  }
  // Only tools that work today are shown (23 Dec 2026): "soon" and "paid" tools stay in the list below, switched off and hidden.
  function usable(t) { return t[3] !== 'soon' && t[3] !== 'paid'; }
  function tile(t) {
    var badge = t[3] === 'paid' ? '<span class="b p">PAID AI</span>' : t[3] === 'soon' ? '<span class="b">Soon</span>' : '';
    return '<button type="button" class="ch-t" data-ch-tool="' + t[0] + '"' + (t[3] === 'soon' ? ' data-soon' : '') + '>' + badge + '<span class="e" aria-hidden="true">' + t[2] + '</span>' + esc(t[1]) + '</button>';
  }
  function home() {
    var chips = '<div class="ch-tabs" style="margin-top:8px">' + [['all', 'All']].concat(CC.BRANDS.slice(0, 4)).map(function (b) {
      return '<button type="button" class="ch-chip" data-ch-brand="' + b[0] + '" aria-pressed="' + (S.brand === b[0]) + '">' + esc(b[1]) + '</button>'; }).join('') + '</div>';
    var doors = '<div class="ch-doors">' +
      '<button type="button" class="ch-door" data-ch-tool="video" style="background:linear-gradient(135deg,#2c2520,#6b4b33)"><b>🎞️ Video editor</b><small>Timeline, cuts, captions, music. Like CapCut.</small></button>' +
      '<button type="button" class="ch-door" data-ch-tool="photo" style="background:linear-gradient(135deg,#1f2a33,#4b6577)"><b>🖌️ Photo &amp; design</b><small>Layers, retouch, cut-out. Like Adobe.</small></button>' +
      '<button type="button" class="ch-door" data-ch-tool="aipic" style="background:linear-gradient(135deg,#2b1f35,#7a4f8f)"><b>✨ AI Create</b><small>Prompt to picture and voice. Like Higgsfield.</small></button>' +
      '<button type="button" class="ch-door" data-ch-tool="house" style="background:linear-gradient(135deg,#2c2a1a,#8a7a3d)"><b>🏠 House video</b><small>Architect plan to a 3D walkthrough video.</small></button></div>';
    var recent = recentList(6), tpls = templatesSec();
    return '<div class="ch-top"><h3>Creative House</h3></div>' + tabsRow() +
      '<input type="search" placeholder="Search tools and projects" data-ch-search value="' + esc(S.q) + '" style="margin-top:10px" aria-label="Search tools and projects">' + chips +
      (S.q ? searchResults() : doors + tpls + GROUPS.map(function (g) {
        return '<div class="ch-sec"><b>' + esc(g[0]) + '</b><small>' + esc(g[1]) + '</small></div><div class="ch-grid">' + g[2].filter(usable).map(tile).join('') + '</div>';
      }).join('') + (recent ? '<div class="ch-sec"><b>Recent</b><small><button type="button" class="ch-chip" data-ch-view="projects">See all</button></small></div>' + recent : ''));
  }
  // Templates (26 Dec 2026): ready-made designs (any size) and ready-made videos, right on the home
  function vtCard(t) {
    var f = (window.LZVideoCore && LZVideoCore.FORMATS[t.format]) || [720, 1280], k = 112 / Math.max(f[0], f[1]);
    return '<button type="button" class="ch-tpl" data-ch-vtpl="' + esc(t.id) + '"><span class="cv"><canvas data-ch-vthumb="' + esc(t.id) + '" width="' + Math.round(f[0] * k) + '" height="' + Math.round(f[1] * k) + '" aria-hidden="true"></canvas><i>▶ ' + t.seconds + ' s</i></span><b>' + esc(t.name) + '</b><small>' + esc(t.kind + ' · ' + t.format) + '</small></button>';
  }
  function dtCard(t) {
    var k = 120 / Math.max(t.w, t.h);
    return '<button type="button" class="ch-tpl" data-ch-go="design:tpl.' + esc(t.id) + '"><span class="cv"><canvas data-ch-tthumb="' + esc(t.id) + '" width="' + Math.round(t.w * k) + '" height="' + Math.round(t.h * k) + '" aria-hidden="true"></canvas></span><b>' + esc(t.name) + '</b><small>' + esc(t.kind) + '</small></button>';
  }
  function templatesSec() {
    var P = window.LZPostTemplates, C = window.LZDesignCore, VT = window.LZVideoTemplates, h = '';
    if (VT && usable(['v', '', '', 'new:video'])) h += '<div class="ch-sec"><b>Video templates</b><small><button type="button" class="ch-chip" data-ch-view="vtemplates">All ' + VT.TEMPLATES.length + '</button></small></div>' +
      '<div class="ch-tpls">' + VT.TEMPLATES.slice(0, 8).map(vtCard).join('') + '</div>';
    if (P && C) h += '<div class="ch-sec"><b>Design templates</b><small>One design, many sizes</small></div>' +
      '<div class="ch-tpls">' + P.TEMPLATES.slice(0, 8).map(dtCard).join('') + '</div>' +
      '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn" data-ch-go="design:ready">All ' + P.TEMPLATES.length + ' design templates</button>' +
      (window.LZSiteTemplates ? '<button type="button" class="ch-btn" data-ch-go="wb:templates">' + window.LZSiteTemplates.TEMPLATES.length + ' website templates</button>' : '') + '</div>';
    return h;
  }
  // every video template, by kind
  function vtemplates() {
    var VT = window.LZVideoTemplates; if (!VT) return '<p class="ch-muted">The video templates did not load. Refresh the page.</p>';
    var kinds = ['All'].concat(VT.KINDS), list = VT.TEMPLATES.filter(function (t) { return !S.vkind || S.vkind === 'All' || t.kind === S.vkind; });
    return '<div class="ch-top"><h3>Video templates</h3><button type="button" class="ch-btn" data-ch-view="home">Back</button></div>' +
      '<p class="ch-muted" style="margin:6px 0">Finished videos with the words written. Pick one, then tap each empty place to add your own photo or video, and change the words.</p>' +
      '<div class="ch-tabs">' + kinds.map(function (k) { return '<button type="button" class="ch-chip" data-ch-vkind="' + esc(k) + '" aria-pressed="' + ((S.vkind || 'All') === k) + '">' + esc(k) + '</button>'; }).join('') + '</div>' +
      '<div class="ch-tgrid">' + list.map(vtCard).join('') + '</div>';
  }
  function useVideoTemplate(id) {
    var VT = window.LZVideoTemplates, t = VT && VT.get(id); if (!t) return;
    return newFrom('video', t.name, VT.data(id), 'clips');
  }
  function drawTemplates() {
    var P = window.LZPostTemplates, C = window.LZDesignCore, VT = window.LZVideoTemplates;
    if (VT) document.querySelectorAll('#creative-root [data-ch-vthumb]').forEach(function (c) { VT.drawStill(c.getContext('2d'), c.dataset.chVthumb, 0, c.width, c.height); });
    var cs = document.querySelectorAll('#creative-root [data-ch-tthumb]'); if (!P || !C || !cs.length) return;
    if (!$('ds-fonts')) { var l = document.createElement('link'); l.id = 'ds-fonts'; l.rel = 'stylesheet'; l.href = C.FONT_CSS; document.head.appendChild(l); }
    var fams = {}; P.TEMPLATES.slice(0, 8).forEach(function (t) { P.fonts(P.doc(t.id)).forEach(function (f) { fams[f] = 1; }); });
    var paintAll = function () { document.querySelectorAll('#creative-root [data-ch-tthumb]').forEach(function (c) { var t = P.get(c.dataset.chTthumb); if (!t) return; var x = c.getContext('2d'); x.clearRect(0, 0, c.width, c.height); C.drawPage(x, P.doc(t.id).pages[0], t.w, t.h, c.width / t.w, {}, {}); }); };
    paintAll();
    var link = $('ds-fonts'), sheet = link && !link.sheet ? new Promise(function (res) { link.addEventListener('load', res); link.addEventListener('error', res); setTimeout(res, 5000); }) : Promise.resolve();
    sheet.then(function () { return Promise.all(Object.keys(fams).map(function (f) { return Promise.all([400, 600, 700, 800, 900].map(function (w) { return document.fonts && document.fonts.load ? document.fonts.load(w + ' 40px "' + f + '"').catch(function () {}) : null; })); })); })
      .then(paintAll, paintAll);
  }
  function searchResults() {
    var q = S.q.toLowerCase(), tools = [];
    GROUPS.forEach(function (g) { g[2].forEach(function (t) { if (t[1].toLowerCase().indexOf(q) >= 0) tools.push(t); }); });
    var proj = (S.list.projects || []).filter(function (p) { return !p.binned_at && p.title.toLowerCase().indexOf(q) >= 0; });
    return (tools.length ? '<div class="ch-sec"><b>Tools</b></div><div class="ch-grid">' + tools.filter(usable).map(tile).join('') + '</div>' : '') +
      (proj.length ? '<div class="ch-sec"><b>Projects</b></div><div class="ch-list">' + proj.slice(0, 20).map(item).join('') + '</div>' : '') +
      (!tools.length && !proj.length ? '<p class="ch-muted">Nothing matches "' + esc(S.q) + '".</p>' : '');
  }
  function mine(p) { return !p.binned_at && (S.brand === 'all' || p.brand === S.brand); }
  function recentList(n) {
    var ps = (S.list.projects || []).filter(mine).slice(0, n);
    return ps.length ? '<div class="ch-list">' + ps.map(item).join('') + '</div>' : '';
  }
  function item(p) {
    var k = KIND[p.kind] || [p.kind, '•'];
    return '<button type="button" class="ch-item" data-ch-open="' + p.id + '"><span class="th" data-ch-cover="' + esc(p.cover_path || '') + '">' + k[1] + '</span><span style="flex:1;min-width:0"><b>' + esc(p.title) + '</b>' +
      '<small>' + esc(k[0]) + ' · ' + esc(BRAND[p.brand] || p.brand) + ' · ' + esc(p.by || '') + ' · ' + esc(when(p.updated_at)) + '</small></span>' + (VIDEO_KINDS.indexOf(p.kind) >= 0 ? pill(p.status) : '') + '</button>';
  }
  function projects() {
    var bin = S.showBin, ps = (S.list.projects || []).filter(function (p) { return bin ? !!p.binned_at : mine(p); });
    return '<div class="ch-top"><h3>Projects</h3><button type="button" class="ch-btn" data-ch="bin">' + (bin ? 'Back to projects' : 'Bin') + '</button></div>' + tabsRow() +
      '<div class="ch-list" style="margin-top:10px">' + (ps.length ? ps.map(function (p) { return bin ? '<div class="ch-item"><span style="flex:1"><b>' + esc(p.title) + '</b><small>' + esc((KIND[p.kind] || [p.kind])[0]) + '</small></span><button type="button" class="ch-btn" data-ch-restore="' + p.id + '">Restore</button></div>' : item(p); }).join('') : '<p class="ch-muted">' + (bin ? 'The bin is empty.' : 'No projects yet. Start with a house video.') + '</p>') + '</div>';
  }
  function approvals() {
    var ps = (S.list.projects || []).filter(function (p) { return !p.binned_at && p.status === 'submitted'; });
    return '<div class="ch-top"><h3>Approvals</h3></div>' + tabsRow() +
      '<p class="ch-muted" style="margin:10px 2px">Videos waiting for approval. Designs are approved in Design Studio → For approval.</p>' +
      '<div class="ch-list">' + (ps.length ? ps.map(item).join('') : '<p class="ch-muted">Nothing is waiting.</p>') + '</div>' +
      '<button type="button" class="ch-btn" data-ch-go="design" style="margin-top:10px">Open Design Studio approvals</button>';
  }
  function menu() {
    return '<div class="ch-top"><h3>All tools</h3></div>' + tabsRow() + '<div class="ch-menu" style="margin-top:10px">' + GROUPS.map(function (g) {
      return '<div class="grp"><h5>' + esc(g[0]) + (g[1] ? ' · ' + esc(g[1]) : '') + '</h5>' + g[2].filter(usable).map(function (t) {
        var note = t[3] === 'paid' ? 'Needs a paid AI service. Off until the owner says yes.' : t[3] === 'soon' ? 'Coming in a later round.' : t[3].indexOf('go:') === 0 ? 'Opens in HQ' : '';
        return '<div class="r" role="button" tabindex="0" data-ch-tool="' + t[0] + '"><span aria-hidden="true">' + t[2] + '</span><span>' + esc(t[1]) + (note ? '<br><small class="ch-muted">' + esc(note) + '</small>' : '') + '</span></div>';
      }).join('') + '</div>';
    }).join('') + '</div>';
  }
  function toolOf(key) { var f = null; GROUPS.forEach(function (g) { g[2].forEach(function (t) { if (t[0] === key) f = t; }); }); return f; }
  function useTool(key) {
    var t = toolOf(key); if (!t) return;
    var a = t[3];
    if (a === 'paid') return toast('ok', t[1] + ' needs a paid AI service, so it is off. The owner can decide to switch it on later.');
    if (a === 'soon') return toast('ok', t[1] + ' is coming in a later round of Creative House.');
    if (a.indexOf('view:ai') === 0) return openAI(a.split(':')[2] || 'picture');
    if (a.indexOf('view:') === 0) { S.view = a.slice(5); return paint(); }
    if (a.indexOf('go:') === 0) return goTab(a.slice(3));
    if (a === 'new:house') return newProject('house', t[0] === 'anim' ? 'Animation' : 'House video');
    if (a.indexOf('new:photo') === 0) return newProject('photo', t[0] === 'photo' ? 'Photo edit' : t[1], a.split(':')[2]);
    if (a.indexOf('new:video') === 0) return newProject('video', t[0] === 'video' ? 'Video' : t[1], a.split(':')[2]);
    if (a === 'new:drama') return newProject('drama', 'Drama');
    if (a === 'new:whiteboard') return newProject('whiteboard', 'Whiteboard video');
    if (a === 'new:blog') return newProject('blog', 'Blog article');
    if (a === 'new:campaign') return newProject('campaign', 'Campaign');
  }
  function openAI(tab, prefill) {
    if (!window.LZCreativeAI) return toast('ok', 'AI Create is not loaded. Refresh HQ and try again.');
    closeEditors(); S.view = 'ai'; S.p = null;
    try { history.replaceState(null, '', '#creative'); } catch (e) {}
    return window.LZCreativeAI.open(helpers(), tab, prefill);
  }
  function closeEditors() {
    if (window.LZCreativePhoto) window.LZCreativePhoto.close();
    if (window.LZCreativeVideo) window.LZCreativeVideo.close();
    if (window.LZCreativeScenes) window.LZCreativeScenes.close();
    if (window.LZCreativeWords) window.LZCreativeWords.close();
    if (window.LZCreativeAI) window.LZCreativeAI.close();
  }
  // Opens another HQ screen the way HQ's own links do (HQ listens for clicks on [data-go]).
  function goTab(tab) {
    var b = document.createElement('button'); b.type = 'button'; b.hidden = true; b.dataset.go = tab;
    document.body.appendChild(b); b.click(); b.remove();
  }

  // ---------- projects ----------
  function newProject(kind, name, tab) {
    return UI.ask({ title: 'New ' + name.toLowerCase(), label: 'Name', placeholder: kind === 'house' ? 'For example: East Legon villa' : kind === 'photo' ? 'For example: Massage gun product photo' : kind === 'drama' ? 'For example: The long week' : kind === 'whiteboard' ? 'For example: How to get your business online' : kind === 'blog' ? 'For example: Why every shop needs a website' : kind === 'campaign' ? 'For example: Christmas massage gun offer' : 'For example: Massage gun promo', ok: 'Create' }).then(function (title) {
      title = String(title || '').trim(); if (!title) return;
      var brand = S.brand === 'all' ? (kind === 'house' ? 'real_estate' : 'lytmoz') : S.brand;
      var data = kind === 'house' ? { camera: 'orbit', light: 'sunset', seconds: 15, format: '9:16', overlay: { title: title, line: '', contact: '' } } : kind === 'video' ? { format: '9:16', clips: [] } : {};
      return rpc('studio_save', { id_: null, kind_: kind, title_: title, brand_: brand, project_id_: null, data_: data, base_version_: null }).then(function (r) {
        return load().then(function () { return openProject(r.id, tab); });
      });
    }).catch(function (e) { toast('fail', e); });
  }
  // A new project made from something that already exists (an AI picture or voice, a campaign post's picture).
  function newFrom(kind, title, data, tab) {
    var brand = S.brand === 'all' ? 'lytmoz' : S.brand;
    return rpc('studio_save', { id_: null, kind_: kind, title_: String(title || 'Untitled').trim().slice(0, 120) || 'Untitled', brand_: brand, project_id_: null, data_: data || {}, base_version_: null })
      .then(function (r) { return load().then(function () { return openProject(r.id, tab); }); })
      .catch(function (e) { toast('fail', e); });
  }
  function openProject(id, tab) {
    closeEditors();
    var r = root(); if (r) r.innerHTML = '<p class="muted">Opening…</p>';
    return rpc('studio_get', { id_: id }).then(function (p) {
      if (p.kind === 'photo' && window.LZCreativePhoto) {
        p.data = p.data || {}; S.p = p; S.view = 'photo';
        try { history.replaceState(null, '', '#creative-' + id); } catch (e) {}
        return window.LZCreativePhoto.open(p, helpers(), tab);
      }
      if (p.kind === 'video' && window.LZCreativeVideo) {
        S.p = p; S.view = 'video';
        try { history.replaceState(null, '', '#creative-' + id); } catch (e) {}
        var vt = { captions: 'captions', sound: 'sound', shape: 'shape' }[tab] || tab;
        return window.LZCreativeVideo.open(p, helpers(), vt);
      }
      if ((p.kind === 'drama' || p.kind === 'whiteboard') && window.LZCreativeScenes) {
        S.p = p; S.view = 'scenes';
        try { history.replaceState(null, '', '#creative-' + id); } catch (e) {}
        return window.LZCreativeScenes.open(p, helpers(), tab);
      }
      if ((p.kind === 'blog' || p.kind === 'campaign') && window.LZCreativeWords) {
        S.p = p; S.view = 'words';
        try { history.replaceState(null, '', '#creative-' + id); } catch (e) {}
        return window.LZCreativeWords.open(p, helpers(), tab);
      }
      if (p.kind !== 'house') { S.view = 'projects'; paint(); return toast('ok', 'This kind of project opens in a later round of Creative House.'); }
      p.data = p.data || {}; S.p = p; S.view = 'editor'; S.rec = null; S.frameOk = false;
      try { history.replaceState(null, '', '#creative-' + id); } catch (e) {}
      return signed([p.video_path, p.cover_path]).then(paint);
    }).catch(function (e) { S.view = 'home'; paint(); toast('fail', e); });
  }
  function save(quiet) {
    var p = S.p;
    return rpc('studio_save', { id_: p.id, kind_: p.kind, title_: p.title, brand_: p.brand, project_id_: p.project_id, data_: p.data, base_version_: p.version }).then(function (r) {
      p.version = r.version; if (!quiet) toast('ok', 'Saved.');
    });
  }

  // =====================================================================================================
  // House video maker
  // =====================================================================================================
  function chips(name, list, val) {
    return '<div class="ch-tabs">' + list.map(function (x) { return '<button type="button" class="ch-chip" data-ch-set="' + name + '" data-v="' + x[0] + '" aria-pressed="' + (String(val) === String(x[0])) + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>';
  }
  function paintHouse() {
    var p = S.p, d = p.data, ov = d.overlay = d.overlay || {}, ro = !p.can_edit, f = CC.FORMATS[d.format || '9:16'];
    var stageW = Math.min(320, (root().clientWidth || 340) - 40), stageH = Math.round(stageW * f[1] / f[0]);
    var vid = p.video_path && url(p.video_path);
    var rec = S.rec, cap = capText();
    root().innerHTML = wrap(
      '<div class="ch-top"><button type="button" class="ch-btn" data-ch="back" aria-label="Back">‹</button><h3>' + esc(p.title) + '</h3>' + (ro ? '' : '<button type="button" class="ch-btn" data-ch="save">Save</button>') + '</div>' +
      '<p class="ch-muted" style="margin:-4px 2px 10px">House video · ' + esc(BRAND[p.brand] || '') + ' · ' + pill(p.status) + (p.review_note ? ' · ' + esc(p.review_note) : '') + '</p>' +
      // 1. ask Claude
      '<div class="ch-card"><h4><span class="ch-n">1</span>Ask Claude for the animation</h4>' +
      '<p class="ch-muted" style="margin:0 0 6px">Fill these in, copy the prompt, then paste it in Claude with the architect\'s plan attached.</p>' +
      '<label for="ch-name">Property name</label><input id="ch-name" data-ch-d="name" value="' + esc(d.name || '') + '" placeholder="4-bedroom villa"' + (ro ? ' disabled' : '') + '>' +
      '<label for="ch-place">Location</label><input id="ch-place" data-ch-d="place" value="' + esc(d.place || '') + '" placeholder="East Legon, Accra"' + (ro ? ' disabled' : '') + '>' +
      '<label for="ch-details">What the plan shows</label><textarea id="ch-details" data-ch-d="details" rows="2" placeholder="2 storeys, 4 bedrooms, pool, 2-car garage"' + (ro ? ' disabled' : '') + '>' + esc(d.details || '') + '</textarea>' +
      '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn p" data-ch="copy-prompt">Copy the prompt</button><a class="ch-btn" href="https://claude.ai/new" target="_blank" rel="noopener">Open Claude</a></div></div>' +
      // 2. paste code
      '<div class="ch-card"><h4><span class="ch-n">2</span>Paste the code Claude made</h4>' +
      '<textarea class="ch-code" id="ch-code" data-ch-d="code" rows="6" spellcheck="false" placeholder="&lt;!DOCTYPE html&gt; …"' + (ro ? ' disabled' : '') + '>' + esc(d.code || '') + '</textarea>' +
      '<p class="ch-muted" style="margin:6px 0 0">It runs in a closed frame that cannot see HQ or your account, and can only load code from the usual open-source code sites.</p>' +
      '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn p" data-ch="run">Show the animation</button></div></div>' +
      // 3. preview + options
      '<div class="ch-card"><h4><span class="ch-n">3</span>Preview and record</h4>' +
      '<label>Camera</label>' + chips('camera', CC.CAMERAS, d.camera || 'orbit') +
      '<label>Light</label>' + chips('light', CC.LIGHTS, d.light || 'sunset') +
      '<label>Length</label>' + chips('seconds', CC.SECONDS.map(function (s) { return [s, s + ' s']; }), d.seconds || 15) +
      '<label>Shape</label>' + chips('format', Object.keys(CC.FORMATS).map(function (k) { return [k, k]; }), d.format || '9:16') +
      '<label for="ch-ovt">Words on the video</label><input id="ch-ovt" data-ch-o="title" value="' + esc(ov.title || '') + '" placeholder="Title, for example: For sale in East Legon"' + (ro ? ' disabled' : '') + '>' +
      '<input data-ch-o="line" value="' + esc(ov.line || '') + '" placeholder="A second line, for example: 4 bedrooms · pool · garage" style="margin-top:6px"' + (ro ? ' disabled' : '') + '>' +
      '<input data-ch-o="contact" value="' + esc(ov.contact || '') + '" placeholder="Contact, for example: WhatsApp 053 872 9743" style="margin-top:6px" aria-label="Contact on the video"' + (ro ? ' disabled' : '') + '>' +
      '<div class="ch-stage" id="ch-stage" style="width:' + stageW + 'px;height:' + stageH + 'px">' + (d.code ? '<iframe id="ch-frame" title="Animation preview" sandbox="allow-scripts"></iframe><span class="ch-tag" id="ch-tag">Loading the animation…</span>' : '<p class="ch-muted" style="color:#bbb;padding:20px;text-align:center">Paste the code and tap "Show the animation".</p>') + '</div>' +
      '<p class="ch-muted" style="margin:0">The words show on the recorded video, not on this preview.</p>' +
      '<div id="ch-recarea">' + (ro ? '' : '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn rec" data-ch="record"' + (d.code ? '' : ' disabled') + '>● Record ' + (d.seconds || 15) + ' s video</button></div>') + '</div>' +
      '</div>' +
      // 4. the video
      ((rec && rec.blob) || vid ? '<div class="ch-card"><h4><span class="ch-n">4</span>' + (rec && rec.blob ? 'Your new video' : 'Saved video') + '</h4>' +
        '<video class="ch-video" controls playsinline src="' + esc(rec && rec.blob ? rec.url : vid) + '"></video>' +
        '<div class="ch-row" style="margin-top:8px">' + (rec && rec.blob && !ro ? '<button type="button" class="ch-btn p" data-ch="keep">Save this video</button>' : '') +
        '<button type="button" class="ch-btn" data-ch="download">Download</button><button type="button" class="ch-btn" data-ch="share">Share</button>' +
        (!ro && p.video_path && (p.status === 'draft' || p.status === 'changes') && !(rec && rec.blob) ? '<button type="button" class="ch-btn" data-ch="submit">Send for approval</button>' : '') +
        (p.status === 'submitted' && S.list && canApprove() && !p.mine ? '<button type="button" class="ch-btn p" data-ch="approve">Approve</button><button type="button" class="ch-btn" data-ch="changes">Ask for changes</button>' : '') + '</div></div>' : '') +
      // 5. client pack
      '<div class="ch-card"><h4><span class="ch-n">5</span>Client pack</h4>' +
      '<label for="ch-cap">Caption</label><textarea id="ch-cap" data-ch-d="caption" rows="4"' + (ro ? ' disabled' : '') + '>' + esc(cap) + '</textarea>' +
      '<div class="ch-row" style="margin-top:8px">' + (ro ? '' : '<button type="button" class="ch-btn" data-ch="ai-caption">Write it with AI</button>') + '<button type="button" class="ch-btn" data-ch="copy-cap">Copy caption</button>' +
      '<a class="ch-btn" target="_blank" rel="noopener" href="' + esc(CC.waLink(cap)) + '" id="ch-wa">Send on WhatsApp</a></div>' +
      '<p class="ch-muted" style="margin:8px 0 0">WhatsApp opens with the caption. Attach the downloaded video there, or use Share to send both together.</p></div>' +
      (ro ? '' : '<button type="button" class="ch-btn" data-ch="bin-this" style="margin-top:4px">Move to bin</button>'));
    if (d.code) runFrame();
  }
  // The caption the team wrote, or one made from the words on the video until they write their own.
  function capText() {
    var d = S.p.data, ov = d.overlay || {};
    return d.caption || CC.caption({ title: ov.title, line: ov.line, place: d.place, contact: ov.contact });
  }
  // What the photo editor borrows from Creative House: the same storage, saving and messages.
  function helpers() {
    return { rpc: rpc, upload: upload, signed: signed, url: url, toast: toast, root: root, wrap: wrap, esc: esc, BRAND: BRAND, slug: CC.slug,
      save: function (quiet) { return save(quiet); }, callAI: callAI, canApprove: canApprove, waLink: CC.waLink, copy: copy,
      ask: function (o) { return UI.ask(o); }, confirm: function (o) { return UI.confirm(o); },
      perm: function (k) { return S.list ? S.list[k] : undefined; }, go: goTab, openAI: openAI, newFrom: newFrom };
  }
  function canApprove() { return !!(S.list && S.list.can_approve); }
  function setOpt(k, v) { S.p.data[k] = k === 'seconds' ? +v : v; paintHouse(); }

  // ---------- the preview frame ----------
  var frameListener = null;
  function stopFrame() {
    if (frameListener) { window.removeEventListener('message', frameListener); frameListener = null; }
  }
  function runFrame() {
    var p = S.p, d = p.data, fr = $('ch-frame'); if (!fr) return;
    stopFrame();
    var bad = CC.checkCode(d.code);
    if (bad) { var t = $('ch-tag'); if (t) t.textContent = bad; return; }
    S.frameOk = false;
    frameListener = function (ev) {
      if (!fr.contentWindow || ev.source !== fr.contentWindow) return;
      var m = ev.data || {}; if (!m.lz) return;
      var tag = $('ch-tag');
      if (m.type === 'ready') { S.frameOk = m.canvas; if (tag) tag.textContent = m.canvas ? 'Preview · runs safely' : 'No canvas found. Ask Claude again with the ready prompt.'; }
      else if (m.type === 'error') { if (tag) tag.textContent = 'The animation has an error: ' + m.msg; if (S.rec && S.rec.busy && /canvas|record/i.test(m.msg)) { S.rec = null; paintHouse(); toast('fail', m.msg); } }
      else if (m.type === 'progress') { var pr = $('ch-prog'); if (pr) pr.style.width = Math.round(m.p * 100) + '%'; }
      else if (m.type === 'shot' && S.rec && S.rec.wantShot) { S.rec.cover = m.blob; S.rec.wantShot = false; }
      else if (m.type === 'video' && S.rec) {
        S.rec.busy = false; S.rec.blob = m.blob; S.rec.mime = m.mime; S.rec.url = URL.createObjectURL(m.blob);
        paintHouse();
      }
    };
    window.addEventListener('message', frameListener);
    fr.srcdoc = CC.frameHtml(d.code, { camera: d.camera || 'orbit', light: d.light || 'sunset', seconds: +d.seconds || 15 });
  }
  function record() {
    var p = S.p, d = p.data;
    if (!$('ch-frame')) return toast('fail', 'Show the animation first.');
    if (!S.frameOk) return toast('fail', 'Wait for the animation to show, then record.');
    var f = CC.FORMATS[d.format || '9:16'], ov = d.overlay || {};
    if (S.rec && S.rec.url) URL.revokeObjectURL(S.rec.url);
    S.rec = { busy: true, wantShot: true };
    var area = $('ch-recarea');
    if (area) area.innerHTML = '<div class="ch-bar"><i id="ch-prog"></i></div><div class="ch-row"><span class="ch-muted">Recording one whole loop…</span><button type="button" class="ch-btn" data-ch="stop">Stop</button></div>';
    // Start the animation again from the beginning, so the video holds one whole loop.
    runFrame();
    var tries = 0, wait = setInterval(function () {
      var fr = $('ch-frame');
      if (S.frameOk && fr && fr.contentWindow) {
        clearInterval(wait);
        setTimeout(function () {
          fr.contentWindow.postMessage({ cmd: 'shot', w: f[0], h: f[1], overlay: ov }, '*');
          fr.contentWindow.postMessage({ cmd: 'record', w: f[0], h: f[1], seconds: +d.seconds || 15, mimes: CC.MIMES, overlay: ov }, '*');
        }, 400);
      } else if (++tries > 100) { clearInterval(wait); S.rec = null; paintHouse(); toast('fail', 'The animation did not start. Check the code and try again.'); }
    }, 200);
  }
  function keepVideo(btn) {
    var p = S.p, r = S.rec; if (!r || !r.blob) return;
    btn.disabled = true; btn.textContent = 'Saving…';
    var cover = r.cover ? upload('thumb', r.cover) : Promise.resolve(null);
    return save(true).then(function () { return Promise.all([upload('video', r.blob), cover]); }).then(function (x) {
      return rpc('studio_set_video', { id_: p.id, video_path_: x[0], cover_path_: x[1] });
    }).then(function () { return rpc('studio_get', { id_: p.id }); }).then(function (np) {
      np.data = np.data || {}; S.p = np; URL.revokeObjectURL(r.url); S.rec = null;
      return signed([np.video_path, np.cover_path]);
    }).then(function () { load(); paintHouse(); toast('ok', 'Video saved. Send it for approval when it is ready for clients.'); })
      .catch(function (e) { btn.disabled = false; btn.textContent = 'Save this video'; toast('fail', e); });
  }
  function videoBlob() {
    if (S.rec && S.rec.blob) return Promise.resolve(S.rec.blob);
    var u = url(S.p.video_path); if (!u) return Promise.reject(new Error('There is no video yet.'));
    return fetch(u).then(function (r) { if (!r.ok) throw new Error('The video could not be opened.'); return r.blob(); });
  }
  function fileName(b) { return CC.slug(S.p.title) + ((b.type || '').indexOf('mp4') >= 0 ? '.mp4' : '.webm'); }
  function download() {
    return videoBlob().then(function (b) {
      var a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = fileName(b); document.body.appendChild(a); a.click();
      setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
    }).catch(function (e) { toast('fail', e); });
  }
  function share() {
    return videoBlob().then(function (b) {
      var f = new File([b], fileName(b), { type: b.type || 'video/mp4' }), text = S.p.data.caption || '';
      if (navigator.canShare && navigator.canShare({ files: [f] })) return navigator.share({ files: [f], text: text, title: S.p.title }).catch(function () {});
      return download();
    }).catch(function (e) { toast('fail', e); });
  }
  function copy(text, ok) {
    var done = function () { toast('ok', ok); };
    if (navigator.clipboard && navigator.clipboard.writeText) return navigator.clipboard.writeText(text).then(done, function () { fallbackCopy(text); done(); });
    fallbackCopy(text); done();
  }
  function fallbackCopy(text) { var t = document.createElement('textarea'); t.value = text; document.body.appendChild(t); t.select(); try { document.execCommand('copy'); } catch (e) {} t.remove(); }
  function aiCaption(btn) {
    var d = S.p.data, ov = d.overlay || {};
    var about = ['Real estate video for clients.', d.name && ('Property: ' + d.name), d.place && ('Location: ' + d.place), d.details && ('Details: ' + d.details), ov.line && ('Highlights: ' + ov.line), ov.contact && ('Contact: ' + ov.contact)].filter(Boolean).join('\n');
    btn.disabled = true; btn.textContent = 'Writing…';
    return callAI({ action: 'copy', goal: 'caption', platform: 'WhatsApp and Instagram', about: about }).then(function (r) {
      d.caption = (r.options || [])[0] || d.caption; paintHouse(); toast('ok', 'Caption written. Check every fact before you send it.');
    }).catch(function (e) { toast('fail', e); }).finally(function () { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'Write it with AI'; } });
  }

  // =====================================================================================================
  // Events
  // =====================================================================================================
  function inRoot(t) { return t.closest && t.closest('#creative-root'); }
  document.addEventListener('click', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var b = t.closest('[data-ch-vtpl],[data-ch-vkind],[data-ch],[data-ch-view],[data-ch-tool],[data-ch-brand],[data-ch-open],[data-ch-set],[data-ch-go],[data-ch-restore]');
    if (!b || b.disabled) return;
    if (b.dataset.chVtpl) { b.disabled = true; return Promise.resolve(useVideoTemplate(b.dataset.chVtpl)).then(function () { b.disabled = false; }); }
    if (b.dataset.chVkind) { S.vkind = b.dataset.chVkind; return paint(); }
    if (b.dataset.chView) { S.view = b.dataset.chView; paint(); if (S.view === 'vtemplates') { var rt = root(); if (rt && rt.getBoundingClientRect().top < 0) window.scrollTo(0, Math.max(0, rt.getBoundingClientRect().top + window.pageYOffset - 70)); } return; }
    if (b.dataset.chTool) return useTool(b.dataset.chTool);
    if (b.dataset.chBrand) { S.brand = b.dataset.chBrand; return paint(); }
    if (b.dataset.chOpen) return openProject(+b.dataset.chOpen);
    if (b.dataset.chGo) return goTab(b.dataset.chGo);
    if (b.dataset.chRestore) return rpc('studio_bin', { id_: +b.dataset.chRestore, binned_: false }).then(load).then(paint).catch(function (e) { toast('fail', e); });
    if (b.dataset.chSet) {
      if (S.rec && S.rec.busy) return toast('ok', 'Wait for the recording to finish.');
      return setOpt(b.dataset.chSet, b.dataset.v);
    }
    switch (b.dataset.ch) {
      case 'retry': return open();
      case 'bin': S.showBin = !S.showBin; return paint();
      case 'back': closeEditors(); S.view = 'home'; S.p = null; try { history.replaceState(null, '', '#creative'); } catch (e) {} return load().then(paint);
      case 'save': return save().catch(function (e) { toast('fail', e); });
      case 'copy-prompt': return copy(CC.housePrompt(S.p.data), 'Prompt copied. Paste it in Claude and attach the plan.');
      case 'run': return paintHouse();
      case 'record': return record();
      case 'stop': { var fr = $('ch-frame'); if (fr && fr.contentWindow) fr.contentWindow.postMessage({ cmd: 'stop' }, '*'); return; }
      case 'keep': return keepVideo(b);
      case 'download': return download();
      case 'share': return share();
      case 'copy-cap': return copy(capText(), 'Caption copied.');
      case 'ai-caption': return aiCaption(b);
      case 'submit': return rpc('studio_submit', { id_: S.p.id }).then(function () { return openProject(S.p.id); }).then(function () { load(); toast('ok', 'Sent for approval.'); }).catch(function (e) { toast('fail', e); });
      case 'approve': return rpc('studio_review', { id_: S.p.id, decision_: 'approved', note_: null }).then(function () { return openProject(S.p.id); }).then(function () { toast('ok', 'Approved.'); }).catch(function (e) { toast('fail', e); });
      case 'changes': return UI.ask({ title: 'Ask for changes', label: 'What should change?', ok: 'Send' }).then(function (n) {
        if (!n) return; return rpc('studio_review', { id_: S.p.id, decision_: 'changes', note_: n }).then(function () { return openProject(S.p.id); });
      }).catch(function (e) { toast('fail', e); });
      case 'bin-this': return UI.confirm({ title: 'Move "' + S.p.title + '" to the bin?', body: 'It can be restored from Projects → Bin.', ok: 'Move to bin' }).then(function (yes) {
        if (!yes) return; return rpc('studio_bin', { id_: S.p.id, binned_: true }).then(function () { S.view = 'projects'; S.p = null; return load(); }).then(paint);
      }).catch(function (e) { toast('fail', e); });
    }
  });
  document.addEventListener('input', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    if (t.matches('[data-ch-search]')) { S.q = t.value.trim(); var pos = t.selectionStart; paint(); var n = document.querySelector('#creative-root [data-ch-search]'); if (n) { n.focus(); try { n.setSelectionRange(pos, pos); } catch (e) {} } return; }
    if (!S.p) return;
    if (t.dataset.chD) { S.p.data[t.dataset.chD] = t.value; if (t.dataset.chD === 'caption') { var w = $('ch-wa'); if (w) w.href = CC.waLink(t.value); } }
    if (t.dataset.chO) { S.p.data.overlay = S.p.data.overlay || {}; S.p.data.overlay[t.dataset.chO] = t.value; }
  });
  document.addEventListener('keydown', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    if ((ev.key === 'Enter' || ev.key === ' ') && t.matches('.ch-menu .r[data-ch-tool]')) { ev.preventDefault(); useTool(t.dataset.chTool); }
  });

  window.LZCreative = { open: open, _state: S };
})();
