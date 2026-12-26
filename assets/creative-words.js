// Creative House blog writer and campaign planner (App 47, round 4). The blog writer turns a topic and the real facts
// into an article with the connected text AI (Gemini first: it has a free tier), lets the team edit and preview it, and
// sends it to HQ's Blog app as a draft, where the Blog app's own review and publishing take over. The campaign planner
// turns what is being promoted into days of posts for each platform, gives each post a picture from the free AI
// allowance if wanted, and puts the posts in HQ's Social Media calendar as drafts. Both check for risky health claims.
// Nothing here posts, publishes or spends money: the Blog and Social Media apps keep those steps.
(function () {
  if (!window.LZWordsCore) return;
  var W = window.LZWordsCore, H = null, S = null;
  var BLOG_TABS = [['brief', 'Brief'], ['edit', 'Article'], ['preview', 'Preview'], ['send', 'Send to Blog']];
  var CAMP_TABS = [['brief', 'Brief'], ['posts', 'Posts'], ['send', 'Calendar']];
  var $ = function (id) { return document.getElementById(id); };
  function esc(s) { return H.esc(s); }
  function D() { return S.p.data; }
  function isBlog() { return S.p.kind === 'blog'; }
  function claims(t) { return window.LZDesignCore && window.LZDesignCore.claims ? window.LZDesignCore.claims(t) : []; }
  function warn(t) {
    var w = claims(t);
    return w.length ? '<div class="cw-warn">Check this: it ' + esc(w.map(function (x) { return x.why + ' ("' + x.word + '")'; }).join('; ')) + '. Health claims can break advertising rules.</div>' : '';
  }
  function chips(name, list, val) {
    return '<div class="ch-tabs" style="flex-wrap:wrap">' + list.map(function (x) { var k = Array.isArray(x) ? x[0] : x, l = Array.isArray(x) ? x[1] : x;
      return '<button type="button" class="ch-chip" data-cw-set="' + name + '" data-v="' + esc(k) + '" aria-pressed="' + (String(val) === String(k)) + '">' + esc(l) + '</button>'; }).join('') + '</div>';
  }
  function today() { var d = new Date(); d.setDate(d.getDate() + 1); return d.toISOString().slice(0, 10); }
  function norm(d) {
    d = d || {};
    d.tone = d.tone || W.TONES[0]; d.language = d.language || 'English';
    if (isBlog()) { d.length = d.length || '800'; d.tags = Array.isArray(d.tags) ? d.tags : []; }
    else {
      d.platforms = Array.isArray(d.platforms) && d.platforms.length ? d.platforms.filter(function (p) { return W.PLATFORMS.indexOf(p) >= 0; }) : ['Instagram', 'Facebook', 'WhatsApp'];
      d.days = W.DAYS.indexOf(+d.days) >= 0 ? +d.days : 7; d.start = /^\d{4}-\d{2}-\d{2}$/.test(d.start || '') ? d.start : today(); d.hour = d.hour || '19';
      d.posts = (Array.isArray(d.posts) ? d.posts : []).slice(0, W.MAX_POSTS).map(W.normPost);
    }
    return d;
  }
  function style() {
    if ($('cw-style')) return;
    var css = '.cw-warn{background:#fff4e5;border:1px solid #f1c58f;color:#7a4a12;border-radius:10px;padding:6px 9px;font-size:12px;margin-top:6px}' +
      '.cw-art{background:#fff;border:1px solid var(--ch-line);border-radius:16px;padding:14px 16px;line-height:1.6;font-size:14.5px}.cw-art h2,.cw-art h3,.cw-art h4{margin:14px 0 6px;line-height:1.25}.cw-art h2{font-size:21px}.cw-art h3{font-size:17px}' +
      '.cw-art blockquote{border-left:3px solid var(--ch-cu);margin:8px 0;padding:2px 10px;color:#5a4f45}.cw-art a{color:#9C5A2C}.cw-art ul,.cw-art ol{padding-left:20px}' +
      '.cw-post{background:#fff;border:1px solid var(--ch-line);border-radius:16px;padding:10px 12px;margin-bottom:10px}.cw-post .hd{display:flex;gap:6px;align-items:center;flex-wrap:wrap;margin-bottom:4px}' +
      '.cw-post .hd b{font-size:13.5px;flex:1;min-width:110px}.cw-post select{width:auto !important;padding:6px 8px !important;font-size:12.5px !important}.cw-post textarea{min-height:70px}' +
      '.cw-pic{width:84px;height:84px;border-radius:12px;background:#efe6da center/cover;flex:none;display:grid;place-items:center;font-size:22px}.cw-opt{border:1px solid var(--ch-line);border-radius:12px;padding:8px;margin-top:6px;font-size:13px;background:#fffaf4}' +
      '.cw-plat{display:flex;gap:6px;align-items:center;justify-content:space-between;border-top:1px solid #f1ebe3;padding:7px 0;font-size:13px}.cw-plat:first-child{border-top:0}';
    var s = document.createElement('style'); s.id = 'cw-style'; s.textContent = css; document.head.appendChild(s);
  }

  // ---------- open ----------
  function open(p, helpers, tab) {
    H = helpers; style(); close();
    p.data = p.data || {};
    S = { p: p, tab: null, busy: null, opts: null, social: null, blog: null };
    norm.call(null, p.data);
    var d = p.data;
    S.tab = tab || (isBlog() ? (d.body ? 'edit' : 'brief') : (d.posts.length ? 'posts' : 'brief'));
    paint();
    var pics = isBlog() ? [] : d.posts.map(function (x) { return x.image; }).filter(Boolean);
    if (pics.length) H.signed(pics).then(function () { if (S) paintPanel(); });
  }
  function close() { S = null; }
  function save(quiet) { return H.save(quiet); }
  function paint() {
    if (!S) return;
    var p = S.p, ro = !p.can_edit, tabs = isBlog() ? BLOG_TABS : CAMP_TABS;
    H.root().innerHTML = H.wrap(
      '<div class="ch-top"><button type="button" class="ch-btn" data-ch="back" aria-label="Back">‹</button><h3>' + esc(p.title) + '</h3>' + (ro ? '' : '<button type="button" class="ch-btn" data-cw="save">Save</button>') + '</div>' +
      '<p class="ch-muted" style="margin:-4px 2px 8px">' + (isBlog() ? 'Blog article' : 'Campaign') + ' · ' + esc(H.BRAND[p.brand] || '') + '</p>' +
      '<div class="ch-tabs" role="tablist">' + tabs.map(function (t, i) { return '<button type="button" class="ch-chip" data-cw-tab="' + t[0] + '" aria-pressed="' + (S.tab === t[0]) + '">' + (i + 1) + '. ' + t[1] + '</button>'; }).join('') + '</div>' +
      '<div id="cw-panel" style="margin-top:10px"></div>');
    paintPanel();
  }
  function busyRow() { return S.busy ? '<p class="ch-muted" style="margin:8px 0 0"><span class="ca-wait" style="display:inline-block;width:14px;height:14px;border-radius:50%;border:2px solid #e6d3bf;border-top-color:#D9956A;animation:caspin 1s linear infinite;vertical-align:-2px;margin-right:6px"></span>' + esc(S.busy) + '</p>' : ''; }
  function paintPanel() {
    if (!S) return;
    var el = $('cw-panel'); if (!el) return;
    el.innerHTML = isBlog() ? blogPanel() : campPanel();
    if (!isBlog()) fillPics();
  }
  function noText() { return H.perm('text') === false ? '<p class="ch-muted" style="margin:0 0 6px">No text AI is connected yet. ' + (H.perm('owner') ? 'Add a free Gemini key in Creative Hub → AI &amp; Integrations.' : 'Ask the owner to add a free Gemini key.') + '</p>' : ''; }
  function input(key, label, val, ph, opts) {
    opts = opts || {}; var ro = !S.p.can_edit;
    var id = 'cw-' + key.replace(/\W/g, '');
    return '<label for="' + id + '">' + esc(label) + '</label>' + (opts.rows ? '<textarea id="' + id + '" data-cw-d="' + key + '" rows="' + opts.rows + '" maxlength="' + (opts.max || 2500) + '" placeholder="' + esc(ph || '') + '"' + (ro ? ' disabled' : '') + '>' + esc(val || '') + '</textarea>'
      : '<input id="' + id + '" data-cw-d="' + key + '" maxlength="' + (opts.max || 300) + '" value="' + esc(val || '') + '" placeholder="' + esc(ph || '') + '"' + (ro ? ' disabled' : '') + '>');
  }

  // =====================================================================================================
  // Blog writer
  // =====================================================================================================
  function blogPanel() {
    var d = D(), ro = !S.p.can_edit;
    if (S.tab === 'brief') {
      return '<div class="ch-card"><h4>What should the article be about?</h4>' + noText() +
        input('topic', 'Topic', d.topic, 'For example: 5 ways a website brings customers to a small business in Accra') +
        input('facts', 'Real facts to use (prices, services, how to reach you)', d.facts, 'Only what is true. The AI uses these facts and nothing else.', { rows: 4 }) +
        input('audience', 'Who will read it', d.audience, 'For example: shop owners in Accra who sell on WhatsApp') +
        input('keyword', 'Words people search for (optional)', d.keyword, 'For example: website design Accra', { max: 80 }) +
        input('cta', 'What should readers do at the end', d.cta, 'For example: Book a free call on WhatsApp') +
        '<label>Length</label>' + chips('length', W.LENGTHS, d.length) +
        '<label>Tone</label>' + chips('tone', W.TONES, d.tone) +
        '<label>Language</label>' + chips('language', W.LANGUAGES, d.language) +
        '<div class="ch-row" style="margin-top:10px">' + (ro ? '' : '<button type="button" class="ch-btn p" data-cw="write"' + (S.busy ? ' disabled' : '') + '>' + (d.body ? 'Write it again with AI' : 'Write it with AI') + '</button>') +
        (ro ? '' : '<button type="button" class="ch-btn" data-cw="own">I will write it myself</button>') + '</div>' +
        (d.body ? '<p class="ch-muted" style="margin:6px 0 0">Writing again replaces the article you have now.</p>' : '') + busyRow() + '</div>';
    }
    if (S.tab === 'edit') {
      var all = [d.title, d.excerpt, d.body].join('\n');
      return '<div class="ch-card">' +
        input('title', 'Title', d.title, 'The article title', { max: 160 }) +
        input('excerpt', 'Summary (shows in lists and on social media)', d.excerpt, 'Under 300 letters', { rows: 2, max: 300 }) +
        input('body', 'Article (## starts a heading, - starts a list, **bold**)', d.body, 'Write the article here…', { rows: 16, max: 50000 }) +
        '<p class="ch-muted" style="margin:4px 0 0" id="cw-wc">' + W.words(d.body) + ' words · about ' + W.readMinutes(d.body) + ' min read</p>' +
        '<div id="cw-warn-slot">' + warn(all) + '</div>' +
        (d.tags && d.tags.length ? '<p class="ch-muted" style="margin:6px 0 0">Tags: ' + esc(d.tags.join(', ')) + '</p>' : '') +
        '<div class="ch-row" style="margin-top:10px">' + (ro ? '' : '<button type="button" class="ch-btn p" data-cw="save">Save</button>') +
        '<button type="button" class="ch-btn" data-cw-tab="preview">Preview</button><button type="button" class="ch-btn" data-cw="copy-blog">Copy</button><button type="button" class="ch-btn" data-cw="dl-blog">Download</button>' +
        '<button type="button" class="ch-btn" data-cw="cover">Make a cover picture</button></div></div>';
    }
    if (S.tab === 'preview') {
      return d.body ? '<article class="cw-art"><h2>' + esc(d.title || 'Untitled') + '</h2>' + (d.excerpt ? '<p style="color:#7C7268"><em>' + esc(d.excerpt) + '</em></p>' : '') + W.md(d.body) + '</article>' +
        '<p class="ch-muted" style="margin:6px 2px 0">' + W.words(d.body) + ' words · about ' + W.readMinutes(d.body) + ' min read · web address part: ' + esc(W.slug(d.slug || d.title)) + '</p>'
        : '<p class="ch-muted">Write the article first.</p>';
    }
    // send
    var canBlog = H.perm('blog'), chk = W.blogPayload(d, d.blog_id), cats = S.blog && S.blog.categories || [];
    if (canBlog && !S.blog) loadBlog();
    return '<div class="ch-card"><h4>Send to the Blog app</h4>' +
      '<p class="ch-muted" style="margin:0 0 8px">It goes in as a draft. Publishing still happens in the Blog app, after review.</p>' +
      (!canBlog ? '<p class="ch-muted">Sending needs Blog writing rights. Ask the owner, or copy the article and paste it yourself.</p>' :
        '<label for="cw-slug">Web address part</label><input id="cw-slug" data-cw-d="slug" maxlength="80" value="' + esc(d.slug || W.slug(d.title)) + '"' + (ro ? ' disabled' : '') + '>' +
        (cats.length ? '<label for="cw-cat">Category</label><select id="cw-cat" data-cw-d="category_id"><option value="">No category</option>' + cats.map(function (c) { return '<option value="' + c.id + '"' + (String(d.category_id) === String(c.id) ? ' selected' : '') + '>' + esc(c.name) + '</option>'; }).join('') + '</select>' : '') +
        (chk.problem ? '<p class="ch-muted" style="color:#8f2f25">' + esc(chk.problem) + '</p>' : '') + warn([d.title, d.body].join('\n')) +
        '<div class="ch-row" style="margin-top:10px">' + (ro ? '' : '<button type="button" class="ch-btn p" data-cw="to-blog"' + (chk.problem || S.busy ? ' disabled' : '') + '>' + (d.blog_id ? 'Update the Blog draft' : 'Send to Blog as a draft') + '</button>') +
        (d.blog_id ? '<button type="button" class="ch-btn" data-cw="open-blog">Open the Blog</button>' : '') + '</div>' +
        (d.blog_id ? '<p class="ch-muted" style="margin:6px 0 0">In the Blog app since ' + esc(d.sent_at ? new Date(d.sent_at).toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : 'earlier') + '. Sending again updates that draft.</p>' : '')) +
      busyRow() + '</div>';
  }
  function loadBlog() {
    S.blog = { categories: [] };
    H.rpc('blog_context').then(function (b) { if (!S) return; S.blog = { categories: b.categories || [] }; if (S.tab === 'send') paintPanel(); }, function () {});
  }
  function writeBlog(btn) {
    var d = D();
    if (String(d.topic || '').trim().length < 5) return H.toast('fail', 'Say what the article is about first.');
    S.busy = 'Writing the article… this can take up to a minute'; paintPanel();
    return H.callAI({ action: 'blog', about: W.blogAsk(d), length: d.length, keyword: d.keyword || '', tone: d.tone, language: d.language }).then(function (r) {
      if (!S) return;
      var b = W.blogFrom(r.result, d.topic);
      d.title = b.title; d.excerpt = b.excerpt; d.body = b.body; d.tags = b.tags; d.slug = '';
      S.busy = null; S.tab = 'edit'; paint();
      H.toast('ok', 'Article written. Read it and check every fact before it goes anywhere.');
      return save(true);
    }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
  }
  function toBlog() {
    var d = D(), chk = W.blogPayload(d, d.blog_id);
    if (chk.problem) return H.toast('fail', chk.problem);
    S.busy = 'Sending to the Blog…'; paintPanel();
    var go = function (args) { return H.rpc('blog_post_save', args); };
    return go(chk.args).catch(function (e) {
      // The draft was deleted or archived in the Blog app: make a new one.
      if (d.blog_id && /does not exist|Restore the article/i.test(e && e.message || '')) { chk.args.id_ = null; return go(chk.args); }
      throw e;
    }).then(function (id) {
      if (!S) return;
      d.blog_id = id; d.slug = chk.args.slug_; d.sent_at = new Date().toISOString(); S.busy = null; paintPanel();
      H.toast('ok', 'In the Blog app as a draft. Publishing happens there.');
      return save(true);
    }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
  }
  function download(name, text, type) {
    var a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([text], { type: type })); a.download = name; document.body.appendChild(a); a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
  }

  // =====================================================================================================
  // Campaign planner
  // =====================================================================================================
  function campPanel() {
    var d = D(), ro = !S.p.can_edit;
    if (S.tab === 'brief') {
      return '<div class="ch-card"><h4>What are we promoting?</h4>' + noText() +
        input('about', 'Product, service or event, with the real facts', d.about, 'For example: Mozlyt massage gun. 6 speeds, 6 heads, case included. Delivery in Accra.', { rows: 4 }) +
        input('offer', 'Offer (optional, only a real one)', d.offer, 'For example: Free delivery in Accra until 31 December', { max: 400 }) +
        input('audience', 'Who it is for', d.audience, 'For example: gym users and office workers in Accra') +
        input('contact', 'How people reach you', d.contact, 'For example: WhatsApp 053 872 9743', { max: 200 }) +
        '<label>Platforms</label><div class="ch-tabs" style="flex-wrap:wrap">' + W.PLATFORMS.map(function (p) { return '<button type="button" class="ch-chip" data-cw-plat="' + esc(p) + '" aria-pressed="' + (d.platforms.indexOf(p) >= 0) + '">' + esc(p) + '</button>'; }).join('') + '</div>' +
        '<label>How long</label>' + chips('days', W.DAYS.map(function (n) { return [n, n + ' days']; }), d.days) +
        '<label for="cw-start">First day</label><input id="cw-start" type="date" data-cw-d="start" value="' + esc(d.start) + '"' + (ro ? ' disabled' : '') + '>' +
        '<label>Time of day</label>' + chips('hour', W.HOURS, d.hour) +
        '<label>Tone</label>' + chips('tone', W.TONES, d.tone) +
        '<label>Language</label>' + chips('language', W.LANGUAGES, d.language) +
        '<div class="ch-row" style="margin-top:10px">' + (ro ? '' : '<button type="button" class="ch-btn p" data-cw="plan"' + (S.busy ? ' disabled' : '') + '>' + (d.posts.length ? 'Plan it again with AI' : 'Plan the posts with AI') + '</button>') +
        (ro ? '' : '<button type="button" class="ch-btn" data-cw="add-post">I will write the posts myself</button>') + '</div>' +
        (d.posts.length ? '<p class="ch-muted" style="margin:6px 0 0">Planning again replaces the ' + d.posts.length + ' posts you have now.</p>' : '') + busyRow() + '</div>';
    }
    if (S.tab === 'posts') {
      if (!d.posts.length) return '<p class="ch-muted">No posts yet. Plan them with AI in the Brief, or add one yourself.</p>' + (ro ? '' : '<button type="button" class="ch-btn" data-cw="add-post">Add a post</button>');
      return busyRow() + d.posts.map(function (p, i) { return postCard(p, i, ro); }).join('') +
        '<div class="ch-row">' + (ro ? '' : '<button type="button" class="ch-btn" data-cw="add-post">Add a post</button><button type="button" class="ch-btn p" data-cw="save">Save</button>') +
        '<button type="button" class="ch-btn" data-cw="copy-plan">Copy the whole plan</button><button type="button" class="ch-btn" data-cw="csv">Download as a table</button></div>';
    }
    // send
    var canSocial = H.perm('social');
    if (canSocial && !S.social) loadSocial();
    var chans = S.social && S.social.channels || [], split = W.socialSplit(d.posts, chans);
    var skips = Object.keys(split.skip);
    return '<div class="ch-card"><h4>Put the posts in the Social Media calendar</h4>' +
      '<p class="ch-muted" style="margin:0 0 8px">Each post goes in as a draft on its day, from ' + esc(W.dayLabel(d.start, 1)) + ' at ' + esc((W.HOURS.filter(function (h) { return h[0] === String(d.hour); })[0] || [0, d.hour + ':00'])[1]) + '. Nothing is published: the team reviews and posts from Social Media.</p>' +
      (!canSocial ? '<p class="ch-muted">This needs Social Media rights. Ask the owner, or copy the plan and share it.</p>' :
        !S.social ? '<p class="ch-muted">Loading the channels…</p>' :
        W.PLATFORMS.filter(function (pl) { return d.posts.some(function (p) { return p.platform === pl; }); }).map(function (pl) {
          var c = pl === 'WhatsApp' ? null : W.channelFor(pl, chans), n = d.posts.filter(function (p) { return p.platform === pl; }).length;
          return '<div class="cw-plat"><span><b>' + esc(pl) + '</b> · ' + n + (n === 1 ? ' post' : ' posts') + '</span><span class="ch-muted">' + (pl === 'WhatsApp' ? 'Not in Social Media: copy or send it from the post' : c ? '→ ' + esc(c.channel_name) : 'No channel registered') + '</span></div>';
        }).join('') +
        (skips.filter(function (k) { return k !== 'WhatsApp'; }).length ? '<p class="ch-muted" style="margin:8px 0 0">Register the missing channels in Social Media first, then come back.</p><button type="button" class="ch-btn" data-ch-go="socialmedia" style="margin-top:6px">Open Social Media</button>' : '') +
        '<div class="ch-row" style="margin-top:10px">' + (S.p.can_edit ? '<button type="button" class="ch-btn p" data-cw="to-social"' + (!split.go.length || S.busy ? ' disabled' : '') + '>' + (split.go.length ? 'Put ' + split.go.length + (split.go.length === 1 ? ' post' : ' posts') + ' in the calendar as drafts' : 'No post can go in yet') + '</button>' : '') +
        (d.posts.some(function (p) { return p.sm_id; }) ? '<button type="button" class="ch-btn" data-ch-go="socialmedia">Open the calendar</button>' : '') + '</div>') +
      '<p class="ch-muted" style="margin:8px 0 0">Posts already in the calendar are updated, not added twice. Pictures stay here: download them from each post to attach when you post.</p>' + busyRow() + '</div>';
  }
  function postCard(p, i, ro) {
    var d = D(), dis = ro ? ' disabled' : '', o = S.opts && S.opts.i === i ? S.opts : null;
    return '<div class="cw-post"><div class="hd"><b>' + esc(W.dayLabel(d.start, p.day)) + (p.sm_id ? ' · <span class="ch-pill green">In calendar</span>' : '') + '</b>' +
      '<select data-cw-p="' + i + '" data-k="platform" aria-label="Platform"' + dis + '>' + W.PLATFORMS.map(function (x) { return '<option' + (p.platform === x ? ' selected' : '') + '>' + x + '</option>'; }).join('') + '</select>' +
      '<select data-cw-p="' + i + '" data-k="format" aria-label="Kind of post"' + dis + '>' + W.FORMATS.map(function (x) { return '<option value="' + x + '"' + (p.format === x ? ' selected' : '') + '>' + W.FORMAT_NAMES[x] + '</option>'; }).join('') + '</select>' +
      '<select data-cw-p="' + i + '" data-k="day" aria-label="Day"' + dis + '>' + Array.apply(null, { length: Math.max(d.days, p.day) }).map(function (_, k) { return '<option value="' + (k + 1) + '"' + (p.day === k + 1 ? ' selected' : '') + '>Day ' + (k + 1) + '</option>'; }).join('') + '</select></div>' +
      '<div style="display:flex;gap:10px;align-items:flex-start"><div style="flex:1;min-width:0">' +
      '<input data-cw-p="' + i + '" data-k="headline" maxlength="100" value="' + esc(p.headline) + '" placeholder="Headline on the picture" aria-label="Headline"' + dis + '>' +
      '<textarea data-cw-p="' + i + '" data-k="caption" maxlength="2000" rows="4" placeholder="Caption" aria-label="Caption" style="margin-top:6px"' + dis + '>' + esc(p.caption) + '</textarea>' +
      '<input data-cw-p="' + i + '" data-k="hashtags" maxlength="300" value="' + esc(p.hashtags) + '" placeholder="#hashtags" aria-label="Hashtags" style="margin-top:6px"' + dis + '>' +
      '<input data-cw-p="' + i + '" data-k="picture" maxlength="400" value="' + esc(p.picture) + '" placeholder="Picture idea" aria-label="Picture idea" style="margin-top:6px"' + dis + '></div>' +
      '<span class="cw-pic" data-cw-pic="' + esc(p.image || '') + '">' + (p.image ? '' : '🖼️') + '</span></div>' +
      '<div data-cw-warn="' + i + '">' + warn([p.headline, p.caption].join('\n')) + '</div>' +
      (o ? '<div>' + o.options.map(function (t, k) { return '<div class="cw-opt">' + esc(t) + warn(t) + '<div class="ch-row" style="margin-top:6px"><button type="button" class="ch-btn" data-cw-useopt="' + k + '">Use this</button></div></div>'; }).join('') + '</div>' : '') +
      '<div class="ch-row" style="margin-top:8px">' +
      (ro ? '' : '<button type="button" class="ch-btn" data-cw-pi="' + i + '" data-a="pic">' + (p.image ? 'New picture' : 'Make the picture · free') + '</button><button type="button" class="ch-btn" data-cw-pi="' + i + '" data-a="rewrite">Write the caption again</button>') +
      '<button type="button" class="ch-btn" data-cw-pi="' + i + '" data-a="copy">Copy</button>' +
      (p.platform === 'WhatsApp' ? '<a class="ch-btn" target="_blank" rel="noopener" href="' + esc(H.waLink(W.postText(p))) + '">Send on WhatsApp</a>' : '') +
      (p.image ? '<button type="button" class="ch-btn" data-cw-pi="' + i + '" data-a="dlpic">Download picture</button><button type="button" class="ch-btn" data-cw-pi="' + i + '" data-a="edit">Edit picture</button>' : '') +
      (ro ? '' : '<button type="button" class="ch-btn" data-cw-pi="' + i + '" data-a="del" aria-label="Remove this post">Remove</button>') + '</div></div>';
  }
  function fillPics() {
    document.querySelectorAll('#creative-root [data-cw-pic]').forEach(function (el) { var u = H.url(el.dataset.cwPic); if (u) { el.style.backgroundImage = 'url("' + u.replace(/"/g, '%22') + '")'; el.textContent = ''; } });
  }
  function loadSocial() {
    S.social = null;
    H.rpc('social_media_context').then(function (c) { if (!S) return; S.social = { channels: c.channels || [] }; if (S.tab === 'send') paintPanel(); },
      function (e) { if (!S) return; S.social = { channels: [] }; H.toast('fail', e); if (S.tab === 'send') paintPanel(); });
  }
  function planPosts() {
    var d = D();
    if (String(d.about || '').trim().length < 5) return H.toast('fail', 'Say what you are promoting first.');
    if (!d.platforms.length) return H.toast('fail', 'Choose at least one platform.');
    S.busy = 'Planning ' + d.days + ' days of posts… this can take up to a minute'; paintPanel();
    return H.callAI({ action: 'campaign', about: W.campaignAsk(d), days: d.days, platforms: d.platforms.join(', '), tone: d.tone, language: d.language }).then(function (r) {
      if (!S) return;
      var pl = W.plan(r.result);
      d.posts = pl.posts.filter(function (p) { return d.platforms.indexOf(p.platform) >= 0; });
      if (!d.posts.length) d.posts = pl.posts;
      if (pl.title && /^Campaign$/i.test(S.p.title)) S.p.title = pl.title.slice(0, 120);
      S.busy = null; S.tab = 'posts'; S.opts = null; paint();
      H.toast('ok', d.posts.length + ' posts planned. Check every fact before they go anywhere.');
      return save(true);
    }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
  }
  function postAct(i, a) {
    var d = D(), p = d.posts[i]; if (!p) return;
    if (a === 'copy') return H.copy(W.postText(p), 'Post copied.');
    if (a === 'del') return H.confirm({ title: 'Remove this post?', body: p.sm_id ? 'Its draft stays in the Social Media calendar; remove it there if it is not needed.' : 'It is taken out of this plan.', ok: 'Remove' }).then(function (y) {
      if (!y || !S) return; d.posts.splice(i, 1); S.opts = null; paintPanel(); return save(true); });
    if (a === 'dlpic') {
      var u = H.url(p.image); if (!u) return;
      return fetch(u).then(function (r) { return r.blob(); }).then(function (b) { download(H.slug(S.p.title) + '-day-' + p.day + '.jpg', b, 'image/jpeg'); }).catch(function (e) { H.toast('fail', e); });
    }
    if (a === 'edit') return H.newFrom('photo', (p.headline || 'Post picture').slice(0, 60), { photo: p.image, original: p.image }, 'crop');
    if (a === 'pic') {
      var idea = p.picture || p.headline || p.caption.slice(0, 200);
      if (String(idea).trim().length < 3) return H.toast('fail', 'Write a picture idea for this post first.');
      S.busy = 'Making the picture for ' + W.dayLabel(d.start, p.day) + '…'; paintPanel();
      return H.callAI({ action: 'image', prompt: W.stylePrompt(idea + ', no text, no words', 'photo') }).then(function (r) {
        p.image = r.path; return H.signed([r.path]);
      }).then(function () { if (!S) return; S.busy = null; paintPanel(); H.toast('ok', 'Picture made. Put the headline on it in the photo editor or Design Studio.'); return save(true); })
        .catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
    }
    if (a === 'rewrite') {
      S.busy = 'Writing three new captions…'; paintPanel();
      var about = [p.headline, p.caption, 'Promoting: ' + (d.about || ''), d.offer ? 'Offer: ' + d.offer : '', d.contact ? 'Contact: ' + d.contact : ''].filter(Boolean).join('\n').slice(0, 3900);
      return H.callAI({ action: 'copy', goal: 'caption', platform: p.platform, tone: d.tone, language: d.language, about: about }).then(function (r) {
        if (!S) return; S.busy = null; S.opts = { i: i, options: r.options || [] }; paintPanel();
      }).catch(function (e) { if (S) { S.busy = null; paintPanel(); } H.toast('fail', e); });
    }
  }
  function toSocial() {
    var d = D(), split = W.socialSplit(d.posts, S.social && S.social.channels);
    if (!split.go.length) return;
    var done = 0, k = 0;
    var next = function () {
      if (!S || k >= split.go.length) return Promise.resolve();
      var g = split.go[k++]; S.busy = 'Putting post ' + k + ' of ' + split.go.length + ' in the calendar…'; paintPanel();
      var args = W.socialArgs(g.post, g.channel, d.start, +d.hour);
      return H.rpc('social_media_post_save', args).catch(function (e) {
        if (args.post_id_ && /not found/i.test(e && e.message || '')) { args.post_id_ = null; return H.rpc('social_media_post_save', args); }
        throw e;
      }).then(function (id) { g.post.sm_id = id; done++; return next(); });
    };
    return next().catch(function (e) { H.toast('fail', e); }).then(function () {
      if (!S) return; S.busy = null; paintPanel();
      if (done) H.toast('ok', done + (done === 1 ? ' post is' : ' posts are') + ' in the Social Media calendar as drafts. Nothing was published.');
      return save(true);
    });
  }

  // ---------- events ----------
  function inRoot(t) { return S && t.closest && t.closest('#creative-root'); }
  document.addEventListener('click', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var b = t.closest('[data-cw],[data-cw-tab],[data-cw-set],[data-cw-plat],[data-cw-pi],[data-cw-useopt]'); if (!b || b.disabled) return;
    var d = D();
    if (b.dataset.cwTab) { S.tab = b.dataset.cwTab; return paint(); }
    if (b.dataset.cwSet) { d[b.dataset.cwSet] = b.dataset.cwSet === 'days' ? +b.dataset.v : b.dataset.v; return paintPanel(); }
    if (b.dataset.cwPlat) { var pl = b.dataset.cwPlat, k = d.platforms.indexOf(pl); if (k >= 0) d.platforms.splice(k, 1); else d.platforms.push(pl); return paintPanel(); }
    if (b.dataset.cwPi) return postAct(+b.dataset.cwPi, b.dataset.a);
    if (b.dataset.cwUseopt) { var p = d.posts[S.opts.i]; if (p) p.caption = S.opts.options[+b.dataset.cwUseopt] || p.caption; S.opts = null; return paintPanel(); }
    switch (b.dataset.cw) {
      case 'save': return save().then(function () { if (S) paintPanel(); }).catch(function (e) { H.toast('fail', e); });
      case 'write': return writeBlog(b);
      case 'own': S.tab = 'edit'; return paint();
      case 'copy-blog': return H.copy((d.title ? '# ' + d.title + '\n\n' : '') + (d.body || ''), 'Article copied.');
      case 'dl-blog': return download(W.slug(d.title || S.p.title) + '.md', (d.title ? '# ' + d.title + '\n\n' : '') + (d.excerpt ? '_' + d.excerpt + '_\n\n' : '') + (d.body || ''), 'text/markdown');
      case 'cover': return H.openAI('picture', { prompt: 'Blog cover picture for an article called "' + (d.title || S.p.title) + '", no text' });
      case 'to-blog': return toBlog();
      case 'open-blog': return H.go('blog');
      case 'plan': return planPosts();
      case 'add-post': d.posts.push(W.normPost({ day: d.posts.length ? d.posts[d.posts.length - 1].day : 1, platform: d.platforms[0] || 'Instagram' }, d.posts.length)); S.tab = 'posts'; return paint();
      case 'copy-plan': return H.copy(W.planText(d), 'Plan copied.');
      case 'csv': return download(H.slug(S.p.title) + '.csv', '\ufeff' + W.planCsv(d), 'text/csv');
      case 'to-social': return toSocial();
    }
  });
  document.addEventListener('input', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var d = D();
    if (t.dataset.cwD) {
      d[t.dataset.cwD] = t.value;
      if (t.dataset.cwD === 'body') { var w = $('cw-wc'); if (w) w.textContent = W.words(t.value) + ' words · about ' + W.readMinutes(t.value) + ' min read'; }
      if (/^(title|excerpt|body)$/.test(t.dataset.cwD)) { var s = $('cw-warn-slot'); if (s) s.innerHTML = warn([d.title, d.excerpt, d.body].join('\n')); }
      return;
    }
    if (t.dataset.cwP != null && t.dataset.cwP !== '' && t.tagName !== 'SELECT') {
      var p = d.posts[+t.dataset.cwP]; if (!p) return; p[t.dataset.k] = t.value;
      var wv = document.querySelector('#creative-root [data-cw-warn="' + t.dataset.cwP + '"]'); if (wv) wv.innerHTML = warn([p.headline, p.caption].join('\n'));
    }
  });
  document.addEventListener('change', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var d = D();
    if (t.dataset.cwD && t.tagName === 'SELECT') { d[t.dataset.cwD] = t.value; return; }
    if (t.dataset.cwD === 'start') { d.start = t.value; return; }
    if (t.dataset.cwP != null && t.dataset.cwP !== '' && t.tagName === 'SELECT') {
      var p = d.posts[+t.dataset.cwP]; if (!p) return;
      p[t.dataset.k] = t.dataset.k === 'day' ? +t.value : t.value;
      if (t.dataset.k === 'day') d.posts.sort(function (a, b) { return a.day - b.day; });
      return paintPanel();
    }
  });

  window.LZCreativeWords = { open: open, close: close, paint: paint, _state: function () { return S; } };
})();
