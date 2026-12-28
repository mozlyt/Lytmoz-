// Creative Hub (formerly AI Studio) for Lytmoz HQ: connect services (owner); website prototypes are started in Website Builder (App 22, 23 Dec 2026),
// preview them safely, revise them, approve them and hand them to a builder as a task.
// API keys are sent once to the database (stored encrypted in Vault) and never come back to the browser.
(function () {
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var UIs = LZ.ui.for('Creative Hub', 'bolt');
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var $ = function (id) { return document.getElementById(id); };
  var S = { access: null, builds: [], view: 'list', id: null, poll: null, people: null, projects: null, width: 'phone' };

  var PROVIDERS = [
    { key: 'gemini', name: 'Google Gemini', icon: 'bolt', what: 'Free to start: writes prototypes and answers Ask AI. On the free tier Google may use what you send to improve its products, so leave out private client details.', where: 'https://aistudio.google.com/api-keys', how: 'Google AI Studio → API Keys → Create API key, then copy it. No card is needed for the free tier. A new key can take a minute to start working, so press Test again if the first test fails.' },
    { key: 'anthropic', name: 'Claude (Anthropic)', icon: 'bolt', what: 'Writes prototypes from a client brief.', where: 'https://console.anthropic.com/settings/keys', how: 'Anthropic Console → API Keys → Create key. Add a few dollars of credit first.' },
    { key: 'openai', name: 'OpenAI', icon: 'bolt', what: 'A second AI that can write prototypes.', where: 'https://platform.openai.com/api-keys', how: 'OpenAI Platform → API keys → Create new secret key. Add credit under Billing first.' },
    { key: 'github', name: 'GitHub', icon: 'code', what: 'One code repository per client.', where: 'https://github.com/settings/personal-access-tokens', how: 'Fine-grained token with access to your repositories (Contents and Administration: read and write).', ref: 'GitHub account or organization name' },
    { key: 'supabase', name: 'Supabase', icon: 'net', what: 'The backend (database and sign-in) for client apps.', where: 'https://supabase.com/dashboard/account/tokens', how: 'Supabase → Account → Access Tokens → Generate new token.', ref: 'Organization ID (optional)' },
    { key: 'resend', name: 'Resend (company email)', icon: 'inbox', what: 'Free: sends and receives the company email in Email & Inbox (100 emails a day, 3,000 a month).', where: 'https://resend.com/api-keys', how: 'Resend → API Keys → Create API key with Full access, so HQ can also read received mail.', ref: 'Sending address, for example Lytmoz <hello@lytmoz.com>' },
    { key: 'cloudflare_calls', name: 'Video calls (Cloudflare Realtime)', icon: 'net', what: 'Free up to 1,000 GB a month: meetings get "Join call in HQ" and the calls run on your own Cloudflare account. HQ warns you at 700 GB and stops new calls at 900 GB, so it stays free.', where: 'https://dash.cloudflare.com/', how: 'Cloudflare → Realtime → Serverless SFU → Create application. Copy the App ID into the App ID box, and paste the App token where it says key.', ref: 'App ID' },
    { key: 'cloudflare', name: 'Cloudflare', icon: 'web', what: 'Pages hosting and client domains.', where: 'https://dash.cloudflare.com/profile/api-tokens', how: 'Cloudflare → My Profile → API Tokens → Create token with Cloudflare Pages: Edit (and DNS: Edit for domains).', ref: 'Account ID (on the right side of your Cloudflare overview page)' }
  ];
  var AI_NAME = { anthropic: 'Claude', openai: 'OpenAI', gemini: 'Gemini', template: 'Ready-made template', manual: 'Changed by hand' };
  var STATUS = { queued: ['Waiting', ''], running: ['Being made…', 'blue'], ready: ['Ready to review', 'green'], failed: ['Failed', 'red'], approved: ['Approved', 'green'] };

  function mailFn(body) { // Resend's Test goes to the mail function, which reads the key from Vault
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/mail', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function callsFn(body) { // the video calls card's Test goes to the video-call function, which checks the App ID and token with Cloudflare
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/video-call', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  // This month's estimated video call data, under the video calls card (owner only)
  function callsUsage(form) {
    if (!form || form.querySelector('.vc-use')) return;
    var box = document.createElement('div'); box.className = 'vc-use'; box.style.cssText = 'font-size:13px;display:flex;flex-direction:column;gap:6px';
    form.insertBefore(box, form.querySelector('.row:last-child'));
    sb.rpc('vc_now').then(function (r) {
      var u = r.data && r.data.usage; if (r.error || !u) { box.remove(); return; }
      var gb = Number(u.gb || 0), pct = Math.min(100, Math.round(gb / 10));
      box.innerHTML = '<p style="margin:0"><b>This month:</b> about ' + esc(gb.toFixed(gb < 10 ? 1 : 0)) + ' GB of the free 1,000 GB · ' + esc(Math.round(u.person_minutes || 0)) + ' person-minutes in ' + esc(u.calls || 0) + (u.calls === 1 ? ' call' : ' calls') + '</p>' +
        '<div style="height:6px;border-radius:6px;background:#EADFD0;overflow:hidden"><div style="height:100%;width:' + pct + '%;background:' + (u.stopped ? '#A3352A' : gb >= u.warn_gb ? '#C17A1B' : '#3E7D5A') + '"></div></div>' +
        '<p class="muted" style="margin:0">HQ warns you at ' + esc(u.warn_gb) + ' GB and stops new calls at ' + esc(u.stop_gb) + ' GB. The count is HQ\'s estimate; Cloudflare\'s own dashboard has the exact figure.</p>' +
        (u.stopped ? '<p class="msg err" style="margin:0">New calls are stopped for this month.</p><div><button type="button" class="btn small" data-vc-resume>Switch calls back on this month</button></div>' : '') +
        (u.resumed ? '<p class="muted" style="margin:0">You switched calls back on this month. Above 1,000 GB Cloudflare charges $0.05 per GB.</p>' : '');
    });
  }
  function callFn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/ai-build', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function busy(btn, on) { if (btn) btn.disabled = on; }
  function msg(el, t, kind) { if (el) LZ.setMsg(el, t, kind); }
  function dollars(c) { return c == null ? '—' : '$' + (Number(c) / 100).toFixed(2); }
  function when(t) { try { return new Date(t).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }); } catch (e) { return ''; } }
  function stuck(b) { return (b.status === 'running' || b.status === 'queued') && Date.now() - new Date(b.created_at).getTime() > 6 * 60000; }
  function canMake() { return S.access && (S.access.owner || S.access.generate); }

  // ---------- entry points ----------
  function start() {
    return sb.rpc('ai_access').then(check).then(function (a) {
      S.access = a || {};
      if (!S.access.owner && (S.access.generate || S.access.builds > 0)) staffNav();
      var m = /^#build-(\d+)$/.exec(location.hash); if (m && (S.access.owner || S.access.generate || S.access.builds > 0)) open('build:' + m[1]);
    }).catch(function () { S.access = {}; });
  }
  function staffNav() {
    if (document.querySelector('.hq-nav .studio-b')) return;
    var anchor = document.querySelector('.hq-nav .nav-i[data-tab="ws"][data-ws-tab="work"]'); if (!anchor) return;
    anchor.insertAdjacentHTML('afterend', '<button type="button" class="nav-i studio-b" role="tab" aria-selected="false">' + ICN('sites') + '<span>Prototypes</span></button>');
    document.querySelector('.hq-nav .studio-b').addEventListener('click', function () { open(); });
    if (window.LZWsRefresh) window.LZWsRefresh();
  }
  function showPanel() {
    document.querySelectorAll('[data-panel]').forEach(function (p) { p.hidden = p.dataset.panel !== 'studio'; });
    document.querySelectorAll('[data-tab],.studio-b').forEach(function (x) { x.setAttribute('aria-selected', x.classList.contains('studio-b') || x.dataset.tab === 'studio' ? 'true' : 'false'); });
  }
  function open(sub) {
    showPanel();
    if (sub && sub.indexOf('build:') === 0) { S.view = 'build'; S.id = +sub.slice(6); } else { S.view = 'list'; S.id = null; }
    (S.access ? Promise.resolve() : start()).then(load);
  }

  // ---------- data ----------
  function load() {
    var view = $('studio-view'); if (!view) return;
    if (!S.builds.length) view.innerHTML = '<p class="muted">Loading…</p>';
    return sb.from('ai_builds').select('id, title, status, provider, model, created_at, updated_at, cost_cents, input_tokens, output_tokens, work_item_id, parent_id, revision_note, error, project_id, client_id, approved_at, created_by, client_response, share_enabled, deposit_invoice_id')
      .order('id', { ascending: false }).limit(150).then(check).then(function (rows) {
        S.builds = rows || []; paint(); schedulePoll();
      }).catch(function (err) { view.innerHTML = '<p class="msg err">' + esc(err.message) + '</p>'; });
  }
  function schedulePoll() {
    clearTimeout(S.poll);
    if (S.builds.some(function (b) { return (b.status === 'running' || b.status === 'queued') && !stuck(b); }) && !$('studio-view').closest('[data-panel]').hidden)
      S.poll = setTimeout(function () { load(); }, 5000);
  }
  function lookups() {
    var jobs = [];
    if (S.projects === null) jobs.push(sb.from('projects').select('id, name').order('name').then(check).then(function (r) { S.projects = r || []; }, function () { S.projects = []; }));
    if (S.people === null) jobs.push(sb.rpc('org_people').then(check).then(function (r) { S.people = (r || []).filter(function (p) { return p.level !== 'owner'; }); }, function () { S.people = []; }));
    return Promise.all(jobs);
  }

  // ---------- list ----------
  function paint() {
    if (window.LZNav) LZNav.push();
    var view = $('studio-view'); if (!view) return;
    if (S.view === 'build') return paintBuild();
    var ready = (S.access.ai_ready || []);
    var form = !canMake() ? '' : !ready.length
      ? '<div class="card stack" style="gap:8px"><strong>Connect an AI first</strong><p class="muted" style="margin:0">' + (S.access.owner ? 'Go to General Settings → AI & Integrations and add a Gemini (free), Claude or OpenAI key.' : 'Ask the owner to connect Gemini, Claude or OpenAI.') + '</p>' + (S.access.owner ? '<button type="button" class="btn small" data-go="set:ai" style="align-self:flex-start">Open AI & Integrations</button>' : '') + '</div>'
      : '<div class="card stack" style="gap:8px"><strong>New client websites start in Website Builder</strong><p class="muted" style="margin:0">Website Builder asks the client\'s questions, plans the pages and then makes the prototype. It appears here for preview, revisions and hand-over.</p><button type="button" class="btn small" data-go="wb" style="align-self:flex-start">' + ICN('web') + 'Open Website Builder</button></div>';
    var list = S.builds.length ? '<div class="card" style="padding:6px 14px">' + S.builds.map(function (b) {
      var st = stuck(b) ? ['Stopped', 'red'] : STATUS[b.status] || [b.status, ''];
      return '<button type="button" class="item" data-ai-open="' + b.id + '" style="width:100%;text-align:left;background:none;border:0;color:inherit;cursor:pointer"><div class="main"><strong>' + esc(b.title) + (b.parent_id ? ' <span class="muted" style="font-weight:400">· revision</span>' : '') + '</strong><span>' + AI_NAME[b.provider] + ' · ' + when(b.created_at) + (S.access.owner && b.cost_cents != null ? ' · ' + dollars(b.cost_cents) : '') + (b.work_item_id ? ' · handed to a builder' : '') + (b.client_response === 'accepted' ? ' · <b style="color:#9FD3AE">client said yes</b>' : b.client_response === 'changes' ? ' · <b>client wants changes</b>' : b.share_enabled ? ' · sent to client' : '') + '</span></div><span class="pill ' + st[1] + '">' + st[0] + '</span></button>';
    }).join('') + '</div>' : '<p class="muted">No prototypes yet.</p>';
    var spend = S.access.owner && S.access.month_cents != null ? '<p class="muted" style="margin:0;font-size:13px">AI spend this month: ' + dollars(S.access.month_cents) + ' (only counted once prices are set in AI & Integrations).</p>' : '';
    view.innerHTML = form + spend + '<h3 class="set-sec" style="margin:6px 0 0">Prototypes</h3>' + list;
    if (canMake() && S.projects === null) lookups().then(function () { if (S.view === 'list' && $('ai-new') && !($('ai-new').brief && $('ai-new').brief.value)) paint(); });
  }

  // ---------- one build ----------
  function paintBuild() {
    if (window.LZNav) LZNav.push();
    var view = $('studio-view');
    view.innerHTML = '<button type="button" class="back" data-ai-back>' + ICN('back') + 'All prototypes</button><p class="muted">Loading…</p>';
    sb.from('ai_builds').select('*').eq('id', S.id).maybeSingle().then(check).then(function (b) {
      if (S.view !== 'build' || S.id !== (b && b.id)) { if (!b) view.innerHTML = '<button type="button" class="back" data-ai-back>' + ICN('back') + 'All prototypes</button><p class="msg err">This prototype is not available to you.</p>'; return; }
      S.cur = b;
      var st = stuck(b) ? ['Stopped', 'red'] : STATUS[b.status] || [b.status, ''];
      var done = b.status === 'ready' || b.status === 'approved';
      var chain = S.builds.filter(function (x) { return x.parent_id === b.id || x.id === b.parent_id; });
      var html = '<button type="button" class="back" data-ai-back>' + ICN('back') + 'All prototypes</button>' +
        '<div class="head">' + ICN('sites') + '<div><h2 class="serif" style="font-size:26px;line-height:1.1">' + esc(b.title) + '</h2><p class="muted sub" style="margin:4px 0 0;font-size:14px">' + AI_NAME[b.provider] + ' · ' + esc(b.model) + ' · ' + when(b.created_at) + '</p></div></div>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap"><span class="pill ' + st[1] + '">' + st[0] + '</span>' + (b.approved_at ? '<span class="pill green">Approved ' + when(b.approved_at) + '</span>' : '') + (S.access.owner && b.cost_cents != null ? '<span class="pill grey">' + dollars(b.cost_cents) + '</span>' : '') + (b.output_tokens ? '<span class="pill grey">' + b.output_tokens + ' tokens written</span>' : '') + '</div>';
      if (b.status === 'running' || b.status === 'queued') html += stuck(b) ? '<p class="msg err">This one stopped before finishing. Make it again.</p>' : '<p class="muted">The AI is writing the prototype. This usually takes 1 to 3 minutes; this page updates by itself.</p>';
      if (b.status === 'failed') html += '<p class="msg err">' + esc(b.error || 'It failed.') + '</p>';
      if (b.revision_note) html += '<div class="card stack" style="gap:6px"><strong>What was changed</strong><p style="margin:0;white-space:pre-wrap">' + esc(b.revision_note) + '</p></div>';
      if (done) html += '<div class="card stack" style="gap:10px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong style="flex:1">Preview</strong>' +
        '<div class="seg" role="group" aria-label="Width"><button type="button" data-ai-w="phone" aria-pressed="' + (S.width === 'phone') + '">Phone</button><button type="button" data-ai-w="desk" aria-pressed="' + (S.width === 'desk') + '">Wide</button></div>' +
        '<button type="button" class="btn small ghost" data-ai-dl>' + ICN('down') + 'Download</button><button type="button" class="btn small ghost" data-ai-tab>Open full screen</button></div>' +
        '<div style="overflow:auto;border-radius:12px;background:#fff"><iframe id="ai-frame" title="Prototype preview" sandbox="allow-scripts" referrerpolicy="no-referrer" style="display:block;border:0;width:' + (S.width === 'phone' ? '390px' : '1200px') + ';max-width:none;height:720px;background:#fff;margin:0 auto"></iframe></div>' +
        '<p class="muted" style="margin:0;font-size:12.5px">Shown in a locked box: it cannot reach your account or Lytmoz data.</p></div>';
      if (b.notes) html += '<div class="card stack" style="gap:6px"><strong>Things to confirm with the client</strong><p style="margin:0;white-space:pre-wrap">' + esc(b.notes) + '</p></div>';
      html += '<details class="card"><summary><strong>The brief</strong></summary><p style="white-space:pre-wrap;margin:10px 0 0">' + esc(b.brief) + '</p></details>';
      if (chain.length) html += '<div class="card stack" style="gap:6px"><strong>Other versions</strong>' + chain.map(function (x) { return '<button type="button" class="btn small ghost" data-ai-open="' + x.id + '" style="align-self:flex-start">' + (x.id === b.parent_id ? 'Earlier version' : 'Revision') + ' · ' + when(x.created_at) + '</button>'; }).join('') + '</div>';
      var gaps = b.status === 'ready' && canMake() ? (String(b.html || '').match(/\[confirm:[^\]]{1,160}\]/g) || []).filter(function (g, i, a) { return a.indexOf(g) === i; }).slice(0, 30) : [];
      if (gaps.length) html += '<form class="card stack" id="ai-facts" style="gap:10px"><strong>Fill in the facts</strong><p class="muted" style="margin:0;font-size:13px">Type the real details and they replace the gaps in the prototype. Leave a box empty to keep that gap for later.</p>' +
        gaps.map(function (g, i) { return '<label>' + esc(g.slice(9, -1).trim()) + '<input name="f' + i + '" data-gap="' + esc(g) + '" maxlength="1000"></label>'; }).join('') +
        '<div class="row"><button class="btn small" type="submit">Save the facts</button><p class="msg" role="status" style="margin:0"></p></div></form>';
      if (done && canMake()) html += clientCard(b);
      if (done && canMake()) html += '<form class="card stack" id="ai-rev" style="gap:10px"><strong>Ask the AI to change it</strong><textarea name="ins" required minlength="3" maxlength="4000" rows="3" placeholder="e.g. Make the colours green and gold, add a menu page, move WhatsApp to the top"></textarea><div class="row"><button class="btn small" type="submit">Make a revised version</button><p class="msg" role="status" style="margin:0"></p></div></form>';
      if (done && canMake()) html += b.work_item_id ? '<p class="muted">Handed to a builder as a task. Follow it in Staff work.</p>' :
        '<form class="card stack" id="ai-asg" style="gap:10px"><strong>Hand to a builder</strong><p class="muted" style="margin:0;font-size:13px">Creates a task in their workspace with a link to this prototype and the list of things to confirm.</p>' +
        '<label>Builder<select name="who" required><option value="">Choose…</option>' + (S.people || []).map(function (p) { return '<option value="' + p.id + '">' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
        '<label>Due date <span class="muted" style="font-weight:400">· optional</span><input type="date" name="due" min="' + new Date().toISOString().slice(0, 10) + '"></label>' +
        '<label>Extra instructions <span class="muted" style="font-weight:400">· optional</span><textarea name="ins" rows="2" maxlength="2000"></textarea></label>' +
        '<div class="row"><button class="btn small" type="submit">Create the task</button><p class="msg" role="status" style="margin:0"></p></div></form>';
      if (S.access.owner) html += '<div class="row" style="gap:8px">' + (b.status === 'ready' ? '<button type="button" class="btn small" data-ai-approve>Approve this version</button>' : '') + '<button type="button" class="btn small ghost" data-ai-del>Delete</button><p class="msg" id="ai-own-msg" role="status" style="margin:0"></p></div>';
      view.innerHTML = html;
      var fr = $('ai-frame'); if (fr) fr.srcdoc = b.html;
      if (b.deposit_invoice_id) sb.from('invoices').select('amount_cents, paid_cents, currency, status').eq('id', b.deposit_invoice_id).maybeSingle().then(check).then(function (i) { var el = $('ai-dep'); if (el && i) el.innerHTML = 'Deposit invoice: <strong>' + money(i.amount_cents, i.currency) + '</strong> · ' + (i.status === 'paid' ? '<span class="pill green">Paid</span>' : '<span class="pill">Waiting for payment</span>'); }).catch(function () {});
      if (done && canMake() && (S.people === null || S.projects === null)) lookups().then(function () { if (S.view === 'build' && S.id === b.id) paintBuild(); });
      if ((b.status === 'running' || b.status === 'queued') && !stuck(b)) { clearTimeout(S.poll); S.poll = setTimeout(function () { if (S.view === 'build' && S.id === b.id) paintBuild(); }, 5000); }
    }).catch(function (err) { view.innerHTML = '<button type="button" class="back" data-ai-back>' + ICN('back') + 'All prototypes</button><p class="msg err">' + esc(err.message) + '</p>'; });
  }


  function money(c, cur) { return (cur === 'USD' ? '$' : cur === 'NGN' ? '₦' : 'GH₵') + (Number(c) / 100).toLocaleString('en-GB', { maximumFractionDigits: 2 }); }
  function shareUrl(b) { return location.origin + '/preview.html?t=' + b.share_token; }
  function clientCard(b) {
    var live = b.share_enabled && b.share_token && new Date(b.share_expires) > new Date(), h = '<div class="card stack" style="gap:10px"><strong>Send to the client</strong>';
    if (live) {
      var url = shareUrl(b), wa = 'Hello' + (b.response_name ? ' ' + b.response_name : '') + ', here is the first look at your website from Lytmoz: ' + url + ' . Tap "I want this" if you like it, or "Change something".';
      h += '<p class="muted" style="margin:0;font-size:13.5px">Anyone with this link can see the draft until ' + when(b.share_expires) + '. Full price ' + money(b.price_cents, b.currency) + ', deposit ' + b.deposit_pct + '%: ' + money(Math.ceil(b.price_cents * b.deposit_pct / 100), b.currency) + '.</p>' +
        '<input readonly value="' + esc(url) + '" onclick="this.select()">' +
        '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-ai-copy="' + esc(url) + '">Copy link</button><a class="btn small ghost" target="_blank" rel="noopener" href="https://wa.me/?text=' + encodeURIComponent(wa) + '">Send on WhatsApp</a><button type="button" class="btn small ghost" data-ai-unshare>Switch link off</button></div>';
    } else h += '<p class="muted" style="margin:0;font-size:13.5px">Creates a private link the client can open without an account. They see the live draft, the price and the ' + b.deposit_pct + '% deposit, and can press "I want this" or "Change something".</p>';
    h += '<form id="ai-share" class="row" style="gap:10px;align-items:flex-end;flex-wrap:wrap"><label style="flex:1 1 140px">Full price<input name="price" type="number" min="1" step="0.01" required value="' + (b.price_cents ? b.price_cents / 100 : '') + '"></label>' +
      '<label style="flex:0 1 110px">Currency<select name="cur">' + ['GHS', 'USD', 'NGN'].map(function (c) { return '<option' + (b.currency === c ? ' selected' : '') + '>' + c + '</option>'; }).join('') + '</select></label>' +
      '<label style="flex:0 1 130px">Link lasts<select name="days"><option value="7">7 days</option><option value="14" selected>14 days</option><option value="30">30 days</option></select></label>' +
      '<button class="btn small" type="submit">' + (live ? 'Update' : 'Create link') + '</button></form><p class="msg" id="ai-share-msg" role="status" style="margin:0"></p></div>';
    if (b.client_response) {
      var acc = b.client_response === 'accepted', waNum = String(b.response_contact || '').replace(/[^0-9]/g, '');
      h += '<div class="card stack" style="gap:8px"><div class="row" style="gap:8px"><strong style="flex:1">The client\'s answer</strong><span class="pill ' + (acc ? 'green' : '') + '">' + (acc ? 'Said yes' : 'Wants changes') + '</span></div>' +
        '<p style="margin:0">' + esc(b.response_name) + ' · <a href="https://wa.me/' + esc(waNum) + '" target="_blank" rel="noopener">' + esc(b.response_contact) + '</a> · ' + when(b.responded_at) + '</p>' +
        (b.response_note ? '<p style="margin:0;white-space:pre-wrap">' + esc(b.response_note) + '</p>' : '') +
        (!acc && b.response_note ? '<button type="button" class="btn small ghost" data-ai-userev style="align-self:flex-start">Use this as the change for a revised version</button>' : '') +
        (b.deposit_invoice_id ? '<p id="ai-dep" style="margin:0" class="muted">Checking the deposit invoice…</p>' :
          acc && S.access.owner ? '<p class="muted" style="margin:0;font-size:13.5px">' + (b.project_id ? '' : 'This client has no Lytmoz account yet. Create their client account and project (Clients & projects), then choose it here. ') + 'The deposit invoice appears in their client portal, where they pay with Mobile Money or card.</p>' +
            '<form id="ai-dep-form" class="row" style="gap:10px;align-items:flex-end;flex-wrap:wrap"><label style="flex:1 1 200px">Client project<select name="proj" required><option value="">Choose…</option>' + (S.projects || []).map(function (p) { return '<option value="' + p.id + '"' + (p.id === b.project_id ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label><button class="btn small" type="submit">Send the deposit invoice</button></form><p class="msg" id="ai-dep-msg" role="status" style="margin:0"></p>' : '') + '</div>';
    }
    return h;
  }

  // ---------- settings (owner) ----------
  function settings(box) {
    if (!box) return;
    box.innerHTML = '<p class="muted">Loading…</p>';
    Promise.all([sb.from('integrations').select('provider, last4, account_ref, status, status_note, checked_at, updated_at').then(check), sb.from('ai_settings').select('*').eq('id', 1).single().then(check), sb.rpc('ai_access').then(check)]).then(function (r) {
      var have = {}; (r[0] || []).forEach(function (x) { have[x.provider] = x; }); var s = r[1]; S.access = r[2];
      var cards = PROVIDERS.map(function (p) {
        var h = have[p.key], pill = !h ? '<span class="pill grey">Not connected</span>' : h.status === 'ok' ? '<span class="pill green">Works · ···' + esc(h.last4) + '</span>' : h.status === 'failed' ? '<span class="pill red">Failed · ···' + esc(h.last4) + '</span>' : '<span class="pill">Saved · ···' + esc(h.last4) + ' · not tested</span>';
        return '<form class="card stack ai-int" data-p="' + p.key + '" style="gap:10px" autocomplete="off"><div class="row" style="gap:10px;align-items:center">' + ICN(p.icon) + '<strong style="flex:1">' + p.name + '</strong>' + pill + '</div>' +
          '<p class="muted" style="margin:0;font-size:13.5px">' + p.what + '</p>' +
          (h && h.status_note ? '<p class="' + (h.status === 'failed' ? 'msg err' : 'muted') + '" style="margin:0;font-size:13px">' + esc(h.status_note) + (h.checked_at ? ' (' + when(h.checked_at) + ')' : '') + '</p>' : '') +
          '<label>' + (h ? 'Replace the key' : 'Paste the key') + '<input type="password" name="key" autocomplete="new-password" spellcheck="false" placeholder="' + (h ? 'Leave empty to keep the saved key' : 'Paste it here, not in any chat') + '"></label>' +
          (p.ref ? '<label>' + p.ref + '<input name="ref" value="' + esc(h && h.account_ref || '') + '" spellcheck="false"></label>' : '') +
          '<p class="muted" style="margin:0;font-size:12.5px">' + p.how + ' <a href="' + p.where + '" target="_blank" rel="noopener">Get the key</a></p>' +
          '<div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn small" type="submit">Save</button>' + (h ? '<button type="button" class="btn small ghost" data-ai-test>Test</button><button type="button" class="btn small ghost" data-ai-rm>Remove</button>' : '') + '<p class="msg" role="status" style="margin:0"></p></div></form>';
      }).join('');
      var cents = function (v) { return v == null ? '' : String(Number(v) / 100); };
      var form = '<form class="card stack" id="ai-set" style="gap:12px"><h3 class="set-sec" style="margin:0">How the AI is used</h3>' +
        '<label>Default AI<select name="dp"><option value="gemini"' + (s.default_provider === 'gemini' ? ' selected' : '') + '>Google Gemini</option><option value="anthropic"' + (s.default_provider === 'anthropic' ? ' selected' : '') + '>Claude (Anthropic)</option><option value="openai"' + (s.default_provider === 'openai' ? ' selected' : '') + '>OpenAI</option></select></label>' +
        '<p class="muted" style="margin:0;font-size:12.5px">If the default AI has no key, HQ uses whichever AI is connected.</p>' +
        '<label>Gemini model<input name="gm" required value="' + esc(s.gemini_model || 'gemini-3.8-flash') + '" spellcheck="false"></label>' +
        '<label>Claude model<input name="am" required value="' + esc(s.anthropic_model) + '" spellcheck="false"></label>' +
        '<label>OpenAI model<input name="om" required value="' + esc(s.openai_model) + '" spellcheck="false"></label>' +
        '<p class="muted" style="margin:0;font-size:12.5px">Model names come from each provider\'s models page. Change them here when a newer model comes out.</p>' +
        '<fieldset class="cat-fs"><legend>Prices, in US dollars per million tokens (copy from each provider\'s pricing page)</legend><div class="row" style="gap:10px;flex-wrap:wrap">' +
        '<label style="flex:1 1 140px">Gemini input<input name="gin" type="number" min="0" step="0.01" placeholder="0 on the free tier" value="' + cents(s.gemini_in_cents) + '"></label><label style="flex:1 1 140px">Gemini output<input name="gout" type="number" min="0" step="0.01" placeholder="0 on the free tier" value="' + cents(s.gemini_out_cents) + '"></label>' +
        '<label style="flex:1 1 140px">Claude input<input name="ai_" type="number" min="0" step="0.01" value="' + cents(s.anthropic_in_cents) + '"></label><label style="flex:1 1 140px">Claude output<input name="ao" type="number" min="0" step="0.01" value="' + cents(s.anthropic_out_cents) + '"></label>' +
        '<label style="flex:1 1 140px">OpenAI input<input name="oi" type="number" min="0" step="0.01" value="' + cents(s.openai_in_cents) + '"></label><label style="flex:1 1 140px">OpenAI output<input name="oo" type="number" min="0" step="0.01" value="' + cents(s.openai_out_cents) + '"></label></div></fieldset>' +
        '<label>Monthly spending limit in US dollars <span class="muted" style="font-weight:400">· empty means no limit</span><input name="lim" type="number" min="0" step="1" value="' + (s.monthly_limit_cents == null ? '' : s.monthly_limit_cents / 100) + '"></label>' +
        '<label>Who can use the Ask AI assistant<select name="cf"><option value="everyone"' + (s.chat_for === 'everyone' ? ' selected' : '') + '>Everyone at Lytmoz</option><option value="permission"' + (s.chat_for === 'permission' ? ' selected' : '') + '>Only positions with the "Use the AI assistant" permission</option><option value="owner"' + (s.chat_for === 'owner' ? ' selected' : '') + '>Only me</option></select></label>' +
        '<label>Longest answer the AI may write (tokens)<input name="mx" type="number" min="2000" max="64000" step="1000" value="' + s.max_output_tokens + '"></label>' +
        '<p class="muted" style="margin:0;font-size:13px">Spent this month: ' + dollars(S.access.month_cents) + '. Each provider also lets you set a hard limit on their own billing page.</p>' +
        '<div class="row"><button class="btn" type="submit">Save</button><p class="msg" role="status" style="margin:0"></p></div></form>';
      box.innerHTML = '<p class="muted" style="margin:0;font-size:13.5px">Keys are stored encrypted in Supabase Vault. After saving, HQ shows only the last 4 characters; nobody can read a key back, not even you. Never paste a key into a chat or message.</p>' + cards + form +
        '<div class="card stack" style="gap:8px"><strong>Who can generate prototypes</strong><p class="muted" style="margin:0;font-size:13.5px">You, plus anyone whose position has the "Generate prototypes with AI" permission. Builders you hand a prototype to can see it even without that permission.</p><button type="button" class="btn small ghost" data-go="co:positions" style="align-self:flex-start">Open the Position Catalogue</button></div>';
      if (have.cloudflare_calls) callsUsage(box.querySelector('form[data-p="cloudflare_calls"]'));
    }).catch(function (err) { box.innerHTML = '<p class="msg err">' + esc(err.message) + '</p>'; });
  }

  // ---------- events ----------
  document.addEventListener('submit', function (e) {
    var f = e.target, m, b;
    if (f.id === 'ai-new') {
      e.preventDefault(); m = f.querySelector('.msg'); b = f.querySelector('button[type=submit]'); busy(b, true); msg(m, 'Starting…', 'ok');
      return void callFn({ action: 'generate', title: f.title.value.trim(), brief: f.brief.value.trim(), provider: f.provider.value, project_id: f.project.value ? +f.project.value : null })
        .then(function (d) { S.view = 'build'; S.id = d.id; return load(); })
        .catch(function (err) { busy(b, false); msg(m, err.message, 'err'); });
    }
    if (f.id === 'ai-rev') {
      e.preventDefault(); m = f.querySelector('.msg'); b = f.querySelector('button[type=submit]'); busy(b, true); msg(m, 'Starting…', 'ok');
      return void callFn({ action: 'revise', build_id: S.id, instruction: f.ins.value.trim() })
        .then(function (d) { S.view = 'build'; S.id = d.id; return load(); })
        .catch(function (err) { busy(b, false); msg(m, err.message, 'err'); });
    }
    if (f.id === 'ai-facts') {
      e.preventDefault(); m = f.querySelector('.msg'); b = f.querySelector('button[type=submit]');
      var facts = {}; Array.prototype.forEach.call(f.querySelectorAll('[data-gap]'), function (i) { if (i.value.trim()) facts[i.dataset.gap] = i.value.trim(); });
      if (!Object.keys(facts).length) return void msg(m, 'Type at least one fact.', 'err');
      busy(b, true);
      return void sb.rpc('ai_build_facts', { build_: S.id, facts_: facts }).then(check)
        .then(function () { return load(); }).catch(function (err) { busy(b, false); msg(m, err.message, 'err'); });
    }
    if (f.id === 'ai-share') {
      e.preventDefault(); b = f.querySelector('button[type=submit]'); busy(b, true);
      return void sb.rpc('ai_build_share', { build_: S.id, price_cents_: Math.round(Number(f.price.value) * 100), currency_: f.cur.value, days_: +f.days.value }).then(check)
        .then(function () { paintBuild(); }).catch(function (err) { busy(b, false); msg($('ai-share-msg'), err.message, 'err'); });
    }
    if (f.id === 'ai-dep-form') {
      e.preventDefault(); b = f.querySelector('button[type=submit]'); busy(b, true);
      return void sb.rpc('ai_build_invoice', { build_: S.id, project_: +f.proj.value }).then(check)
        .then(function () { paintBuild(); }).catch(function (err) { busy(b, false); msg($('ai-dep-msg'), err.message, 'err'); });
    }
    if (f.id === 'ai-asg') {
      e.preventDefault(); m = f.querySelector('.msg'); b = f.querySelector('button[type=submit]'); busy(b, true);
      return void sb.rpc('ai_build_assign', { build_: S.id, assignee_: f.who.value, instructions_: f.ins.value.trim() || null, due_: f.due.value || null, reviewer_: null }).then(check)
        .then(function () { return load(); }).catch(function (err) { busy(b, false); msg(m, err.message, 'err'); });
    }
    if (f.classList && f.classList.contains('ai-int')) {
      e.preventDefault(); m = f.querySelector('.msg'); b = f.querySelector('button[type=submit]'); var p = f.dataset.p, key = f.key.value.trim(), ref = f.ref ? f.ref.value.trim() : null;
      busy(b, true);
      var job = key ? sb.rpc('integration_set', { provider_: p, key_: key, account_ref_: ref }) : f.ref ? sb.rpc('integration_set_ref', { provider_: p, account_ref_: ref }) : Promise.resolve({ error: { message: 'Paste the key first.' } });
      return void job.then(check).then(function () { f.key.value = ''; return key ? callFn({ action: 'test', provider: p }).catch(function () {}) : null; })
        .then(function () { settings($('ai-settings')); }).catch(function (err) { busy(b, false); msg(m, err.message, 'err'); });
    }
    if (f.id === 'ai-set') {
      e.preventDefault(); m = f.querySelector('.msg'); b = f.querySelector('button[type=submit]'); busy(b, true);
      var c = function (v) { return v === '' ? null : Math.round(Number(v) * 100 * 10000) / 10000; };
      return void sb.from('ai_settings').update({ default_provider: f.dp.value, gemini_model: f.gm.value.trim(), gemini_in_cents: c(f.gin.value), gemini_out_cents: c(f.gout.value), anthropic_model: f.am.value.trim(), openai_model: f.om.value.trim(), anthropic_in_cents: c(f.ai_.value), anthropic_out_cents: c(f.ao.value), openai_in_cents: c(f.oi.value), openai_out_cents: c(f.oo.value), monthly_limit_cents: f.lim.value === '' ? null : Math.round(Number(f.lim.value) * 100), max_output_tokens: +f.mx.value, chat_for: f.cf.value, updated_at: new Date().toISOString() }).eq('id', 1).then(check)
        .then(function () { busy(b, false); msg(m, 'Saved.', 'ok'); }).catch(function (err) { busy(b, false); msg(m, err.message, 'err'); });
    }
  });
  document.addEventListener('click', function (e) {
    var t = e.target, x, f;
    if ((x = t.closest('[data-ai-open]'))) { S.view = 'build'; S.id = +x.dataset.aiOpen; clearTimeout(S.poll); return paintBuild(); }
    if (t.closest('[data-ai-back]')) { S.view = 'list'; S.id = null; if (/^#build-/.test(location.hash)) history.replaceState(null, '', location.pathname); return load(); }
    if ((x = t.closest('[data-ai-w]'))) { S.width = x.dataset.aiW; var fr = $('ai-frame'); if (fr) fr.style.width = S.width === 'phone' ? '390px' : '1200px'; document.querySelectorAll('[data-ai-w]').forEach(function (y) { y.setAttribute('aria-pressed', y === x ? 'true' : 'false'); }); return; }
    if (t.closest('[data-ai-dl]') && S.cur) { var a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([S.cur.html], { type: 'text/html' })); a.download = (S.cur.title || 'prototype').replace(/[^\w-]+/g, '-').toLowerCase() + '.html'; document.body.appendChild(a); a.click(); a.remove(); return; }
    if (t.closest('[data-ai-tab]') && S.cur) { var w = window.open('', '_blank'); if (w) { w.opener = null; w.document.write('<!DOCTYPE html><meta name="viewport" content="width=device-width,initial-scale=1"><title>' + esc(S.cur.title) + '</title><style>html,body,iframe{margin:0;border:0;width:100%;height:100%}</style><iframe sandbox="allow-scripts"></iframe>'); w.document.close(); w.document.querySelector('iframe').srcdoc = S.cur.html; } return; }
    if ((x = t.closest('[data-ai-copy]'))) { var done_ = function () { x.textContent = 'Copied'; setTimeout(function () { x.textContent = 'Copy link'; }, 2000); }; if (navigator.clipboard) navigator.clipboard.writeText(x.dataset.aiCopy).then(done_, function () {}); return; }
    if ((x = t.closest('[data-ai-unshare]'))) { x.disabled = true; return void sb.rpc('ai_build_unshare', { build_: S.id }).then(check).then(function () { paintBuild(); }).catch(function (err) { x.disabled = false; msg($('ai-share-msg'), err.message, 'err'); }); }
    if (t.closest('[data-ai-userev]') && S.cur && $('ai-rev')) { $('ai-rev').ins.value = S.cur.response_note || ''; $('ai-rev').scrollIntoView({ block: 'center' }); $('ai-rev').ins.focus(); return; }
    if (t.closest('[data-ai-approve]')) { x = t.closest('[data-ai-approve]'); x.disabled = true; return void sb.rpc('ai_build_approve', { build_: S.id }).then(check).then(function () { return load(); }).catch(function (err) { x.disabled = false; msg($('ai-own-msg'), err.message, 'err'); }); }
    if (t.closest('[data-ai-del]')) { var bid = S.id; return void UIs.confirm({ title: 'Delete this prototype?', danger: true, irreversible: true, points: ['Its task, if any, stays.'], action: 'Delete prototype',
      run: function () { return sb.rpc('ai_build_delete', { build_: bid }).then(check); }, done: 'Prototype deleted.', after: function () { S.view = 'list'; S.id = null; load(); } }); }
    if ((x = t.closest('[data-ai-test]'))) { f = x.closest('form'); x.disabled = true; msg(f.querySelector('.msg'), 'Testing…', 'ok'); return void (f.dataset.p === 'resend' ? mailFn({ action: 'test' }) : f.dataset.p === 'cloudflare_calls' ? callsFn({ action: 'test' }) : callFn({ action: 'test', provider: f.dataset.p })).then(function () { settings($('ai-settings')); }).catch(function (err) { x.disabled = false; msg(f.querySelector('.msg'), err.message, 'err'); }); }
    if ((x = t.closest('[data-vc-resume]'))) { var rsx = x; return void UIs.confirm({ title: 'Switch video calls back on this month?', points: ['New calls in HQ can start again until the month ends.', 'Above Cloudflare\'s free 1,000 GB, Cloudflare charges $0.05 per GB, and that only works if a card is on your Cloudflare account.', 'From next month the stop level works again by itself.'], action: 'Switch back on' }).then(function (y) { if (!y) return; rsx.disabled = true; sb.rpc('vc_resume_month', { on_: true }).then(function (r) { if (r.error) { rsx.disabled = false; return UIs.fail(r.error); } settings($('ai-settings')); }); }); }
    if ((x = t.closest('[data-ai-rm]'))) { f = x.closest('form'); var rmx = x, rmf = f; return void UIs.confirm({ title: 'Remove the ' + (f.dataset.p === 'anthropic' ? 'Claude' : f.dataset.p === 'openai' ? 'OpenAI' : f.dataset.p === 'gemini' ? 'Gemini' : f.dataset.p === 'resend' ? 'Resend' : f.dataset.p === 'cloudflare_calls' ? 'video calls' : f.dataset.p) + ' connection?', danger: true, points: ['The saved key is deleted.', 'HQ cannot use this provider until you connect it again.'], action: 'Remove connection' }).then(function (y) { if (y) studioRm(rmx, rmf); }); }
    function studioRm(x, f) { x.disabled = true; return void sb.rpc('integration_remove', { provider_: f.dataset.p }).then(check).then(function () { settings($('ai-settings')); }).catch(function (err) { x.disabled = false; msg(f.querySelector('.msg'), err.message, 'err'); }); }

  });

  window.LZStudio = { start: start, open: open, settings: settings, key: function () { return S.view === 'build' && S.id ? 'studio:' + S.id : 'studio'; } };
})();
