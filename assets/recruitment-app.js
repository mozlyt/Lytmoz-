// App 5 — Recruitment: jobs (often for an empty position) and candidates moving through applied → screening →
// interview → offer → hired, or not hired. Interviews get a free video link and a private Calendar entry for each
// interviewer, who scores the candidate. Hiring sends the normal staff invitation (owner only). Candidates not hired
// lose their personal details after 12 months. Interviewers see only the candidates they interview.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Recruitment', 'user-plus'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null };
  var STAGES = [['applied', 'Applied'], ['screening', 'Screening'], ['interview', 'Interview'], ['offer', 'Offer'], ['hired', 'Hired'], ['rejected', 'Not hired'], ['withdrawn', 'Withdrew']];
  var SL = {}; STAGES.forEach(function (s) { SL[s[0]] = s[1]; });
  var SRC = [['referral', 'Referral'], ['walk_in', 'Walk-in'], ['whatsapp', 'WhatsApp'], ['social', 'Social media'], ['website', 'Website'], ['agency', 'Agency'], ['other', 'Other']];
  var REC = { strong_yes: 'Strong yes', yes: 'Yes', no: 'No', strong_no: 'Strong no' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Recruitment needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('rc-root'); }
  function load() { return rpc('rc_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading hiring…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function cand(id) { return (S.data.candidates || []).find(function (c) { return String(c.id) === String(id); }); }
  function job(id) { return (S.data.jobs || []).find(function (j) { return String(j.id) === String(id); }); }
  function stagePill(s) { var t = s === 'hired' ? 'green' : s === 'offer' || s === 'interview' ? 'amber' : s === 'rejected' || s === 'withdrawn' ? 'grey' : 'grey'; return '<span class="pill ' + t + '">' + esc(SL[s] || s) + '</span>'; }
  function cActs(c) {
    var d = S.data, b = [btn('data-rc-act="view" data-id="' + c.id + '"', 'Details')], open_ = ['hired', 'rejected', 'withdrawn'].indexOf(c.stage) < 0;
    (c.interviews || []).forEach(function (i) { if (i.mine && !i.scored_by_me && i.status === 'scheduled' && new Date(i.starts_at) < new Date()) b.push(btn('data-rc-act="score" data-id="' + i.id + '" data-name="' + esc(c.name) + '"', 'Score', true)); });
    if (d.can_manage && open_ && !c.purged) {
      var next = { applied: 'screening', screening: 'interview', interview: 'offer', offer: 'hired' }[c.stage];
      if (c.stage !== 'offer') b.push(btn('data-rc-act="interview" data-id="' + c.id + '"', 'Interview'));
      if (next && next !== 'interview') b.push(btn('data-rc-act="stage" data-to="' + next + '" data-id="' + c.id + '"', next === 'hired' ? 'Mark hired' : 'Move to ' + SL[next], true));
      if (c.stage === 'applied') b.push(btn('data-rc-act="stage" data-to="screening" data-id="' + c.id + '"', 'Screening'));
      b.push(btn('data-rc-act="close" data-id="' + c.id + '"', 'Not hired'), btn('data-rc-act="edit" data-id="' + c.id + '"', 'Edit'));
    }
    if (d.owner && c.stage === 'hired' && !c.invited) b.push(btn('data-rc-act="invite" data-id="' + c.id + '"', 'Send staff invitation', true));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function overview() {
    var fr = F(), d = S.data, cs = d.candidates || [], live = cs.filter(function (c) { return ['hired', 'rejected', 'withdrawn'].indexOf(c.stage) < 0; });
    var k = fr.kpis([{ label: 'Open jobs', value: (d.jobs || []).filter(function (j) { return j.status === 'open'; }).length }, { label: 'Candidates in progress', value: live.length },
      { label: 'Interviews coming', value: cs.reduce(function (a, c) { return a + (c.interviews || []).filter(function (i) { return i.status === 'scheduled' && new Date(i.starts_at) > new Date(); }).length; }, 0) },
      { label: 'Offers out', value: cs.filter(function (c) { return c.stage === 'offer'; }).length }]);
    var needs = [];
    cs.forEach(function (c) { (c.interviews || []).forEach(function (i) { if (i.mine && !i.scored_by_me && i.status === 'scheduled' && new Date(i.ends_at) < new Date()) needs.push({ title: 'Score the interview: ' + c.name, meta: c.job, since: i.ends_at, actions: btn('data-rc-act="score" data-id="' + i.id + '" data-name="' + esc(c.name) + '"', 'Score', true) }); }); });
    if (d.owner) cs.filter(function (c) { return c.stage === 'hired' && !c.invited; }).forEach(function (c) { needs.push({ title: 'Send the staff invitation: ' + c.name, meta: 'Hired for ' + c.job, since: c.updated_at, actions: btn('data-rc-act="invite" data-id="' + c.id + '"', 'Send invitation', true) }); });
    var pipe = '<div class="lzf-kpis">' + STAGES.slice(0, 5).map(function (s) { var n = cs.filter(function (c) { return c.stage === s[0]; }).length; return '<div class="lzf-kpi"><span>' + esc(s[1]) + '</span><b>' + n + '</b></div>'; }).join('') + '</div>';
    var feed = (d.events || []).slice(0, 10).map(function (e) { return { when: e.at, ref: e.candidate || 'Jobs', what: e.event.replace(/_/g, ' '), note: e.actor || '' }; });
    return k + fr.needs(needs, 'Nothing waits: no interview to score and no invitation to send.') + fr.section('Pipeline', pipe, { open: true }) + fr.section('Latest hiring activity', fr.feed(feed, 'No activity yet.'), { open: false, count: feed.length });
  }
  function candidatesTab() {
    var fr = F(), rows = (S.data.candidates || []).map(function (c) { return Object.assign({ stage_key: c.stage, job_key: String(c.job_id) }, c); });
    return fr.table('rc-cands', [{ k: 'name', label: 'Candidate', html: function (c) { return '<b>' + esc(c.name) + '</b><span class="lzf-sub">' + esc(c.job + (c.avg ? ' · score ' + c.avg + '/5' : '')) + '</span>'; }, text: function (c) { return c.name + ' ' + c.job; } },
      { k: 'stage', label: 'Stage', main: true, html: function (c) { return stagePill(c.stage); }, text: function (c) { return SL[c.stage]; } },
      { k: 'source', label: 'From', text: function (c) { return (SRC.find(function (s) { return s[0] === c.source; }) || ['', c.source])[1]; } },
      { k: 'phone', label: 'Contact', text: function (c) { return [c.phone, c.email].filter(Boolean).join(' · '); } },
      { k: 'id', label: '', act: true, html: cActs, text: function () { return ''; } }], rows,
      { search: 'Search candidates', filters: [{ k: 'stage_key', label: 'Stage', options: STAGES }, { k: 'job_key', label: 'Job', options: (S.data.jobs || []).map(function (j) { return [String(j.id), j.title]; }) }], empty: S.data.can_view ? 'No candidates yet. Add one with "+ Candidate".' : 'No interviews for you.', share: 'candidates' });
  }
  function jobsTab() {
    var fr = F();
    return fr.table('rc-jobs', [{ k: 'title', label: 'Job', html: function (j) { return '<b>' + esc(j.title) + '</b><span class="lzf-sub">' + esc([j.department, j.position, j.location].filter(Boolean).join(' · ')) + '</span>'; }, text: function (j) { return j.title + ' ' + (j.department || ''); } },
      { k: 'status', label: 'Status', main: true, html: function (j) { return '<span class="pill ' + (j.status === 'open' ? 'green' : 'grey') + '">' + esc(j.status.replace('_', ' ')) + '</span>'; }, text: function (j) { return j.status; } },
      { k: 'openings', label: 'Openings' }, { k: 'counts', label: 'Candidates', text: function (j) { var c = j.counts || {}; return Object.keys(c).map(function (k) { return (SL[k] || k) + ' ' + c[k]; }).join(', ') || 'none'; } },
      { k: 'id', label: '', act: true, html: function (j) { return S.data.can_manage ? btn('data-rc-act="job" data-id="' + j.id + '"', 'Edit') : ''; }, text: function () { return ''; } }], S.data.jobs || [], { empty: 'No jobs yet. Open one with "+ Job".' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-rc-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, v = fr.viewFor(d.can_view);
    var tabs = v === 'overseer' && d.can_view ? [['overview', 'Overview'], ['candidates', 'Candidates'], ['jobs', 'Jobs']] : [['candidates', 'My interviews']];
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'overview' ? overview() : S.tab === 'jobs' ? jobsTab() : candidatesTab();
    var acts = d.can_manage ? '<div class="row lzf-actions">' + btn('data-rc-act="edit"', '+ Candidate', true) + btn('data-rc-act="job"', '+ Job') + '</div>' : '';
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-rc-tab') + acts + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Recruitment tracks jobs and candidates, books interviews into each interviewer\'s Calendar with a free video link, and collects scorecards. When someone is hired, the owner sends the normal staff invitation; Recruitment never creates accounts. Candidates not hired keep their details for 12 months, then the details are removed.</p></details></div>';
  }
  function localDT(d) { var z = new Date(d.getTime() - d.getTimezoneOffset() * 60000); return z.toISOString().slice(0, 16); }
  var ACT = {
    job: function (b) { var j = b.dataset.id ? job(b.dataset.id) : null, d = S.data;
      return UI.ask({ title: j ? 'Edit ' + j.title : 'Open a job', fields: [
        { name: 'title', label: 'Job title', required: true, min: 2, maxlength: 120, value: j ? j.title : '' },
        { name: 'pos', label: 'For position (optional)', type: 'select', options: [['', 'No position']].concat((d.positions || []).map(function (p) { return [String(p.id), p.title + (p.empty ? ' (empty)' : '')]; })), value: j && j.position_id ? String(j.position_id) : '' },
        { name: 'dep', label: 'Department', type: 'select', options: [['', 'From the position']].concat((d.departments || []).map(function (x) { return [String(x.id), x.name]; })), value: j && j.department_id ? String(j.department_id) : '' },
        { name: 'type', label: 'Contract', type: 'select', options: [['permanent', 'Permanent'], ['fixed_term', 'Fixed term'], ['part_time', 'Part time'], ['temporary', 'Temporary'], ['consultancy', 'Consultancy'], ['internship', 'Internship']], value: j ? j.employment_type : 'permanent' },
        { name: 'loc', label: 'Location', maxlength: 120, value: j ? j.location : '' }, { name: 'open', label: 'Openings', type: 'number', value: j ? j.openings : 1 },
        { name: 'status', label: 'Status', type: 'select', options: [['open', 'Open'], ['on_hold', 'On hold'], ['closed', 'Closed']], value: j ? j.status : 'open' },
        { name: 'desc', label: 'What the job is', type: 'textarea', maxlength: 4000, value: j ? j.description : '' }],
        action: 'Save', run: function (v) { return rpc('rc_job_save', { job_id_: j ? j.id : null, title_: v.title, department_id_: v.dep ? Number(v.dep) : null, position_id_: v.pos ? Number(v.pos) : null, employment_type_: v.type, location_: v.loc, description_: v.desc, openings_: Number(v.open || 1), status_: v.status, closes_on_: null }); }, done: 'Job saved.', after: refresh }); },
    edit: function (b) { var c = b.dataset.id ? cand(b.dataset.id) : null, jobs = (S.data.jobs || []).filter(function (j) { return j.status === 'open'; });
      if (!c && !jobs.length) return UI.tell({ title: 'Open a job first', body: 'Candidates are added to an open job.' });
      return UI.ask({ title: c ? 'Edit ' + c.name : 'Add a candidate', fields: (c ? [] : [{ name: 'job', label: 'Job', type: 'select', options: jobs.map(function (j) { return [String(j.id), j.title]; }) }]).concat([
        { name: 'name', label: 'Name', required: true, min: 2, maxlength: 120, value: c ? c.name : '' }, { name: 'phone', label: 'Phone', maxlength: 40, value: c ? c.phone : '', inputmode: 'tel' },
        { name: 'email', label: 'Email (needed for the staff invitation)', type: 'email', maxlength: 200, value: c ? c.email : '' },
        { name: 'source', label: 'Came from', type: 'select', options: SRC, value: c ? c.source : 'referral' },
        { name: 'cv', label: 'CV link (https, optional)', maxlength: 1000, value: c ? c.cv_link : '' }, { name: 'notes', label: 'Notes', type: 'textarea', maxlength: 2000, value: c ? c.notes : '' }]),
        action: 'Save', run: function (v) { return rpc('rc_candidate_save', { cand_id_: c ? c.id : null, job_id_: c ? c.job_id : Number(v.job), name_: v.name, email_: v.email, phone_: v.phone, source_: v.source, cv_link_: v.cv, notes_: v.notes }); }, done: 'Candidate saved.', after: refresh }); },
    view: function (b) { var c = cand(b.dataset.id); if (!c) return; var fr = F();
      UI.tell({ title: c.name + ' · ' + (SL[c.stage] || c.stage), points: [c.job, [c.phone, c.email].filter(Boolean).join(' · ') || 'No contact details', c.cv_link ? 'CV: ' + c.cv_link : 'No CV link'].concat(c.notes ? [c.notes] : [])
        .concat((c.interviews || []).map(function (i) { return 'Interview ' + fr.when(i.starts_at) + ' (' + i.status + ')' + (i.meeting_url ? ' · ' + i.meeting_url : '') + ' · ' + (i.panel || []).map(function (p) { return p.name + (p.scored ? ' ✓' : ''); }).join(', ') +
          ((i.scores || []).length ? ' · ' + i.scores.map(function (s) { return s.by + ': ' + REC[s.recommendation] + (s.skills ? ' (' + [s.skills, s.experience, s.attitude, s.communication].join('/') + ')' : '') + (s.comment ? ' – ' + s.comment : ''); }).join('; ') : ''); })) }); },
    interview: function (b) { var c = cand(b.dataset.id); return UI.ask({ title: 'Interview ' + (c ? c.name : ''), body: 'Each interviewer gets a private Calendar entry and is told.', fields: [
        { name: 'at', label: 'Starts', type: 'datetime-local', required: true, value: localDT(new Date(Date.now() + 86400000)) }, { name: 'mins', label: 'Minutes', type: 'number', value: 45 },
        { name: 'who', label: 'Interviewer', type: 'select', options: (S.data.staff || []).map(function (p) { return [p.id, p.name]; }) },
        { name: 'who2', label: 'Second interviewer (optional)', type: 'select', options: [['', 'None']].concat((S.data.staff || []).map(function (p) { return [p.id, p.name]; })) },
        { name: 'video', label: 'How to meet', type: 'select', options: [['jitsi', 'Free video link (Jitsi)'], ['link', 'Paste a Zoom / Meet link'], ['none', 'In person']], value: 'jitsi' },
        { name: 'url', label: 'Meeting link (if pasted)', maxlength: 1000 }, { name: 'loc', label: 'Place (if in person)', maxlength: 240 }],
        action: 'Book interview', run: function (v) { var who = [v.who].concat(v.who2 && v.who2 !== v.who ? [v.who2] : []); return rpc('rc_interview_add', { cand_: Number(b.dataset.id), starts_at_: new Date(v.at).toISOString(), minutes_: Number(v.mins || 45), interviewers_: who, video_: v.video, meeting_url_: v.url, location_: v.loc }); }, done: 'Interview booked.', after: refresh }); },
    score: function (b) { var n = [['5', '5 – excellent'], ['4', '4 – good'], ['3', '3 – fair'], ['2', '2 – weak'], ['1', '1 – poor']];
      return UI.ask({ title: 'Score ' + (b.dataset.name || 'the candidate'), body: 'Your scorecard cannot be changed once sent.', fields: [
        { name: 'skills', label: 'Skills for the job', type: 'select', options: n, value: '3' }, { name: 'exp', label: 'Experience', type: 'select', options: n, value: '3' },
        { name: 'att', label: 'Attitude', type: 'select', options: n, value: '3' }, { name: 'com', label: 'Communication', type: 'select', options: n, value: '3' },
        { name: 'rec', label: 'Recommendation', type: 'select', options: Object.keys(REC).map(function (k) { return [k, REC[k]]; }), value: 'yes' },
        { name: 'comment', label: 'Comment', type: 'textarea', maxlength: 2000 }],
        action: 'Send scorecard', run: function (v) { return rpc('rc_score', { interview_: Number(b.dataset.id), skills_: Number(v.skills), experience_: Number(v.exp), attitude_: Number(v.att), communication_: Number(v.com), recommendation_: v.rec, comment_: v.comment }); }, done: 'Scorecard sent.', after: refresh }); },
    stage: function (b) { var to = b.dataset.to, c = cand(b.dataset.id);
      return UI.ask({ title: (to === 'hired' ? 'Mark ' : 'Move ') + (c ? c.name : '') + (to === 'hired' ? ' hired?' : ' to ' + SL[to] + '?'), points: to === 'hired' ? [S.data.owner ? 'You can then send the staff invitation.' : 'The owner is asked to send the staff invitation.'] : [],
        fields: [{ name: 'note', label: to === 'offer' ? 'Offer (pay, start date)' : 'Note (optional)', type: 'textarea', maxlength: 500 }],
        action: to === 'hired' ? 'Mark hired' : 'Move', run: function (v) { return rpc('rc_stage', { cand_: Number(b.dataset.id), stage_: to, note_: v.note || '' }); }, done: 'Updated.', after: refresh }); },
    close: function (b) { return UI.ask({ title: 'Close this application?', fields: [{ name: 'how', label: 'Outcome', type: 'select', options: [['rejected', 'Not hired'], ['withdrawn', 'Candidate withdrew']], value: 'rejected' }, { name: 'note', label: 'Why (kept with the record)', type: 'textarea', required: true, min: 3, maxlength: 500 }],
        action: 'Close', run: function (v) { return rpc('rc_stage', { cand_: Number(b.dataset.id), stage_: v.how, note_: v.note }); }, done: 'Application closed. Personal details are removed after 12 months.', after: refresh }); },
    invite: function (b) { var c = cand(b.dataset.id); return UI.confirm({ title: 'Send the staff invitation to ' + (c ? c.name : '') + '?', points: ['The normal Lytmoz invitation for the job\'s position or department.', 'You get a join link to share by WhatsApp or email.'], action: 'Create invitation',
        run: function () { return rpc('rc_invite', { cand_: Number(b.dataset.id) }).then(function (r) { S.link = location.origin + '/join.html?t=' + r.token; }); },
        done: 'Invitation created.', after: function () { refresh().then(function () { if (S.link) UI.tell({ title: 'Share this join link', body: S.link, points: ['It also appears under People & Roles → Invitations.'] }); S.link = null; }); } }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-rc-tab],[data-rc-act],[data-rc-retry]'); if (!b || !b.closest('[data-panel="recruitment"]')) return;
    if (b.dataset.rcTab) { S.tab = b.dataset.rcTab; paint(); return; }
    if (b.dataset.rcRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.rcAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZRecruitment = { open: open };
})();
