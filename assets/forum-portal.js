// Forum (App 25) in the client portal: clients and linked partners ask questions, share ideas and reply.
// Members see each other by first name and initial; the Lytmoz team's replies are marked.
(function () {
  if (!window.LZ || !window.LZFormat) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZFormat.esc, U = LZ.ui.for('Community', 'chat');
  var S = { data: null, topic: null, cat: '' };
  var CAT = { general: 'General', websites: 'Websites', apps: 'Apps & systems', marketing: 'Marketing', business: 'Running a business' };
  function rpc(fn, a) { return sb.rpc(fn, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function root() { return document.getElementById('fm-portal'); }
  function when(iso) { var d = new Date(iso); return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) + ' ' + d.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); }
  function load() { return rpc('fm_context', { topic_: S.topic }).then(function (d) { S.data = d; }, function (e) {
    if (S.topic) { S.topic = null; return load(); }
    S.data = null; var r = root(); if (r) r.innerHTML = '<p class="muted">' + esc(/schema cache|PGRST202/.test(e.message || '') ? 'The community opens soon.' : e.message) + '</p>'; throw e; }); }
  function post(p, first) {
    return '<article class="card fm-post' + (p.team ? ' team' : '') + '"><p class="fm-who">' + esc(p.who) + ' · ' + esc(when(p.created_at)) + (p.hidden ? ' · <b>hidden by Lytmoz: ' + esc(p.hidden_reason || '') + '</b>' : '') + '</p><div class="fm-body">' + LZFormat.format(p.body) + '</div></article>';
  }
  function paint() {
    var r = root(); if (!r || !S.data) return;
    if (S.topic && S.data.topic) {
      var t = S.data.topic;
      r.innerHTML = '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn ghost small" data-fp-back>← All topics</button>' + (t.locked || t.hidden ? '' : '<button type="button" class="btn small" data-fp-reply>Reply</button>') + '</div>' +
        '<h2 class="fm-title">' + esc(t.title) + '</h2><p class="muted" style="margin:0;font-size:13px">' + esc(CAT[t.category]) + (t.locked ? ' · closed to new replies' : '') + '</p>' +
        (t.hidden ? '<p class="msg err">Lytmoz hid this topic: ' + esc(t.hidden_reason || '') + '</p>' : '') + post(t, true) + (t.posts || []).map(function (p) { return post(p); }).join('');
      return;
    }
    var ts = (S.data.topics || []).filter(function (t) { return !S.cat || t.category === S.cat; });
    r.innerHTML = '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-fp-new>+ Ask a question</button></div>' +
      '<div class="fm-chips">' + [['', 'All']].concat(Object.keys(CAT).map(function (k) { return [k, CAT[k]]; })).map(function (c) { return '<button type="button" class="chip" data-fp-cat="' + c[0] + '" aria-pressed="' + (S.cat === c[0]) + '">' + esc(c[1]) + '</button>'; }).join('') + '</div>' +
      (ts.length ? ts.map(function (t) {
        return '<button type="button" class="card fm-topic" data-fp-open="' + t.id + '"><strong>' + (t.pinned ? '📌 ' : '') + esc(t.title) + '</strong><span class="muted">' + esc(CAT[t.category]) + ' · ' + esc(t.who) + ' · ' + t.replies + ' repl' + (t.replies === 1 ? 'y' : 'ies') + (t.team_replied && !t.team ? ' · answered by Lytmoz' : '') + (t.locked ? ' · closed' : '') + (t.hidden ? ' · hidden by Lytmoz' : '') + '</span></button>'; }).join('')
        : '<p class="muted">No topics here yet. Ask the first question.</p>') +
      '<p class="muted" style="font-size:13px;margin:0">Others see you by your first name and initial. Be kind; no adverts. The Lytmoz team may hide posts that break this, and will tell you why.</p>';
  }
  function open() { var r = root(); if (r && !S.data) r.innerHTML = '<p class="muted">Loading…</p>'; return load().then(paint, function () {}); }
  document.addEventListener('click', function (e) {
    var go = e.target.closest && e.target.closest('[data-go="community"],[data-view="community"]'); if (go) { S.topic = null; setTimeout(open, 0); return; }
    var b = e.target.closest && e.target.closest('[data-fp-open],[data-fp-back],[data-fp-new],[data-fp-reply],[data-fp-cat]'); if (!b || !b.closest('#fm-portal')) return;
    if (b.dataset.fpOpen) { S.topic = Number(b.dataset.fpOpen); load().then(paint).then(function () { window.scrollTo(0, 0); }, function () {}); }
    else if (b.dataset.fpBack !== undefined) { S.topic = null; load().then(paint, function () {}); }
    else if (b.dataset.fpCat !== undefined) { S.cat = b.dataset.fpCat; paint(); }
    else if (b.dataset.fpNew !== undefined) U.ask({ title: 'Ask a question', body: 'Other clients, partners and the Lytmoz team can answer.', fields: [{ name: 'c', label: 'Category', type: 'select', value: S.cat || 'general', options: Object.keys(CAT).map(function (k) { return [k, CAT[k]]; }) }, { name: 't', label: 'Title', required: true, min: 5, maxlength: 140 }, { name: 'b', label: 'Your question or idea', type: 'textarea', required: true, min: 2, maxlength: 5000 }],
      action: 'Post', run: function (v) { return rpc('fm_topic_add', { category_: v.c, title_: v.t, body_: v.b }).then(function (id) { S.topic = id; }); }, done: 'Posted.', after: function () { return load().then(paint, function () {}); } });
    else if (b.dataset.fpReply !== undefined) { var t = S.data.topic; U.ask({ title: 'Reply: ' + t.title, fields: [{ name: 'b', label: 'Your reply', type: 'textarea', required: true, min: 2, maxlength: 5000 }], action: 'Reply',
      run: function (v) { return rpc('fm_reply', { topic_: t.id, body_: v.b }); }, done: 'Replied.', after: function () { return load().then(paint, function () {}); } }); }
  });
  if (location.hash === '#community') setTimeout(open, 1500);
})();
