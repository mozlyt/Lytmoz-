// Design Studio (part of App 47 Creative Hub): posts, stories, carousels, flyers, listing pictures, thumbnails and
// banners, drawn on the phone from layers; shared templates with blanks; brand kits; versions; approval; and the AI
// helpers (words with the connected text AI, free backgrounds with Cloudflare Workers AI, product cut-out on the
// phone with a small free model). Pictures stay in the private hq-design bucket. Nothing here posts to a social
// network or spends money; Google's paid image AI is not used.
(function () {
  if (!window.LZ || !window.LZDesignCore) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, C = window.LZDesignCore;
  var UI = LZ.ui && LZ.ui.for ? LZ.ui.for('Design Studio', 'brand') : null;
  var BUCKET = 'hq-design';
  var S = { ctx: null, error: null, view: 'home', tab: 'designs', filter: 'all', q: '', ed: null, urls: {}, imgs: {}, kitEdit: null, newOpen: false };
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var STATUS = { draft: ['Draft', 'grey'], submitted: ['Waiting for approval', 'blue'], approved: ['Approved', 'green'], changes: ['Changes asked', 'red'] };

  function rpc(n, a) { return sb.rpc(n, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) {
    var m = e && e.message || String(e || 'Something went wrong.');
    if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Design Studio needs its database update before it can be used.';
    return UI ? UI.friendly(e) : m;
  }
  function toast(kind, t) { if (UI) UI[kind](t); }
  function root() { return $('design-root'); }
  function when(t) { try { return new Date(t).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }); } catch (e) { return ''; } }
  function can(k) { return !!(S.ctx && S.ctx.can && S.ctx.can[k]); }
  function pill(st) { var s = STATUS[st] || [st, '']; return '<span class="pill ' + s[1] + '">' + esc(s[0]) + '</span>'; }

  // ---------- look ----------
  function style() {
    if ($('ds-style')) return;
    var css = '.ds-tabs{display:flex;gap:6px;overflow-x:auto;padding-bottom:2px}.ds-tabs button{white-space:nowrap}' +
      '.ds-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px}' +
      '.ds-card{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:8px;display:flex;flex-direction:column;gap:6px;cursor:pointer;color:inherit;text-align:left;font:inherit}' +
      '.ds-thumb{aspect-ratio:1/1;border-radius:10px;background:#24201C center/contain no-repeat;display:flex;align-items:center;justify-content:center;color:var(--muted);font-size:12px;overflow:hidden}' +
      '.ds-rthumb{width:100%;height:auto;display:block;border-radius:10px;background:#EDE5DA}.ds-sizes{display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));gap:10px}.ds-size{display:flex;flex-direction:column;gap:4px;padding:8px;border:1px solid var(--line,#E2D8CB);border-radius:12px;background:var(--card,#fff);cursor:pointer}.ds-size:has(input:checked){border-color:#C9874A;box-shadow:0 0 0 2px rgba(201,135,74,.35)}.ds-sbox{height:136px;display:flex;align-items:center;justify-content:center;background:#EDE5DA;border-radius:8px}.ds-sbox canvas{max-width:100%;max-height:130px;border-radius:4px;box-shadow:0 1px 3px rgba(0,0,0,.15)}.ds-sname{font-size:13px;font-weight:600;line-height:1.25}.ds-size small{color:var(--muted);font-size:12px}.ds-card b{font-size:14px;line-height:1.25;word-break:break-word}.ds-card small{color:var(--muted);font-size:12px}' +
      '.ds-ed{display:flex;flex-direction:column;gap:10px}.ds-top{display:flex;gap:8px;align-items:center}.ds-top input{flex:1;min-width:0;padding:9px 12px}' +
      '.ds-stage{background:repeating-conic-gradient(#1b1916 0% 25%,#24201c 0% 50%) 50%/20px 20px;border-radius:14px;padding:10px;display:flex;justify-content:center;touch-action:none;overflow:hidden}' +
      '.ds-stage canvas{max-width:100%;touch-action:none;box-shadow:0 4px 24px rgba(0,0,0,.45);display:block}' +
      '.ds-tools{display:grid;grid-auto-flow:column;grid-auto-columns:minmax(54px,1fr);gap:4px;overflow-x:auto;padding-bottom:2px}.ds-tools button{display:flex;flex-direction:column;align-items:center;gap:3px;font:inherit;font-size:11.5px;background:var(--field);color:var(--soft);border:1px solid var(--line);border-radius:12px;padding:8px 2px;min-height:52px;cursor:pointer}' +
      '.ds-tools button[aria-pressed="true"]{border-color:var(--copper);color:var(--text)}.ds-tools .ic{width:18px;height:18px}' +
      '.ds-panel{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:14px;display:flex;flex-direction:column;gap:10px}' +
      '.ds-panel label{display:flex;flex-direction:column;gap:5px;font-size:13px;color:var(--soft)}.ds-panel input[type=color]{height:42px;padding:4px}' +
      '.ds-two{display:grid;grid-template-columns:1fr 1fr;gap:8px}.ds-three{display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px}' +
      '.ds-sw{display:flex;flex-wrap:wrap;gap:6px}.ds-sw button{width:30px;height:30px;border-radius:50%;border:2px solid var(--line2);cursor:pointer}' +
      '.ds-pages{display:flex;gap:6px;overflow-x:auto;align-items:center}.ds-pages button{min-width:40px}' +
      '.ds-layers{display:flex;flex-direction:column;gap:4px}.ds-layers .ly{display:flex;align-items:center;gap:6px;padding:8px;border-radius:10px;background:var(--field);border:1px solid transparent}' +
      '.ds-layers .ly.on{border-color:var(--copper)}.ds-layers .ly span{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;font-size:13px}' +
      '.ds-opts{display:flex;flex-direction:column;gap:8px}.ds-opt{background:var(--field);border-radius:12px;padding:10px;display:flex;flex-direction:column;gap:8px;white-space:pre-wrap}' +
      '.ds-warn{background:#3A2A1E;color:var(--copper2);border-radius:12px;padding:10px;font-size:13px}' +
      '.ds-fmts{display:flex;flex-direction:column;gap:6px;max-height:320px;overflow:auto}.ds-fmts label{flex-direction:row;align-items:center;gap:8px}.ds-fmts input{width:auto}' +
      '@media(max-width:420px){.ds-tools button{font-size:10.5px}.ds-grid{grid-template-columns:repeat(2,1fr)}}';
    var el = document.createElement('style'); el.id = 'ds-style'; el.textContent = css; document.head.appendChild(el);
    if (!$('ds-fonts')) { var l = document.createElement('link'); l.id = 'ds-fonts'; l.rel = 'stylesheet'; l.href = C.FONT_CSS; document.head.appendChild(l); }
  }

  // ---------- pictures from private storage ----------
  function signed(paths) {
    var now = Date.now(), need = paths.filter(function (p) { return p && (!S.urls[p] || S.urls[p].until < now); });
    need = need.filter(function (p, i) { return need.indexOf(p) === i; });
    if (!need.length) return Promise.resolve();
    return sb.storage.from(BUCKET).createSignedUrls(need, 3600).then(function (r) {
      (r.data || []).forEach(function (x) { if (x.signedUrl) S.urls[x.path] = { url: x.signedUrl, until: now + 50 * 60000 }; });
    }).catch(function () {});
  }
  function url(p) { return p && S.urls[p] ? S.urls[p].url : ''; }
  // Pictures are fetched as files so the drawing can be exported (a picture from another address would block it).
  function loadImg(path) {
    if (!path) return Promise.resolve(null);
    if (S.imgs[path]) return S.imgs[path];
    S.imgs[path] = signed([path]).then(function () {
      if (!url(path)) throw new Error('A picture could not be opened.');
      return fetch(url(path));
    }).then(function (r) { if (!r.ok) throw new Error('A picture could not be opened.'); return r.blob(); })
      .then(function (b) { return createImageBitmap(b); })
      .catch(function (e) { delete S.imgs[path]; throw e; });
    return S.imgs[path];
  }
  function upload(kind, blob) {
    var mime = blob.type || 'image/png';
    return rpc('design_media_start', { kind_: kind, mime_: mime, bytes_: blob.size }).then(function (path) {
      return sb.storage.from(BUCKET).upload(path, blob, { contentType: mime, upsert: false }).then(function (r) {
        if (r.error) throw r.error;
        return rpc('design_media_done', { path_: path });
      });
    });
  }
  function canvasBlob(cv, type, q) { return new Promise(function (res) { cv.toBlob(res, type || 'image/png', q || 0.92); }); }
  // A phone photo made smaller (longest side 2400px) before it is stored.
  function shrink(file) {
    return createImageBitmap(file).then(function (img) {
      var k = Math.min(1, 2400 / Math.max(img.width, img.height)), cv = document.createElement('canvas');
      cv.width = Math.round(img.width * k); cv.height = Math.round(img.height * k);
      cv.getContext('2d').drawImage(img, 0, 0, cv.width, cv.height);
      var png = /png|webp/.test(file.type || '');
      return canvasBlob(cv, png ? 'image/png' : 'image/jpeg', 0.9).then(function (b) { return { blob: b, w: cv.width, h: cv.height }; });
    });
  }
  function pickFile() {
    return new Promise(function (res) {
      var i = document.createElement('input'); i.type = 'file'; i.accept = 'image/png,image/jpeg,image/webp';
      i.onchange = function () { res(i.files && i.files[0] || null); }; i.click();
    });
  }

  // ---------- home ----------
  function load() {
    return rpc('design_context').then(function (d) { S.ctx = d; S.error = null; }, function (e) { S.error = friendly(e); });
  }
  function open(sub) {
    style();
    var r = root(); if (!r) return;
    var m = /^design:(\d+)$/.exec(sub || '');
    var rm = /^tpl\.([a-z0-9-]+)$/.exec(sub || ''); // 'design:tpl.<template id>' opens that template's size picker
    if (sub === 'ready' || sub === 'templates') S.tab = sub;
    if (rm) { S.tab = 'ready'; S.rpick = rm[1]; } else if (sub === 'ready') S.rpick = null;
    r.innerHTML = '<p class="muted">Loading Design Studio…</p>';
    load().then(function () {
      if (m && !S.error) return openDesign(+m[1]);
      S.view = 'home'; paint();
    });
  }
  function paint() {
    var r = root(); if (!r) return;
    if (S.error) { r.innerHTML = '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-ds="retry">Try again</button>'; return; }
    if (!S.ctx) { r.innerHTML = '<p class="muted">Loading…</p>'; return; }
    if (S.view === 'editor' && S.ed) return paintEditor();
    r.innerHTML = home(); if (S.tab === 'ready') drawReady();
    var on = r.querySelector('.ds-tabs .btn:not(.ghost)'); if (on && on.parentNode) on.parentNode.scrollLeft = Math.max(0, on.offsetLeft - 12);
    var items = S.ctx.items || [];
    signed(items.map(function (x) { return x.thumb_path; }).filter(Boolean).slice(0, 120)).then(function () {
      document.querySelectorAll('[data-ds-thumb]').forEach(function (el) { var u = url(el.dataset.dsThumb); if (u) { el.style.backgroundImage = 'url("' + u.replace(/"/g, '%22') + '")'; el.textContent = ''; } });
    });
  }
  function tabs() {
    var t = [['designs', 'Designs'], ['ready', 'Ready-made'], ['templates', 'Team templates']];
    if (can('approve')) t.push(['approve', 'For approval (' + (S.ctx.items || []).filter(function (x) { return x.kind === 'design' && x.status === 'submitted' && !x.binned_at; }).length + ')']);
    t.push(['kits', 'Brand kits'], ['bin', 'Bin']);
    if (S.ctx.owner) t.push(['settings', 'AI settings']);
    return '<div class="ds-tabs">' + t.map(function (x) { return '<button class="btn small ' + (S.tab === x[0] ? '' : 'ghost') + '" data-ds-tab="' + x[0] + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>';
  }
  function card(x, extra) {
    var f = C.format(x.format_id);
    return '<div class="ds-card" role="button" tabindex="0" data-ds-open="' + x.id + '"><div class="ds-thumb" data-ds-thumb="' + esc(x.thumb_path || '') + '">' + (x.thumb_path ? '' : 'No picture yet') + '</div>' +
      '<b>' + esc(x.title) + '</b><small>' + esc((f ? f.groupName + ' · ' + f.name : x.width + '×' + x.height)) + '</small>' +
      '<div class="row" style="gap:6px">' + (x.kind === 'template' ? '<span class="pill ' + (x.published ? 'green' : 'grey') + '">' + (x.published ? 'Published' : 'Not published') + '</span>' : pill(x.status)) + '</div>' +
      '<small>' + esc(x.by || '') + ' · ' + when(x.updated_at) + '</small>' + (extra || '') + '</div>';
  }
  function home() {
    var h = '<div class="row between" style="gap:8px">' + tabs() + '</div>', items = S.ctx.items || [];
    if (S.tab === 'designs') {
      var q = S.q.toLowerCase(), list = items.filter(function (x) {
        if (x.kind !== 'design' || x.binned_at) return false;
        if (S.filter === 'mine' && !x.mine) return false;
        if (S.filter !== 'all' && S.filter !== 'mine' && x.status !== S.filter) return false;
        return !q || x.title.toLowerCase().indexOf(q) >= 0;
      });
      h += '<div class="row" style="gap:8px;flex-wrap:wrap">' + (can('use') ? '<button class="btn" data-ds="new">' + ICN('plus') + 'New design</button>' : '') + (window.LZPostTemplates ? '<button class="btn ghost" data-ds-tab="ready">Ready-made templates</button>' : '') +
        '<input type="search" id="ds-q" placeholder="Search designs" value="' + esc(S.q) + '" style="flex:1;min-width:160px"></div>' +
        '<div class="seg" role="group" aria-label="Show">' + [['all', 'All'], ['mine', 'Mine'], ['draft', 'Drafts'], ['submitted', 'Waiting'], ['changes', 'Changes asked'], ['approved', 'Approved']].map(function (f) { return '<button type="button" data-ds-filter="' + f[0] + '" aria-pressed="' + (S.filter === f[0]) + '">' + f[1] + '</button>'; }).join('') + '</div>';
      h += S.newOpen ? newForm() : '';
      h += list.length ? '<div class="ds-grid">' + list.map(function (x) { return card(x); }).join('') + '</div>' :
        '<div class="card"><strong>No designs here yet.</strong><p class="muted">' + (can('use') ? 'Start with New design, or open Templates and use one.' : 'Designs made by the team show here.') + '</p></div>';
    } else if (S.tab === 'ready') h += readyMade();
    else if (S.tab === 'templates') {
      var tl = items.filter(function (x) { return x.kind === 'template' && !x.binned_at; });
      h += can('templates') ? '<div class="row"><button class="btn" data-ds="newtpl">' + ICN('plus') + 'New template</button></div>' + (S.newOpen ? newForm() : '') : '';
      h += '<p class="muted" style="margin:0">A template keeps the layout and brand. Its blanks (headline, price, photo…) are filled in for each new post.</p>';
      h += tl.length ? '<div class="ds-grid">' + tl.map(function (x) {
        return card(x, can('use') && (x.published || can('templates')) ? '<button class="btn small" data-ds-use="' + x.id + '">Use this template</button>' : '');
      }).join('') + '</div>' : '<div class="card"><strong>No templates yet.</strong><p class="muted">' + (can('templates') ? 'Make a design, then save it as a template from its More menu.' : 'Template managers publish templates here.') + '</p></div>';
    } else if (S.tab === 'approve') {
      var al = items.filter(function (x) { return x.kind === 'design' && x.status === 'submitted' && !x.binned_at; });
      h += al.length ? '<div class="ds-grid">' + al.map(function (x) { return card(x); }).join('') + '</div>' : '<div class="card"><strong>Nothing is waiting for approval.</strong></div>';
    } else if (S.tab === 'kits') h += kits();
    else if (S.tab === 'bin') {
      var bl = items.filter(function (x) { return x.binned_at && (x.mine || can('templates')); });
      h += bl.length ? '<div class="ds-grid">' + bl.map(function (x) { return card(x, '<button class="btn small ghost" data-ds-restore="' + x.id + '">Restore</button>'); }).join('') + '</div>' : '<div class="card"><strong>The bin is empty.</strong></div>';
    } else if (S.tab === 'settings') h += settings();
    return h;
  }
  // ---------- ready-made post templates (assets/post-templates.js) ----------
  // one template, many sizes (26 Dec 2026): the sizes people ask for most, the template's own size first
  var READY_SIZES = ['ig-square', 'ig-portrait', 'ig-story', 'fb-post', 'fb-landscape', 'fb-cover', 'wa-status', 'tt-photo', 'yt-thumb', 'x-post', 'li-landscape', 'pin', 'web-banner', 'flyer-a5', 'poster-a4'];
  function readySizes(t) { return [t.format_id].concat(READY_SIZES.filter(function (f) { return f !== t.format_id; })).map(C.format).filter(Boolean); }
  function readyDoc(t, f) { var P = window.LZPostTemplates; return f.id === t.format_id ? P.doc(t.id) : C.adaptDoc(P.doc(t.id), t.w, t.h, f.w, f.h); }
  function sizePicker(t) {
    return '<div class="ds-panel"><div class="row between" style="gap:8px"><strong>' + esc(t.name) + ': choose sizes</strong><button type="button" class="btn small ghost" data-ds="rback">Back</button></div>' +
      '<p class="muted" style="margin:0;font-size:13px">One template, many designs. Tick every size you need. Each one becomes its own design, linked to the others, with the same words and photo blanks.</p>' +
      '<div class="ds-sizes">' + readySizes(t).map(function (f) {
        var k = 130 / Math.max(f.w, f.h), own = f.id === t.format_id;
        return '<label class="ds-size"><span class="ds-sbox"><canvas data-ds-sthumb="' + f.id + '" width="' + Math.round(f.w * k) + '" height="' + Math.round(f.h * k) + '" aria-hidden="true"></canvas></span>' +
          '<span class="ds-sname"><input type="checkbox" value="' + f.id + '"' + (own ? ' checked' : '') + '> ' + esc(f.groupName + ' · ' + f.name) + '</span><small>' + f.w + '×' + f.h + (own ? ' · made for this size' : '') + '</small></label>';
      }).join('') + '</div><p class="msg" role="status" id="ds-rmsg"></p><button type="button" class="btn" data-ds="rmake">Make the designs</button></div>';
  }
  // bring the top of Design Studio into view below HQ's sticky top bar
  function toTop() {
    var rr = root(), bar = document.querySelector('.hq-bar'); if (!rr) return;
    var y = rr.getBoundingClientRect().top + window.pageYOffset - (bar ? bar.offsetHeight : 0) - 8;
    if (y < window.pageYOffset) window.scrollTo(0, Math.max(0, y));
  }
  function readyMade() {
    var P = window.LZPostTemplates; if (!P) return '<div class="card"><strong>The ready-made templates did not load.</strong><p class="muted">Refresh the page.</p></div>';
    var pt = S.rpick && P.get(S.rpick); if (pt && can('use')) return sizePicker(pt);
    var kinds = ['All'].concat(P.KINDS), list = P.TEMPLATES.filter(function (t) { return S.rkind === 'All' || !S.rkind || t.kind === S.rkind; });
    return '<p class="muted" style="margin:0">Finished designs you can use in any size: Instagram, Facebook, WhatsApp status, TikTok, YouTube thumbnail, flyer, poster and more. Pick one, choose the sizes, then change the words and add your photo.</p>' +
      '<div class="seg" role="group" aria-label="Type of post" style="overflow-x:auto;flex-wrap:nowrap">' + kinds.map(function (k) { return '<button type="button" data-ds-rkind="' + esc(k) + '" aria-pressed="' + ((S.rkind || 'All') === k) + '">' + esc(k) + '</button>'; }).join('') + '</div>' +
      '<div class="ds-grid">' + list.map(function (t) {
        return '<div class="ds-card ds-ready"><canvas class="ds-rthumb" data-ds-rthumb="' + t.id + '" width="300" height="' + Math.round(300 * t.h / t.w) + '" aria-label="' + esc(t.name) + '"></canvas>' +
          '<b>' + esc(t.name) + '</b><small>' + esc(t.sizeName + ' · ' + t.kind) + '</small>' + (can('use') ? '<button class="btn small" data-ds-ready="' + t.id + '">Use this</button>' : '') + '</div>';
      }).join('') + '</div>';
  }
  function drawReady() {
    var P = window.LZPostTemplates, cs = document.querySelectorAll('[data-ds-rthumb],[data-ds-sthumb]'); if (!P || !cs.length) return;
    var fams = {}; P.TEMPLATES.forEach(function (t) { P.fonts(P.doc(t.id)).forEach(function (f) { fams[f] = 1; }); });
    var pt = S.rpick && P.get(S.rpick);
    var paintAll = function () {
      document.querySelectorAll('[data-ds-rthumb]').forEach(function (c) { var t = P.get(c.dataset.dsRthumb); if (!t) return; var x = c.getContext('2d'); x.clearRect(0, 0, c.width, c.height); C.drawPage(x, P.doc(t.id).pages[0], t.w, t.h, c.width / t.w, {}, {}); });
      if (pt) document.querySelectorAll('[data-ds-sthumb]').forEach(function (c) { var f = C.format(c.dataset.dsSthumb); if (!f) return; var x = c.getContext('2d'); x.clearRect(0, 0, c.width, c.height); C.drawPage(x, readyDoc(pt, f).pages[0], f.w, f.h, c.width / f.w, {}, {}); });
    };
    paintAll();
    // the font file list may still be loading: wait for it, then for the fonts themselves, then draw again
    var link = $('ds-fonts'), sheet = link && !link.sheet ? new Promise(function (res) { link.addEventListener('load', res); link.addEventListener('error', res); setTimeout(res, 5000); }) : Promise.resolve();
    sheet.then(function () { return Promise.all(Object.keys(fams).map(function (f) { return Promise.all([400, 600, 700, 800, 900].map(function (w) { return document.fonts && document.fonts.load ? document.fonts.load(w + ' 40px "' + f + '"').catch(function () {}) : null; })); })); })
      .then(paintAll, paintAll);
  }
  function useReady(id, fmts) {
    var P = window.LZPostTemplates, t = P && P.get(id); if (!t) return Promise.reject(new Error('That template did not load. Refresh the page.'));
    var fs = (fmts && fmts.length ? fmts : [t.format_id]).map(C.format).filter(Boolean); if (!fs.length) return Promise.reject(new Error('Tick at least one size.'));
    var first = null, family = null, msg = $('ds-rmsg');
    return fs.reduce(function (pr, f, i) {
      return pr.then(function () {
        var own = f.id === t.format_id;
        return rpc('design_save', { id_: null, kind_: 'design', title_: (fs.length > 1 || !own ? t.name + ' · ' + f.groupName + ' ' + f.name : t.name).slice(0, 120), category_: own ? (t.cat || 'post') : f.cat,
          format_id_: f.id, width_: f.w, height_: f.h, doc_: readyDoc(t, f), brand_kit_id_: null, project_id_: null, template_id_: null, family_id_: family, thumb_path_: null, base_version_: null })
          .then(function (r) { if (!first) { first = r.id; family = r.id; } if (msg && fs.length > 1) LZ.setMsg(msg, (i + 1) + ' of ' + fs.length + ' made…', 'ok'); });
      });
    }, Promise.resolve()).then(function () { S.rpick = null; return load().then(function () { return openDesign(first); }); });
  }
  function newForm() {
    var tpl = S.newKind === 'template', kitsOn = (S.ctx.kits || []).filter(function (k) { return k.active; });
    return '<form id="ds-new" class="ds-panel"><div class="row between"><strong>' + (tpl ? 'New template' : 'New design') + '</strong><button type="button" class="btn small ghost" data-ds="cancelnew">Cancel</button></div>' +
      '<label>Name<input name="title" required maxlength="120" placeholder="' + (tpl ? 'e.g. Product promo, square' : 'e.g. Massage gun Friday post') + '"></label>' +
      '<label>Size<select name="fmt">' + C.GROUPS.map(function (g) { return '<optgroup label="' + esc(g.name) + '">' + C.FORMATS.filter(function (f) { return f.group === g.id; }).map(function (f) { return '<option value="' + f.id + '">' + esc(g.name + ' · ' + f.name + ' (' + f.w + '×' + f.h + ')') + '</option>'; }).join('') + '</optgroup>'; }).join('') + '<option value="custom">Custom size…</option></select></label>' +
      '<div class="ds-two" id="ds-custom" hidden><label>Width (px)<input name="w" type="number" min="64" max="8000" value="1080"></label><label>Height (px)<input name="h" type="number" min="64" max="8000" value="1080"></label></div>' +
      '<label>Brand kit<select name="kit"><option value="">None</option>' + kitsOn.map(function (k) { return '<option value="' + k.id + '">' + esc(k.name) + '</option>'; }).join('') + '</select></label>' +
      '<p class="msg" role="status"></p><button class="btn" type="submit">Start designing</button></form>';
  }

  // ---------- brand kits ----------
  function kits() {
    var ks = S.ctx.kits || [], h = '';
    if (can('templates')) h += '<div class="row"><button class="btn" data-ds="newkit">' + ICN('plus') + 'New brand kit</button></div>';
    if (S.kitEdit) h += kitForm(S.kitEdit === 'new' ? null : ks.find(function (k) { return k.id === S.kitEdit; }));
    h += ks.length ? ks.map(function (k) {
      return '<div class="card stack" style="gap:8px"><div class="row between"><strong>' + esc(k.name) + (k.active ? '' : ' <span class="pill grey">Not in use</span>') + '</strong>' +
        (can('templates') ? '<button class="btn small ghost" data-ds-kit="' + k.id + '">Edit</button>' : '') + '</div>' +
        '<div class="ds-sw">' + (k.colors || []).map(function (c) { return '<button type="button" title="' + esc(c) + '" style="background:' + esc(c) + '" tabindex="-1"></button>'; }).join('') + '</div>' +
        '<small class="muted">Headings: ' + esc(k.heading_font) + ' · Text: ' + esc(k.body_font) + ' · ' + (k.logos || []).length + ' logo(s)' + (k.contact ? ' · ' + esc(k.contact) : '') + '</small></div>';
    }).join('') : '<div class="card"><strong>No brand kits yet.</strong><p class="muted">A brand kit keeps a business\'s colours, fonts, logos and contact line, so every design starts on-brand.</p></div>';
    return h;
  }
  function fontOptions(cur) { return C.FONTS.map(function (f) { return '<option' + (f === cur ? ' selected' : '') + '>' + esc(f) + '</option>'; }).join(''); }
  function kitForm(k) {
    var d = k || { name: '', colors: ['#0E0D0C', '#C98A5E', '#F2EDE4'], heading_font: 'Montserrat', body_font: 'Manrope', logos: [], contact: '', project_id: null, active: true };
    S.kitDraft = { logos: (d.logos || []).slice() };
    return '<form id="ds-kit" class="ds-panel"><div class="row between"><strong>' + (k ? 'Edit brand kit' : 'New brand kit') + '</strong><button type="button" class="btn small ghost" data-ds="cancelkit">Cancel</button></div>' +
      '<label>Name<input name="name" required maxlength="80" value="' + esc(d.name) + '" placeholder="e.g. Lytmoz, MOZLYT, or a client"></label>' +
      '<label>Colours, as #RRGGBB, separated by commas<input name="colors" value="' + esc((d.colors || []).join(', ')) + '"></label>' +
      '<div class="ds-two"><label>Heading font<select name="hf">' + fontOptions(d.heading_font) + '</select></label><label>Text font<select name="bf">' + fontOptions(d.body_font) + '</select></label></div>' +
      '<label>Contact line <span class="muted">· optional</span><input name="contact" maxlength="200" value="' + esc(d.contact) + '" placeholder="e.g. WhatsApp 053 872 9743 · lytmoz.com"></label>' +
      '<label>Client project <span class="muted">· optional</span><select name="proj"><option value="">Not for a client</option>' + (S.ctx.projects || []).map(function (p) { return '<option value="' + p.id + '"' + (p.id === d.project_id ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
      '<div class="stack" style="gap:6px"><span class="muted" style="font-size:13px">Logos (PNG with a see-through background works best)</span><div id="ds-kit-logos" class="row" style="gap:6px"></div><button type="button" class="btn small ghost" data-ds="kitlogo">Add a logo</button></div>' +
      '<label style="flex-direction:row;align-items:center;gap:8px"><input type="checkbox" name="active" style="width:auto"' + (d.active ? ' checked' : '') + '> In use</label>' +
      '<p class="msg" role="status"></p><button class="btn" type="submit">Save brand kit</button></form>';
  }
  function paintKitLogos() {
    var box = $('ds-kit-logos'); if (!box || !S.kitDraft) return;
    var ls = S.kitDraft.logos;
    signed(ls).then(function () {
      box.innerHTML = ls.length ? ls.map(function (p, i) { return '<span class="row" style="gap:4px;background:var(--field);border-radius:10px;padding:4px"><img src="' + esc(url(p)) + '" alt="" style="height:40px;max-width:80px;object-fit:contain"><button type="button" class="btn small ghost" data-ds-kitrm="' + i + '" aria-label="Remove logo">×</button></span>'; }).join('') : '<span class="muted" style="font-size:13px">No logos yet.</span>';
    });
  }

  // ---------- owner settings: free AI backgrounds ----------
  function settings() {
    var e = S.ctx.engines || {}, cf = e.cloudflare_ai, cap = (S.ctx.settings || {}).image_daily_cap;
    return '<div class="ds-panel"><strong>Words (headlines, captions, hashtags)</strong>' +
      (e.gemini ? '<p class="msg ok" style="margin:0">Gemini is connected. Design Studio uses it first, because it has a free tier.</p>' :
        e.text ? '<p class="muted" style="margin:0">A paid AI is connected, and Design Studio will use it. To use a free one instead, add a Gemini key in Creative Hub → AI &amp; Integrations.</p>' :
          '<p class="muted" style="margin:0">No AI is connected yet. Add a free Gemini key in Creative Hub → AI &amp; Integrations.</p>') +
      '<p class="muted" style="margin:0;font-size:13px">On Gemini\'s free tier Google may use what you send to improve its products, so leave private client details out.</p></div>' +
      '<form id="ds-cf" class="ds-panel"><strong>Free AI backgrounds (Cloudflare Workers AI)</strong>' +
      (cf ? '<p class="muted" style="margin:0">Saved token ends in ' + esc(cf.last4 || '') + ' · Account ' + esc(cf.account || '') + ' · ' + (cf.status === 'ok' ? '<span class="pill green">Works</span>' : cf.status === 'failed' ? '<span class="pill red">Failed</span>' : '<span class="pill grey">Not tested</span>') + (cf.note ? ' · ' + esc(cf.note) : '') + '</p>' : '') +
      '<ol class="muted" style="margin:0;padding-left:20px;font-size:13.5px;line-height:1.6"><li>Sign in at dash.cloudflare.com with the account you already use.</li><li>Open <b>Workers AI</b> and choose <b>Use REST API</b>.</li><li>Choose <b>Create a Workers AI API Token</b>, then <b>Create API Token</b>, and copy it.</li><li>Copy the <b>Account ID</b> shown on the same page.</li><li>Paste both here and save. HQ asks for your authenticator code first.</li></ol>' +
      '<label>Account ID<input name="acct" spellcheck="false" autocomplete="off" value="' + esc(cf && cf.account || '') + '"></label>' +
      '<label>' + (cf ? 'Replace the token' : 'API token') + '<input name="key" type="password" autocomplete="new-password" spellcheck="false" placeholder="Paste it here, not in any chat"></label>' +
      '<p class="msg" role="status"></p><div class="row"><button class="btn" type="submit">Save</button>' + (cf ? '<button type="button" class="btn ghost" data-ds="cftest">Test</button>' : '') + '</div>' +
      '<p class="muted" style="margin:0;font-size:13px">Cloudflare gives 10,000 free "neurons" a day, about 170 square pictures. HQ never goes past the daily number below, so it stays free.</p></form>' +
      '<form id="ds-cap" class="ds-panel"><label>AI backgrounds a day for the whole team (0 switches them off, 160 at most)<input name="cap" type="number" min="0" max="160" value="' + (cap == null ? 100 : cap) + '"></label>' +
      '<p class="muted" style="margin:0;font-size:13px">Used today: ' + (e.images_today || 0) + '.</p><p class="msg" role="status"></p><button class="btn" type="submit">Save</button></form>';
  }

  // =====================================================================================================
  // Editor
  // =====================================================================================================
  function openDesign(id) {
    var r = root(); if (r) r.innerHTML = '<p class="muted">Opening the design…</p>';
    return rpc('design_get', { id_: id }).then(function (d) {
      var doc = d.doc && d.doc.pages ? d.doc : C.newDoc(d.width, d.height);
      S.ed = { d: d, doc: doc, page: 0, sel: null, undo: [], redo: [], dirty: false, panel: (d.template_id || doc.ready) && hasBlanks(doc) ? 'blanks' : 'text', canEdit: !!d.can_edit, mode: null, guides: null };
      S.view = 'editor';
      try { history.replaceState(null, '', '#design-' + id); } catch (e) {}
      return preload(doc).then(paint);
    }).catch(function (e) { S.view = 'home'; paint(); toast('fail', e); });
  }
  function hasBlanks(doc) { return doc.pages.some(function (p) { return p.layers.some(function (L) { return L.field; }); }); }
  function preload(doc) {
    var ps = [];
    doc.pages.forEach(function (p) { p.layers.forEach(function (L) { if (L.type === 'image' && L.src) ps.push(L.src); }); });
    var fonts = {};
    doc.pages.forEach(function (p) { p.layers.forEach(function (L) { if (L.type === 'text') fonts[(L.italic ? 'italic ' : '') + (L.weight || 400) + ' 40px "' + L.font + '"'] = 1; }); });
    var fl = document.fonts && document.fonts.load ? Object.keys(fonts).map(function (f) { return document.fonts.load(f).catch(function () {}); }) : [];
    return signed(ps).then(function () { return Promise.all(ps.map(function (p) { return loadImg(p).catch(function () { return null; }); }).concat(fl)); }).then(function () { return null; });
  }
  function page() { return S.ed.doc.pages[S.ed.page]; }
  function W() { return S.ed.d.width; } function H() { return S.ed.d.height; }
  function sel() { if (!S.ed || !S.ed.sel) return null; var l = page().layers; for (var i = 0; i < l.length; i++) if (l[i].id === S.ed.sel) return l[i]; return null; }
  function imgMap() { var m = {}; Object.keys(S.imgs).forEach(function (k) { if (S.imgs[k] && S.imgs[k].__v) m[k] = S.imgs[k].__v; }); return m; }
  // keep loaded pictures available synchronously for drawing
  var _load = loadImg;
  loadImg = function (p) { var pr = _load(p); if (pr && !pr.__hooked) { pr.__hooked = true; pr.then(function (v) { if (S.imgs[p]) S.imgs[p].__v = v; }, function () {}); } return pr; };

  function snapshot() { return JSON.stringify(S.ed.doc); }
  function remember() { S.ed.undo.push(snapshot()); if (S.ed.undo.length > 60) S.ed.undo.shift(); S.ed.redo = []; S.ed.dirty = true; }
  function undo() { if (!S.ed.undo.length) return; S.ed.redo.push(snapshot()); S.ed.doc = JSON.parse(S.ed.undo.pop()); S.ed.page = Math.min(S.ed.page, S.ed.doc.pages.length - 1); S.ed.sel = null; S.ed.dirty = true; paintEditor(); }
  function redo() { if (!S.ed.redo.length) return; S.ed.undo.push(snapshot()); S.ed.doc = JSON.parse(S.ed.redo.pop()); S.ed.sel = null; S.ed.dirty = true; paintEditor(); }
  // A locked layer from a template can only be changed by template managers.
  function editable(L) { return S.ed.canEdit && L && (!L.lock || can('templates')); }

  function paintEditor() {
    var r = root(), e = S.ed, d = e.d; if (!r) return;
    var f = C.format(d.format_id), ro = !e.canEdit;
    var h = '<div class="ds-ed">' +
      '<div class="ds-top"><button type="button" class="btn small ghost" data-ds="back" aria-label="Back to designs">' + ICN('back') + '</button>' +
      '<input id="ds-title" value="' + esc(d.title) + '" maxlength="120" aria-label="Design name"' + (ro ? ' disabled' : '') + '>' +
      (ro ? '' : '<button type="button" class="btn small" data-ds="save" id="ds-save">' + (e.dirty ? 'Save' : 'Saved') + '</button>') +
      '<button type="button" class="btn small ghost" data-ds="more" aria-label="More">⋯</button></div>' +
      '<div class="row" style="gap:6px;font-size:13px">' + (d.kind === 'template' ? '<span class="pill ' + (d.published ? 'green' : 'grey') + '">Template · ' + (d.published ? 'published' : 'not published') + '</span>' : pill(d.status)) +
      '<span class="muted">' + esc(f ? f.groupName + ' · ' + f.name : '') + ' ' + d.width + '×' + d.height + '</span>' + (ro ? '<span class="pill grey">View only</span>' : '') +
      (ro ? '' : '<span style="flex:1"></span><button type="button" class="btn small ghost" data-ds="undo"' + (e.undo.length ? '' : ' disabled') + '>Undo</button><button type="button" class="btn small ghost" data-ds="redo"' + (e.redo.length ? '' : ' disabled') + '>Redo</button>') + '</div>' +
      (d.review_note && d.status === 'changes' ? '<div class="ds-warn"><b>Changes asked by ' + esc(d.reviewed_by || '') + ':</b> ' + esc(d.review_note) + '</div>' : '') +
      reviewBar() + pagesBar() +
      '<div class="ds-stage" id="ds-stage"><canvas id="ds-cv" aria-label="Design canvas"></canvas></div>' +
      (ro ? '' : '<div class="ds-tools" role="toolbar">' + [['blanks', 'Blanks', 'edit'], ['text', 'Text', 'doc'], ['photo', 'Photo', 'files'], ['shape', 'Shapes', 'blocks'], ['brand', 'Brand', 'brand'], ['bg', 'Colour', 'sun'], ['ai', 'AI', 'bolt'], ['layers', 'Layers', 'menu']]
        .filter(function (t) { return t[0] !== 'blanks' || hasBlanks(e.doc); }).map(function (t) { return '<button type="button" data-ds-panel="' + t[0] + '" aria-pressed="' + (e.panel === t[0] && !sel()) + '">' + ICN(t[2]) + t[1] + '</button>'; }).join('') + '</div>') +
      '<div id="ds-panel">' + panel() + '</div></div>';
    r.innerHTML = h;
    setupCanvas(); draw();
    if (e.panel === 'layers') {} // nothing extra
  }
  function reviewBar() {
    var d = S.ed.d;
    if (d.kind !== 'design' || d.status !== 'submitted' || !can('approve') || (d.mine && !S.ctx.owner)) return '';
    return '<div class="ds-panel"><strong>This design is waiting for your approval</strong><div class="row"><button class="btn small" data-ds="approve">Approve</button><button class="btn small ghost" data-ds="changes">Ask for changes</button></div></div>';
  }
  function pagesBar() {
    var e = S.ed, n = e.doc.pages.length;
    if (n === 1 && e.d.category !== 'carousel') return '';
    return '<div class="ds-pages"><span class="muted" style="font-size:13px">Slides</span>' + e.doc.pages.map(function (p, i) { return '<button type="button" class="btn small ' + (i === e.page ? '' : 'ghost') + '" data-ds-page="' + i + '">' + (i + 1) + '</button>'; }).join('') +
      (e.canEdit ? '<button type="button" class="btn small ghost" data-ds="addpage" aria-label="Add a slide">+</button>' + (n > 1 ? '<button type="button" class="btn small ghost" data-ds="dupage">Copy slide</button><button type="button" class="btn small ghost" data-ds="delpage">Remove slide</button>' : '') : '') + '</div>';
  }

  // ---------- canvas ----------
  var CV = { el: null, ctx: null, scale: 1, raf: 0, dpr: 1 };
  function setupCanvas() {
    var cv = $('ds-cv'), st = $('ds-stage'); if (!cv || !st) return;
    var maxW = Math.max(200, st.clientWidth - 20), maxH = Math.max(260, Math.min(window.innerHeight * 0.62, 760));
    var k = Math.min(maxW / W(), maxH / H()), dpr = Math.min(2, window.devicePixelRatio || 1);
    cv.style.width = Math.round(W() * k) + 'px'; cv.style.height = Math.round(H() * k) + 'px';
    cv.width = Math.round(W() * k * dpr); cv.height = Math.round(H() * k * dpr);
    CV.el = cv; CV.ctx = cv.getContext('2d'); CV.scale = k * dpr; CV.view = k; CV.dpr = dpr;
    cv.onpointerdown = down; cv.onpointermove = move; cv.onpointerup = cv.onpointercancel = up;
  }
  function draw() {
    if (!CV.ctx || !S.ed) return;
    var ctx = CV.ctx; ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, CV.el.width, CV.el.height);
    // text heights follow their words
    page().layers.forEach(function (L) { if (L.type === 'text') L.h = Math.max(C.textHeight(ctx, L), 8); });
    C.drawPage(ctx, page(), W(), H(), CV.scale, imgMap());
    var L = sel(); if (!L) { guides(ctx); return; }
    var s = CV.scale, c = C.center(L), hr = 11 * CV.dpr;
    ctx.save(); ctx.translate(c.x * s, c.y * s); ctx.rotate((L.rot || 0) * Math.PI / 180);
    ctx.strokeStyle = '#2F80ED'; ctx.lineWidth = 2 * CV.dpr; ctx.setLineDash(L.lock ? [6 * CV.dpr, 4 * CV.dpr] : []);
    ctx.strokeRect(-L.w * s / 2, -L.h * s / 2, L.w * s, L.h * s); ctx.setLineDash([]);
    if (editable(L)) {
      ctx.fillStyle = '#fff'; ctx.strokeStyle = '#2F80ED';
      ctx.beginPath(); ctx.arc(L.w * s / 2, L.h * s / 2, hr, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(0, -L.h * s / 2); ctx.lineTo(0, -L.h * s / 2 - 26 * CV.dpr); ctx.stroke();
      ctx.beginPath(); ctx.arc(0, -L.h * s / 2 - 26 * CV.dpr, hr, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
    }
    ctx.restore(); guides(ctx);
  }
  function guides(ctx) {
    var g = S.ed.guides; if (!g) return;
    ctx.save(); ctx.strokeStyle = '#E0457B'; ctx.lineWidth = 1 * CV.dpr; ctx.setLineDash([5 * CV.dpr, 4 * CV.dpr]);
    if (g.v) { ctx.beginPath(); ctx.moveTo(W() / 2 * CV.scale, 0); ctx.lineTo(W() / 2 * CV.scale, H() * CV.scale); ctx.stroke(); }
    if (g.h) { ctx.beginPath(); ctx.moveTo(0, H() / 2 * CV.scale); ctx.lineTo(W() * CV.scale, H() / 2 * CV.scale); ctx.stroke(); }
    ctx.restore();
  }
  function redraw() { if (CV.raf) return; CV.raf = requestAnimationFrame(function () { CV.raf = 0; draw(); }); }
  function pt(ev) { var r = CV.el.getBoundingClientRect(); return { x: (ev.clientX - r.left) / CV.view, y: (ev.clientY - r.top) / CV.view }; }
  function onHandle(L, p) {
    var loc = C.toLocal(L, p.x, p.y), tol = 22 / CV.view;
    if (Math.abs(loc.x - L.w) < tol && Math.abs(loc.y - L.h) < tol) return 'resize';
    if (Math.abs(loc.x - L.w / 2) < tol && Math.abs(loc.y - (-26 / CV.view)) < tol) return 'rotate';
    return null;
  }
  function down(ev) {
    if (!S.ed) return;
    var p = pt(ev), L = sel(), mode = null;
    if (L && editable(L)) mode = onHandle(L, p);
    if (!mode) {
      var hitL = C.topHit(page().layers, p.x, p.y, true);
      if (!hitL) { S.ed.sel = null; S.ed.mode = null; refreshPanel(); draw(); return; }
      if (hitL.id !== S.ed.sel) { S.ed.sel = hitL.id; refreshPanel(); }
      L = hitL; mode = editable(L) ? 'move' : null;
    }
    if (!mode) { draw(); return; }
    CV.el.setPointerCapture && CV.el.setPointerCapture(ev.pointerId);
    var c = C.center(L), a = (L.rot || 0) * Math.PI / 180;
    S.ed.mode = { kind: mode, start: p, before: snapshot(), orig: { x: L.x, y: L.y, w: L.w, h: L.h, rot: L.rot || 0, size: L.size },
      tl: { x: c.x + (-L.w / 2) * Math.cos(a) - (-L.h / 2) * Math.sin(a), y: c.y + (-L.w / 2) * Math.sin(a) + (-L.h / 2) * Math.cos(a) } };
    ev.preventDefault(); draw();
  }
  function move(ev) {
    var m = S.ed && S.ed.mode; if (!m) return;
    var L = sel(); if (!L) return;
    var p = pt(ev), o = m.orig;
    if (m.kind === 'move') {
      L.x = Math.round(o.x + p.x - m.start.x); L.y = Math.round(o.y + p.y - m.start.y);
      S.ed.guides = C.snap(L, W(), H(), 8 / CV.view);
    } else if (m.kind === 'resize') {
      var a = o.rot * Math.PI / 180, dx = p.x - m.tl.x, dy = p.y - m.tl.y;
      var lw = dx * Math.cos(-a) - dy * Math.sin(-a), lh = dx * Math.sin(-a) + dy * Math.cos(-a);
      var nw = Math.max(12, lw), nh = Math.max(12, lh);
      if (L.type === 'image' && !L.free) { var k = Math.max(nw / o.w, nh / o.h); nw = o.w * k; nh = o.h * k; }
      if (L.type === 'text') { nh = L.h; }
      L.w = Math.round(nw); L.h = Math.round(nh);
      L.x = Math.round(m.tl.x + (L.w / 2) * Math.cos(a) - (L.h / 2) * Math.sin(a) - L.w / 2);
      L.y = Math.round(m.tl.y + (L.w / 2) * Math.sin(a) + (L.h / 2) * Math.cos(a) - L.h / 2);
    } else if (m.kind === 'rotate') {
      var c = C.center(L), deg = Math.atan2(p.y - c.y, p.x - c.x) * 180 / Math.PI + 90;
      deg = ((deg % 360) + 360) % 360; [0, 90, 180, 270, 360].forEach(function (s) { if (Math.abs(deg - s) < 4) deg = s % 360; });
      L.rot = Math.round(deg);
    }
    redraw();
  }
  function up() {
    var m = S.ed && S.ed.mode; if (!m) return;
    S.ed.mode = null; S.ed.guides = null;
    if (snapshot() !== m.before) { S.ed.undo.push(m.before); S.ed.redo = []; S.ed.dirty = true; markDirty(); refreshPanel(); }
    draw();
  }
  function markDirty() { var b = $('ds-save'); if (b) b.textContent = S.ed.dirty ? 'Save' : 'Saved'; }
  function refreshPanel() {
    var p = $('ds-panel'); if (p) p.innerHTML = panel();
    document.querySelectorAll('[data-ds-panel]').forEach(function (b) { b.setAttribute('aria-pressed', String(b.dataset.dsPanel === S.ed.panel && !sel())); });
    var u = document.querySelector('[data-ds="undo"]'), r = document.querySelector('[data-ds="redo"]');
    if (u) u.disabled = !S.ed.undo.length; if (r) r.disabled = !S.ed.redo.length;
    if (S.ed.panel === 'brand' && !sel()) paintBrandLogos();
  }

  // ---------- panels ----------
  function swatches(prop) {
    var kit = (S.ctx.kits || []).find(function (k) { return k.id === S.ed.d.brand_kit_id; });
    var cs = (kit && kit.colors || []).concat(['#FFFFFF', '#111111']);
    return '<div class="ds-sw">' + cs.map(function (c) { return '<button type="button" style="background:' + esc(c) + '" data-ds-swatch="' + esc(prop) + '" data-c="' + esc(c) + '" aria-label="Use ' + esc(c) + '"></button>'; }).join('') + '</div>';
  }
  function num(name, label, v, min, max, step) { return '<label>' + label + '<input type="number" data-ds-prop="' + name + '" value="' + v + '" min="' + min + '" max="' + max + '" step="' + (step || 1) + '"></label>'; }
  function color(name, label, v) { return '<label>' + label + '<input type="color" data-ds-prop="' + name + '" value="' + esc(/^#[0-9a-f]{6}$/i.test(v || '') ? v : '#000000') + '"></label>'; }
  function panel() {
    var e = S.ed; if (!e.canEdit) return viewPanel();
    var L = sel(); if (L) return layerPanel(L);
    if (e.panel === 'blanks') return blanksPanel();
    if (e.panel === 'text') return '<div class="ds-panel"><strong>Add words</strong><div class="ds-two">' +
      '<button class="btn small ghost" data-ds-add="heading">Heading</button><button class="btn small ghost" data-ds-add="sub">Subheading</button>' +
      '<button class="btn small ghost" data-ds-add="body">Body text</button><button class="btn small ghost" data-ds-add="price">Price tag</button>' +
      '<button class="btn small ghost" data-ds-add="cta">Button</button><button class="btn small ghost" data-ds-add="contact">Contact line</button></div>' +
      '<p class="muted" style="margin:0;font-size:13px">Tap a layer on the picture to change it. Drag to move, the round corner to resize, the top dot to turn it.</p></div>';
    if (e.panel === 'photo') return '<div class="ds-panel"><strong>Add a photo</strong><button class="btn" data-ds="photo">' + ICN('up') + 'Choose a photo</button>' +
      '<p class="muted" style="margin:0;font-size:13px">Photos are kept privately in HQ. Use only photos you own or may use.</p>' +
      '<button class="btn small ghost" data-ds-add="frame">Add an empty photo frame (a blank for templates)</button></div>';
    if (e.panel === 'shape') return '<div class="ds-panel"><strong>Add a shape</strong><div class="ds-two"><button class="btn small ghost" data-ds-add="rect">Box</button><button class="btn small ghost" data-ds-add="round">Rounded box</button>' +
      '<button class="btn small ghost" data-ds-add="ellipse">Circle</button><button class="btn small ghost" data-ds-add="line">Line</button><button class="btn small ghost" data-ds-add="band">Colour band</button><button class="btn small ghost" data-ds-add="badge">Badge</button></div></div>';
    if (e.panel === 'brand') return brandPanel();
    if (e.panel === 'bg') return bgPanel();
    if (e.panel === 'ai') return aiPanel();
    if (e.panel === 'layers') return layersPanel();
    return '';
  }
  function viewPanel() {
    var d = S.ed.d;
    return '<div class="ds-panel"><p class="muted" style="margin:0">' + (d.kind === 'template' && can('use') ? 'Use this template to make your own design from it.' : 'You can look at this design and export it, but only ' + esc(d.by || 'its maker') + ' or a template manager can change it.') + '</p>' +
      (d.kind === 'template' && can('use') ? '<button class="btn" data-ds-use="' + d.id + '">Use this template</button>' : '') +
      (S.ed.doc.caption ? '<div class="ds-opt"><b>Caption</b>' + esc(S.ed.doc.caption) + '</div>' : '') + '</div>';
  }
  function layerPanel(L) {
    var lockedForMe = L.lock && !can('templates'), h = '<div class="ds-panel"><div class="row between"><strong>' + esc(layerName(L)) + '</strong><button class="btn small ghost" data-ds="deselect">Done</button></div>';
    if (lockedForMe) return h + '<p class="muted" style="margin:0">This part of the template is locked, so the brand stays right.</p></div>';
    if (L.type === 'text') {
      h += '<label>Words<textarea data-ds-prop="text" rows="3" maxlength="2000">' + esc(L.text) + '</textarea></label>' +
        '<div class="ds-two"><label>Font<select data-ds-prop="font">' + fontOptions(L.font) + '</select></label>' + num('size', 'Size', L.size, 6, 1200) + '</div>' +
        '<div class="ds-two"><label>Weight<select data-ds-prop="weight">' + [[400, 'Regular'], [600, 'Semi-bold'], [800, 'Bold'], [900, 'Black']].map(function (w) { return '<option value="' + w[0] + '"' + (+L.weight === w[0] ? ' selected' : '') + '>' + w[1] + '</option>'; }).join('') + '</select></label>' + color('color', 'Colour', L.color) + '</div>' +
        swatches('color') +
        '<div class="seg" role="group" aria-label="Align">' + ['left', 'center', 'right'].map(function (a) { return '<button type="button" data-ds-set="align" data-v="' + a + '" aria-pressed="' + (L.align === a) + '">' + { left: 'Left', center: 'Centre', right: 'Right' }[a] + '</button>'; }).join('') + '</div>' +
        '<div class="ds-three">' + num('lh', 'Line height', L.lh || 1.2, 0.7, 3, 0.05) + num('pad', 'Padding', L.pad || 0, 0, 400) + num('radius', 'Corners', L.radius || 0, 0, 400) + '</div>' +
        '<div class="ds-two"><label>Behind the words<select data-ds-prop="bg"><option value=""' + (!L.bg ? ' selected' : '') + '>Nothing</option><option value="' + esc(L.bg || '#C98A5E') + '"' + (L.bg ? ' selected' : '') + '>A colour</option></select></label>' + (L.bg ? color('bg', 'That colour', L.bg) : '<span></span>') + '</div>' +
        '<div class="row" style="gap:6px"><button class="btn small ' + (L.upper ? '' : 'ghost') + '" data-ds-toggle="upper">CAPITALS</button><button class="btn small ' + (L.italic ? '' : 'ghost') + '" data-ds-toggle="italic"><i>Italic</i></button><button class="btn small ' + (L.shadow ? '' : 'ghost') + '" data-ds-toggle="shadow">Shadow</button></div>';
    } else if (L.type === 'image') {
      h += '<div class="row" style="gap:6px"><button class="btn small" data-ds="replace">' + (L.src ? 'Replace photo' : 'Choose a photo') + '</button>' + (L.src ? '<button class="btn small ghost" data-ds="cutout">Cut out the product</button>' : '') + '</div>' +
        '<div class="seg" role="group" aria-label="Fit">' + [['cover', 'Fill the frame'], ['contain', 'Show all of it']].map(function (f) { return '<button type="button" data-ds-set="fit" data-v="' + f[0] + '" aria-pressed="' + ((L.fit || 'cover') === f[0]) + '">' + f[1] + '</button>'; }).join('') + '</div>' +
        '<div class="ds-two">' + num('radius', 'Corners', L.radius || 0, 0, 2000) + '<label>&nbsp;<button type="button" class="btn small ghost" data-ds-toggle="flip">Mirror</button></label></div>' +
        '<label style="flex-direction:row;align-items:center;gap:8px"><input type="checkbox" data-ds-check="free" style="width:auto"' + (L.free ? ' checked' : '') + '> Stretch freely when resizing</label>';
    } else {
      h += '<div class="ds-two">' + color('fill', 'Fill', L.fill || '#000000') + color('stroke', 'Outline', L.stroke || '#000000') + '</div>' + swatches('fill') +
        '<div class="ds-two">' + num('sw', 'Outline width', L.sw || 0, 0, 200) + (L.type === 'rect' ? num('radius', 'Corners', L.radius || 0, 0, 2000) : '<span></span>') + '</div>' +
        '<button class="btn small ghost" data-ds="nofill">' + (L.fill ? 'No fill' : 'Add fill') + '</button>';
    }
    h += '<div class="ds-three">' + num('opacity', 'See-through', Math.round((1 - (L.opacity == null ? 1 : L.opacity)) * 100), 0, 95) + num('rot', 'Turn (°)', L.rot || 0, 0, 359) + '<span></span></div>' +
      '<div class="ds-two">' + num('x', 'Left (px)', L.x, -8000, 8000) + num('y', 'Top (px)', L.y, -8000, 8000) + num('w', 'Width', L.w, 4, 8000) + (L.type === 'text' ? '<span></span>' : num('h', 'Height', L.h, 4, 8000)) + '</div>' +
      '<div class="row" style="gap:6px;flex-wrap:wrap"><button class="btn small ghost" data-ds-arr="front">To front</button><button class="btn small ghost" data-ds-arr="up">Forward</button><button class="btn small ghost" data-ds-arr="down">Back</button><button class="btn small ghost" data-ds-arr="back">To back</button></div>' +
      '<div class="row" style="gap:6px;flex-wrap:wrap"><button class="btn small ghost" data-ds="centerx">Centre across</button><button class="btn small ghost" data-ds="centery">Centre down</button><button class="btn small ghost" data-ds="dup">Duplicate</button><button class="btn small ghost" data-ds="del">Delete</button></div>';
    if (can('templates')) h += '<div class="ds-two"><label>Blank name for templates<input data-ds-prop="field" maxlength="30" value="' + esc(L.field || '') + '" placeholder="e.g. headline, price, photo"></label>' +
      '<label>&nbsp;<button type="button" class="btn small ' + (L.lock ? '' : 'ghost') + '" data-ds-toggle="lock">' + (L.lock ? 'Locked' : 'Lock it') + '</button></label></div>';
    return h + '</div>';
  }
  function layerName(L) {
    if (L.field) return 'Blank: ' + L.field;
    if (L.type === 'text') return '“' + String(L.text || '').slice(0, 24) + (String(L.text || '').length > 24 ? '…' : '') + '”';
    return { image: 'Photo', rect: 'Box', ellipse: 'Circle' }[L.type] || 'Layer';
  }
  function blanksPanel() {
    var h = '<div class="ds-panel"><strong>Fill the blanks</strong>';
    S.ed.doc.pages.forEach(function (p, pi) {
      p.layers.forEach(function (L) {
        if (!L.field) return;
        if (L.type === 'text') h += '<label>' + esc(L.field) + (S.ed.doc.pages.length > 1 ? ' (slide ' + (pi + 1) + ')' : '') + '<textarea rows="2" data-ds-blank="' + esc(L.id) + '" data-page="' + pi + '">' + esc(L.text) + '</textarea></label>';
        else if (L.type === 'image') h += '<div class="row between"><span>' + esc(L.field) + '</span><button class="btn small" data-ds-blankimg="' + esc(L.id) + '" data-page="' + pi + '">' + (L.src ? 'Replace photo' : 'Choose a photo') + '</button></div>';
      });
    });
    return h + '</div>';
  }
  function brandPanel() {
    var ks = (S.ctx.kits || []).filter(function (k) { return k.active || k.id === S.ed.d.brand_kit_id; }), kit = ks.find(function (k) { return k.id === S.ed.d.brand_kit_id; });
    var h = '<div class="ds-panel"><strong>Brand</strong><label>Brand kit<select data-ds-kitpick><option value="">None</option>' + ks.map(function (k) { return '<option value="' + k.id + '"' + (kit && kit.id === k.id ? ' selected' : '') + '>' + esc(k.name) + '</option>'; }).join('') + '</select></label>';
    if (!kit) return h + '<p class="muted" style="margin:0;font-size:13px">' + (ks.length ? 'Choose a brand kit to use its colours, fonts, logos and contact line.' : 'No brand kits yet. ' + (can('templates') ? 'Make one in Brand kits.' : 'A template manager makes them.')) + '</p></div>';
    return h + '<div class="ds-sw">' + (kit.colors || []).map(function (c) { return '<button type="button" style="background:' + esc(c) + '" tabindex="-1" aria-hidden="true"></button>'; }).join('') + '</div>' +
      '<div id="ds-brand-logos" class="row" style="gap:6px"></div>' +
      (kit.contact ? '<button class="btn small ghost" data-ds-add="contact">Add the contact line</button>' : '') +
      '<button class="btn small ghost" data-ds="applyfonts">Use the kit\'s fonts on every text layer</button></div>';
  }
  function paintBrandLogos() {
    var box = $('ds-brand-logos'), kit = (S.ctx.kits || []).find(function (k) { return k.id === S.ed.d.brand_kit_id; });
    if (!box || !kit) return;
    var ls = kit.logos || [];
    signed(ls).then(function () {
      box.innerHTML = ls.length ? ls.map(function (p) { return '<button type="button" class="btn small ghost" data-ds-logo="' + esc(p) + '" style="padding:4px 8px"><img src="' + esc(url(p)) + '" alt="Logo" style="height:36px;max-width:90px;object-fit:contain"></button>'; }).join('') : '<span class="muted" style="font-size:13px">This kit has no logos yet.</span>';
    });
  }
  function bgPanel() {
    var bg = page().bg || { type: 'color', color: '#FFFFFF' };
    return '<div class="ds-panel"><strong>Background</strong><div class="seg" role="group" aria-label="Background">' + [['color', 'One colour'], ['gradient', 'Two colours'], ['none', 'See-through']].map(function (t) { return '<button type="button" data-ds-bgtype="' + t[0] + '" aria-pressed="' + (bg.type === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>' +
      (bg.type === 'none' ? '<p class="muted" style="margin:0;font-size:13px">Export as PNG to keep it see-through.</p>' :
        '<div class="ds-two"><label>Colour<input type="color" data-ds-bg="color" value="' + esc(bg.color || '#FFFFFF') + '"></label>' + (bg.type === 'gradient' ? '<label>Second colour<input type="color" data-ds-bg="color2" value="' + esc(bg.color2 || '#000000') + '"></label>' : '<span></span>') + '</div>' +
        (bg.type === 'gradient' ? '<label>Direction (°)<input type="number" min="0" max="359" data-ds-bg="angle" value="' + (bg.angle == null ? 160 : bg.angle) + '"></label>' : '') + swatches('bg')) + '</div>';
  }
  function aiPanel() {
    var e = S.ctx.engines || {}, cap = (S.ctx.settings || {}).image_daily_cap, a = S.ed.ai || {};
    var h = '<div class="ds-panel"><strong>Words with AI</strong>' + (e.text ? '' : '<p class="muted" style="margin:0">No AI is connected yet. ' + (S.ctx.owner ? 'Add a free Gemini key in Creative Hub → AI &amp; Integrations.' : 'Ask the owner to add one.') + '</p>') +
      '<div class="ds-two"><label>Write<select id="ds-ai-goal">' + [['headline', 'Headlines'], ['caption', 'Captions'], ['hashtags', 'Hashtags']].map(function (g) { return '<option value="' + g[0] + '"' + (a.goal === g[0] ? ' selected' : '') + '>' + g[1] + '</option>'; }).join('') + '</select></label>' +
      '<label>For<select id="ds-ai-plat">' + ['Instagram', 'Facebook', 'TikTok', 'WhatsApp', 'LinkedIn', 'X', 'YouTube', 'A flyer'].map(function (p) { return '<option' + (a.platform === p ? ' selected' : '') + '>' + p + '</option>'; }).join('') + '</select></label></div>' +
      '<label>What is the post about? Give the real facts (product, price, offer, how to order)<textarea id="ds-ai-about" rows="3" maxlength="2000">' + esc(a.about || '') + '</textarea></label>' +
      '<label>Tone<select id="ds-ai-tone">' + ['friendly and confident', 'warm and caring', 'bold and exciting', 'calm and professional', 'playful'].map(function (t) { return '<option' + (a.tone === t ? ' selected' : '') + '>' + t + '</option>'; }).join('') + '</select></label>' +
      '<button class="btn" data-ds="aicopy"' + (e.text ? '' : ' disabled') + '>Write 3 options</button><div class="ds-opts" id="ds-ai-out">' + aiOptions() + '</div></div>';
    h += '<div class="ds-panel"><strong>Background picture with AI</strong>' + (e.images ? '<p class="muted" style="margin:0;font-size:13px">Free: ' + Math.max(0, (cap || 0) - (e.images_today || 0)) + ' of ' + (cap || 0) + ' left today for the team. The picture is placed behind everything; add your real product photo on top.</p>' :
      '<p class="muted" style="margin:0">Not connected yet. ' + (S.ctx.owner ? 'Connect Cloudflare Workers AI (free) in Design Studio → AI settings.' : 'Ask the owner to connect it.') + '</p>') +
      '<label>Describe the scene<textarea id="ds-ai-prompt" rows="2" maxlength="600" placeholder="e.g. soft gold light on a clean marble table, calm spa mood, no people, no text">' + esc(a.prompt || '') + '</textarea></label>' +
      '<div class="row" style="gap:6px;flex-wrap:wrap">' + ['studio light, plain backdrop', 'outdoor, Accra street, golden hour', 'wooden market stall', 'luxury dark background with gold', 'fresh green nature', 'clean modern kitchen'].map(function (s) { return '<button type="button" class="btn small ghost" data-ds-aistyle="' + esc(s) + '">' + esc(s) + '</button>'; }).join('') + '</div>' +
      '<button class="btn" data-ds="aiimage"' + (e.images ? '' : ' disabled') + '>Make the background</button></div>';
    h += '<div class="ds-panel"><strong>Cut out a product</strong><p class="muted" style="margin:0;font-size:13px">Tap a photo on the design, then "Cut out the product". It runs on this phone for free. The first time downloads about 20 MB, so Wi-Fi is best.</p></div>';
    return h;
  }
  function aiOptions() {
    var a = S.ed.ai || {}; if (!a.options) return '';
    return a.options.map(function (o, i) {
      var warn = C.claims(o);
      return '<div class="ds-opt">' + esc(o) + (warn.length ? '<div class="ds-warn">Check this: it ' + esc(warn.map(function (w) { return w.why + ' ("' + w.word + '")'; }).join('; ')) + '.</div>' : '') +
        '<div class="row" style="gap:6px">' + (a.goal === 'headline' ? '<button class="btn small" data-ds-aiuse="' + i + '" data-how="layer">Put it on the design</button>' : '<button class="btn small" data-ds-aiuse="' + i + '" data-how="caption">' + (a.goal === 'hashtags' ? 'Add to the caption' : 'Use as the caption') + '</button>') + '</div></div>';
    }).join('');
  }
  function layersPanel() {
    var ls = page().layers.slice().reverse();
    return '<div class="ds-panel"><strong>Layers (top first)</strong>' + (ls.length ? '<div class="ds-layers">' + ls.map(function (L) {
      return '<div class="ly' + (L.id === S.ed.sel ? ' on' : '') + '"><span role="button" tabindex="0" data-ds-sel="' + esc(L.id) + '">' + esc(layerName(L)) + (L.lock ? ' · locked' : '') + '</span>' +
        '<button class="btn small ghost" data-ds-hide="' + esc(L.id) + '">' + (L.hidden ? 'Show' : 'Hide') + '</button></div>';
    }).join('') + '</div>' : '<p class="muted" style="margin:0">Nothing on this slide yet.</p>') +
      '<div class="ds-panel" style="padding:10px"><strong>Caption for the post</strong><textarea id="ds-caption" rows="4" maxlength="5000" placeholder="The words that go with the picture when it is posted">' + esc(S.ed.doc.caption || '') + '</textarea>' + claimsBox(S.ed.doc.caption) + '</div></div>';
  }
  function claimsBox(t) { var w = C.claims(t); return w.length ? '<div class="ds-warn">Check this: it ' + esc(w.map(function (x) { return x.why + ' ("' + x.word + '")'; }).join('; ')) + '.</div>' : ''; }

  // ---------- changing layers ----------
  function add(kind) {
    var w = W(), h = H(), m = Math.min(w, h), kit = (S.ctx.kits || []).find(function (k) { return k.id === S.ed.d.brand_kit_id; }), L;
    var hf = kit ? kit.heading_font : 'Montserrat', bf = kit ? kit.body_font : 'Manrope', c1 = kit && kit.colors[1] || '#C98A5E', c0 = kit && kit.colors[0] || '#111111';
    if (kind === 'heading') L = C.newLayer('text', w, h, { text: 'Your headline', font: hf, weight: 900, size: Math.round(m * 0.09) });
    else if (kind === 'sub') L = C.newLayer('text', w, h, { text: 'A short line under the headline', font: bf, weight: 600, size: Math.round(m * 0.045), y: Math.round(h * 0.22) });
    else if (kind === 'body') L = C.newLayer('text', w, h, { text: 'More details here', font: bf, weight: 400, size: Math.round(m * 0.035), y: Math.round(h * 0.6) });
    else if (kind === 'price') L = C.newLayer('text', w, h, { text: 'GH₵ 0.00', font: hf, weight: 900, size: Math.round(m * 0.06), color: '#FFFFFF', bg: c1, pad: Math.round(m * 0.02), radius: Math.round(m * 0.03), w: Math.round(w * 0.36), x: Math.round(w * 0.06), y: Math.round(h * 0.75), field: can('templates') ? 'price' : '' });
    else if (kind === 'cta') L = C.newLayer('text', w, h, { text: 'Order on WhatsApp', font: bf, weight: 800, size: Math.round(m * 0.04), color: '#FFFFFF', bg: c0, pad: Math.round(m * 0.022), radius: Math.round(m * 0.06), w: Math.round(w * 0.56), y: Math.round(h * 0.86) });
    else if (kind === 'contact') L = C.newLayer('text', w, h, { text: kit && kit.contact || 'WhatsApp · website', font: bf, weight: 600, size: Math.round(m * 0.03), y: Math.round(h * 0.93), w: Math.round(w * 0.9) });
    else if (kind === 'frame') L = C.newLayer('image', w, h, { field: 'photo' });
    else if (kind === 'rect') L = C.newLayer('rect', w, h, { radius: 0, fill: c1 });
    else if (kind === 'round') L = C.newLayer('rect', w, h, { fill: c1 });
    else if (kind === 'ellipse') L = C.newLayer('ellipse', w, h, { fill: c1 });
    else if (kind === 'line') L = C.newLayer('rect', w, h, { fill: c0, radius: 0, h: Math.max(4, Math.round(m * 0.008)), w: Math.round(w * 0.6), y: Math.round(h / 2) });
    else if (kind === 'band') L = C.newLayer('rect', w, h, { fill: c1, radius: 0, x: 0, w: w, h: Math.round(h * 0.18), y: Math.round(h * 0.82) });
    else if (kind === 'badge') L = C.newLayer('ellipse', w, h, { fill: c1, w: Math.round(m * 0.24), h: Math.round(m * 0.24), x: Math.round(w * 0.72), y: Math.round(h * 0.05) });
    if (!L) return;
    remember(); page().layers.push(L); S.ed.sel = L.id; paintEditor();
  }
  function addImageLayer(path, img, opts) {
    var w = W(), h = H(), k = Math.min(w * 0.7 / img.width, h * 0.7 / img.height, 1e9);
    var L = C.newLayer('image', w, h, Object.assign({ src: path, fit: 'contain', w: Math.round(img.width * k), h: Math.round(img.height * k) }, opts || {}));
    if (!opts || opts.x == null) { L.x = Math.round((w - L.w) / 2); L.y = Math.round((h - L.h) / 2); }
    remember();
    if (opts && opts.bottom) page().layers.unshift(L); else page().layers.push(L);
    S.ed.sel = L.id; paintEditor();
  }
  function choosePhoto(kind) {
    return pickFile().then(function (f) {
      if (!f) return null;
      if (f.size > 25 * 1048576) throw new Error('That photo is larger than 25 MB.');
      toast('info', 'Adding the photo…');
      return shrink(f).then(function (s) { return upload(kind || 'photo', s.blob); }).then(function (path) { return loadImg(path).then(function (img) { S.imgs[path].__v = img; return { path: path, img: img }; }); });
    });
  }
  function setProp(L, k, v) {
    if (['size', 'pad', 'radius', 'sw', 'x', 'y', 'w', 'h', 'rot', 'weight'].indexOf(k) >= 0) v = Math.round(+v || 0);
    if (k === 'lh') v = Math.max(0.7, Math.min(3, +v || 1.2));
    if (k === 'opacity') { L.opacity = Math.max(0.05, 1 - (Math.max(0, Math.min(95, +v || 0)) / 100)); return; }
    if (k === 'size') v = Math.max(6, Math.min(1200, v));
    if (k === 'field') v = String(v || '').slice(0, 30);
    L[k] = v;
  }

  // ---------- saving and exporting ----------
  function render(pageIdx, maxSide, type) {
    var w = W(), h = H(), k = maxSide ? Math.min(1, maxSide / Math.max(w, h)) : 1, cv = document.createElement('canvas');
    cv.width = Math.round(w * k); cv.height = Math.round(h * k);
    var ctx = cv.getContext('2d');
    if (type === 'image/jpeg') { ctx.fillStyle = '#FFFFFF'; ctx.fillRect(0, 0, cv.width, cv.height); }
    C.drawPage(ctx, S.ed.doc.pages[pageIdx], w, h, k, imgMap(), { placeholders: false });
    return canvasBlob(cv, type || 'image/png', 0.92);
  }
  function save() {
    var e = S.ed, d = e.d, title = ($('ds-title') && $('ds-title').value || d.title).trim();
    if (!title) return Promise.reject(new Error('Give the design a name.'));
    var b = $('ds-save'); if (b) { b.disabled = true; b.textContent = 'Saving…'; }
    return preload(e.doc).then(function () { return render(0, 480, 'image/jpeg'); }).then(function (blob) { return upload('thumb', blob); }).then(function (thumb) {
      return rpc('design_save', { id_: d.id, kind_: d.kind, title_: title, category_: d.category, format_id_: d.format_id, width_: d.width, height_: d.height, doc_: e.doc,
        brand_kit_id_: d.brand_kit_id || null, project_id_: d.project_id || null, template_id_: d.template_id || null, family_id_: d.family_id || null, thumb_path_: thumb, base_version_: d.version });
    }).then(function (r) {
      d.version = r.version; d.title = title; e.dirty = false;
      return rpc('design_get', { id_: d.id }).then(function (nd) { e.d = nd; paintEditor(); toast('ok', 'Saved.'); });
    }).catch(function (err) { if (b) { b.disabled = false; b.textContent = 'Save'; } throw err; });
  }
  function download(blob, name) {
    var a = document.createElement('a'), u = URL.createObjectURL(blob); a.href = u; a.download = name; document.body.appendChild(a); a.click(); a.remove();
    setTimeout(function () { URL.revokeObjectURL(u); }, 4000);
  }
  function fileName(ext, i) { return (S.ed.d.title || 'design').replace(/[^\w\- ]+/g, '').trim().replace(/\s+/g, '-').slice(0, 60) + (i != null && S.ed.doc.pages.length > 1 ? '-' + (i + 1) : '') + '.' + ext; }
  function exportAs(kind) {
    return preload(S.ed.doc).then(function () {
      if (kind === 'pdf') {
        var f = C.format(S.ed.d.format_id), dpi = f && f.print ? 300 : 72;
        return Promise.all(S.ed.doc.pages.map(function (p, i) { return render(i, null, 'image/jpeg').then(function (b) { return b.arrayBuffer(); }).then(function (ab) { return { jpeg: new Uint8Array(ab), w: W(), h: H() }; }); }))
          .then(function (pages) { download(new Blob([C.pdf(pages, dpi)], { type: 'application/pdf' }), fileName('pdf')); });
      }
      var type = kind === 'jpg' ? 'image/jpeg' : 'image/png';
      return S.ed.doc.pages.reduce(function (pr, p, i) { return pr.then(function () { return render(i, null, type).then(function (b) { download(b, fileName(kind, i)); }); }); }, Promise.resolve());
    });
  }
  function submit() {
    var e = S.ed, warn = C.claims(C.docText(e.doc));
    var go = function () {
      return (e.dirty ? save() : Promise.resolve()).then(function () { return preload(S.ed.doc); }).then(function () {
        if (S.ed.doc.pages.length > 1) {
          return Promise.all(S.ed.doc.pages.map(function (p, i) { return render(i, null, 'image/jpeg').then(function (b) { return b.arrayBuffer(); }).then(function (ab) { return { jpeg: new Uint8Array(ab), w: W(), h: H() }; }); }))
            .then(function (pages) { return new Blob([C.pdf(pages, 72)], { type: 'application/pdf' }); });
        }
        return render(0, null, 'image/png');
      }).then(function (blob) {
        if (blob.size > 15728640) return render(0, null, 'image/jpeg');
        return blob;
      }).then(function (blob) { return upload('export', blob); })
        .then(function (path) { return rpc('design_submit', { id_: S.ed.d.id, export_path_: path }); })
        .then(function () { return rpc('design_get', { id_: S.ed.d.id }); }).then(function (nd) { S.ed.d = nd; paintEditor(); });
    };
    if (!UI) return go();
    return UI.confirm({ title: 'Send "' + e.d.title + '" for approval?', points: (warn.length ? ['Check the words first: it ' + warn.map(function (w) { return w.why + ' ("' + w.word + '")'; }).join('; ') + '.'] : []).concat(['An approver looks at it before it is used.', 'If you change it later, it goes back to draft.']),
      action: 'Send for approval', run: go, done: 'Sent for approval.' });
  }

  // ---------- More menu ----------
  function more() {
    var e = S.ed, d = e.d, items = [['png', 'Download as PNG'], ['jpg', 'Download as JPG'], ['pdf', 'Download as PDF' + (e.doc.pages.length > 1 ? ' (all slides)' : '')]];
    if (e.canEdit && d.kind === 'design') items.push(['resize', 'Resize for other sizes']);
    if (e.canEdit && d.kind === 'design' && (d.status === 'draft' || d.status === 'changes')) items.push(['submit', 'Send for approval']);
    if (d.kind === 'design' && d.status === 'approved' && can('link')) items.push(['link', 'Attach to a Social Media post']);
    if (can('templates') && d.kind === 'design') items.push(['astpl', 'Save as a template']);
    if (can('templates') && d.kind === 'template') items.push(['publish', d.published ? 'Stop sharing this template' : 'Publish this template to the team']);
    if (can('use')) items.push(['copy', 'Make a copy']);
    if ((d.versions || []).length > 1 && e.canEdit) items.push(['versions', 'Earlier versions']);
    if (e.canEdit) items.push(['bin', 'Move to the bin']);
    var p = $('ds-panel'); if (!p) return;
    S.ed.sel = null;
    p.innerHTML = '<div class="ds-panel"><div class="row between"><strong>More</strong><button class="btn small ghost" data-ds="closemore">Close</button></div>' +
      items.map(function (x) { return '<button class="btn ghost" style="justify-content:flex-start" data-ds-more="' + x[0] + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>';
    draw();
  }
  function resizeSheet() {
    var d = S.ed.d, p = $('ds-panel'), common = ['ig-square', 'ig-portrait', 'ig-story', 'fb-landscape', 'wa-status', 'yt-thumb', 'x-post', 'li-landscape', 'flyer-a5'];
    p.innerHTML = '<div class="ds-panel"><div class="row between"><strong>Resize for other sizes</strong><button class="btn small ghost" data-ds="closemore">Close</button></div>' +
      '<p class="muted" style="margin:0;font-size:13px">Each size becomes its own design, linked to this one. Check each one and touch it up before sending it for approval.</p>' +
      '<div class="ds-fmts">' + C.FORMATS.filter(function (f) { return f.id !== d.format_id; }).map(function (f) { return '<label><input type="checkbox" value="' + f.id + '"' + (common.indexOf(f.id) >= 0 ? ' checked' : '') + '> ' + esc(f.groupName + ' · ' + f.name + ' (' + f.w + '×' + f.h + ')') + '</label>'; }).join('') + '</div>' +
      '<p class="msg" role="status" id="ds-rs-msg"></p><button class="btn" data-ds="doresize">Make the sizes</button></div>';
  }
  function doResize(btn) {
    var e = S.ed, d = e.d, ids = [].slice.call(document.querySelectorAll('.ds-fmts input:checked')).map(function (i) { return i.value; });
    if (!ids.length) return Promise.reject(new Error('Tick at least one size.'));
    btn.disabled = true;
    var done = 0, msg = $('ds-rs-msg'), family = d.family_id || d.id;
    var saveFirst = e.dirty ? save() : Promise.resolve();
    return saveFirst.then(function () { return preload(e.doc); }).then(function () {
      return ids.reduce(function (pr, id) {
        return pr.then(function () {
          var f = C.format(id), doc = C.resizeDoc(e.doc, d.width, d.height, f.w, f.h);
          var cv = document.createElement('canvas'), k = Math.min(1, 480 / Math.max(f.w, f.h)); cv.width = Math.round(f.w * k); cv.height = Math.round(f.h * k);
          var ctx = cv.getContext('2d'); doc.pages[0].layers.forEach(function (L) { if (L.type === 'text') L.h = C.textHeight(ctx, L); });
          C.drawPage(ctx, doc.pages[0], f.w, f.h, k, imgMap(), { placeholders: false });
          return canvasBlob(cv, 'image/jpeg', 0.85).then(function (b) { return upload('thumb', b); }).then(function (thumb) {
            return rpc('design_save', { id_: null, kind_: 'design', title_: (d.title + ' · ' + f.name).slice(0, 120), category_: f.cat, format_id_: f.id, width_: f.w, height_: f.h, doc_: doc,
              brand_kit_id_: d.brand_kit_id || null, project_id_: d.project_id || null, template_id_: d.template_id || null, family_id_: family, thumb_path_: thumb, base_version_: null });
          }).then(function () { done++; if (msg) LZ.setMsg(msg, done + ' of ' + ids.length + ' made…', 'ok'); });
        });
      }, Promise.resolve());
    }).then(function () { toast('ok', done + ' new size' + (done === 1 ? '' : 's') + ' made. They are in Designs.'); return load(); })
      .finally(function () { btn.disabled = false; });
  }
  function linkSheet() {
    var p = $('ds-panel'), posts = S.ctx.posts || [], on = S.ed.d.posts || [];
    p.innerHTML = '<div class="ds-panel"><div class="row between"><strong>Attach to a Social Media post</strong><button class="btn small ghost" data-ds="closemore">Close</button></div>' +
      (posts.length ? posts.map(function (x) { var linked = on.indexOf(x.id) >= 0; return '<div class="row between" style="gap:8px"><span style="flex:1;min-width:0">' + esc(x.title) + '<br><small class="muted">' + esc(x.channel || '') + ' · ' + esc(x.status) + (x.scheduled_for ? ' · ' + when(x.scheduled_for) : '') + '</small></span>' +
        '<button class="btn small ' + (linked ? 'ghost' : '') + '" data-ds-link="' + x.id + '" data-on="' + (linked ? 0 : 1) + '">' + (linked ? 'Take off' : 'Attach') + '</button></div>'; }).join('') :
        '<p class="muted" style="margin:0">No open post drafts. Make one in Social Media first.</p>') + '</div>';
  }
  function versionsSheet() {
    var p = $('ds-panel'), vs = S.ed.d.versions || [];
    p.innerHTML = '<div class="ds-panel"><div class="row between"><strong>Earlier versions</strong><button class="btn small ghost" data-ds="closemore">Close</button></div>' +
      '<p class="muted" style="margin:0;font-size:13px">The last 30 saves are kept. Bringing one back puts it on the canvas; Save keeps it as the newest version.</p>' +
      vs.map(function (v) { return '<div class="row between"><span>Version ' + v.version + ' · ' + when(v.saved_at) + ' · ' + esc(v.by || '') + '</span>' + (v.version === S.ed.d.version ? '<span class="pill grey">Now</span>' : '<button class="btn small ghost" data-ds-ver="' + v.version + '">Bring back</button>') + '</div>'; }).join('') + '</div>';
  }

  // ---------- AI ----------
  function callAI(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/design-ai', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'The AI did not answer. Try again.'); return d; }); });
    });
  }
  function aiCopy(btn) {
    var a = S.ed.ai = S.ed.ai || {};
    a.goal = $('ds-ai-goal').value; a.platform = $('ds-ai-plat').value; a.about = $('ds-ai-about').value.trim(); a.tone = $('ds-ai-tone').value;
    if (a.about.length < 5) return Promise.reject(new Error('Say what the post is about first.'));
    btn.disabled = true; btn.textContent = 'Writing…';
    return callAI({ action: 'copy', goal: a.goal, about: a.about, platform: a.platform, tone: a.tone }).then(function (r) { a.options = r.options; refreshPanel(); })
      .finally(function () { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'Write 3 options'; } });
  }
  function aiImage(btn) {
    var a = S.ed.ai = S.ed.ai || {}; a.prompt = $('ds-ai-prompt').value.trim();
    if (a.prompt.length < 3) return Promise.reject(new Error('Describe the scene first.'));
    btn.disabled = true; btn.textContent = 'Making the picture…';
    return callAI({ action: 'image', prompt: a.prompt }).then(function (r) {
      S.ctx.engines.images_today = (S.ctx.settings.image_daily_cap || 0) - r.left;
      return loadImg(r.path).then(function (img) {
        S.imgs[r.path].__v = img;
        addImageLayer(r.path, img, { x: 0, y: 0, w: W(), h: H(), fit: 'cover', free: true, bottom: true });
        toast('ok', 'Background added behind everything. ' + r.left + ' left today.');
      });
    }).finally(function () { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'Make the background'; } });
  }

  // ---------- product cut-out on the phone (U²-Net small, Apache 2.0) ----------
  var ORT = null;
  function ort() {
    if (ORT) return ORT;
    ORT = new Promise(function (res, rej) {
      if (window.ort) return res(window.ort);
      var s = document.createElement('script'); s.src = 'assets/vendor/ort/ort.wasm.min.js'; s.async = true;
      s.onload = function () { res(window.ort); }; s.onerror = function () { rej(new Error('The cut-out tool could not be loaded. Check the internet connection.')); };
      document.head.appendChild(s);
    }).then(function (o) {
      o.env.wasm.wasmPaths = new URL('assets/vendor/ort/', location.href).href; o.env.wasm.numThreads = 1;
      return o.InferenceSession.create('assets/models/u2netp.onnx', { executionProviders: ['wasm'] }).then(function (s) { return { ort: o, s: s }; });
    }).catch(function (e) { ORT = null; throw e; });
    return ORT;
  }
  // The photo with its background made see-through (up to 2000 px on the long edge). Creative House uses it too.
  function removeBg(img) {
    return ort().then(function (m) {
      var n = C.CUT, small = document.createElement('canvas'); small.width = n; small.height = n;
      var sc = small.getContext('2d'); sc.drawImage(img, 0, 0, n, n);
      var input = new m.ort.Tensor('float32', C.cutInput(sc.getImageData(0, 0, n, n).data), [1, 3, n, n]);
      var feeds = {}; feeds[m.s.inputNames[0]] = input;
      return m.s.run(feeds).then(function (out) {
        var mask = C.cutMask(out[m.s.outputNames[0]].data), mc = document.createElement('canvas'); mc.width = n; mc.height = n;
        var md = mc.getContext('2d').createImageData(n, n);
        for (var i = 0; i < n * n; i++) { md.data[i * 4] = md.data[i * 4 + 1] = md.data[i * 4 + 2] = 255; md.data[i * 4 + 3] = mask[i]; }
        mc.getContext('2d').putImageData(md, 0, 0);
        var k = Math.min(1, 2000 / Math.max(img.width, img.height)), w = Math.round(img.width * k), h = Math.round(img.height * k);
        var full = document.createElement('canvas'); full.width = w; full.height = h; var fc = full.getContext('2d');
        fc.drawImage(img, 0, 0, w, h); fc.globalCompositeOperation = 'destination-in'; fc.drawImage(mc, 0, 0, w, h);
        fc.globalCompositeOperation = 'source-over';
        return full;
      });
    });
  }
  function cutout(L, btn) {
    var img = S.imgs[L.src] && S.imgs[L.src].__v;
    if (!img) return Promise.reject(new Error('Wait for the photo to load, then try again.'));
    btn.disabled = true; btn.textContent = 'Cutting out… (first time can take a minute)';
    return removeBg(img).then(function (full) {
        var w = full.width, h = full.height, fc = full.getContext('2d');
        var data = fc.getImageData(0, 0, w, h).data, alpha = new Uint8Array(w * h);
        for (var j = 0; j < w * h; j++) alpha[j] = data[j * 4 + 3];
        var box = C.alphaBox(alpha, w, h, 24);
        if (!box || box.w * box.h < w * h * 0.01) throw new Error('No product was found in this photo. Try a photo with the product in the middle and a plain background.');
        var crop = document.createElement('canvas'); crop.width = box.w; crop.height = box.h;
        crop.getContext('2d').drawImage(full, box.x, box.y, box.w, box.h, 0, 0, box.w, box.h);
        return canvasBlob(crop, 'image/png');
    }).then(function (blob) { return upload('cutout', blob); }).then(function (path) {
      return loadImg(path).then(function (ci) {
        S.imgs[path].__v = ci; remember();
        var c = C.center(L), k2 = Math.min(L.w / ci.width, L.h / ci.height);
        L.src = path; L.fit = 'contain'; L.w = Math.max(12, Math.round(ci.width * k2)); L.h = Math.max(12, Math.round(ci.height * k2)); L.x = Math.round(c.x - L.w / 2); L.y = Math.round(c.y - L.h / 2);
        paintEditor(); toast('ok', 'Cut out. Check the edges; a photo on a plain background gives the cleanest result.');
      });
    }).finally(function () { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'Cut out the product'; } });
  }

  // =====================================================================================================
  // Events
  // =====================================================================================================
  function run(p, okText) { return Promise.resolve(p).then(function () { if (okText) toast('ok', okText); }).catch(function (e) { toast('fail', e); }); }
  function inRoot(t) { return t.closest && t.closest('#design-root'); }
  document.addEventListener('click', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var b = t.closest('[data-ds],[data-ds-tab],[data-ds-rkind],[data-ds-ready],[data-ds-filter],[data-ds-open],[data-ds-use],[data-ds-restore],[data-ds-kit],[data-ds-kitrm],[data-ds-panel],[data-ds-add],[data-ds-swatch],[data-ds-set],[data-ds-toggle],[data-ds-arr],[data-ds-sel],[data-ds-hide],[data-ds-page],[data-ds-more],[data-ds-link],[data-ds-ver],[data-ds-aiuse],[data-ds-aistyle],[data-ds-logo],[data-ds-bgtype],[data-ds-blankimg]');
    if (!b) return;
    var a = b.dataset, e = S.ed, L = e && sel();
    if (a.dsTab) { S.tab = a.dsTab; S.newOpen = false; S.kitEdit = null; S.rpick = null; return paint(); }
    if (a.dsFilter) { S.filter = a.dsFilter; return paint(); }
    if (a.dsRkind) { S.rkind = a.dsRkind; return paint(); }
    if (a.dsReady) { S.rpick = a.dsReady; paint(); toTop(); return; }
    if (a.dsOpen && !t.closest('button')) return openDesign(+a.dsOpen);
    if (a.dsUse) return run(rpc('design_copy', { id_: +a.dsUse, as_: 'design', title_: 'From ' + ((S.ctx.items || []).find(function (x) { return x.id === +a.dsUse; }) || (S.ed && S.ed.d) || { title: 'template' }).title.slice(0, 100) }).then(function (id) { return load().then(function () { return openDesign(id); }); }));
    if (a.dsRestore) return run(rpc('design_bin', { id_: +a.dsRestore, binned_: false }).then(load).then(paint), 'Restored.');
    if (a.dsKit) { S.kitEdit = +a.dsKit; paint(); return paintKitLogos(); }
    if (a.dsKitrm) { S.kitDraft.logos.splice(+a.dsKitrm, 1); return paintKitLogos(); }
    if (a.dsPanel) { e.panel = a.dsPanel; e.sel = null; refreshPanel(); return draw(); }
    if (a.dsAdd) return add(a.dsAdd);
    if (a.dsSwatch && L && editable(L)) { remember(); L[a.dsSwatch] = a.c; refreshPanel(); markDirty(); return draw(); }
    if (a.dsSwatch === 'bg' && e) { remember(); page().bg = Object.assign({}, page().bg, { color: a.c, type: page().bg && page().bg.type === 'gradient' ? 'gradient' : 'color' }); refreshPanel(); markDirty(); return draw(); }
    if (a.dsSet && L && editable(L)) { remember(); L[a.dsSet] = a.v; refreshPanel(); markDirty(); return draw(); }
    if (a.dsToggle && L) {
      if (a.dsToggle === 'lock' && !can('templates')) return;
      if (!editable(L) && a.dsToggle !== 'lock') return;
      remember(); L[a.dsToggle] = !L[a.dsToggle]; refreshPanel(); markDirty(); return draw();
    }
    if (a.dsArr && L && editable(L)) {
      var ls = page().layers, i = ls.indexOf(L); remember(); ls.splice(i, 1);
      var j = a.dsArr === 'front' ? ls.length : a.dsArr === 'back' ? 0 : a.dsArr === 'up' ? Math.min(ls.length, i + 1) : Math.max(0, i - 1);
      ls.splice(j, 0, L); markDirty(); refreshPanel(); return draw();
    }
    if (a.dsSel) { e.sel = a.dsSel; refreshPanel(); return draw(); }
    if (a.dsHide) { var hl = page().layers.find(function (x) { return x.id === a.dsHide; }); if (hl && editable(hl)) { remember(); hl.hidden = !hl.hidden; refreshPanel(); markDirty(); draw(); } return; }
    if (a.dsPage) { e.page = +a.dsPage; e.sel = null; return paintEditor(); }
    if (a.dsBgtype) { remember(); page().bg = Object.assign({ color: '#FFFFFF', color2: '#000000', angle: 160 }, page().bg, { type: a.dsBgtype }); refreshPanel(); markDirty(); return draw(); }
    if (a.dsLogo) return run(loadImg(a.dsLogo).then(function (img) { S.imgs[a.dsLogo].__v = img; var k = Math.min(W(), H()) * 0.22 / Math.max(img.width, img.height); addImageLayer(a.dsLogo, img, { fit: 'contain', w: Math.round(img.width * k), h: Math.round(img.height * k), x: Math.round(W() * 0.05), y: Math.round(H() * 0.05) }); }));
    if (a.dsBlankimg) {
      var pg = e.doc.pages[+a.page], bl = pg.layers.find(function (x) { return x.id === a.dsBlankimg; });
      return run(choosePhoto('photo').then(function (r) { if (!r || !bl) return; remember(); bl.src = r.path; e.page = +a.page; paintEditor(); }));
    }
    if (a.dsMore) return moreAction(a.dsMore, b);
    if (a.dsLink) return run(rpc('design_link_post', { design_: e.d.id, post_: +a.dsLink, link_: a.on === '1' }).then(function () { return rpc('design_get', { id_: e.d.id }); }).then(function (nd) { e.d = nd; linkSheet(); }), a.on === '1' ? 'Attached to the post.' : 'Taken off the post.');
    if (a.dsVer) return run(rpc('design_version_doc', { id_: e.d.id, version_: +a.dsVer }).then(function (doc) { remember(); e.doc = doc; e.page = 0; e.sel = null; return preload(doc).then(paintEditor); }), 'Version ' + a.dsVer + ' is back on the canvas. Save to keep it.');
    if (a.dsAiuse) {
      var o = e.ai.options[+a.dsAiuse];
      if (b.dataset.how === 'layer') { add('heading'); var hl2 = sel(); if (hl2) { hl2.text = o; refreshPanel(); draw(); } return; }
      remember(); e.doc.caption = e.ai.goal === 'hashtags' && e.doc.caption ? (e.doc.caption + '\n\n' + o).slice(0, 5000) : o.slice(0, 5000); markDirty(); toast('ok', 'Caption updated. See it under Layers.'); return;
    }
    if (a.dsAistyle) { var pr = $('ds-ai-prompt'); if (pr) pr.value = (pr.value ? pr.value.replace(/[,. ]+$/, '') + ', ' : '') + a.dsAistyle; return; }
    switch (a.ds) {
      case 'retry': return open();
      case 'new': S.newOpen = true; S.newKind = 'design'; return paint();
      case 'newtpl': S.newOpen = true; S.newKind = 'template'; return paint();
      case 'cancelnew': S.newOpen = false; return paint();
      case 'newkit': S.kitEdit = 'new'; paint(); return paintKitLogos();
      case 'cancelkit': S.kitEdit = null; return paint();
      case 'kitlogo': return run(pickFile().then(function (f) { if (!f) return; return shrink(f).then(function (s) { return upload('logo', s.blob); }).then(function (p) { S.kitDraft.logos.push(p); paintKitLogos(); }); }));
      case 'cftest': return run(callAI({ action: 'test' }).then(function (r) { toast(r.status === 'ok' ? 'ok' : 'warn', r.note); return load().then(paint); }));
      case 'back':
        var leave = function () { S.view = 'home'; S.ed = null; try { history.replaceState(null, '', location.pathname); } catch (x) {} return load().then(paint); };
        if (e && e.dirty && UI) return UI.confirm({ title: 'Leave without saving?', points: ['Your changes since the last save will be lost.'], action: 'Leave', danger: true }).then(function (ok) { if (ok) leave(); });
        return leave();
      case 'save': return run(save());
      case 'undo': return undo();
      case 'redo': return redo();
      case 'more': return more();
      case 'closemore': return refreshPanel();
      case 'deselect': e.sel = null; refreshPanel(); return draw();
      case 'photo': return run(choosePhoto('photo').then(function (r) { if (r) addImageLayer(r.path, r.img); }));
      case 'replace': return run(choosePhoto('photo').then(function (r) { if (!r || !L) return; remember(); L.src = r.path; paintEditor(); }));
      case 'cutout': return run(cutout(L, b));
      case 'centerx': if (L && editable(L)) { remember(); L.x = Math.round((W() - L.w) / 2); refreshPanel(); markDirty(); draw(); } return;
      case 'centery': if (L && editable(L)) { remember(); L.y = Math.round((H() - L.h) / 2); refreshPanel(); markDirty(); draw(); } return;
      case 'dup': if (L && editable(L)) { remember(); var cp = C.clone(L); cp.id = C.uid(); cp.x += 24; cp.y += 24; cp.lock = false; page().layers.push(cp); e.sel = cp.id; paintEditor(); } return;
      case 'del': if (L && editable(L)) { remember(); page().layers.splice(page().layers.indexOf(L), 1); e.sel = null; paintEditor(); } return;
      case 'nofill': if (L && editable(L)) { remember(); L.fill = L.fill ? '' : '#C98A5E'; refreshPanel(); markDirty(); draw(); } return;
      case 'applyfonts':
        var kit = (S.ctx.kits || []).find(function (k) { return k.id === e.d.brand_kit_id; }); if (!kit) return;
        remember(); e.doc.pages.forEach(function (p) { p.layers.forEach(function (x) { if (x.type === 'text' && editable(x)) x.font = x.size >= Math.min(W(), H()) * 0.06 ? kit.heading_font : kit.body_font; }); });
        return preload(e.doc).then(paintEditor);
      case 'addpage': remember(); e.doc.pages.push({ bg: C.clone(page().bg), layers: [] }); e.page = e.doc.pages.length - 1; e.sel = null; return paintEditor();
      case 'dupage': remember(); var np = C.clone(page()); np.layers.forEach(function (x) { x.id = C.uid(); }); e.doc.pages.splice(e.page + 1, 0, np); e.page++; return paintEditor();
      case 'delpage': if (e.doc.pages.length < 2) return; remember(); e.doc.pages.splice(e.page, 1); e.page = Math.max(0, e.page - 1); e.sel = null; return paintEditor();
      case 'aicopy': return run(aiCopy(b));
      case 'aiimage': return run(aiImage(b));
      case 'doresize': return run(doResize(b));
      case 'rback': S.rpick = null; paint(); return toTop();
      case 'rmake': {
        var picked = [].slice.call(document.querySelectorAll('.ds-sizes input:checked')).map(function (i) { return i.value; });
        if (!picked.length) { LZ.setMsg($('ds-rmsg'), 'Tick at least one size.', 'err'); return; }
        b.disabled = true;
        return run(useReady(S.rpick, picked), picked.length > 1 ? picked.length + ' designs made, one for each size. This is the first; the others are in Designs.' : 'Made a copy for you. Fill in the blanks and add your photo.').then(function () { b.disabled = false; });
      }
      case 'approve': return UI && UI.confirm({ title: 'Approve "' + e.d.title + '"?', points: ['It can then be attached to a Social Media post and used.'], action: 'Approve', run: function () { return rpc('design_review', { id_: e.d.id, decision_: 'approved', note_: null }).then(function () { return rpc('design_get', { id_: e.d.id }); }).then(function (nd) { e.d = nd; paintEditor(); }); }, done: 'Approved.' });
      case 'changes': return UI && UI.ask({ title: 'Ask for changes to "' + e.d.title + '"', fields: [{ name: 'note', label: 'What should change?', type: 'textarea', required: true, min: 3 }], action: 'Send', run: function (v) { return rpc('design_review', { id_: e.d.id, decision_: 'changes', note_: v.note }).then(function () { return rpc('design_get', { id_: e.d.id }); }).then(function (nd) { e.d = nd; paintEditor(); }); }, done: 'Sent back with your note.' });
    }
  });
  function moreAction(k, b) {
    var e = S.ed, d = e.d;
    if (k === 'png' || k === 'jpg' || k === 'pdf') return run(exportAs(k));
    if (k === 'resize') return resizeSheet();
    if (k === 'submit') return submit();
    if (k === 'link') return linkSheet();
    if (k === 'versions') return versionsSheet();
    if (k === 'astpl') return run((e.dirty ? save() : Promise.resolve()).then(function () { return rpc('design_copy', { id_: d.id, as_: 'template', title_: (d.title + ' template').slice(0, 120) }); }).then(function (id) { return load().then(function () { return openDesign(id); }); }), 'Template made. Mark its blanks, then publish it.');
    if (k === 'publish') return run(rpc('design_publish', { id_: d.id, published_: !d.published }).then(function () { return rpc('design_get', { id_: d.id }); }).then(function (nd) { e.d = nd; paintEditor(); }), d.published ? 'The template is no longer shared.' : 'Published. The team can use it now.');
    if (k === 'copy') return run((e.dirty ? save() : Promise.resolve()).then(function () { return rpc('design_copy', { id_: d.id, as_: 'design', title_: ('Copy of ' + d.title).slice(0, 120) }); }).then(function (id) { return load().then(function () { return openDesign(id); }); }), 'Copy made.');
    if (k === 'bin' && UI) return UI.confirm({ title: 'Move "' + d.title + '" to the bin?', points: ['You can restore it from the Bin.', 'It is taken off any Social Media post.'], action: 'Move to bin', danger: true,
      run: function () { return rpc('design_bin', { id_: d.id, binned_: true }).then(function () { S.view = 'home'; S.ed = null; return load().then(paint); }); }, done: 'Moved to the bin.' });
  }
  document.addEventListener('input', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    if (t.id === 'ds-q') { S.q = t.value; var pos = t.selectionStart; paint(); var q = $('ds-q'); if (q) { q.focus(); try { q.setSelectionRange(pos, pos); } catch (x) {} } return; }
    if (!S.ed) return;
    var L = sel();
    if (t.dataset.dsProp && L && editable(L)) { if (!S.ed._typing) { remember(); S.ed._typing = true; } setProp(L, t.dataset.dsProp, t.value); markDirty(); redraw(); return; }
    if (t.dataset.dsBg) { if (!S.ed._typing) { remember(); S.ed._typing = true; } page().bg[t.dataset.dsBg] = t.dataset.dsBg === 'angle' ? (+t.value || 0) : t.value; markDirty(); redraw(); return; }
    if (t.dataset.dsBlank) { var bl = S.ed.doc.pages[+t.dataset.page].layers.find(function (x) { return x.id === t.dataset.dsBlank; }); if (bl) { if (!S.ed._typing) { remember(); S.ed._typing = true; } bl.text = t.value; markDirty(); if (+t.dataset.page === S.ed.page) redraw(); } return; }
    if (t.id === 'ds-caption') { if (!S.ed._typing) { remember(); S.ed._typing = true; } S.ed.doc.caption = t.value; markDirty(); return; }
    if (t.id === 'ds-title') { S.ed.dirty = true; markDirty(); }
  });
  document.addEventListener('change', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    if (S.ed) S.ed._typing = false;
    if (t.name === 'fmt' && t.form && t.form.id === 'ds-new') { var cu = $('ds-custom'); if (cu) cu.hidden = t.value !== 'custom'; return; }
    if (!S.ed) return;
    var L = sel();
    if (t.dataset.dsProp && L && editable(L)) {
      setProp(L, t.dataset.dsProp, t.value);
      if (t.dataset.dsProp === 'font' || t.dataset.dsProp === 'weight') { preload(S.ed.doc).then(draw); }
      if (['bg', 'font', 'weight'].indexOf(t.dataset.dsProp) >= 0) refreshPanel();
      draw(); return;
    }
    if (t.dataset.dsCheck && L && editable(L)) { remember(); L[t.dataset.dsCheck] = t.checked; markDirty(); return; }
    if (t.hasAttribute('data-ds-kitpick')) { remember(); S.ed.d.brand_kit_id = t.value ? +t.value : null; markDirty(); refreshPanel(); return; }
    if (t.id === 'ds-caption') { var w = t.parentNode.querySelector('.ds-warn'); var nb = claimsBox(t.value); if (w) w.outerHTML = nb || ''; else if (nb) t.insertAdjacentHTML('afterend', nb); }
  });
  document.addEventListener('submit', function (ev) {
    var f = ev.target; if (!inRoot(f)) return;
    var m = f.querySelector('.msg'), b = f.querySelector('button[type=submit]');
    var fail = function (err) { if (b) b.disabled = false; LZ.setMsg(m, friendly(err), 'err'); };
    if (f.id === 'ds-new') {
      ev.preventDefault(); b.disabled = true;
      var fmt = f.fmt.value, fo = fmt === 'custom' ? { id: 'custom', w: Math.round(+f.w.value), h: Math.round(+f.h.value), cat: 'other' } : C.format(fmt);
      if (!(fo.w >= 64 && fo.w <= 8000 && fo.h >= 64 && fo.h <= 8000)) return fail(new Error('Width and height must be between 64 and 8000 pixels.'));
      var kit = f.kit.value ? +f.kit.value : null, kd = (S.ctx.kits || []).find(function (k) { return k.id === kit; });
      var doc = C.newDoc(fo.w, fo.h, kd && kd.colors[2] ? { type: 'color', color: kd.colors[2] } : null);
      return rpc('design_save', { id_: null, kind_: S.newKind === 'template' ? 'template' : 'design', title_: f.title.value.trim(), category_: fo.cat || 'post', format_id_: fo.id, width_: fo.w, height_: fo.h, doc_: doc,
        brand_kit_id_: kit, project_id_: kd && kd.project_id || null, template_id_: null, family_id_: null, thumb_path_: null, base_version_: null })
        .then(function (r) { S.newOpen = false; return load().then(function () { return openDesign(r.id); }); }).catch(fail);
    }
    if (f.id === 'ds-kit') {
      ev.preventDefault(); b.disabled = true;
      var colors = f.colors.value.split(/[,\s]+/).map(function (c) { return c.trim(); }).filter(Boolean).map(function (c) { return c[0] === '#' ? c : '#' + c; });
      return rpc('design_kit_save', { id_: S.kitEdit === 'new' ? null : S.kitEdit, name_: f.name.value.trim(), colors_: colors, heading_font_: f.hf.value, body_font_: f.bf.value, logos_: S.kitDraft.logos, contact_: f.contact.value.trim(), project_id_: f.proj.value ? +f.proj.value : null, active_: f.active.checked })
        .then(function () { S.kitEdit = null; toast('ok', 'Brand kit saved.'); return load().then(paint); }).catch(fail);
    }
    if (f.id === 'ds-cf') {
      ev.preventDefault(); b.disabled = true;
      var key = f.key.value.trim(), acct = f.acct.value.trim();
      if (!/^[0-9a-f]{32}$/i.test(acct)) return fail(new Error('The Account ID is 32 letters and numbers. Copy it again from Cloudflare.'));
      var job = key ? sb.rpc('integration_set', { provider_: 'cloudflare_ai', key_: key, account_ref_: acct }) : sb.rpc('integration_set_ref', { provider_: 'cloudflare_ai', account_ref_: acct });
      return job.then(LZ.check).then(function () { f.key.value = ''; return callAI({ action: 'test' }).catch(function () {}); })
        .then(function () { return load().then(paint); }).catch(fail);
    }
    if (f.id === 'ds-cap') {
      ev.preventDefault(); b.disabled = true;
      return rpc('design_settings_save', { image_daily_cap_: Math.round(+f.cap.value) }).then(function () { toast('ok', 'Saved.'); return load().then(paint); }).catch(fail);
    }
  });
  document.addEventListener('keydown', function (ev) {
    if (!S.ed || S.view !== 'editor' || !$('design-root') || $('design-root').closest('[hidden]')) return;
    var tag = (ev.target.tagName || '').toLowerCase(); if (tag === 'input' || tag === 'textarea' || tag === 'select') return;
    if ((ev.ctrlKey || ev.metaKey) && ev.key === 'z') { ev.preventDefault(); return ev.shiftKey ? redo() : undo(); }
    var L = sel(); if (!L || !editable(L)) return;
    if (ev.key === 'Delete' || ev.key === 'Backspace') { ev.preventDefault(); remember(); page().layers.splice(page().layers.indexOf(L), 1); S.ed.sel = null; return paintEditor(); }
    var step = ev.shiftKey ? 10 : 1, mv = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] }[ev.key];
    if (mv) { ev.preventDefault(); remember(); L.x += mv[0]; L.y += mv[1]; markDirty(); draw(); }
  });
  window.addEventListener('resize', function () { if (S.view === 'editor' && $('ds-cv')) { setupCanvas(); draw(); } });
  window.addEventListener('beforeunload', function (ev) { if (S.ed && S.ed.dirty) { ev.preventDefault(); ev.returnValue = ''; } });

  window.LZDesign = { open: open, removeBg: removeBg, _state: S };
})();
