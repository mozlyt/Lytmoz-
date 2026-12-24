// App 24 Blog and App 25 Forum in HQ.
// Blog: write posts, publish them to lytmoz.com/blog, hide them, add a cover picture. Forum: the Lytmoz team answers
// clients and partners, and pins, locks or hides topics and replies (hiding needs a reason). Clients use the forum in the
// portal (assets/forum-portal.js).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, F = function () { return LZ.frame; };
  var UB = LZ.ui.for('Blog', 'edit'), UF = LZ.ui.for('Forum', 'chat');
  var B = { data: null, error: null, tab: null }, M = { data: null, error: null, tab: null, topic: null };
  var IMG = /^image\/(jpeg|png|webp)$/, MAXIMG = 5242880;
  var CAT = { general: 'General', websites: 'Websites', apps: 'Apps & systems', marketing: 'Marketing', business: 'Running a business' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'This app needs its database update before it can be used.'; return m; }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function row(a) { return '<div class="row" style="gap:6px;flex-wrap:wrap">' + a.join('') + '</div>'; }
  function coverUrl(p) { return p ? LZ.cfg.supabaseUrl + '/storage/v1/object/public/blog-images/' + p.split('/').map(encodeURIComponent).join('/') : ''; }

  // ======================================================================= Blog
  function broot() { return document.getElementById('bg-root'); }
  function bload() { return rpc('bg_context').then(function (d) { B.data = d; B.error = null; }, function (e) { B.error = friendly(e); }); }
  function bpaint() { var r = broot(); if (r) r.innerHTML = brender(); }
  function bopen(sub) { if (sub && /^[a-z]+$/.test(sub)) B.tab = sub; var r = broot(); if (r && !B.data) r.innerHTML = '<p class="muted">Loading posts…</p>'; bload().then(bpaint); }
  function brefresh() { return bload().then(bpaint); }
  function post(id) { return (B.data.posts || []).find(function (p) { return String(p.id) === String(id); }); }
  var ST = { published: 'Published', draft: 'Draft', hidden: 'Hidden' };
  function prow(p) {
    var a = [btn('data-bg-act="edit" data-id="' + p.id + '"', 'Edit', p.status === 'draft')];
    if (p.status !== 'published') a.push(btn('data-bg-act="publish" data-id="' + p.id + '"', 'Publish', p.status !== 'draft'));
    if (p.status === 'published') { a.push('<a class="btn small ghost" href="/blog/?p=' + encodeURIComponent(p.slug) + '" target="_blank" rel="noopener">View on site</a>'); a.push(btn('data-bg-act="draft" data-id="' + p.id + '"', 'Back to draft')); }
    if (p.status !== 'hidden') a.push(btn('data-bg-act="hide" data-id="' + p.id + '"', 'Hide'));
    a.push(btn('data-bg-act="cover" data-id="' + p.id + '"', p.cover_path ? 'Change cover' : 'Add cover'));
    if (p.cover_path) a.push(btn('data-bg-act="nocover" data-id="' + p.id + '"', 'Remove cover'));
    return { title: p.title, meta: [ST[p.status], p.status === 'published' ? F().when(p.published_at) : 'changed ' + F().when(p.updated_at), p.words + ' words', 'by ' + p.byline].join(' · '),
      detail: '/blog/?p=' + p.slug + (p.summary ? ' · ' + p.summary : ''), actions: row(a) };
  }
  function brender() {
    if (B.error) return '<p class="msg err">' + esc(B.error) + '</p><button class="btn ghost" data-bg-retry>Try again</button>';
    if (!B.data) return '<p class="muted">Loading…</p>';
    var fr = F(), ps = B.data.posts || [], by = function (s) { return ps.filter(function (p) { return p.status === s; }); };
    var tabs = [['published', 'Published', by('published').length], ['draft', 'Drafts', by('draft').length], ['hidden', 'Hidden', by('hidden').length], ['history', 'History']];
    if (!tabs.some(function (t) { return t[0] === B.tab; })) B.tab = by('draft').length && !by('published').length ? 'draft' : 'published';
    var body = B.tab === 'history' ? fr.list((B.data.events || []).map(function (e) { return { title: ({ created: 'Written', edited: 'Edited', published: 'Published', draft: 'Back to draft', hidden: 'Hidden', cover_set: 'Cover added', cover_removed: 'Cover removed' })[e.event] || e.event, meta: [e.post, e.actor, fr.when(e.at)].filter(Boolean).join(' · ') }; }), 'Nothing yet.')
      : fr.list(by(B.tab).map(prow), { published: 'Nothing published yet. Write a post, then tap Publish: it appears on lytmoz.com/blog.', draft: 'No drafts.', hidden: 'No hidden posts.' }[B.tab]);
    return '<div class="lzf">' + fr.tabs(tabs, B.tab, 'data-bg-tab') + '<div class="row lzf-actions">' + btn('data-bg-act="new"', '+ New post', true) + '<a class="btn small ghost" href="/blog/" target="_blank" rel="noopener">Open the blog</a></div>' + body +
      '<details class="muted" style="font-size:13px"><summary>How to write a post</summary><p>Leave a blank line between paragraphs. Start a line with "## " for a heading and "- " for a list. **Two stars** make text bold, and [words](https://address) makes a link. Published posts appear on lytmoz.com/blog for everyone; drafts and hidden posts never do. Cover pictures are JPG, PNG or WebP, up to 5 MB, and are public once the post is published.</p></details></div>';
  }
  function editor(p) {
    UB.ask({ title: p ? 'Edit: ' + p.title : 'New post', body: p && p.status === 'published' ? 'This post is live: saving changes it on the site at once.' : 'Saved as a draft. Nothing appears on the site until you publish.',
      fields: [{ name: 't', label: 'Title', required: true, min: 3, maxlength: 160, value: p ? p.title : '' },
        { name: 's', label: 'Web address', hint: 'lytmoz.com/blog/?p=… Leave empty to make it from the title.', maxlength: 80, value: p ? p.slug : '' },
        { name: 'm', label: 'Summary', type: 'textarea', hint: 'One or two sentences shown in the list and to search engines.', maxlength: 300, value: p ? p.summary : '' },
        { name: 'b', label: 'Post', type: 'textarea', maxlength: 40000, value: p ? p.body : '' },
        { name: 'y', label: 'Byline', hint: 'Shown as the author, e.g. Lytmoz or your name.', maxlength: 80, value: p ? p.byline : 'Lytmoz' }],
      action: 'Save', run: function (v) { return rpc('bg_save', { post_: p ? p.id : null, title_: v.t, slug_: v.s, summary_: v.m, body_: v.b, byline_: v.y }); }, done: 'Saved.', after: brefresh });
  }
  var BACT = {
    new: function () { editor(null); },
    edit: function (b) { editor(post(b.dataset.id)); },
    publish: function (b) { var p = post(b.dataset.id);
      UB.confirm({ title: 'Publish "' + p.title + '"?', body: 'It appears on lytmoz.com/blog for everyone, at /blog/?p=' + p.slug + '.', action: 'Publish',
        run: function () { return rpc('bg_status', { post_: p.id, status_: 'published' }); }, done: 'Published.', after: brefresh }); },
    draft: function (b) { rpc('bg_status', { post_: Number(b.dataset.id), status_: 'draft' }).then(function () { UB.ok('Back to draft: it is off the site.'); brefresh(); }, function (e) { UB.tell({ title: 'Could not change it', body: friendly(e) }); }); },
    hide: function (b) { var p = post(b.dataset.id);
      UB.confirm({ title: 'Hide "' + p.title + '"?', body: 'It comes off the site and out of your drafts. You can publish it again later.', action: 'Hide',
        run: function () { return rpc('bg_status', { post_: p.id, status_: 'hidden' }); }, done: 'Hidden.', after: brefresh }); },
    nocover: function (b) { rpc('bg_cover', { post_: Number(b.dataset.id), path_: null }).then(function () { UB.ok('Cover removed.'); brefresh(); }, function (e) { UB.tell({ title: 'Could not remove it', body: friendly(e) }); }); },
    cover: function (b) { var p = post(b.dataset.id), i = document.createElement('input'); i.type = 'file'; i.accept = 'image/jpeg,image/png,image/webp'; i.hidden = true; document.body.appendChild(i);
      i.addEventListener('change', function () { var f = i.files && i.files[0]; i.remove(); if (!f) return;
        if (!IMG.test(f.type)) return UB.tell({ title: 'Pictures only', body: 'Use a JPG, PNG or WebP picture.' });
        if (f.size > MAXIMG) return UB.tell({ title: 'Picture too large', body: 'Cover pictures can be at most 5 MB.' });
        var path = 'c/' + p.id + '/' + Date.now() + '-' + (f.name.replace(/[^A-Za-z0-9._-]+/g, '_').slice(-60) || 'cover');
        UB.ask({ title: 'Cover for "' + p.title + '"', body: f.name, action: 'Upload', working: 'Uploading…',
          run: function () { return sb.storage.from('blog-images').upload(path, f, { contentType: f.type, upsert: false }).then(function (r) { if (r.error) throw r.error; return rpc('bg_cover', { post_: p.id, path_: path }); }); },
          done: 'Cover added.', after: brefresh }); });
      i.click(); }
  };

  // ======================================================================= Forum
  function froot() { return document.getElementById('fm-root'); }
  function fload() { return rpc('fm_context', { topic_: M.topic }).then(function (d) { M.data = d; M.error = null; }, function (e) { M.error = friendly(e); if (M.topic) { M.topic = null; return fload(); } }); }
  function fpaint() { var r = froot(); if (r) r.innerHTML = frender(); }
  function fopen(sub) { if (sub && /^[a-z]+$/.test(sub)) M.tab = sub; M.topic = null; var r = froot(); if (r && !M.data) r.innerHTML = '<p class="muted">Loading the forum…</p>'; fload().then(fpaint); }
  function frefresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return fload().then(fpaint); }
  function trow(t) {
    return { title: (t.pinned ? '📌 ' : '') + t.title, meta: [CAT[t.category], t.who, t.replies + ' repl' + (t.replies === 1 ? 'y' : 'ies'), t.locked ? 'locked' : '', t.hidden ? 'hidden: ' + (t.hidden_reason || '') : '', !t.team && !t.team_replied && !t.hidden ? 'waiting for the team' : ''].filter(Boolean).join(' · '),
      since: !t.team && !t.team_replied && !t.hidden ? t.created_at : null, actions: row([btn('data-fm-act="open" data-id="' + t.id + '"', 'Open', true)]) };
  }
  function topicView() {
    var t = M.data.topic, fr = F(), a = [btn('data-fm-act="back"', '← Topics'), btn('data-fm-act="reply"', 'Reply as the team', true),
      btn('data-fm-act="mod" data-k="topic" data-a="' + (t.pinned ? 'unpin' : 'pin') + '"', t.pinned ? 'Unpin' : 'Pin'),
      btn('data-fm-act="mod" data-k="topic" data-a="' + (t.locked ? 'unlock' : 'lock') + '"', t.locked ? 'Unlock' : 'Lock'),
      btn('data-fm-act="mod" data-k="topic" data-a="' + (t.hidden ? 'show' : 'hide') + '"', t.hidden ? 'Show again' : 'Hide topic')];
    var first = '<article class="fm-post' + (t.team ? ' team' : '') + '"><p class="fm-who">' + esc(t.who) + ' · ' + esc(fr.when(t.created_at)) + ' · ' + esc(CAT[t.category]) + '</p><div class="fm-body">' + LZFormat.format(t.body) + '</div></article>';
    var posts = (t.posts || []).map(function (p) {
      return '<article class="fm-post' + (p.team ? ' team' : '') + (p.hidden ? ' hidden' : '') + '"><p class="fm-who">' + esc(p.who) + ' · ' + esc(fr.when(p.created_at)) + (p.hidden ? ' · hidden: ' + esc(p.hidden_reason || '') : '') + '</p><div class="fm-body">' + LZFormat.format(p.body) + '</div>' +
        row([btn('data-fm-act="mod" data-k="post" data-id="' + p.id + '" data-a="' + (p.hidden ? 'show' : 'hide') + '"', p.hidden ? 'Show again' : 'Hide reply')]) + '</article>'; }).join('');
    return '<div class="lzf"><div class="row lzf-actions">' + a.join('') + '</div><h3 class="fm-title">' + esc(t.title) + '</h3>' + (t.hidden ? '<p class="msg err">Hidden from members: ' + esc(t.hidden_reason) + '</p>' : '') + (t.locked ? '<p class="muted">Locked: members cannot reply.</p>' : '') + first + posts + '</div>';
  }
  function frender() {
    if (M.error) return '<p class="msg err">' + esc(M.error) + '</p><button class="btn ghost" data-fm-retry>Try again</button>';
    if (!M.data) return '<p class="muted">Loading…</p>';
    if (M.topic && M.data.topic) return topicView();
    var fr = F(), ts = M.data.topics || [], wait = ts.filter(function (t) { return !t.team && !t.team_replied && !t.hidden; }), hid = ts.filter(function (t) { return t.hidden; }), all = ts.filter(function (t) { return !t.hidden; });
    var tabs = [['waiting', 'Waiting', wait.length], ['all', 'All topics', all.length], ['hidden', 'Hidden', hid.length]];
    if (!tabs.some(function (t) { return t[0] === M.tab; })) M.tab = wait.length ? 'waiting' : 'all';
    var list = M.tab === 'waiting' ? wait : M.tab === 'hidden' ? hid : all;
    return '<div class="lzf">' + fr.tabs(tabs, M.tab, 'data-fm-tab') + '<div class="row lzf-actions">' + btn('data-fm-act="new"', '+ Post as the team', true) + '</div>' +
      fr.list(list.map(trow), { waiting: 'Every question has an answer from the team.', all: 'No topics yet. Clients and partners start them from the portal; you can post an announcement here.', hidden: 'Nothing hidden.' }[M.tab]) +
      '<details class="muted" style="font-size:13px"><summary>Who uses the forum</summary><p>Clients, and partners linked to an account, use it from the client portal. They see each other by first name and initial only. Your replies show as "Lytmoz team". Hiding needs a reason, which the author sees. Members can post up to 10 times an hour.</p></details></div>';
  }
  var FACT = {
    open: function (b) { M.topic = Number(b.dataset.id); fload().then(fpaint).then(function () { window.scrollTo(0, 0); }); },
    back: function () { M.topic = null; fload().then(fpaint); },
    new: function () { UF.ask({ title: 'Post as the Lytmoz team', body: 'For announcements or tips. It counts as answered.', fields: [{ name: 'c', label: 'Category', type: 'select', options: Object.keys(CAT).map(function (k) { return [k, CAT[k]]; }) }, { name: 't', label: 'Title', required: true, min: 5, maxlength: 140 }, { name: 'b', label: 'Text', type: 'textarea', required: true, min: 2, maxlength: 5000 }],
      action: 'Post', run: function (v) { return rpc('fm_topic_add', { category_: v.c, title_: v.t, body_: v.b }); }, done: 'Posted.', after: frefresh }); },
    reply: function () { var t = M.data.topic; UF.ask({ title: 'Reply: ' + t.title, fields: [{ name: 'b', label: 'Reply', type: 'textarea', required: true, min: 2, maxlength: 5000 }], action: 'Reply',
      run: function (v) { return rpc('fm_reply', { topic_: t.id, body_: v.b }); }, done: 'Replied.', after: frefresh }); },
    mod: function (b) { var k = b.dataset.k, a = b.dataset.a, id = k === 'topic' ? M.data.topic.id : Number(b.dataset.id);
      var go = function (r) { return rpc('fm_moderate', { kind_: k, id_: id, action_: a, reason_: r || '' }); };
      if (a === 'hide') UF.ask({ title: k === 'topic' ? 'Hide this topic' : 'Hide this reply', body: 'Members stop seeing it. The author sees that it was hidden, with your reason.', fields: [{ name: 'r', label: 'Reason', required: true, min: 3, maxlength: 300 }], action: 'Hide', danger: true,
        run: function (v) { return go(v.r); }, done: 'Hidden.', after: frefresh });
      else go().then(function () { UF.ok({ pin: 'Pinned.', unpin: 'Unpinned.', lock: 'Locked.', unlock: 'Unlocked.', show: 'Shown again.' }[a]); frefresh(); }, function (e) { UF.tell({ title: 'Could not change it', body: friendly(e) }); }); }
  };

  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-bg-tab],[data-bg-act],[data-bg-retry],[data-fm-tab],[data-fm-act],[data-fm-retry]'); if (!b) return;
    if (b.closest('[data-panel="blog"]')) {
      if (b.dataset.bgTab) { B.tab = b.dataset.bgTab; bpaint(); return; }
      if (b.dataset.bgRetry !== undefined) { bopen(B.tab); return; }
      var f = BACT[b.dataset.bgAct]; if (f) { e.preventDefault(); f(b); }
    } else if (b.closest('[data-panel="forum"]')) {
      if (b.dataset.fmTab) { M.tab = b.dataset.fmTab; fpaint(); return; }
      if (b.dataset.fmRetry !== undefined) { fopen(M.tab); return; }
      var g = FACT[b.dataset.fmAct]; if (g) { e.preventDefault(); g(b); }
    }
  });
  window.LZBlogForum = { openBlog: bopen, openForum: fopen, coverUrl: coverUrl };
})();
