// App 7 — Appraisals: review cycles. Each person writes a self-review; their manager writes a review with goals and a
// 1–5 rating beside facts from HQ (tasks, attendance, courses); the person reads and acknowledges it. Only the person,
// their manager, HR (appraisals.manage) and the owner see a review. A completed review cannot be changed.
// Probation (25 Dec 2026): when a person's end of probation is set, their manager writes a probation review in the last
// 2 weeks: confirm (with a confirmation letter), extend (at most 6 months in all) or not confirmed. The person acknowledges it.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Appraisals', 'star'), F = function () { return LZ.frame; };
  var S = { data: null, pb: null, error: null, tab: null };
  var OUT = { confirm: ['green', 'confirmed'], extend: ['amber', 'extended'], not_confirmed: ['red', 'not confirmed'] };
  var ST = { self: ['grey', 'self-review due'], manager: ['amber', 'manager\'s review due'], acknowledge: ['amber', 'to acknowledge'], done: ['green', 'complete'] };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Appraisals needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('apr-root'); }
  function load() { return Promise.all([rpc('apr_context'), rpc('pb_context').catch(function () { return null; })]).then(function (x) { S.data = x[0]; S.pb = x[1]; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading appraisals…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function day(d) { return d ? new Date(d + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
  function pill(s) { var t = ST[s] || ['grey', s]; return '<span class="pill ' + t[0] + '">' + esc(t[1]) + '</span>'; }
  function all() { var d = S.data; return [].concat(d.mine || [], d.to_review || [], d.all || []); }
  function rev(id) { return all().find(function (r) { return String(r.id) === String(id); }); }
  function facts(f) { f = f || {}; return 'Tasks done ' + (f.tasks_done || 0) + ', overdue ' + (f.tasks_overdue || 0) + ' · present ' + (f.days_present || 0) + ' days (late ' + (f.days_late || 0) + ', absent ' + (f.days_absent || 0) + ') · courses ' + (f.courses_done || 0); }
  function points(r) {
    var s = r.self_review || {}, m = r.manager_review || {}, out = [r.cycle + ' · ' + day(r.period_start) + ' to ' + day(r.period_end), 'Reviewer: ' + (r.manager || ''), 'Facts: ' + facts(r.facts)];
    if (s.achievements) out.push('Self – achieved: ' + s.achievements); if (s.challenges) out.push('Self – challenges: ' + s.challenges); if (s.next_goals) out.push('Self – next: ' + s.next_goals);
    if (m.strengths) out.push('Manager – strengths: ' + m.strengths); if (m.improve) out.push('Manager – to improve: ' + m.improve); if (m.comment) out.push('Manager – comment: ' + m.comment);
    if (r.rating) out.push('Rating: ' + r.rating + ' of 5');
    (r.goals || []).forEach(function (g) { out.push('Goal: ' + g.goal + (g.measure ? ' (' + g.measure + ')' : '') + (g.due_on ? ' by ' + day(g.due_on) : '')); });
    if (r.ack_at) out.push('Acknowledged ' + F().when(r.ack_at) + (r.ack_comment ? ': ' + r.ack_comment : ''));
    return out;
  }
  function acts(r, role) {
    var b = [btn('data-apr-act="view" data-id="' + r.id + '"', 'Read')];
    if (role === 'mine' && r.status === 'self' && r.cycle_status === 'open') b.push(btn('data-apr-act="self" data-id="' + r.id + '"', 'Write self-review', true));
    if (role === 'mine' && r.status === 'acknowledge') b.push(btn('data-apr-act="ack" data-id="' + r.id + '"', 'Acknowledge', true));
    if (role === 'review' && (r.status === 'manager' || (r.status === 'self' && new Date(r.self_due + 'T23:59:59') < new Date())) && r.cycle_status === 'open') b.push(btn('data-apr-act="manager" data-id="' + r.id + '"', 'Write review', true));
    if (role === 'hr' && (r.status === 'self' || r.status === 'manager')) b.push(btn('data-apr-act="reviewer" data-id="' + r.id + '"', 'Change reviewer'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function table(id, rows, role, empty) {
    var fr = F();
    return fr.table(id, [{ k: 'name', label: role === 'mine' ? 'Review' : 'Person', html: function (r) { return '<b>' + esc(role === 'mine' ? r.cycle : r.name) + '</b><span class="lzf-sub">' + esc((role === 'mine' ? 'Reviewer ' + r.manager : r.cycle + ' · reviewer ' + r.manager)) + '</span>'; }, text: function (r) { return r.name + ' ' + r.cycle; } },
      { k: 'status', label: 'Status', main: true, html: function (r) { return pill(r.status); }, text: function (r) { return (ST[r.status] || [0, r.status])[1]; } },
      { k: 'rating', label: 'Rating', text: function (r) { return r.rating ? r.rating + ' / 5' : '—'; } },
      { k: 'facts', label: 'Facts', text: function (r) { return facts(r.facts); } },
      { k: 'id', label: '', act: true, html: function (r) { return acts(r, role); }, text: function () { return ''; } }], rows, { search: role === 'mine' ? '' : 'Search people', empty: empty, share: role === 'hr' ? 'appraisals' : '' });
  }
  function overview() {
    var fr = F(), d = S.data, c = (d.cycles || []).find(function (x) { return x.status === 'open'; }) || (d.cycles || [])[0], cnt = (c && c.counts) || {};
    var k = fr.kpis([{ label: 'Cycle', value: c ? c.name : 'none' }, { label: 'Self-reviews due', value: cnt.self || 0 }, { label: 'Manager reviews due', value: cnt.manager || 0 },
      { label: 'Complete', value: (cnt.done || 0) + ' of ' + Object.keys(cnt).reduce(function (a, x) { return a + cnt[x]; }, 0) }, { label: 'Average rating', value: c && c.avg_rating ? Number(c.avg_rating).toFixed(1) : '—' }]);
    var needs = (d.to_review || []).filter(function (r) { return r.status === 'manager'; }).map(function (r) { return { title: 'Write the review: ' + r.name, meta: 'Due ' + day(r.manager_due), since: r.self_at, actions: acts(r, 'review') }; })
      .concat((d.mine || []).filter(function (r) { return r.status === 'self' || r.status === 'acknowledge'; }).map(function (r) { return { title: r.status === 'self' ? 'Write your self-review' : 'Acknowledge your review', meta: r.cycle, actions: acts(r, 'mine') }; }));
    var cyc = fr.table('apr-cycles', [{ k: 'name', label: 'Cycle', html: function (x) { return '<b>' + esc(x.name) + '</b><span class="lzf-sub">' + esc(day(x.period_start) + ' to ' + day(x.period_end) + ' · self by ' + day(x.self_due) + ' · managers by ' + day(x.manager_due)) + '</span>'; }, text: function (x) { return x.name; } },
      { k: 'status', label: 'Status', main: true, html: function (x) { return '<span class="pill ' + (x.status === 'open' ? 'amber' : x.status === 'closed' ? 'green' : 'grey') + '">' + esc(x.status) + '</span>'; }, text: function (x) { return x.status; } },
      { k: 'id', label: '', act: true, html: function (x) { return x.status === 'draft' ? btn('data-apr-act="opencycle" data-id="' + x.id + '"', 'Open the cycle', true) + ' ' + btn('data-apr-act="cycle" data-id="' + x.id + '"', 'Edit') : x.status === 'open' ? btn('data-apr-act="closecycle" data-id="' + x.id + '"', 'Close the cycle') : ''; }, text: function () { return ''; } }], d.cycles || [], { empty: 'No cycles yet. Start one with "+ Review cycle".' });
    return k + fr.needs(pbNeeds().concat(needs), 'Nothing waits for you in Appraisals.') + fr.section('Review cycles', cyc, { open: true, count: (d.cycles || []).length });
  }
  function pbAll() { var p = S.pb || {}; return [].concat(p.to_decide || [], p.decided || [], p.mine || []); }
  function pbRev(id) { return pbAll().find(function (r) { return String(r.id) === String(id); }); }
  function pbLeft(r) { var d = Number(r.days_left); return d > 1 ? d + ' days left' : d === 1 ? '1 day left' : d === 0 ? 'ends today' : 'ended ' + (-d) + (d === -1 ? ' day ago' : ' days ago'); }
  function pbPill(r) { if (r.status === 'decided') { var t = OUT[r.outcome] || ['grey', r.outcome]; return '<span class="pill ' + t[0] + '">' + esc(t[1]) + '</span>'; } var d = Number(r.days_left); return '<span class="pill ' + (d <= 0 ? 'red' : d <= 14 ? 'amber' : 'grey') + '">' + esc(d <= 14 ? 'review due · ' + pbLeft(r) : 'on probation · ' + pbLeft(r)) + '</span>'; }
  function pbPoints(r) {
    var out = ['Probation ' + day(r.starts_on) + ' to ' + day(r.ends_on), 'Reviewer: ' + (r.manager || '—'), 'Facts: ' + facts(r.facts)];
    if (r.status === 'decided') {
      out.push('Result: ' + (OUT[r.outcome] || [0, r.outcome])[1] + (r.new_end ? ', new end ' + day(r.new_end) : '') + (r.rating ? ' · rating ' + r.rating + ' of 5' : ''));
      if (r.strengths) out.push('Strengths: ' + r.strengths); if (r.improve) out.push('To improve: ' + r.improve); if (r.comment) out.push('Comment: ' + r.comment);
      out.push('Decided by ' + (r.decided_by || '') + (r.decided_at ? ' · ' + F().when(r.decided_at) : ''));
      out.push(r.ack_at ? 'Acknowledged ' + F().when(r.ack_at) + (r.ack_comment ? ': ' + r.ack_comment : '') : 'Not acknowledged yet');
    }
    return out;
  }
  function pbActs(r, role) {
    var b = [btn('data-apr-act="pbview" data-id="' + r.id + '"', 'Read')];
    if (r.letter) b.push(btn('data-apr-act="pbletter" data-id="' + r.id + '"', 'Letter'));
    if (role === 'decide' && r.status === 'due' && Number(r.days_left) <= 14) b.push(btn('data-apr-act="pbdecide" data-id="' + r.id + '"', 'Write probation review', true));
    if (role === 'decide' && r.status === 'due' && S.pb.can_manage) b.push(btn('data-apr-act="pbreviewer" data-id="' + r.id + '"', 'Change reviewer'));
    if (role === 'mine' && r.status === 'decided' && !r.ack_at) b.push(btn('data-apr-act="pback" data-id="' + r.id + '"', 'Acknowledge', true));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function pbTable(id, rows, role, empty) {
    return F().table(id, [{ k: 'name', label: role === 'mine' ? 'Probation' : 'Person', html: function (r) { return '<b>' + esc(role === 'mine' ? 'Your probation' : r.name) + '</b><span class="lzf-sub">' + esc((r.job_title ? r.job_title + ' · ' : '') + day(r.starts_on) + ' to ' + day(r.ends_on) + (role === 'mine' ? '' : ' · reviewer ' + (r.manager || '—'))) + '</span>'; }, text: function (r) { return r.name; } },
      { k: 'status', label: 'Status', main: true, html: pbPill, text: function (r) { return r.status; } },
      { k: 'rating', label: 'Rating', text: function (r) { return r.rating ? r.rating + ' / 5' : '—'; } },
      { k: 'id', label: '', act: true, html: function (r) { return pbActs(r, role); }, text: function () { return ''; } }], rows, { search: role === 'mine' ? '' : 'Search people', empty: empty });
  }
  function probation() {
    var fr = F(), p = S.pb || {}, due = p.to_decide || [], soon = due.filter(function (r) { return Number(r.days_left) <= 14; });
    var k = fr.kpis([{ label: 'On probation', value: due.length }, { label: 'Review due now', value: soon.length }, { label: 'Overdue', value: due.filter(function (r) { return Number(r.days_left) < 0; }).length }, { label: 'Decided', value: (p.decided || []).length }]);
    var how = '<p class="muted" style="font-size:13px">A review opens when the end of probation is set (from the accepted offer, or in Employees &amp; Contracts). The reviewer is reminded 14 days before and on the day, and writes it in the last 2 weeks: confirm, extend (up to 6 months in all) or not confirmed.</p>';
    return k + how + fr.section('Waiting for a decision', pbTable('pb-due', due, 'decide', 'Nobody is on probation right now.'), { open: true, count: due.length }) +
      fr.section('Decided', pbTable('pb-done', p.decided || [], 'decide', 'No probation reviews decided yet.'), { open: !due.length, count: (p.decided || []).length });
  }
  function pbNeeds() {
    var p = S.pb || {};
    return (p.to_decide || []).filter(function (r) { return Number(r.days_left) <= 14; }).map(function (r) { return { title: 'Probation review: ' + r.name, meta: pbLeft(r) + ' · ends ' + day(r.ends_on), actions: pbActs(r, 'decide') }; })
      .concat((p.mine || []).filter(function (r) { return r.status === 'decided' && !r.ack_at; }).map(function (r) { return { title: 'Acknowledge your probation review', meta: (OUT[r.outcome] || [0, r.outcome])[1], actions: pbActs(r, 'mine') }; }));
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-apr-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, v = fr.viewFor(d.can_manage);
    var pb = S.pb, pbTab = pb && (pb.can_manage || (pb.to_decide || []).length || (pb.decided || []).length) ? [['probation', 'Probation', (pb.to_decide || []).filter(function (r) { return Number(r.days_left) <= 14; }).length]] : [];
    var tabs = (v === 'overseer' && d.can_manage ? [['overview', 'Overview'], ['all', 'All reviews']] : []).concat(pbTab).concat((d.to_review || []).length ? [['team', 'Reviews I write', (d.to_review || []).filter(function (r) { return r.status === 'manager'; }).length]] : []).concat([['mine', 'My reviews']]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var mineTop = S.tab === 'mine' && pb && (pb.mine || []).length ? F().needs(pbNeeds().filter(function (n) { return /^Acknowledge/.test(n.title); }), '') + F().section('Probation', pbTable('pb-mine', pb.mine, 'mine', ''), { open: true, count: pb.mine.length }) : '';
    var body = S.tab === 'probation' ? probation() : S.tab === 'overview' ? overview() : S.tab === 'all' ? table('apr-all', d.all || [], 'hr', 'No reviews yet.') : S.tab === 'team' ? table('apr-team', d.to_review || [], 'review', 'No reviews for you to write.') : mineTop + table('apr-mine', d.mine || [], 'mine', 'No reviews yet. You are told when a review cycle opens.');
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-apr-tab') + (d.can_manage && S.tab === 'overview' ? '<div class="row lzf-actions">' + btn('data-apr-act="cycle"', '+ Review cycle', true) + '</div>' : '') + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Appraisals runs review cycles: a self-review, then the manager\'s review with goals and a 1–5 rating beside facts from HQ, then the person acknowledges it. New staff also get a probation review at the end of probation: confirm, extend or not confirmed. Only the person, their manager, HR and the owner see a review. It does not change pay or end anyone\'s access; use Payroll and the leaving steps for that.</p></details></div>';
  }
  function iso(d) { return d.toISOString().slice(0, 10); }
  var ACT = {
    view: function (b) { var r = rev(b.dataset.id); if (r) UI.tell({ title: (r.name || 'Review') + ' · ' + r.cycle, points: points(r) }); },
    cycle: function (b) { var c = b.dataset.id ? (S.data.cycles || []).find(function (x) { return String(x.id) === b.dataset.id; }) : null, t = new Date();
      return UI.ask({ title: c ? 'Edit ' + c.name : 'New review cycle', body: 'Opening the cycle makes a review for every active staff member, reviewed by their manager.', fields: [
        { name: 'name', label: 'Name', required: true, min: 3, maxlength: 80, value: c ? c.name : '', placeholder: 'e.g. Second half 2026' },
        { name: 'ps', label: 'Period from', type: 'date', required: true, value: c ? c.period_start : iso(new Date(t.getFullYear(), t.getMonth() - 6, 1)) },
        { name: 'pe', label: 'Period to', type: 'date', required: true, value: c ? c.period_end : iso(t) },
        { name: 'sd', label: 'Self-reviews due', type: 'date', required: true, value: c ? c.self_due : iso(new Date(Date.now() + 7 * 86400000)) },
        { name: 'md', label: 'Manager reviews due', type: 'date', required: true, value: c ? c.manager_due : iso(new Date(Date.now() + 14 * 86400000)) }],
        action: 'Save', run: function (v) { return rpc('apr_cycle_save', { cycle_id_: c ? c.id : null, name_: v.name, period_start_: v.ps, period_end_: v.pe, self_due_: v.sd, manager_due_: v.md }); }, done: 'Cycle saved. Open it when ready.', after: refresh }); },
    opencycle: function (b) { return UI.confirm({ title: 'Open this review cycle?', points: ['Every active staff member gets a review and is told to write their self-review.', 'Each is reviewed by their recorded manager, else their department head, else you.'], action: 'Open',
        run: function () { return rpc('apr_cycle_open', { cycle_id_: Number(b.dataset.id) }); }, done: 'Cycle opened.', after: refresh }); },
    closecycle: function (b) { return UI.confirm({ title: 'Close this review cycle?', points: ['Reviews not finished stay as they are; nothing more can be written in this cycle.'], action: 'Close', run: function () { return rpc('apr_cycle_close', { cycle_id_: Number(b.dataset.id) }); }, done: 'Cycle closed.', after: refresh }); },
    self: function (b) { return UI.ask({ title: 'Your self-review', body: 'Your manager reads this before writing their review. It cannot be changed once sent.', fields: [
        { name: 'a', label: 'What you achieved', type: 'textarea', required: true, min: 10, maxlength: 3000, rows: 4 }, { name: 'c', label: 'What was hard', type: 'textarea', maxlength: 3000 },
        { name: 'n', label: 'What you want to do next', type: 'textarea', maxlength: 3000 }],
        action: 'Send', run: function (v) { return rpc('apr_self_submit', { review_: Number(b.dataset.id), achievements_: v.a, challenges_: v.c, next_goals_: v.n }); }, done: 'Self-review sent to your manager.', after: refresh }); },
    manager: function (b) { var r = rev(b.dataset.id), s = (r && r.self_review) || {};
      return UI.ask({ title: 'Review ' + (r ? r.name : ''), points: [r ? 'Facts: ' + facts(r.facts) : ''].concat(s.achievements ? ['They achieved: ' + s.achievements] : ['No self-review was sent.']), fields: [
        { name: 'st', label: 'Strengths', type: 'textarea', required: true, min: 10, maxlength: 3000 }, { name: 'im', label: 'What to improve', type: 'textarea', required: true, min: 10, maxlength: 3000 },
        { name: 'rt', label: 'Rating', type: 'select', options: [['5', '5 – outstanding'], ['4', '4 – strong'], ['3', '3 – meets expectations'], ['2', '2 – needs improvement'], ['1', '1 – well below']], value: '3' },
        { name: 'g1', label: 'Goal for the next period', required: true, min: 3, maxlength: 300 }, { name: 'm1', label: 'How it is measured', maxlength: 300 },
        { name: 'g2', label: 'Second goal (optional)', maxlength: 300 }, { name: 'co', label: 'Comment', type: 'textarea', maxlength: 3000 }],
        action: 'Send review', run: function (v) { var g = [{ goal: v.g1, measure: v.m1 }].concat(v.g2 ? [{ goal: v.g2 }] : []); return rpc('apr_manager_submit', { review_: Number(b.dataset.id), strengths_: v.st, improve_: v.im, comment_: v.co, rating_: Number(v.rt), goals_: g }); }, done: 'Review sent. They are asked to acknowledge it.', after: refresh }); },
    ack: function (b) { var r = rev(b.dataset.id); return UI.ask({ title: 'Acknowledge your review', points: r ? points(r) : [], fields: [{ name: 'c', label: 'Your comment (optional)', type: 'textarea', maxlength: 1000 }],
        action: 'Acknowledge', run: function (v) { return rpc('apr_ack', { review_: Number(b.dataset.id), comment_: v.c }); }, done: 'Acknowledged. Your manager has been told.', after: refresh }); },
    reviewer: function (b) { var r = rev(b.dataset.id); return UI.ask({ title: 'Reviewer for ' + (r ? r.name : ''), fields: [{ name: 'who', label: 'Reviewer', type: 'select', options: (S.data.staff || []).filter(function (p) { return !r || p.id !== r.profile_id; }).map(function (p) { return [p.id, p.name]; }), value: r ? r.manager_id : '' }],
        action: 'Save', run: function (v) { return rpc('apr_reviewer_set', { review_: Number(b.dataset.id), manager_: v.who }); }, done: 'Reviewer changed.', after: refresh }); }
  };
  ACT.pbview = function (b) { var r = pbRev(b.dataset.id); if (r) UI.tell({ title: (r.name || 'Probation') + ' · probation review', points: pbPoints(r) }); };
  ACT.pbletter = function (b) { var r = pbRev(b.dataset.id); if (r && r.letter) UI.tell({ title: 'Confirmation letter · ' + r.name, points: r.letter.split('\n').map(function (l) { return l.replace(/^## /, ''); }).filter(function (l) { return l.trim(); }) }); };
  ACT.pbdecide = function (b) { var r = pbRev(b.dataset.id); if (!r) return;
    return UI.ask({ title: 'Probation review: ' + r.name, points: ['Probation ' + day(r.starts_on) + ' to ' + day(r.ends_on) + ' (' + pbLeft(r) + ')', 'Facts: ' + facts(r.facts), 'They are told the result and asked to acknowledge it. It cannot be changed once sent.'], fields: [
      { name: 'oc', label: 'Decision', type: 'select', options: [['confirm', 'Confirm their appointment'], ['extend', 'Extend probation'], ['not_confirmed', 'Not confirmed']], value: 'confirm' },
      { name: 'rt', label: 'Rating', type: 'select', options: [['5', '5 – outstanding'], ['4', '4 – strong'], ['3', '3 – meets expectations'], ['2', '2 – needs improvement'], ['1', '1 – well below']], value: '3' },
      { name: 'st', label: 'Strengths', type: 'textarea', required: true, min: 10, maxlength: 3000 },
      { name: 'im', label: 'What to improve', type: 'textarea', required: true, min: 10, maxlength: 3000 },
      { name: 'ex', label: 'If extending: by how long', type: 'select', options: [['', 'Not extending'], ['1', '1 month'], ['2', '2 months'], ['3', '3 months']], value: '' },
      { name: 'co', label: 'Comment (needed to extend or not confirm)', type: 'textarea', maxlength: 3000 }],
      action: 'Send decision', run: function (v) { return rpc('pb_decide', { review_: Number(b.dataset.id), outcome_: v.oc, rating_: Number(v.rt), strengths_: v.st, improve_: v.im, comment_: v.co, extend_months_: v.ex ? Number(v.ex) : null }); },
      done: 'Decision sent. They are asked to acknowledge it.', after: refresh }); };
  ACT.pback = function (b) { var r = pbRev(b.dataset.id); return UI.ask({ title: 'Acknowledge your probation review', points: r ? pbPoints(r) : [], fields: [{ name: 'c', label: 'Your comment (optional)', type: 'textarea', maxlength: 1000 }],
      action: 'Acknowledge', run: function (v) { return rpc('pb_ack', { review_: Number(b.dataset.id), comment_: v.c }); }, done: 'Acknowledged. Your manager has been told.', after: refresh }); };
  ACT.pbreviewer = function (b) { var r = pbRev(b.dataset.id); return UI.ask({ title: 'Reviewer for ' + (r ? r.name : ''), fields: [{ name: 'who', label: 'Reviewer', type: 'select', options: (S.data.staff || []).filter(function (p) { return !r || p.id !== r.profile_id; }).map(function (p) { return [p.id, p.name]; }), value: r ? r.manager_id : '' }],
      action: 'Save', run: function (v) { return rpc('pb_manager_set', { review_: Number(b.dataset.id), manager_: v.who }); }, done: 'Reviewer changed.', after: refresh }); };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-apr-tab],[data-apr-act],[data-apr-retry]'); if (!b || !b.closest('[data-panel="appraisals"]')) return;
    if (b.dataset.aprTab) { S.tab = b.dataset.aprTab; paint(); return; }
    if (b.dataset.aprRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.aprAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZAppraisals = { open: open };
})();
