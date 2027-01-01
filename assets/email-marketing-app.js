// App 58 — Email Marketing. Campaigns to people who agreed to get them (23 Dec 2026).
// 27 Dec 2026: one Email Marketing for every company HQ sends for (Lytmoz, MOZLYT). Each company has a brand kit (logo,
// colours, fonts, footer) that every campaign and order update wears, its own people, its own Resend key and its own
// free allowance. Order updates email buyers at each step of their order (owner switches them on).
// Sending: the owner sends a test to their own email, then presses Send (or schedules it). The campaign-send function sends
// through Resend's free plan, 100 emails a day and 3,000 a month shared with Email & Inbox; the rest wait their turn.
// Only contacts marked as agreed get campaigns. Every email has an unsubscribe link that updates the contact at once.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, $ = function (id) { return document.getElementById(id); };
  var S = { d: null, error: null, view: 'home', cur: null, edit: null, contact: null, confirm: null, note: '', busy: false, list: '', cbrand: '', ou: null, ouErr: null, sample: null, prev: {}, kit: null };
  var STAGES = [['received', 'Order received'], ['confirmed', 'Order confirmed'], ['paid', 'Payment received'], ['on_the_way', 'On its way'], ['delivered', 'Delivered'], ['cancelled', 'Cancelled']];
  var COLS = [['main', 'Main colour', 'Name at the top, buttons and links'], ['accent', 'Highlight', 'Small touches only'], ['background', 'Page background', 'Around the email'],
    ['card', 'Email card', 'Behind the words'], ['soft', 'Soft background', 'Quiet boxes'], ['text', 'Text', 'Headings and words'], ['muted', 'Quiet text', 'Footer and notes'], ['line', 'Lines', 'Outlines and dividers']];
  var ST = { draft: ['Draft', ''], ready: ['Draft', ''], scheduled: ['Scheduled', 'amber'], sending: ['Sending', 'amber'], sent: ['Sent', 'green'], cancelled: ['Stopped', ''], archived: ['Archived', ''] };
  var CS = { pending: ['Waiting for their OK', 'amber'], subscribed: ['Agreed', 'green'], unsubscribed: ['Unsubscribed', ''], bounced: ['Email bounced', 'red'], complaint: ['Marked as spam', 'red'] };

  function root() { return $('em-root'); }
  function H() { return window.LZHome; }
  function rpc(n, a) { return sb.rpc(n, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Email Marketing needs its database update before it can be used.'; if (/42501|permission/i.test(m) && !/owner/i.test(m)) return 'Your account does not have permission to do that.'; return m; }
  function callFn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/campaign-send', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function load() {
    return Promise.all([rpc('email_marketing_context'), rpc('email_picture_choices').catch(function () { return null; })]).then(function (x) {
      var d = x[0], p = x[1] || { pictures: [], campaigns: {}, can_pick: false };
      (d.campaigns || []).forEach(function (c) { c.design_id = p.campaigns[String(c.id)] || null; });
      S.d = d; S.pics = p; S.error = null; if (S.cur) S.cur = camp(S.cur.id);
    }, function (e) { S.error = friendly(e); });
  }
  // Pictures from Design Studio (approved designs only, 1 Jan 2027). They stay private: HQ shows them through a short signed link.
  function pics() { return (S.pics && S.pics.pictures) || []; }
  function picOf(id) { return pics().filter(function (x) { return x.id === id; })[0] || null; }
  function picUrl(path) {
    S.urls = S.urls || {}; if (!path) return null;
    if (S.urls[path] === undefined) { S.urls[path] = null; sb.storage.from('hq-design').createSignedUrl(path, 3600).then(function (r) { if (r.data && r.data.signedUrl) { S.urls[path] = r.data.signedUrl; paint(); } }); }
    return S.urls[path];
  }
  function withPic(html, path) {
    if (!html || html.indexOf('<!--LZPIC-->') < 0) return html;
    var u = picUrl(path);
    return html.replace('<!--LZPIC-->', u ? '<img src="' + esc(u) + '" alt="" width="512" style="display:block;width:100%;max-width:512px;height:auto;border:0;border-radius:12px;margin:0 0 18px">' : '');
  }
  function camp(id) { return (S.d.campaigns || []).filter(function (c) { return String(c.id) === String(id); })[0] || null; }
  function contactOf(id) { return (S.d.contacts || []).filter(function (c) { return String(c.id) === String(id); })[0] || null; }
  function brands() { return S.d.brands || []; }
  function mainDomain() { var m = brands().filter(function (b) { return b.main_domain; })[0]; return m ? m.domain : ''; }
  function brandOf(dom) { return brands().filter(function (b) { return b.domain === dom; })[0] || brands()[0] || {}; }
  function brandName(dom) { return brandOf(dom).brand || dom || ''; }
  function aliasesFor(dom) { return (S.d.aliases || []).filter(function (a) { return !dom || a.domain === dom; }); }
  function alias(id, dom) { var l = aliasesFor(dom); return l.filter(function (a) { return a.id === id; })[0] || l.filter(function (a) { return a.is_default; })[0] || l.filter(function (a) { return /^info@/.test(a.address); })[0] || l[0] || null; }
  // an email exactly as it goes out, in a sealed frame (no scripts, no links to this page)
  function frame(html, h) { return '<iframe class="em-frame" sandbox="" referrerpolicy="no-referrer" title="Email preview" style="display:block;width:100%;height:' + (h || 520) + 'px;border:1px solid var(--line);border-radius:12px;background:#fff" srcdoc="' + esc(html) + '"></iframe>'; }
  function preview2(key, brand, subject, pre, body, design) {
    var k = key + '|' + brand + '|' + subject + '|' + pre + '|' + body + '|' + (design || '');
    if (S.prev[k] && S.prev[k].html) return S.prev[k];
    if (!S.prev[k]) { S.prev[k] = { loading: true }; rpc('email_marketing_preview', { brand_: brand, subject_: subject || '', preview_text_: pre || '', body_text_: body || '', design_: design || null }).then(function (r) { S.prev[k] = r || {}; paint(); }, function () { S.prev[k] = { failed: true }; paint(); }); }
    return S.prev[k];
  }
  function fromLine(c) { var a = alias(c && c.from_alias_id, c && c.brand_domain); return a ? a.name + ' <' + a.address + '>' : 'Your default address'; }
  function listName(t) { return t ? 'List: ' + t : 'Everyone who agreed'; }
  function when(v) { if (!v) return ''; var d = new Date(v); return d.toLocaleString('en-GB', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' }); }
  function pill(map, v) { var x = map[v] || [v, '']; return H().pill(x[0], x[1]); }
  function isHome() { return S.view === 'home'; }
  function paint() { var e = root(); if (H()) H().head('emailmarketing', !isHome()); if (e) e.innerHTML = render(); }
  function go(v) { S.view = v; S.note = ''; S.confirm = null; paint(); window.scrollTo(0, 0); }
  function loadOu() { return rpc('ou_context').then(function (d) { S.ou = d; S.ouErr = null; }, function (e) { S.ouErr = friendly(e); }); }
  function open(sub) {
    S.view = ['contacts', 'campaigns', 'brands', 'orders'].indexOf(sub) >= 0 ? sub : 'home'; if (S.view === 'orders') loadOu().then(paint); S.cur = null; S.edit = null; S.contact = null; S.confirm = null; S.note = '';
    var e = root(); if (e && !S.d) e.innerHTML = '<p class="muted">Loading Email Marketing…</p>';
    load().then(paint);
  }
  function b() { return S.d.budget || {}; }
  function daysFor(n) { var x = b(), per = Math.max(1, (x.day_limit || 100) - (x.reserve || 10)); var today = x.campaign_left || 0; if (n <= today) return 0; return Math.ceil((n - today) / per); }
  function spread(n) { var d = daysFor(n); return d === 0 ? (n === 1 ? 'It can go today.' : 'All ' + n + ' can go today.') : (b().campaign_left || 0) + ' go today and the rest over about ' + d + ' more day' + (d === 1 ? '' : 's') + ', to stay inside the free plan.'; }
  function backBtn(label, view) { return '<button type="button" class="btn small ghost" data-em-go="' + view + '">' + esc(label) + '</button>'; }
  function msg() { return S.note ? '<p class="msg" role="status" style="margin:0">' + esc(S.note) + '</p>' : ''; }

  function setup() {
    if (S.d.ready) return '';
    return '<div class="card stack" style="gap:6px;border-color:#E2A97F"><strong>Connect email first</strong><p style="margin:0;font-size:14px">' + (S.d.can_send ?
      'In Resend (resend.com, free): API Keys, then Create API key with <b>Full access</b>. Paste it in Settings, AI &amp; Integrations, Resend.' : 'The owner connects Resend in Settings, AI &amp; Integrations.') + '</p></div>';
  }
  function allowance() {
    var bs = brands().length ? brands() : [{ brand: 'HQ', budget: b() }];
    return bs.map(function (br) {
      var x = br.budget || {};
      return (bs.length > 1 ? '<p style="margin:6px 0 4px;font-weight:700">' + esc(br.brand) + (br.ready === false ? ' <span class="muted" style="font-weight:400">· not connected yet</span>' : '') + '</p>' : '') +
        H().stats([{ label: 'Sent today', value: (x.day_used || 0) + ' of ' + (x.day_limit || 100) }, { label: 'Sent this month', value: (x.month_used || 0) + ' of ' + (x.month_limit || 3000) },
          { label: 'Room for campaigns today', value: String(x.campaign_left || 0), tone: x.campaign_left ? '' : 'warn' }, { label: 'Waiting to go', value: String(x.queued || 0), tone: x.queued ? 'warn' : '' }]);
    }).join('') + (bs.length > 1 ? '<p class="muted" style="margin:6px 0 0;font-size:12.5px">Each company has its own free Resend account, so one company\u2019s emails never use up the other\u2019s.</p>' : '');
  }

  function home() {
    var d = S.d, st = d.stats || {}, live = (d.campaigns || []).filter(function (c) { return c.status !== 'archived'; }), rows = live.slice(0, 5), starts = [];
    starts.push({ attrs: 'data-em-go="campaigns"', icon: 'doc', title: 'Campaigns', help: 'Write, test and send an email to your list.', count: live.length });
    if (d.can_manage) starts.push({ attrs: 'data-em-new', icon: 'plus', title: 'New campaign', help: 'Start a new email.' });
    if (d.can_manage) starts.push({ attrs: 'data-em-go="contacts"', icon: 'person', title: 'People and lists', help: 'Who agreed to get your emails.', count: st.subscribed || 0 });
    starts.push({ attrs: 'data-em-go="brands"', icon: 'spark', title: 'Brand kits', help: 'Logo, colours and footer each company\u2019s emails wear.', count: brands().length });
    starts.push({ attrs: 'data-em-go="orders"', icon: 'inbox', title: 'Order updates', help: 'Emails that tell buyers where their order is.' });
    return H().page({ title: 'Email Marketing', action: d.can_manage ? { label: 'New', attrs: 'data-em-new' } : null,
      lead: 'Send email campaigns, in each company\u2019s own look, to people who agreed to hear from it.', starts: starts, msgId: 'em-msg',
      sections: [{ title: 'Latest campaigns', link: rows.length ? { label: 'See all', attrs: 'data-em-go="campaigns"' } : null,
          html: setup() + (rows.length ? H().list(rows.map(item)) : H().empty('doc', 'No campaigns yet.', d.can_manage ? 'Press New to write your first one.' : '')) },
        { title: 'Free sending allowance', html: allowance() },
        { title: 'Your people', html: H().stats([{ label: 'Agreed', value: String(st.subscribed || 0), attrs: 'data-em-go="contacts"' }, { label: 'Waiting for their OK', value: String(st.pending || 0), tone: st.pending ? 'warn' : '', attrs: 'data-em-go="contacts"' },
          { label: 'Unsubscribed', value: String(st.unsubscribed || 0), attrs: 'data-em-go="contacts"' }, { label: 'All contacts', value: String(st.contacts || 0), attrs: 'data-em-go="contacts"' }]) }],
      foot: 'Only people marked as agreed get campaigns. Every email has an unsubscribe link.' });
  }
  function item(c) {
    var s = c.stats || {}, sub = c.status === 'sent' || c.status === 'sending' ? (s.sent || 0) + ' sent' + (s.opened ? ', ' + s.opened + ' opened' : '') + (s.queued ? ', ' + s.queued + ' waiting' : '')
      : c.status === 'scheduled' ? 'Goes ' + when(c.scheduled_at) : (c.subject || 'No subject yet') + ' · ' + c.eligible_count + ' people';
    return { attrs: 'data-em-open="' + c.id + '"', title: c.name, pill: pill(ST, c.status), sub: (brands().length > 1 ? brandName(c.brand_domain) + ' · ' : '') + sub };
  }

  function campaignsView() {
    var rows = (S.d.campaigns || []).filter(function (c) { return S.list === 'archived' ? c.status === 'archived' : c.status !== 'archived'; });
    return backBtn('Back', 'home') + '<div class="row" style="justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap"><h3 style="margin:0">Campaigns</h3>' +
      (S.d.can_manage ? '<button type="button" class="btn small" data-em-new>New campaign</button>' : '') + '</div>' +
      '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Show campaigns"><button type="button" class="btn small ' + (S.list === 'archived' ? 'ghost' : '') + '" data-em-filter="">Current</button><button type="button" class="btn small ' + (S.list === 'archived' ? '' : 'ghost') + '" data-em-filter="archived">Archived</button></div>' +
      (rows.length ? H().list(rows.map(item)) : '<div class="card"><p class="muted" style="margin:0">' + (S.list === 'archived' ? 'Nothing archived.' : 'No campaigns yet.') + '</p></div>');
  }

  // What the email looks like: the same HTML the campaign-send function sends, in the company's brand kit.
  function preview(c) {
    var p = preview2('c' + c.id, c.brand_domain || mainDomain(), c.subject, c.preview_text, c.body_text, c.design_id);
    if (p.html) return '<div class="muted" style="font-size:12.5px;margin:0 0 6px;overflow-wrap:anywhere">From ' + esc(fromLine(c)) + '<br><b style="color:var(--text)">' + esc(p.subject || c.subject || 'No subject yet') + '</b></div>' + frame(withPic(p.html, p.picture_path), c.design_id ? 760 : 560);
    return plainPreview(c);
  }
  function plainPreview(c) {
    var name = 'Ama', body = String(c.body_text || '').split('{name}').join(name);
    var paras = body.replace(/\r\n/g, '\n').split(/\n{2,}/).map(function (p) { return p.trim(); }).filter(Boolean).map(function (p) { return '<p style="margin:0 0 12px;line-height:1.55;white-space:pre-wrap;overflow-wrap:anywhere">' + esc(p) + '</p>'; }).join('');
    var a = alias(c.from_alias_id);
    return '<div style="background:#f6f1e7;border-radius:14px;padding:12px">' +
      '<div style="font-size:12.5px;color:#7d6f60;margin:0 0 8px;overflow-wrap:anywhere">From ' + esc(fromLine(c)) + '<br><b style="color:#2b2118">' + esc(String(c.subject || '').split('{name}').join(name) || 'No subject yet') + '</b></div>' +
      '<div style="background:#fff;border-radius:12px;padding:16px;font-size:15px;color:#2b2118">' + (paras || '<p class="muted" style="margin:0">No message yet.</p>') + '</div>' +
      '<p style="font-size:11.5px;color:#7d6f60;margin:8px 4px 0">You get this email because you agreed to hear from ' + esc(a ? a.name : 'Lytmoz') + '. <u>Unsubscribe</u></p></div>';
  }
  function campaignView() {
    var c = S.cur, d = S.d, s = c.stats || {}, open = ['draft', 'ready', 'cancelled'].indexOf(c.status) >= 0, rows = [], went = c.status === 'sent' || c.status === 'sending';
    var h = backBtn('Back', 'campaigns') + '<article class="card stack" style="gap:10px"><div class="row" style="justify-content:space-between;gap:8px;align-items:center"><h3 style="margin:0;overflow-wrap:anywhere">' + esc(c.name) + '</h3>' + pill(ST, c.status) + '</div>' +
      '<div class="muted" style="font-size:13.5px;overflow-wrap:anywhere">' + (brands().length > 1 ? '<div><b>Company:</b> ' + esc(brandName(c.brand_domain)) + '</div>' : '') + '<div><b>To:</b> ' + esc(listName(c.audience_tag)) + ' · ' + (went ? (s.total || 0) + ' ' + ((s.total || 0) === 1 ? 'person' : 'people') : c.eligible_count + ' ' + (c.eligible_count === 1 ? 'person' : 'people') + ' agreed') + '</div>' +
      (c.scheduled_at && c.status === 'scheduled' ? '<div><b>Goes:</b> ' + esc(when(c.scheduled_at)) + '</div>' : '') + (c.finished_at ? '<div><b>Finished:</b> ' + esc(when(c.finished_at)) + '</div>' : '') + '</div>';
    if (c.status === 'sent' || c.status === 'sending') {
      h += H().stats([{ label: 'Sent', value: String(s.sent || 0) }, { label: 'Delivered', value: String(s.delivered || 0) }, { label: 'Opened', value: String(s.opened || 0) },
        { label: c.status === 'sending' ? 'Waiting to go' : 'Not sent', value: String(c.status === 'sending' ? (s.queued || 0) : (s.failed || 0) + (s.skipped || 0)), tone: (s.failed || 0) ? 'bad' : '' }]) +
        ((s.bounced || s.complained) ? '<p class="muted" style="margin:0;font-size:13px">' + (s.bounced || 0) + ' bounced and ' + (s.complained || 0) + ' marked it as spam. They will not get campaigns again.</p>' : '') +
        '<p class="muted" style="margin:0;font-size:12.5px">Results come from Resend and update every 10 minutes for 7 days. Opens show only if open tracking is on for your domain in Resend.</p>';
    }
    h += preview(c);
    if (c.test_ok) h += '<p class="msg" style="margin:0">Test sent to ' + esc(c.test_to || 'you') + ', ' + esc(when(c.test_sent_at)) + '.</p>';
    else if (open && c.test_sent_at) h += '<p class="muted" style="margin:0;font-size:13px">You changed the email after the last test. Send yourself a new test first.</p>';
    if (S.confirm === 'send') h += confirmBox(c);
    else if (S.confirm === 'schedule') h += scheduleBox(c);
    else {
      if (open && d.can_send && d.ready) {
        rows.push('<button type="button" class="btn small ' + (c.test_ok ? 'ghost' : '') + '" data-em-test' + (S.busy ? ' disabled' : '') + '>' + (S.busy ? 'Sending test…' : c.test_ok ? 'Send another test' : 'Send me a test') + '</button>');
        if (c.test_ok && c.eligible_count) rows.push('<button type="button" class="btn small" data-em-confirm="send">Send to ' + c.eligible_count + '</button><button type="button" class="btn small ghost" data-em-confirm="schedule">Schedule</button>');
      }
      if (open && d.can_manage) rows.push('<button type="button" class="btn small ghost" data-em-edit>Edit</button>');
      if ((c.status === 'scheduled' || c.status === 'sending') && d.can_send) rows.push('<button type="button" class="btn small ghost" data-em-stop>' + (c.status === 'scheduled' ? 'Cancel the schedule' : 'Stop sending') + '</button>');
      if (d.can_manage && (c.status === 'sent' || open)) rows.push('<button type="button" class="btn small ghost" data-em-copy>Make a copy</button>');
      if (d.can_manage && open) rows.push('<button type="button" class="btn small ghost" data-em-archive>Archive</button>');
      if (rows.length) h += '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Campaign actions">' + rows.join('') + '</div>';
      if (open && !d.can_send) h += '<p class="muted" style="margin:0;font-size:13px">Someone with the right \u201cSend email campaigns\u201d sends the test and presses Send. The owner gives that right in Position catalogue.</p>';
      if (open && d.can_send && !c.eligible_count) h += '<p class="muted" style="margin:0;font-size:13px">Nobody in this list has agreed to get emails yet. Mark people as agreed in People and lists.</p>';
    }
    return h + msg() + '</article>';
  }
  function confirmBox(c) {
    return '<div class="card stack" style="gap:8px;border-color:#E2A97F"><strong>Send \u201c' + esc(c.name) + '\u201d to ' + c.eligible_count + ' ' + (c.eligible_count === 1 ? 'person' : 'people') + '?</strong>' +
      '<p style="margin:0;font-size:14px">' + esc(spread(c.eligible_count)) + ' An email cannot be taken back once it goes.</p>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn" data-em-send' + (S.busy ? ' disabled' : '') + '>' + (S.busy ? 'Starting…' : 'Yes, send it') + '</button><button type="button" class="btn ghost" data-em-confirm="">Not now</button></div></div>';
  }
  function localInput(d) { return new Date(d.getTime() - d.getTimezoneOffset() * 60e3).toISOString().slice(0, 16); }
  function scheduleBox(c) {
    var t = new Date(Date.now() + 3600e3); t.setMinutes(0, 0, 0);
    return '<form id="em-schedule" class="card stack" style="gap:8px;border-color:#E2A97F"><strong>When should it go?</strong>' +
      '<label>Day and time<input type="datetime-local" name="at" required value="' + localInput(t) + '" min="' + localInput(new Date()) + '"></label>' +
      '<p class="muted" style="margin:0;font-size:13px">It goes to everyone in the list who has agreed by then (' + c.eligible_count + ' people today).' + (c.eligible_count > 90 ? ' Larger lists go over a few days.' : '') + '</p>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn" type="submit"' + (S.busy ? ' disabled' : '') + '>Schedule it</button><button type="button" class="btn ghost" data-em-confirm="">Not now</button></div></form>';
  }

  function picField(c) {
    var list = pics(), cur = S.picPick !== undefined ? S.picPick : (c.design_id || null), p = picOf(cur), u = p ? picUrl(p.thumb_path || p.path) : null;
    if (!list.length) return '<p class="muted" style="margin:0;font-size:13px">A picture from Design Studio can go at the top of the email. None is approved yet: approve a design in Creative Hub, Design Studio, then come back.</p>';
    return '<label>Picture at the top <span class="muted" style="font-weight:400">\u00b7 optional, approved designs from Design Studio</span><select name="design" data-em-pic>' +
      '<option value="">No picture</option>' + list.map(function (x) { return '<option value="' + x.id + '"' + (x.id === cur ? ' selected' : '') + '>' + esc(x.title) + '</option>'; }).join('') + '</select></label>' +
      (p ? '<div class="row" style="gap:10px;align-items:center">' + (u ? '<img src="' + esc(u) + '" alt="" style="width:72px;height:72px;object-fit:cover;border-radius:10px;border:1px solid var(--line)">' : '<span class="muted" style="font-size:13px">Loading the picture\u2026</span>') +
        '<span class="muted" style="font-size:13px">It shows above the message, in every email of this campaign.</span></div>' : '');
  }
  function campaignForm() {
    var c = S.edit || {}, d = S.d, dom = c.brand_domain || mainDomain(), lists = (d.lists || []).filter(function (l) { return !l.brand_domain || l.brand_domain === dom; });
    var al = aliasesFor(dom), dflt = alias(null, dom), pick = (al.filter(function (a) { return a.id === c.from_alias_id; })[0] || dflt || {}).id;
    return backBtn('Cancel', c.id ? 'campaign' : 'campaigns') + '<form id="em-campaign-form" class="card stack" style="gap:10px" autocomplete="off"><strong>' + (c.id ? 'Edit campaign' : 'New campaign') + '</strong>' +
      (brands().length > 1 ? '<label>Company<select name="brand" data-em-brand-pick>' + brands().map(function (x) { return '<option value="' + esc(x.domain) + '"' + (x.domain === dom ? ' selected' : '') + '>' + esc(x.brand) + '</option>'; }).join('') + '</select></label>' +
        '<p class="muted" style="margin:-4px 0 0;font-size:12.5px">The email wears this company\u2019s brand kit and goes only to people who agreed to hear from it.</p>' : '') +
      '<label>Name (only HQ sees this)<input name="name" required minlength="2" maxlength="140" value="' + esc(c.name || '') + '" placeholder="January offer"></label>' +
      (al.length > 1 ? '<label>From<select name="from_alias">' + al.map(function (a) { return '<option value="' + a.id + '"' + (a.id === pick ? ' selected' : '') + '>' + esc(a.name + ' <' + a.address + '>') + '</option>'; }).join('') + '</select></label>'
        : '<p class="muted" style="margin:0;font-size:13px">From ' + esc(al[0] ? al[0].name + ' <' + al[0].address + '>' : 'your default address') + '</p>') +
      '<label>Who gets it<select name="tag"><option value="">Everyone who agreed</option>' + lists.map(function (l) { return '<option value="' + esc(l.tag) + '"' + (l.tag === c.audience_tag ? ' selected' : '') + '>' + esc(l.tag) + ' (' + l.agreed + ' agreed)</option>'; }).join('') + '</select></label>' +
      '<label>Subject<input name="subject" required maxlength="200" value="' + esc(c.subject || '') + '"></label>' +
      '<label>Preview line <span class="muted" style="font-weight:400">· optional, shown after the subject in the inbox</span><input name="preview" maxlength="240" value="' + esc(c.preview_text || '') + '"></label>' +
      picField(c) +
      '<label>Message<textarea name="body" required rows="10" maxlength="30000">' + esc(c.body_text || '') + '</textarea></label>' +
      '<p class="muted" style="margin:0;font-size:12.5px">Write {name} where you want the person\u2019s first name. Leave an empty line between paragraphs. Web links become clickable. The unsubscribe line is added for you.</p>' +
      '<div class="row" style="gap:8px;align-items:center"><button class="btn" type="submit">Save</button></div>' + msg() + '</form>';
  }

  function contactsView() {
    var rows = S.d.contacts || [], lists = S.d.lists || [], f = S.list === 'archived' ? '' : S.list;
    var cb = S.cbrand || '', shown = rows.filter(function (c) { return (!f || (c.tags || []).indexOf(f) >= 0) && (!cb || c.brand_domain === cb); });
    if (cb) lists = lists.filter(function (l) { return l.brand_domain === cb; });
    var chip = function (k, l) { return '<button type="button" class="btn small ' + ((f || '') === k ? '' : 'ghost') + '" data-em-filter="' + esc(k) + '">' + esc(l) + '</button>'; };
    return backBtn('Back', 'home') + '<div class="row" style="justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap"><h3 style="margin:0">People and lists</h3>' +
      '<div class="row" style="gap:6px;flex-wrap:wrap"><button type="button" class="btn small" data-em-contact-new>Add a person</button><button type="button" class="btn small ghost" data-em-clients' + (S.busy ? ' disabled' : '') + '>Bring in HQ clients</button></div></div>' +
      '<p class="muted" style="margin:0;font-size:13.5px">Mark someone as agreed only when they said yes to getting your emails, and write down how. Clients you bring in wait for their OK and get nothing until then.</p>' + msg() +
      (brands().length > 1 ? '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Show company"><button type="button" class="btn small ' + (cb ? 'ghost' : '') + '" data-em-cbrand="">All companies</button>' +
        brands().map(function (x) { return '<button type="button" class="btn small ' + (cb === x.domain ? '' : 'ghost') + '" data-em-cbrand="' + esc(x.domain) + '">' + esc(x.brand) + '</button>'; }).join('') + '</div>' : '') +
      (lists.length > 5 ? '<label style="max-width:360px">Show list<select data-em-listpick><option value="">Everyone</option>' + lists.map(function (l) { return '<option value="' + esc(l.tag) + '"' + (f === l.tag ? ' selected' : '') + '>' + esc(l.tag + ' (' + l.contacts + ')') + '</option>'; }).join('') + '</select></label>'
        : lists.length ? '<div class=\"row mk-xrow lz-scrollrow\" role=\"toolbar\" aria-label="Show list">' + chip('', 'Everyone') + lists.map(function (l) { return chip(l.tag, l.tag + ' (' + l.contacts + ')'); }).join('') + '</div>' : '') +
      (shown.length ? H().list(shown.map(function (c) { return { attrs: 'data-em-contact="' + c.id + '"', title: c.display_name || c.email, pill: pill(CS, c.consent_status), sub: (brands().length > 1 ? brandName(c.brand_domain) + ' · ' : '') + (c.display_name ? c.email + ' · ' : '') + ((c.tags || []).join(', ') || 'No list') }; }))
        : '<div class="card"><p class="muted" style="margin:0">No people yet.</p></div>');
  }
  function contactForm() {
    var c = S.contact || {}, today = new Date().toISOString().slice(0, 10), st = c.consent_status || 'pending';
    var opt = function (v, l, help) { return '<label style="display:flex;flex-direction:row;justify-content:flex-start;align-items:flex-start;gap:10px;font-weight:400;text-align:left;margin:0"><input type="radio" name="status" value="' + v + '"' + (st === v ? ' checked' : '') + ' style="width:20px;height:20px;flex:none;margin:2px 0 0"><span><b>' + l + '</b><br><small class="muted">' + help + '</small></span></label>'; };
    var extra = st === 'bounced' || st === 'complaint' ? opt(st, CS[st][0], 'They get nothing.') : '';
    return backBtn('Cancel', 'contacts') + '<form id="em-contact-form" class="card stack" style="gap:10px" autocomplete="off"><strong>' + (c.id ? 'Edit person' : 'Add a person') + '</strong>' +
      (brands().length > 1 ? '<label>Agreed to hear from<select name="brand">' + brands().map(function (x) { var dm = c.brand_domain || S.cbrand || mainDomain(); return '<option value="' + esc(x.domain) + '"' + (x.domain === dm ? ' selected' : '') + '>' + esc(x.brand) + '</option>'; }).join('') + '</select></label>' : '') +
      '<label>Email<input name="email" type="email" required maxlength="254" value="' + esc(c.email || '') + '" inputmode="email" autocapitalize="none"></label>' +
      '<label>Name<input name="name" maxlength="160" value="' + esc(c.display_name || '') + '"></label>' +
      '<label>Lists <span class="muted" style="font-weight:400">· separate with commas</span><input name="tags" maxlength="400" value="' + esc((c.tags || []).join(', ')) + '" placeholder="clients, newsletter"></label>' +
      '<fieldset class="stack" style="gap:8px;border:1px solid var(--line);border-radius:10px;padding:10px"><legend style="padding:0 4px">Did they agree to get your emails?</legend>' +
      opt('subscribed', 'Yes, they agreed', 'They get campaigns.') + opt('pending', 'Not yet', 'They get nothing until they agree.') + opt('unsubscribed', 'They asked to stop', 'They get nothing.') + extra + '</fieldset>' +
      '<label>How did they agree, or ask to stop?<input name="source" maxlength="240" value="' + esc(c.consent_source || '') + '" placeholder="Signed up on the website form"></label>' +
      '<label>When did they agree?<input type="date" name="at" max="' + today + '" value="' + esc(c.consented_at ? String(c.consented_at).slice(0, 10) : today) + '"></label>' +
      '<div class="row" style="gap:8px;align-items:center"><button class="btn" type="submit">Save</button></div>' + msg() + '</form>';
  }

  // ---------- brand kits ----------
  function swatches(k) { return '<div class="row" style="gap:6px;flex-wrap:wrap" aria-label="Colours">' + COLS.map(function (c) { return '<span title="' + esc(c[1] + ' ' + k[c[0]]) + '" style="width:28px;height:28px;border-radius:8px;border:1px solid rgba(0,0,0,.15);background:' + esc(k[c[0]]) + '"></span>'; }).join('') + '</div>'; }
  function kitHead(k) {
    return '<div class="row" style="gap:10px;align-items:center">' + (/^https:\/\//.test(k.logo_url || '') ? '<img src="' + esc(k.logo_url) + '" alt="" width="40" height="40" style="width:40px;height:40px;border-radius:10px;background:#fff;object-fit:contain">' : '') +
      '<span style="font:700 21px/1 ' + esc(k.heading_font) + ',Georgia,serif;letter-spacing:.06em;color:' + esc(k.main) + ';background:' + esc(k.background) + ';padding:8px 10px;border-radius:10px">' + esc(k.wordmark || k.brand) + '</span></div>';
  }
  function brandsView() {
    var d = S.d;
    return backBtn('Back', 'home') + '<h3 style="margin:0">Brand kits</h3>' +
      '<p class="muted" style="margin:0;font-size:13.5px">Every campaign and order update wears its company\u2019s kit. Change the kit once and every email after that follows.</p>' + msg() +
      brands().map(function (k) {
        var froms = aliasesFor(k.domain).map(function (a) { return a.address; });
        return '<article class="card stack" style="gap:10px">' + '<div class="row" style="justify-content:space-between;gap:8px;align-items:center;flex-wrap:wrap">' + kitHead(k) +
          (k.ready ? H().pill('Email connected', 'green') : H().pill('Not connected', 'amber')) + '</div>' + swatches(k) +
          '<div class="muted" style="font-size:13.5px;overflow-wrap:anywhere"><div><b>Fonts:</b> ' + esc(k.heading_font) + ' for headings, ' + esc(k.body_font) + ' for words</div>' +
          '<div><b>Buttons:</b> ' + (k.button === 'outline' ? 'outlined in ' + esc(k.main) : 'filled ' + esc(k.main)) + '</div>' +
          '<div><b>Sends from:</b> ' + esc(froms.join(', ') || 'no address yet') + '</div>' +
          (k.contact ? '<div><b>Contact line:</b> ' + esc(k.contact) + '</div>' : '') + (k.footer ? '<div><b>Footer:</b> ' + esc(k.footer) + '</div>' : '') + '</div>' +
          '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-em-sample="' + esc(k.domain) + '">See a sample email</button>' +
          (d.can_brand ? '<button type="button" class="btn small ghost" data-em-kit="' + esc(k.domain) + '">Edit the kit</button>' : '') + '</div></article>';
      }).join('') + (d.can_brand ? '' : '<p class="muted" style="margin:0;font-size:13px">The owner, Email Marketing managers and Design Studio template managers change brand kits.</p>');
  }
  function sampleView() {
    var k = brandOf(S.sample), body = 'Hi {name},\n\nThis is how ' + (k.brand || '') + '\u2019s emails look. Your words go here, with links like ' + (k.website || 'https://example.com') + ' made clickable.\n\nThank you for being with us.';
    var p = preview2('sample', k.domain, 'A note from ' + (k.brand || ''), '', body);
    return backBtn('Back', 'brands') + '<h3 style="margin:0">' + esc(k.brand) + ' sample email</h3>' + (p.html ? frame(p.html, 560) : '<p class="muted">' + (p.failed ? 'Could not load the sample.' : 'Loading the sample\u2026') + '</p>');
  }
  function brandForm() {
    var k = S.kit || brandOf(S.sample), col = function (c) { return '<label style="display:flex;align-items:center;gap:10px;font-weight:400"><input type="color" name="c_' + c[0] + '" value="' + esc(String(k[c[0]] || '#000000').toLowerCase()) + '" style="width:48px;height:40px;padding:2px;flex:none"><span><b>' + esc(c[1]) + '</b><br><small class="muted">' + esc(c[2]) + '</small></span></label>'; };
    var rad = function (v, l) { return '<label style="display:flex;flex-direction:row;align-items:center;gap:8px;font-weight:400;margin:0"><input type="radio" name="button" value="' + v + '"' + (k.button === v ? ' checked' : '') + ' style="width:20px;height:20px;flex:none">' + l + '</label>'; };
    return backBtn('Cancel', 'brands') + '<form id="em-kit-form" class="card stack" style="gap:10px" autocomplete="off"><strong>' + esc(k.brand) + ' brand kit</strong>' +
      '<label>Kit name<input name="name" required minlength="2" maxlength="80" value="' + esc(k.brand) + '"></label>' +
      '<label>Name shown at the top of emails<input name="wordmark" required maxlength="40" value="' + esc(k.wordmark || k.brand) + '"></label>' +
      '<label>Logo <span class="muted" style="font-weight:400">· a picture\u2019s web address, starting https://</span><input name="logo_url" maxlength="300" inputmode="url" value="' + esc(k.logo_url || '') + '"></label>' +
      '<fieldset class="stack" style="gap:8px;border:1px solid var(--line);border-radius:10px;padding:10px"><legend style="padding:0 4px">Colours</legend>' + COLS.map(col).join('') + '</fieldset>' +
      '<fieldset class="row" style="gap:16px;border:1px solid var(--line);border-radius:10px;padding:10px;flex-wrap:wrap"><legend style="padding:0 4px">Buttons</legend>' + rad('outline', 'Outlined') + rad('filled', 'Filled') + '</fieldset>' +
      '<label>Heading font<input name="heading_font" required maxlength="40" value="' + esc(k.heading_font) + '"></label>' +
      '<label>Text font<input name="body_font" required maxlength="40" value="' + esc(k.body_font) + '"></label>' +
      '<p class="muted" style="margin:-4px 0 0;font-size:12.5px">Mail apps show only common fonts. Georgia and Arial look the same everywhere; others fall back to them.</p>' +
      '<label>Website<input name="website" maxlength="200" inputmode="url" value="' + esc(k.website || '') + '"></label>' +
      '<label>WhatsApp number<input name="whatsapp" maxlength="30" inputmode="tel" value="' + esc(k.whatsapp || '') + '"></label>' +
      '<label>Contact line<input name="contact" maxlength="200" value="' + esc(k.contact || '') + '"></label>' +
      '<label>Footer<input name="footer" maxlength="200" value="' + esc(k.footer || '') + '"></label>' +
      '<div class="row" style="gap:8px;align-items:center"><button class="btn" type="submit"' + (S.busy ? ' disabled' : '') + '>Save the kit</button></div>' + msg() + '</form>';
  }

  // ---------- order updates for buyers ----------
  function ouBiz() { return (S.ou && S.ou.businesses) || []; }
  function ordersView() {
    var h = backBtn('Back', 'home') + '<h3 style="margin:0">Order updates</h3>' + msg();
    if (S.ouErr) return h + '<p class="msg err">' + esc(S.ouErr) + '</p>';
    if (!S.ou) return h + '<p class="muted">Loading\u2026</p>';
    if (!ouBiz().length) return h + '<div class="card"><p class="muted" style="margin:0">Nothing here for your account.</p></div>';
    return h + ouBiz().map(function (o) {
      var a = o.allowance || {}, c = o.counts || {}, from = o.from || ('support@' + (o.brand && o.brand.domain));
      var x = '<article class="card stack" style="gap:10px"><div class="row" style="justify-content:space-between;gap:8px;align-items:center;flex-wrap:wrap">' + kitHead(o.brand || {}) + (o.enabled ? H().pill('On', 'green') : H().pill('Off', '')) + '</div>';
      x += o.enabled ? '<p style="margin:0">Buyers who give an email at checkout get an email at each step, from <b>' + esc(from) + '</b>, with a link to follow their order. On since ' + esc(when(o.enabled_at)) + '.</p>'
        : '<p style="margin:0">Off: buyers get no emails yet. When it is on, each buyer who gives an email at checkout gets one at each step below, from <b>' + esc(from) + '</b>, with a link to follow their order. Orders placed before it is switched on get nothing.</p>';
      x += H().stats([{ label: 'Order updates today', value: String(a.updates_today || 0) + ' of ' + (o.day_cap || 40) }, { label: o.name + ' emails today', value: (a.day_used || 0) + ' of ' + (a.day_limit || 100) },
        { label: 'Waiting to go', value: String(c.waiting || 0), tone: c.waiting ? 'warn' : '' }, { label: 'Did not go', value: String(c.failed || 0), tone: c.failed ? 'bad' : '' }]);
      x += '<p class="muted" style="margin:0;font-size:12.5px">' + esc(o.name) + ' has its own free Resend allowance: 100 emails a day for its campaigns, inbox replies and order updates together. Order updates stop at ' + (o.day_cap || 40) + ' a day so replies always have room; the rest wait for the next day.</p>';
      x += '<p style="margin:4px 0 0;font-weight:700">What buyers get</p>' + H().list(STAGES.filter(function (st) { return (o.stages || []).indexOf(st[0]) >= 0; }).map(function (st) {
        var p = (o.previews || {})[st[0]] || {}; return { attrs: 'data-em-oup="' + esc(o.business) + ':' + st[0] + '"', title: st[1], sub: p.subject || '' }; }));
      if ((o.recent || []).length) x += '<p style="margin:4px 0 0;font-weight:700">Latest</p>' + H().list(o.recent.slice(0, 8).map(function (r) {
        var lab = (STAGES.filter(function (st) { return st[0] === r.stage; })[0] || [r.stage, r.stage])[1];
        return { title: 'Order #' + r.order + ': ' + lab, pill: pill({ sent: ['Sent', 'green'], queued: ['Waiting', 'amber'], sending: ['Sending', 'amber'], failed: ['Did not go', 'red'], skipped: ['Not sent', ''] }, r.status), sub: r.to + ' · ' + when(r.at) + (r.error && r.status !== 'sent' ? ' · ' + r.error : '') }; }));
      if (o.can_switch) {
        if (S.confirm === 'ou:' + o.business) x += '<div class="card stack" style="gap:8px;border-color:#E2A97F"><strong>' + (o.enabled ? 'Switch off ' + esc(o.name) + ' order updates?' : 'Switch on ' + esc(o.name) + ' order updates?') + '</strong>' +
          '<p style="margin:0;font-size:14px">' + (o.enabled ? 'Buyers stop getting emails. Emails still waiting are not sent.' : 'Real buyers start getting these emails for orders placed from now on. An email cannot be taken back once it goes.') + '</p>' +
          '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn" data-em-ouset="' + esc(o.business) + ':' + (o.enabled ? 'off' : 'on') + '"' + (S.busy ? ' disabled' : '') + '>' + (o.enabled ? 'Yes, switch off' : 'Yes, switch on') + '</button><button type="button" class="btn ghost" data-em-confirm="">Not now</button></div></div>';
        else x += '<div class="row" style="gap:8px"><button type="button" class="btn small' + (o.enabled ? ' ghost' : '') + '" data-em-confirm="ou:' + esc(o.business) + '"' + (o.ready ? '' : ' disabled') + '>' + (o.enabled ? 'Switch off' : 'Switch on') + '</button></div>' +
          (o.ready ? '' : '<p class="muted" style="margin:0;font-size:13px">Connect ' + esc(o.name) + '\u2019s Resend key first, in Email &amp; Inbox, Email addresses.</p>');
      } else x += '<p class="muted" style="margin:0;font-size:13px">The owner switches order updates on or off.</p>';
      return x + '</article>';
    }).join('');
  }
  function ouPreviewView() {
    var k = String(S.sample || '').split(':'), o = ouBiz().filter(function (x) { return x.business === k[0]; })[0] || {}, p = (o.previews || {})[k[1]] || {};
    var lab = (STAGES.filter(function (st) { return st[0] === k[1]; })[0] || ['', ''])[1];
    return backBtn('Back', 'orders') + '<h3 style="margin:0">' + esc(lab) + '</h3><div class="muted" style="font-size:12.5px;overflow-wrap:anywhere">From ' + esc(p.from || '') + '<br><b style="color:var(--text)">' + esc(p.subject || '') + '</b></div>' +
      (p.html ? frame(p.html, 600) : '<p class="muted">No preview.</p>') + '<p class="muted" style="margin:0;font-size:12.5px">A sample order. Real emails show the buyer\u2019s own items, total and tracking link.</p>';
  }

  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-em-retry>Try again</button>';
    if (!S.d || !H()) return '<p class="muted">Loading…</p>';
    if (S.view === 'campaigns') return campaignsView();
    if (S.view === 'campaign' && S.cur) return campaignView();
    if (S.view === 'edit') return campaignForm();
    if (S.view === 'contacts') return contactsView();
    if (S.view === 'contact') return contactForm();
    if (S.view === 'brands') return brandsView();
    if (S.view === 'sample') return sampleView();
    if (S.view === 'kit') return brandForm();
    if (S.view === 'orders') return ordersView();
    if (S.view === 'oupreview') return ouPreviewView();
    return home();
  }
  function after(note, view) { return load().then(function () { S.note = note || ''; if (view) S.view = view; S.busy = false; S.confirm = null; paint(); }); }
  function fail(e) { S.busy = false; S.note = friendly(e); paint(); }
  function agreedAt(day, old) {
    if (old && String(old).slice(0, 10) === day) return old;
    return day === new Date().toISOString().slice(0, 10) ? new Date().toISOString() : new Date(day + 'T12:00:00Z').toISOString();
  }

  document.addEventListener('click', function (e) {
    var t = e.target.closest('[data-em-go],[data-em-new],[data-em-open],[data-em-edit],[data-em-test],[data-em-confirm],[data-em-send],[data-em-stop],[data-em-copy],[data-em-archive],[data-em-contact-new],[data-em-contact],[data-em-clients],[data-em-filter],[data-em-retry],[data-em-cbrand],[data-em-sample],[data-em-kit],[data-em-oup],[data-em-ouset]');
    if (!t || !t.closest('[data-panel="emailmarketing"]')) return;
    var c = S.cur;
    if (t.dataset.emGo) { if (t.dataset.emGo !== 'campaign') S.list = ''; if (t.dataset.emGo === 'orders' && !S.ou) loadOu().then(paint); go(t.dataset.emGo); }
    else if (t.hasAttribute('data-em-cbrand')) { S.cbrand = t.dataset.emCbrand || ''; S.list = ''; paint(); }
    else if (t.dataset.emSample) { S.sample = t.dataset.emSample; go('sample'); }
    else if (t.dataset.emKit) { S.kit = brandOf(t.dataset.emKit); go('kit'); }
    else if (t.dataset.emOup) { S.sample = t.dataset.emOup; go('oupreview'); }
    else if (t.dataset.emOuset) { var q = t.dataset.emOuset.split(':'); S.busy = true; paint();
      rpc('ou_switch', { business_: q[0], on_: q[1] === 'on' }).then(function (r) { return loadOu().then(function () { S.busy = false; S.confirm = null; S.note = r && r.enabled ? 'Order updates are on. Buyers of new orders get emails from now on.' : 'Order updates are off.'; paint(); }); }, fail); }
    else if (t.hasAttribute('data-em-new')) { S.edit = { brand_domain: S.cbrand || mainDomain() }; S.picPick = undefined; go('edit'); }
    else if (t.dataset.emOpen) { S.cur = camp(t.dataset.emOpen); go('campaign'); }
    else if (t.hasAttribute('data-em-edit')) { S.edit = c; S.picPick = undefined; go('edit'); }
    else if (t.hasAttribute('data-em-filter')) { S.list = t.dataset.emFilter; paint(); }
    else if (t.hasAttribute('data-em-confirm')) { S.confirm = t.dataset.emConfirm || null; S.note = ''; paint(); }
    else if (t.hasAttribute('data-em-retry')) open();
    else if (t.hasAttribute('data-em-test')) { S.busy = true; S.note = ''; paint(); callFn({ action: 'test', campaign_id: c.id }).then(function (r) { return after('Test sent to ' + r.to + '. Check it looks right, then press Send.'); }, fail); }
    else if (t.hasAttribute('data-em-send')) { S.busy = true; paint(); rpc('email_marketing_send', { campaign_id_: c.id, at_: null }).then(function (r) { return after('Sending started. ' + spread(r.people)); }, fail); }
    else if (t.hasAttribute('data-em-stop')) { S.busy = true; rpc('email_marketing_cancel', { campaign_id_: c.id }).then(function (r) { return after(r.not_sent ? r.not_sent + ' emails were stopped before they went.' : 'Stopped.'); }, fail); }
    else if (t.hasAttribute('data-em-copy')) { rpc('email_marketing_campaign_save', { campaign_id_: null, name_: (c.name + ' (copy)').slice(0, 140), subject_: c.subject, preview_text_: c.preview_text || '', body_text_: c.body_text, audience_tag_: c.audience_tag || '', status_: 'draft', from_alias_: c.from_alias_id || null, brand_: c.brand_domain || null })
      .then(function (id) { return (c.design_id ? rpc('email_marketing_campaign_picture', { campaign_id_: id, design_id_: c.design_id }).catch(function () {}) : Promise.resolve()).then(function () { return id; }); })
      .then(function (id) { return load().then(function () { S.cur = camp(id); S.note = 'Copy made. Send yourself a test before sending it.'; S.view = 'campaign'; paint(); }); }, fail); }
    else if (t.hasAttribute('data-em-archive')) { rpc('email_marketing_campaign_save', { campaign_id_: c.id, name_: c.name, subject_: c.subject, preview_text_: c.preview_text || '', body_text_: c.body_text, audience_tag_: c.audience_tag || '', status_: 'archived', from_alias_: c.from_alias_id || null, brand_: c.brand_domain || null })
      .then(function () { return after('Archived.', 'campaigns'); }, fail); }
    else if (t.hasAttribute('data-em-contact-new')) { S.contact = {}; go('contact'); }
    else if (t.dataset.emContact) { S.contact = contactOf(t.dataset.emContact); go('contact'); }
    else if (t.hasAttribute('data-em-clients')) { S.busy = true; paint(); rpc('email_marketing_add_clients').then(function (n) { return after(n ? n + ' clients added to the "clients" list, waiting for their OK.' : 'All HQ clients with an email are already here.'); }, fail); }
  });

  document.addEventListener('submit', function (e) {
    var f = e.target, v;
    if (f.id === 'em-campaign-form') {
      e.preventDefault(); v = Object.fromEntries(new FormData(f)); var c = S.edit || {};
      rpc('email_marketing_campaign_save', { campaign_id_: c.id || null, name_: v.name, subject_: v.subject, preview_text_: v.preview || '', body_text_: v.body, audience_tag_: v.tag || '', status_: 'draft',
        from_alias_: v.from_alias ? Number(v.from_alias) : ((alias(null, v.brand || c.brand_domain || mainDomain()) || {}).id || null), brand_: v.brand || c.brand_domain || mainDomain() })
        .then(function (id) { var want = v.design ? Number(v.design) : null; return (want !== (c.design_id || null) ? rpc('email_marketing_campaign_picture', { campaign_id_: id, design_id_: want }) : Promise.resolve()).then(function () { return id; }); })
        .then(function (id) { S.picPick = undefined; return load().then(function () { S.cur = camp(id); S.edit = null; S.view = 'campaign'; S.note = 'Saved. Send yourself a test next.'; paint(); }); }, fail);
    } else if (f.id === 'em-schedule') {
      e.preventDefault(); v = new FormData(f).get('at'); var at = new Date(v);
      if (isNaN(at) || at.getTime() < Date.now() + 120e3) { S.note = 'Choose a time at least a few minutes from now.'; paint(); return; }
      S.busy = true; rpc('email_marketing_send', { campaign_id_: S.cur.id, at_: at.toISOString() }).then(function (r) { return after('Scheduled for ' + when(r.at) + '. It goes to everyone who has agreed by then.'); }, fail);
    } else if (f.id === 'em-contact-form') {
      e.preventDefault(); v = Object.fromEntries(new FormData(f)); var p = S.contact || {};
      var tags = String(v.tags || '').split(',').map(function (x) { return x.trim().toLowerCase(); }).filter(Boolean).filter(function (x, i, a) { return a.indexOf(x) === i; });
      rpc('email_marketing_contact_save', { contact_id_: p.id || null, email_: v.email, name_: v.name || '', tags_: tags, consent_status_: v.status, consent_source_: v.source || '',
        consented_at_: v.status === 'subscribed' ? agreedAt(v.at, p.consented_at) : null, brand_: v.brand || p.brand_domain || S.cbrand || mainDomain() })
        .then(function () { return after('Saved.', 'contacts'); }, fail);
    }
  });

  // picking another company in the campaign form keeps what was typed and shows that company's addresses and lists
  document.addEventListener('change', function (e) { // a long list of lists shows as a dropdown (1 Jan 2027)
    var t = e.target; if (t && t.hasAttribute && t.hasAttribute('data-em-listpick')) { S.list = t.value; paint(); }
    if (t && t.hasAttribute && t.hasAttribute('data-em-pic')) { var f = t.form, v = Object.fromEntries(new FormData(f)); S.edit = Object.assign({}, S.edit || {}, { name: v.name, subject: v.subject, preview_text: v.preview, body_text: v.body, audience_tag: v.tag || '' }); S.picPick = v.design ? Number(v.design) : null; paint(); }
  });
  document.addEventListener('change', function (e) {
    var t = e.target; if (!t || !t.hasAttribute || !t.hasAttribute('data-em-brand-pick')) return;
    var f = t.form, v = Object.fromEntries(new FormData(f)), c = S.edit || {};
    S.edit = Object.assign({}, c, { brand_domain: v.brand, name: v.name, subject: v.subject, preview_text: v.preview, body_text: v.body, audience_tag: '', from_alias_id: null }); paint();
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'em-kit-form') return;
    e.preventDefault(); var v = Object.fromEntries(new FormData(f)), k = S.kit || {}, st = {};
    COLS.forEach(function (c) { st[c[0]] = v['c_' + c[0]]; });
    st.button = v.button || 'outline'; st.logo_url = (v.logo_url || '').trim(); st.wordmark = (v.wordmark || '').trim(); st.website = (v.website || '').trim(); st.whatsapp = (v.whatsapp || '').trim(); st.footer = (v.footer || '').trim();
    S.busy = true; paint();
    rpc('email_brand_save', { domain_: k.domain, name_: v.name, style_: st, heading_font_: (v.heading_font || '').trim(), body_font_: (v.body_font || '').trim(), contact_: (v.contact || '').trim() })
      .then(function () { S.prev = {}; return after('Saved. Every email from ' + (k.brand || 'this company') + ' now wears this kit.', 'brands'); }, fail);
  });

  window.LZEmailMarketing = { open: open };
})();
