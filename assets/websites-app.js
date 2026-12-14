// App 22 · Website Builder. Creates new client websites through the shared Platform Creation Engine
// (questions -> plan -> AI prototype via the existing ai-build function -> checks -> client approval -> publish),
// and connects sites clients already own without changing them (verification tag, reachability, pages, technology).
// Reads and writes go through pf_* functions and the platform-connect function; the database decides who may do what.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Website Builder', 'web');
  var $ = function (id) { return document.getElementById(id); };
  var ST = { planning: ['Answering questions', ''], spec_ready: ['Plan ready', 'blue'], building: ['Prototype being made', 'blue'], in_review: ['Checking and review', 'amber'],
    approved: ['Approved by client', 'green'], live: ['Live', 'green'], connecting: ['Waiting for verification', 'amber'], connected: ['Connected', 'green'],
    needs_attention: ['Needs attention', 'red'], paused: ['Paused', ''], archived: ['Archived', ''] };
  var BST = { queued: ['Waiting', ''], running: ['Being made…', 'blue'], ready: ['Ready', 'green'], failed: ['Failed', 'red'], approved: ['Approved', 'green'] };
  var TECH = { wordpress: 'WordPress', shopify: 'Shopify', wix: 'Wix', squarespace: 'Squarespace', webflow: 'Webflow', custom: 'Custom-built' };
  var EV = { created: 'started it', answers: 'saved the answers', spec: 'made the plan', build_linked: 'added a prototype', checked: 'ran the checks', approved: 'recorded the client\'s approval',
    published: 'published it', unpublished: 'unpublished it', paused: 'paused it', resumed: 'resumed it', archived: 'archived it', verified: 'ownership verified',
    scanned: 'connection checked', connection_lost: 'the site could not be reached', settings: 'changed settings', note: 'added a note' };
  var W = { view: 'list', id: null, data: null, list: null, who: null, choices: null, mode: 'create', q: '', err: null, busy: false, poll: null };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Website Builder needs its database update before it can be used.' : m; }
  function pill(t, cls) { return '<span class="pill' + (cls ? ' ' + cls : '') + '">' + esc(t) + '</span>'; }
  function stPill(s) { var x = ST[s] || [s, '']; return pill(x[0], x[1]); }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function msg(t, kind) { var el = $('wb-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(id, t) { var el = $(id); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }
  function act(p) { if (W.busy) return Promise.resolve(); W.busy = true; return p.then(function (v) { W.busy = false; return v; }, function (e) { W.busy = false; throw e; }); }
  function callFn(name, body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/' + name, { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }

  // ---------- loading ----------
  function load() {
    W.err = null;
    var who = W.who ? Promise.resolve() : rpc('pf_who').then(function (x) { W.who = x; });
    var p = W.view === 'detail' ? rpc('pf_get', { pid: W.id }).then(function (x) { W.data = x; })
      : W.view === 'new' ? (W.choices ? Promise.resolve() : rpc('pf_choices').then(function (x) { W.choices = x; }))
      : rpc('pf_list', { kind_: 'website', q_: W.q || null }).then(function (x) { W.list = x; });
    return Promise.all([who, p]).catch(function (e) { W.err = friendly(e); });
  }
  function paint() { var b = $('wb-root'); if (b) b.innerHTML = render(); watch(); }
  function go() { var b = $('wb-root'); if (!b) return; if (!b.innerHTML) b.innerHTML = '<p class="muted">Loading websites…</p>'; return load().then(paint); }
  function open(sub) {
    var projectStart = !!W.prefillProjectId;
    W.view = projectStart ? 'new' : (sub && /^\d+$/.test(sub) ? 'detail' : 'list');
    W.id = W.view === 'detail' ? +sub : null;
    W.who = null;
    var b = $('wb-root'); if (b) b.innerHTML = '';
    go();
  }
  // while a prototype is being made, look again every 6 seconds (up to 4 minutes)
  function watch() {
    clearTimeout(W.poll);
    var running = W.view === 'detail' && W.data && (W.data.builds || []).some(function (b) { return b.status === 'running' || b.status === 'queued'; });
    if (running && (W.pollN = (W.pollN || 0) + 1) <= 40) W.poll = setTimeout(function () { if ($('wb-root') && W.view === 'detail') load().then(paint); }, 6000);
    else if (!running) W.pollN = 0;
  }

  // ---------- rendering ----------
  function render() {
    if (W.err) return '<p class="msg err">' + esc(W.err) + '</p><button type="button" class="btn ghost" data-wb-retry>Try again</button>';
    if (W.view === 'new') return newForm();
    if (W.view === 'detail') return detail();
    return list();
  }
  function list() {
    var can = W.who && W.who.websites, rows = W.list || [];
    var head = '<div class="row between" style="gap:8px;flex-wrap:wrap"><form id="wb-search" class="row" style="gap:8px;flex:1 1 220px"><input name="q" type="search" placeholder="Search websites or clients" value="' + esc(W.q) + '" aria-label="Search websites" style="flex:1"><button class="btn ghost small" type="submit">Search</button></form>' +
      (can ? '<div class="row" style="gap:8px"><button type="button" class="btn small" data-wb-new="create">New website</button><button type="button" class="btn small ghost" data-wb-new="connect">Connect a site</button></div>' : '') + '</div>';
    if (!rows.length) return head + '<div class="card"><p class="muted" style="margin:0">' + (W.q ? 'No websites match.' : 'No websites yet. Create a new one for a client, or connect a site they already have.') + '</p></div>';
    return head + '<p id="wb-msg" class="msg" role="status" hidden></p><div class="stack" style="gap:8px">' + rows.map(function (p) {
      var sub = (p.mode === 'connect' ? 'Connected · ' + esc((p.connected_url || '').replace(/^https:\/\//, '')) : 'Made by Lytmoz') + (p.client ? ' · ' + esc(p.client) : '') + (p.pages ? ' · ' + p.pages + ' pages' : '') + ' · ' + when(p.updated_at);
      return '<button type="button" class="card" data-wb-open="' + p.id + '" style="text-align:left;color:var(--text);font:inherit;width:100%;display:flex;flex-direction:column;gap:4px;cursor:pointer;padding:12px 14px">' +
        '<span class="row between" style="gap:8px;flex-wrap:wrap"><strong style="overflow-wrap:anywhere;min-width:0">' + esc(p.name) + '</strong>' + stPill(p.status) + '</span><small class="muted">' + sub + '</small></button>';
    }).join('') + '</div>';
  }
  function newForm() {
    var c = W.choices || { clients: [], projects: [] }, conn = W.mode === 'connect';
    var selectedProject = c.projects.filter(function (x) { return String(x.id) === String(W.prefillProjectId || ''); })[0] || null;
    return '<button type="button" class="btn ghost small" data-wb-back style="align-self:flex-start">Back</button>' +
      '<form id="wb-new" class="card stack" style="gap:10px" novalidate><h3 style="margin:0">' + (conn ? 'Connect a site the client already has' : 'Create a new website') + '</h3>' +
      '<p class="muted" style="margin:0;font-size:14px">' + (conn ? 'Their site keeps its own design, pages and code. Lytmoz only reads it to check it and list its pages, after the client proves it is theirs.' : 'You will answer questions about the business, make a plan, generate a prototype with AI, check it, get the client\'s approval and publish it to its own link.') + '</p>' +
      '<label>Name<input name="name" maxlength="120" required placeholder="' + (conn ? 'e.g. Ama Bakes main site' : 'e.g. Ama Bakes') + '"></label>' +
      (conn ? '<label>Address of the site<input name="url" inputmode="url" maxlength="300" placeholder="https://their-site.com" required></label>' : '<label>Link name (optional)<input name="slug" maxlength="40" placeholder="ama-bakes"><small class="muted">The site will open at lytmoz.com/site/?p=link-name</small></label>') +
      '<label>Client<select name="client"><option value="">No client yet</option>' + c.clients.map(function (x) { return '<option value="' + x.id + '"' + (selectedProject && selectedProject.client_id === x.id ? ' selected' : '') + '>' + esc(x.name) + '</option>'; }).join('') + '</select></label>' +
      '<label>Project (optional)<select name="project"><option value="">None</option>' + c.projects.map(function (x) { return '<option value="' + x.id + '" data-client="' + esc(x.client_id || '') + '"' + (selectedProject && String(selectedProject.id) === String(x.id) ? ' selected' : '') + '>' + esc(x.name) + '</option>'; }).join('') + '</select></label>' +
      '<p id="wb-new-msg" class="msg" role="alert" hidden></p><div><button class="btn" type="submit">' + (conn ? 'Connect' : 'Start') + '</button></div></form>';
  }
  function steps(p) {
    var order = ['planning', 'spec_ready', 'building', 'in_review', 'approved', 'live'], names = ['Questions', 'Plan', 'Prototype', 'Checks', 'Approval', 'Live'];
    var at = order.indexOf(p.status); if (at < 0) at = p.status === 'paused' ? 5 : -1;
    return '<ol class="row" style="gap:6px;flex-wrap:wrap;list-style:none;padding:0;margin:0;font-size:13px">' + names.map(function (n, i) {
      return '<li class="pill' + (i < at ? ' green' : i === at ? ' blue' : '') + '">' + (i + 1) + '. ' + n + '</li>';
    }).join('') + '</ol>';
  }
  function detail() {
    var d = W.data, p = d.platform, can = d.can_manage, live = p.status === 'live';
    var info = [['Client', p.client || '—'], ['Project', p.project || '—'], ['Started', when(p.created_at)]];
    if (p.public_url) info.push([p.mode === 'connect' ? 'Address' : 'Public link', '<a href="' + esc(p.public_url) + '" target="_blank" rel="noopener noreferrer">' + esc(p.public_url.replace(/^https:\/\//, '')) + '</a>']);
    var head = '<button type="button" class="btn ghost small" data-wb-back style="align-self:flex-start">Back</button>' +
      '<div class="card stack" style="gap:10px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0;overflow-wrap:anywhere">' + esc(p.name) + '</h3>' + stPill(p.status) + '</div>' +
      (p.mode === 'create' && p.status !== 'archived' ? steps(p) : '') +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px;font-size:14px">' + info.map(function (i) { return '<div><small class="muted">' + i[0] + '</small><div style="overflow-wrap:anywhere">' + (i[0] === 'Public link' || i[0] === 'Address' ? i[1] : esc(i[1])) + '</div></div>'; }).join('') + '</div>' +
      (can ? stateButtons(p) : '') + '</div><p id="wb-msg" class="msg" role="status" hidden></p>';
    var body = p.mode === 'connect' ? connectView(d, can) : createView(d, can, live);
    return head + body + notes(d, can);
  }
  function stateButtons(p) {
    var b = [];
    if (p.status === 'live' || p.status === 'connected' || p.status === 'needs_attention') b.push(['pause', 'Pause']);
    if (p.status === 'paused') b.push(['resume', 'Resume']);
    if (p.mode === 'create' && (p.status === 'live' || p.status === 'paused')) b.push(['unpublish', 'Unpublish']);
    if (p.status !== 'archived') b.push(['archive', 'Archive']);
    return '<div class="row" style="gap:8px;flex-wrap:wrap">' + b.map(function (x) { return '<button type="button" class="btn small ghost" data-wb-state="' + x[0] + '">' + x[1] + '</button>'; }).join('') + '</div>';
  }

  // created websites
  function createView(d, can, live) {
    var p = d.platform, a = d.answers || {}, out = '';
    var locked = live || p.status === 'archived' || !can;
    out += '<details class="card"' + (p.status === 'planning' ? ' open' : '') + '><summary><strong>1. Questions about the business</strong> <small class="muted">' + Object.keys(a).length + ' of ' + d.questions.length + ' answered</small></summary>' +
      '<form id="wb-answers" class="stack" style="gap:10px;margin-top:10px" novalidate>' + d.questions.map(function (q) { return question(q, a[q.key], locked); }).join('') +
      '<p id="wb-answers-msg" class="msg" role="alert" hidden></p>' + (locked ? '' : '<div><button class="btn small" type="submit">Save answers</button></div>') + '</form></details>';
    var s = d.spec;
    out += '<div class="card stack" style="gap:8px"><strong>2. Plan</strong>' + (s ? planView(s) : '<p class="muted" style="margin:0">No plan yet. Answer the required questions, then make the plan.</p>') +
      (locked ? '' : '<form id="wb-plan" class="stack" style="gap:8px"><label>Notes for the plan (optional)<textarea name="notes" rows="2" maxlength="2000"></textarea></label><p id="wb-plan-msg" class="msg" role="alert" hidden></p><div><button class="btn small" type="submit">' + (s ? 'Make a new plan from the answers' : 'Make the plan') + '</button></div></form>') + '</div>';
    out += '<div class="card stack" style="gap:10px"><strong>3. Prototype, checks and approval</strong>';
    if (!s) out += '<p class="muted" style="margin:0">Make the plan first.</p>';
    else {
      if (can && !locked) {
        out += W.who && W.who.generate
          ? '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-wb-generate>Generate a prototype with AI</button><small class="muted" style="align-self:center">Uses the plan as the brief. AI use is charged to Lytmoz\'s AI account.</small></div>'
          : '<p class="muted" style="margin:0;font-size:14px">Ask someone with "Generate prototypes" access to generate it.</p>';
        out += '<form id="wb-link" class="row" style="gap:8px;align-items:flex-end;flex-wrap:wrap"><label style="flex:0 1 220px">Or add a prototype you made in AI Studio (its number)<input name="build" type="number" min="1"></label><button class="btn small ghost" type="submit">Add</button><p id="wb-link-msg" class="msg" role="alert" hidden style="flex-basis:100%"></p></form>';
      }
      out += (d.builds || []).length ? d.builds.map(function (b) { return buildCard(b, p, can && !locked); }).join('') : '<p class="muted" style="margin:0">No prototype yet.</p>';
    }
    out += '</div>';
    if (can && p.status === 'approved') out += '<div class="card stack" style="gap:8px"><strong>4. Publish</strong><p class="muted" style="margin:0;font-size:14px">The approved prototype goes live at lytmoz.com/site/?p=' + esc(p.slug) + ' and appears in the client\'s Websites &amp; apps. The draft label is removed.</p><div><button type="button" class="btn" data-wb-publish>Publish</button></div></div>';
    return out;
  }
  function question(q, v, locked) {
    var req = q.required ? ' <span class="muted" style="font-weight:400">(needed)</span>' : '', dis = locked ? ' disabled' : '', help = q.help ? '<small class="muted">' + esc(q.help) + '</small>' : '';
    if (q.type === 'multi') return '<fieldset style="border:0;padding:0;margin:0"><legend style="font-size:14px">' + esc(q.label) + req + '</legend>' + help + '<div class="row" style="gap:6px 14px;flex-wrap:wrap;margin-top:4px">' +
      q.options.map(function (o) { return '<label class="row" style="gap:6px;flex-direction:row;align-items:center;font-size:14px"><input type="checkbox" name="' + q.key + '" value="' + esc(o) + '"' + (v && v.indexOf(o) >= 0 ? ' checked' : '') + dis + '>' + esc(o) + '</label>'; }).join('') + '</div></fieldset>';
    if (q.type === 'choice') return '<label><span>' + esc(q.label) + req + '</span><select name="' + q.key + '"' + dis + '><option value="">—</option>' + q.options.map(function (o) { return '<option' + (o === v ? ' selected' : '') + '>' + esc(o) + '</option>'; }).join('') + '</select>' + help + '</label>';
    if (q.type === 'long') return '<label><span>' + esc(q.label) + req + '</span><textarea name="' + q.key + '" rows="3" maxlength="4000"' + dis + '>' + esc(v || '') + '</textarea>' + help + '</label>';
    return '<label><span>' + esc(q.label) + req + '</span><input name="' + q.key + '" maxlength="300" value="' + esc(v || '') + '"' + dis + '>' + help + '</label>';
  }
  function planView(s) {
    var sp = s.spec || {};
    return '<small class="muted">Version ' + s.version + ' · ' + esc(s.by || '') + ' · ' + when(s.created_at) + '</small>' +
      '<div style="font-size:14px"><b>Pages:</b> ' + (sp.pages || []).map(function (pg) { return esc(pg.name); }).join(' · ') + '</div>' +
      (sp.features && sp.features.length ? '<div style="font-size:14px"><b>Features:</b> ' + sp.features.map(esc).join(', ') + '</div>' : '') +
      '<div style="font-size:14px"><b>Look:</b> ' + esc((sp.style && sp.style.look) || '') + (sp.style && sp.style.colours ? ' · ' + esc(sp.style.colours) : '') + '</div>' +
      '<details><summary style="font-size:14px">The brief the AI receives</summary><pre style="white-space:pre-wrap;font-size:13px;margin:6px 0 0">' + esc(s.brief) + '</pre></details>';
  }
  function buildCard(b, p, can) {
    var st = BST[b.status] || [b.status, ''], c = b.check, tags = [];
    if (b.live) tags.push(pill('Live', 'green')); else if (b.approved) tags.push(pill('Approved', 'green'));
    if (b.client_response === 'accepted') tags.push(pill('Client said yes', 'green')); else if (b.client_response === 'changes') tags.push(pill('Client wants changes', 'amber')); else if (b.share) tags.push(pill('Sent to client'));
    var h = '<div class="card stack" style="gap:8px;background:var(--bg2,transparent)"><div class="row between" style="gap:8px;flex-wrap:wrap"><span><b>#' + b.id + '</b> ' + esc(b.title) + ' <small class="muted">' + when(b.created_at) + '</small></span><span class="row" style="gap:6px;flex-wrap:wrap">' + pill(st[0], st[1]) + tags.join('') + '</span></div>';
    if (b.error) h += '<p class="msg err" style="margin:0">' + esc(b.error) + '</p>';
    if (b.response_note) h += '<div style="font-size:14px">Client: "' + esc(b.response_note) + '"</div>';
    if (c) h += '<details' + (c.failed ? ' open' : '') + '><summary style="font-size:14px">Checks: ' + (c.failed ? '<b style="color:#E9A39B">' + c.failed + ' to fix</b>' : '<b style="color:#9FD3AE">passed</b>') + (c.warned ? ' · ' + c.warned + ' to look at' : '') + ' <small class="muted">' + when(c.at) + '</small></summary><ul style="margin:6px 0 0;padding-left:0;list-style:none;font-size:14px">' +
      c.results.map(function (r) { return '<li>' + (r.level === 'ok' ? '✓' : r.level === 'warn' ? '!' : '✗') + ' ' + esc(r.check) + ' <small class="muted">' + esc(r.detail) + '</small></li>'; }).join('') + '</ul></details>';
    if (b.status === 'ready') {
      var btns = ['<button type="button" class="btn small ghost" data-wb-preview="' + b.id + '">Preview</button>'];
      if (can) {
        btns.push('<button type="button" class="btn small ghost" data-wb-check="' + b.id + '">' + (c ? 'Check again' : 'Run the checks') + '</button>');
        btns.push('<button type="button" class="btn small ghost" data-wb-studio="' + b.id + '">' + (b.share ? 'Share link' : 'Send to the client') + '</button>');
        if (W.who && W.who.generate) btns.push('<button type="button" class="btn small ghost" data-wb-revise="' + b.id + '">Ask AI for changes</button>');
        if (!b.approved && p.status !== 'live') btns.push('<button type="button" class="btn small" data-wb-approve="' + b.id + '" data-accepted="' + (b.client_response === 'accepted' ? 1 : 0) + '">' + (b.client_response === 'accepted' ? 'Use the approved one' : 'Record approval') + '</button>');
      }
      h += '<div class="row" style="gap:8px;flex-wrap:wrap">' + btns.join('') + '</div>';
    }
    return h + '</div>';
  }

  // connected sites
  function connectView(d, can) {
    var p = d.platform, t = p.tech || {}, c = d.last_connection_check, out = '';
    if (!p.verified_at && can && d.verify_token) {
      var tag = '<meta name="lytmoz-site-verification" content="' + d.verify_token + '">';
      var wa = 'Hello, to connect your website to Lytmoz please add this line inside the <head> of your home page, then tell us when it is done: ' + tag;
      out += '<div class="card stack" style="gap:8px"><strong>Prove the site belongs to the client</strong><p class="muted" style="margin:0;font-size:14px">Ask the client (or their web person) to add this line inside the &lt;head&gt; of the home page. Nothing else on their site changes. Then press "Check now".</p>' +
        '<pre style="white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px;margin:0;padding:10px;border:1px solid var(--line);border-radius:10px">' + esc(tag) + '</pre>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-wb-copy="' + esc(tag) + '">Copy</button><a class="btn small ghost" target="_blank" rel="noopener" href="https://wa.me/?text=' + encodeURIComponent(wa) + '">Send on WhatsApp</a></div></div>';
    }
    out += '<div class="card stack" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>Connection</strong>' + (can && p.status !== 'archived' && p.status !== 'paused' ? '<button type="button" class="btn small" data-wb-scan>Check now</button>' : '') + '</div>' +
      (c ? '<small class="muted">Last checked ' + when(c.at) + '</small><ul style="margin:0;padding-left:0;list-style:none;font-size:14px">' + c.results.map(function (r) { return '<li>' + (r.level === 'ok' ? '✓' : r.level === 'warn' ? '!' : '✗') + ' ' + esc(r.check) + ' <small class="muted">' + esc(r.detail) + '</small></li>'; }).join('') + '</ul>' : '<p class="muted" style="margin:0">Not checked yet.</p>') + '</div>';
    if (p.verified_at) {
      out += '<div class="card stack" style="gap:6px"><strong>What the site runs on</strong><div style="font-size:14px">' + esc(TECH[t.platform] || 'Not known yet') + (t.title ? ' · "' + esc(t.title) + '"' : '') + '</div>' +
        (t.blog ? '<div style="font-size:14px">✓ It has a blog that the Blog app can connect to.</div>' : '') +
        (t.shop ? '<div style="font-size:14px">✓ It has a ' + esc(t.shop.type === 'shopify' ? 'Shopify' : 'WooCommerce') + ' catalogue that eCommerce can bring into a Lytmoz marketplace.</div>' : '') +
        '<small class="muted">The site keeps its own design and code. Lytmoz does not change it.</small></div>';
      var pages = d.page_list || [];
      out += '<details class="card"><summary><strong>Pages</strong> <small class="muted">' + pages.length + ' found in its sitemap</small></summary>' + (pages.length ? '<ul style="margin:8px 0 0;padding-left:18px;font-size:14px">' + pages.slice(0, 200).map(function (g) {
        return '<li style="overflow-wrap:anywhere"><a href="' + esc(g.url) + '" target="_blank" rel="noopener noreferrer">' + esc(g.url.replace(/^https:\/\/[^/]+/, '') || '/') + '</a></li>';
      }).join('') + '</ul>' + (pages.length > 200 ? '<small class="muted">and ' + (pages.length - 200) + ' more</small>' : '') : '<p class="muted" style="margin:8px 0 0">No sitemap was found. The site still works; ask the client to add one for better search results.</p>') + '</details>';
    }
    return out;
  }
  function notes(d, can) {
    return '<details class="card"><summary><strong>History</strong></summary>' + (can ? '<form id="wb-note" class="row" style="gap:8px;margin-top:8px;flex-wrap:wrap"><input name="note" maxlength="2000" placeholder="Add a note" style="flex:1 1 200px" aria-label="Note"><button class="btn small ghost" type="submit">Add</button></form>' : '') +
      '<ul style="margin:8px 0 0;padding-left:18px;font-size:14px">' + (d.history || []).map(function (e) {
        return '<li>' + esc(e.who || 'Lytmoz') + ' ' + esc(EV[e.kind] || e.kind) + (e.note ? ': "' + esc(e.note) + '"' : '') + ' <small class="muted">' + when(e.at) + '</small></li>';
      }).join('') + '</ul></details>';
  }

  // ---------- actions ----------
  function preview(id) {
    var w = window.open('', '_blank'); if (!w) return msg('Allow pop-ups to preview.', 'err');
    w.opener = null;
    sb.from('ai_builds').select('title, html').eq('id', id).maybeSingle().then(function (r) {
      if (r.error || !r.data || !r.data.html) { w.close(); return msg('You cannot open this prototype.', 'err'); }
      w.document.write('<!DOCTYPE html><meta name="viewport" content="width=device-width,initial-scale=1"><title>' + esc(r.data.title) + '</title><style>html,body,iframe{margin:0;border:0;width:100%;height:100%}</style><iframe sandbox="allow-scripts"></iframe>');
      w.document.close(); w.document.querySelector('iframe').srcdoc = r.data.html;
    });
  }
  function toStudio(id) { var b = document.createElement('button'); b.dataset.go = 'studio:' + id; b.hidden = true; document.body.appendChild(b); b.click(); b.remove(); }
  function generate(instr, parent) {
    var p = W.data.platform, body = parent ? { action: 'revise', build_id: parent, instruction: instr } : { action: 'generate', title: p.name, brief: W.data.spec.brief, project_id: p.project_id || null };
    msg(parent ? 'Asking the AI for the changes…' : 'Starting the prototype. It takes a minute or two.', 'ok');
    return act(callFn('ai-build', body).then(function (r) { return rpc('pf_link_build', { pid: p.id, build_id_: r.id }); })).then(go).catch(function (er) { msg(friendly(er), 'err'); });
  }
  // a reason the database requires (3+ characters), asked in a Lytmoz dialog; resolves to the reason or null
  function reason(o) { return UI.ask({ title: o.title, danger: o.danger, points: o.points, fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: o.action }).then(function (v) { return v ? v.why : null; }); }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#wb-root')) return;
    if (t.closest('[data-wb-retry]')) return go();
    if ((x = t.closest('[data-wb-new]'))) { W.view = 'new'; W.mode = x.dataset.wbNew; return go(); }
    if ((x = t.closest('[data-wb-open]'))) { W.view = 'detail'; W.id = +x.dataset.wbOpen; W.pollN = 0; return go(); }
    if (t.closest('[data-wb-back]')) { W.view = 'list'; W.id = null; W.data = null; clearTimeout(W.poll); return go(); }
    if ((x = t.closest('[data-wb-preview]'))) return preview(+x.dataset.wbPreview);
    if ((x = t.closest('[data-wb-studio]'))) return toStudio(+x.dataset.wbStudio);
    if ((x = t.closest('[data-wb-copy]'))) { (navigator.clipboard ? navigator.clipboard.writeText(x.dataset.wbCopy) : Promise.reject()).then(function () { msg('Copied.', 'ok'); }, function () { msg('Long-press the line to copy it.', 'err'); }); return; }
    if (t.closest('[data-wb-generate]')) return void generate(null, null);
    if ((x = t.closest('[data-wb-revise]'))) { var wbR = +x.dataset.wbRevise; return void UI.ask({ title: 'Ask for a new version', body: 'AI builds a new version from this one with your changes.', fields: [{ name: 'ins', label: 'What should change?', type: 'textarea', required: true, min: 3, maxlength: 2000, placeholder: 'e.g. Make the header green and add a menu page' }], action: 'Build new version' }).then(function (v) { if (v) generate(v.ins, wbR); }); }
    if ((x = t.closest('[data-wb-check]'))) return void act(rpc('pf_check_build', { pid: W.id, build_id_: +x.dataset.wbCheck })).then(go).catch(function (er) { msg(friendly(er), 'err'); });
    if ((x = t.closest('[data-wb-approve]'))) {
      var wbB = +x.dataset.wbApprove, wbP = W.id, wbAp = function (how) { return act(rpc('pf_approve', { pid: wbP, build_id_: wbB, how_: how })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); };
      if (x.dataset.accepted === '1') return void wbAp(null);
      return void UI.ask({ title: 'Record the client\'s approval', body: 'The client has not approved it in their portal, so say how they approved it.', fields: [{ name: 'how', label: 'How did the client approve it?', maxlength: 300, placeholder: 'e.g. Approved on WhatsApp on 12 Dec' }], action: 'Record approval' }).then(function (v) { if (v) wbAp(v.how); });
    }
    if (t.closest('[data-wb-publish]')) { var wbPub = W.id; return void UI.confirm({ title: 'Publish this website?', points: ['It goes live at its public link.', 'You can pause or unpublish it later.'], action: 'Publish' }).then(function (y) { if (y) wbPublish(wbPub); }); }
    function wbPublish(pid) { return void act(rpc('pf_publish', { pid: pid })).then(function (url) { return go().then(function () { msg('Published at ' + url, 'ok'); }); }).catch(function (er) { msg(friendly(er), 'err'); }); }
    if ((x = t.closest('[data-wb-state]'))) {
      var a = x.dataset.wbState, wbS = W.id, WS = { pause: ['Pause this website?', ['It is offline until you resume it.'], 'Pause', true],
        resume: ['Resume this website?', ['It is live again at its public link.'], 'Resume', false], unpublish: ['Unpublish this website?', ['Its public link stops working.', 'You can publish it again later.'], 'Unpublish', true],
        archive: ['Archive this website?', ['It leaves the active list.', 'Its history is kept.'], 'Archive', true] }[a];
      return void reason({ title: WS[0], points: WS[1], action: WS[2], danger: WS[3] }).then(function (why) { if (why) act(rpc('pf_set_state', { pid: wbS, action_: a, why_: why })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); });
    }
    if (t.closest('[data-wb-scan]')) { msg('Checking the site…', 'ok'); return void act(callFn('platform-connect', { action: 'check', platform_id: W.id })).then(function (r) { return go().then(function () { msg(r.status === 'connected' ? 'Connected. ' + r.pages + ' pages found.' : r.failed ? 'The check found ' + r.failed + ' problem(s). See below.' : 'Checked.', r.failed ? 'err' : 'ok'); }); }).catch(function (er) { msg(friendly(er), 'err'); }); }
  });
  document.addEventListener('change', function (e) {
    var f = e.target.form; if (!f || f.id !== 'wb-new' || e.target.name !== 'project') return;
    var o = e.target.selectedOptions[0]; if (o && o.dataset.client) f.client.value = o.dataset.client;
  });
  document.addEventListener('input', function (e) { var f = e.target.form; if (!f || !/^wb-/.test(f.id)) return; var m = f.querySelector('.msg'); if (m) m.hidden = true; });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!/^wb-(search|new|answers|plan|link|note)$/.test(f.id)) return;
    e.preventDefault();
    if (f.id === 'wb-search') { W.q = f.q.value.trim(); return go(); }
    if (f.id === 'wb-new') {
      var conn = W.mode === 'connect', body = { kind: 'website', mode: W.mode, name: f.name.value.trim(), client_id: f.client.value || null, project_id: f.project.value || null };
      if (body.name.length < 2) return formErr('wb-new-msg', 'Give it a name.');
      if (conn) { body.url = f.url.value.trim(); if (!body.url) return formErr('wb-new-msg', 'Give the address of the site.'); } else if (f.slug.value.trim()) body.slug = f.slug.value.trim().toLowerCase();
      return void act(rpc('pf_create', { f: body })).then(function (id) { W.prefillProjectId = null; W.view = 'detail'; W.id = id; return go(); }).catch(function (er) { formErr('wb-new-msg', friendly(er)); });
    }
    if (f.id === 'wb-answers') {
      var a = {}; W.data.questions.forEach(function (q) {
        if (q.type === 'multi') a[q.key] = [].map.call(f.querySelectorAll('input[name="' + q.key + '"]:checked'), function (i) { return i.value; });
        else a[q.key] = (f[q.key].value || '').trim();
      });
      return void act(rpc('pf_answers_save', { pid: W.id, a: a })).then(function () { return go().then(function () { msg('Answers saved.', 'ok'); }); }).catch(function (er) { formErr('wb-answers-msg', friendly(er)); });
    }
    if (f.id === 'wb-plan') return void act(rpc('pf_spec_build', { pid: W.id, notes_: f.notes.value.trim() || null })).then(go).catch(function (er) { formErr('wb-plan-msg', friendly(er)); });
    if (f.id === 'wb-link') { if (!(+f.build.value > 0)) return formErr('wb-link-msg', 'Give the prototype number.'); return void act(rpc('pf_link_build', { pid: W.id, build_id_: +f.build.value })).then(go).catch(function (er) { formErr('wb-link-msg', friendly(er)); }); }
    if (f.id === 'wb-note') { if (f.note.value.trim().length < 2) return; return void act(rpc('pf_note', { pid: W.id, note_: f.note.value.trim() })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); }
  });
  // staff: the Websites entry shows only for people who can see Website Builder
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.wb-staff'); if (!b) return;
    rpc('pf_who').then(function (w) { b.hidden = !(w && w.view); }, function () { b.hidden = true; });
  }
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="wb"]') && !document.body.classList.contains('owner-mode')) open(null); });
  window.LZWebsites = {
    open: open,
    staffEntry: staffEntry,
    openForProject: function (projectId) {
      if (!(Number(projectId) > 0)) return Promise.reject(new Error('Open a saved project first.'));
      return rpc('pf_who').then(function (who) {
        if (!who || !who.websites) throw new Error('You need Website Builder access to start a website or app build. Ask your manager to grant it.');
        W.prefillProjectId = Number(projectId);
        W.mode = 'create';
        var nav = document.querySelector('.hq-nav .nav-i[data-tab="wb"]');
        if (!nav) throw new Error('Website Builder is not available in this workspace.');
        nav.click();
      });
    }
  };
})();
