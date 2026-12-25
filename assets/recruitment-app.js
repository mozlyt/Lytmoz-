// App 5 — Recruitment: jobs (often for an empty position) and candidates moving through applied → screening →
// interview → offer → hired, or not hired. Interviews get a free video link and a private Calendar entry for each
// interviewer, who scores the candidate. Hiring sends the normal staff invitation (the owner, or HR holding the
// recruitment.invite right). Every hire gets an onboarding checklist: three steps tick themselves (invitation sent, joined
// HQ, contract active) and HR ticks the rest, including the company email with its address. Candidates not hired lose
// their personal details after 12 months. Interviewers see only the candidates they interview; a new hire sees their own
// checklist under "My first days".
// Hiring links (24 Dec 2026): the invitation names the work address; interviewers score the position's own requirements;
// the position's starter pack becomes checklist steps that tick themselves (work address, training, rules accepted);
// HR hands equipment over, optionally recording the asset from Fixed Assets; the new person accepts the company rules.
// Offer letters (24 Dec 2026): at the Offer stage HR makes the offer (pay, start date, probation, leave, last day to
// answer); HQ writes the letter and gives a private link to send by WhatsApp or email. The hire accepts on offer.html by
// typing their name, which marks them hired; HR can also record a paper acceptance. The staff invitation comes after.
// Joining details (25 Dec 2026): the new person fills in their Ghana Card, SSNIT, date of birth, address, emergency
// contact and pay details, and adds a card photo; HR sees last 4 digits, opens a full number on record, and checks the card.
// Leaving steps (25 Dec 2026): HR records that someone is leaving (reason, notice day, last day) and HQ shows the legal
// notice (Labour Act 2003, section 17) and a leaving checklist. Handover, equipment, certificate of service, contract and
// access tick themselves; HR ticks final pay and the exit interview. The person sees "My last days" and writes handover
// notes. Only the owner ends HQ access, with the same "End the address" step as Email & Inbox.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Recruitment', 'user-plus'), F = function () { return LZ.frame; };
  var S = { data: null, ob: null, lv: null, error: null, tab: null, home: true };
  var WHY = { resigned: 'Resigned', end_of_contract: 'End of contract', not_confirmed: 'Not confirmed after probation', dismissed: 'Dismissed', redundancy: 'Redundancy', retired: 'Retired', other: 'Other' };
  var STAGES = [['applied', 'Applied'], ['screening', 'Screening'], ['interview', 'Interview'], ['offer', 'Offer'], ['hired', 'Hired'], ['rejected', 'Not hired'], ['withdrawn', 'Withdrew']];
  var SL = {}; STAGES.forEach(function (s) { SL[s[0]] = s[1]; });
  var SRC = [['referral', 'Referral'], ['walk_in', 'Walk-in'], ['whatsapp', 'WhatsApp'], ['social', 'Social media'], ['website', 'Website'], ['agency', 'Agency'], ['other', 'Other']];
  var REC = { strong_yes: 'Strong yes', yes: 'Yes', no: 'No', strong_no: 'Strong no' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Recruitment needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('rc-root'); }
  function load() {
    return Promise.all([rpc('rc_context'), rpc('rc_onboard_context').catch(function () { return null; }), rpc('lv_context').catch(function () { return null; })])
      .then(function (r) { S.data = r[0]; S.ob = r[1]; S.lv = r[2]; S.error = null; }, function (e) { S.error = friendly(e); });
  }
  function dom() { return (S.ob && S.ob.mail_domain) || 'lytmoz.com'; }
  function localFor(name) { return String(name || '').trim().split(/\s+/)[0].toLowerCase().normalize('NFD').replace(/[^a-z0-9]/g, '').slice(0, 30); }
  function candOfInterview(id) { return (S.data.candidates || []).find(function (c) { return (c.interviews || []).some(function (i) { return String(i.id) === String(id); }); }); }
  function canInvite() { return !!(S.data && S.data.owner) || !!(S.ob && S.ob.can_invite); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; S.home = !sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading hiring…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function isHome() { return S.home && !S.error && !!S.data && (S.data.can_view || S.data.can_manage) && !!window.LZHome; }
  function paint() { var r = root(); if (window.LZHome) window.LZHome.head('recruitment', !isHome()); if (r) r.innerHTML = render(); }
  // ---------- home (cream design, 23 Dec 2026), for people who run hiring; interviewers keep "My interviews" ----------
  function home() {
    var H = window.LZHome, d = S.data, cs = d.candidates || [], man = d.can_manage, live = cs.filter(function (c) { return ['hired', 'rejected', 'withdrawn'].indexOf(c.stage) < 0; });
    var openJobs = (d.jobs || []).filter(function (j) { return j.status === 'open'; }).length;
    var coming = cs.reduce(function (a, c) { return a + (c.interviews || []).filter(function (i) { return i.status === 'scheduled' && new Date(i.starts_at) > new Date(); }).length; }, 0);
    var tone = function (st) { return st === 'hired' ? 'green' : st === 'offer' || st === 'interview' ? 'amber' : st === 'screening' ? 'blue' : ''; };
    var recent = cs.slice().sort(function (a, b) { return String(b.updated_at || '').localeCompare(String(a.updated_at || '')); }).slice(0, 6);
    return H.page({ title: 'Recruitment', action: man ? { label: 'Add candidate', attrs: 'data-rc-act="edit"' } : null,
      lead: 'Open jobs, follow each candidate and book interviews.',
      starts: (man ? [{ attrs: 'data-rc-act="edit"', icon: 'hire', title: 'Add a candidate', help: 'Someone who applied, by referral, walk-in or WhatsApp.' },
        { attrs: 'data-rc-act="job"', icon: 'plus', title: 'Open a job', help: 'The role, department, contract and how many you need.' }] : [{ attrs: 'data-rc-tab="jobs"', icon: 'list', title: 'Jobs', help: 'Open, on hold and closed jobs.', count: openJobs }])
        .concat([{ attrs: 'data-rc-tab="candidates"', icon: 'person', title: 'Candidates', help: 'Everyone in progress and the stage they are at.', count: live.length }]),
      sections: [{ title: 'Recent candidates', link: cs.length ? { label: 'See all', attrs: 'data-rc-tab="candidates"' } : null,
          html: recent.length ? H.list(recent.map(function (c) { return { attrs: 'data-rc-act="view" data-id="' + c.id + '"', title: c.name, pill: H.pill(SL[c.stage] || c.stage, tone(c.stage)), sub: (c.job || 'No job') + (c.avg ? ' · score ' + c.avg + '/5' : '') }; }))
            : H.empty('hire', 'No candidates yet.', man ? 'Open a job, then add the people who apply.' : 'Candidates show here once someone adds them.') },
        { title: 'At a glance', html: H.stats([{ label: 'Open jobs', value: String(openJobs), attrs: 'data-rc-tab="jobs"' },
          { label: 'In progress', value: String(live.length), attrs: 'data-rc-tab="candidates"' },
          { label: 'Interviews coming', value: String(coming), attrs: 'data-rc-tab="overview"' },
          { label: 'Hired', value: String(cs.filter(function (c) { return c.stage === 'hired'; }).length), tone: 'good', attrs: 'data-rc-tab="candidates"' }]) }],
      foot: 'Interviews go into each interviewer\'s Calendar with a free video link.' });
  }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function cand(id) { return (S.data.candidates || []).find(function (c) { return String(c.id) === String(id); }); }
  function job(id) { return (S.data.jobs || []).find(function (j) { return String(j.id) === String(id); }); }
  function stagePill(s) { var t = s === 'hired' ? 'green' : s === 'offer' || s === 'interview' ? 'amber' : s === 'rejected' || s === 'withdrawn' ? 'grey' : 'grey'; return '<span class="pill ' + t + '">' + esc(SL[s] || s) + '</span>'; }
  var FREQ = { monthly: 'per month', weekly: 'per week', daily: 'per day', hourly: 'per hour' };
  function day(d) { return d ? new Date(d + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
  function money(o) { return o.currency + ' ' + Number(o.pay).toLocaleString('en-GB', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' ' + (FREQ[o.frequency] || ''); }
  function offerLine(o) {
    if (!o) return '';
    var st = { sent: 'Offer sent, answer by ' + day(o.expires_on), accepted: (o.recorded ? 'Offer accepted on paper ' : 'Offer accepted ') + day(String(o.responded_at || '').slice(0, 10)), declined: 'Offer declined', withdrawn: 'Offer withdrawn', expired: 'Offer ended on ' + day(o.expires_on) }[o.status] || o.status;
    return st + ' · ' + money(o) + ' · starts ' + day(o.start_on);
  }
  function offerLink(c) { return c && c.offer && c.offer.token ? location.origin + '/offer.html?t=' + c.offer.token : ''; }
  function waNumber(ph) { var d = String(ph || '').replace(/[^0-9]/g, ''); if (/^0\d{9}$/.test(d)) d = '233' + d.slice(1); return d.length >= 10 ? d : ''; }
  function addDays(n) { var t = new Date(); t.setDate(t.getDate() + n); return t.toISOString().slice(0, 10); }
  function cActs(c) {
    var d = S.data, b = [btn('data-rc-act="view" data-id="' + c.id + '"', 'Details')], open_ = ['hired', 'rejected', 'withdrawn'].indexOf(c.stage) < 0;
    (c.interviews || []).forEach(function (i) { if (i.mine && !i.scored_by_me && i.status === 'scheduled' && new Date(i.starts_at) < new Date()) b.push(btn('data-rc-act="score" data-id="' + i.id + '" data-name="' + esc(c.name) + '"', 'Score', true)); });
    if (d.can_manage && open_ && !c.purged) {
      var next = { applied: 'screening', screening: 'interview', interview: 'offer', offer: 'hired' }[c.stage];
      if (c.stage !== 'offer') b.push(btn('data-rc-act="interview" data-id="' + c.id + '"', 'Interview'));
      if (c.stage === 'offer') {
        var o = c.offer;
        if (o && o.status === 'sent') b.push(btn('data-rc-act="offershare" data-id="' + c.id + '"', 'Send offer link', true), btn('data-rc-act="offerpaper" data-id="' + c.id + '"', 'Accepted on paper'), btn('data-rc-act="offerwithdraw" data-id="' + c.id + '"', 'Withdraw offer'));
        else b.push(btn('data-rc-act="offer" data-id="' + c.id + '"', o ? 'Make a new offer' : 'Make offer letter', true));
      } else if (next && next !== 'interview') b.push(btn('data-rc-act="stage" data-to="' + next + '" data-id="' + c.id + '"', 'Move to ' + SL[next], true));
      if (c.stage === 'applied') b.push(btn('data-rc-act="stage" data-to="screening" data-id="' + c.id + '"', 'Screening'));
      b.push(btn('data-rc-act="close" data-id="' + c.id + '"', 'Not hired'), btn('data-rc-act="edit" data-id="' + c.id + '"', 'Edit'));
    }
    if (canInvite() && c.stage === 'hired' && !c.invited) b.push(btn('data-rc-act="invite" data-id="' + c.id + '"', 'Send staff invitation', true));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function overview() {
    var fr = F(), d = S.data, cs = d.candidates || [], live = cs.filter(function (c) { return ['hired', 'rejected', 'withdrawn'].indexOf(c.stage) < 0; });
    var k = fr.kpis([{ label: 'Open jobs', value: (d.jobs || []).filter(function (j) { return j.status === 'open'; }).length }, { label: 'Candidates in progress', value: live.length },
      { label: 'Interviews coming', value: cs.reduce(function (a, c) { return a + (c.interviews || []).filter(function (i) { return i.status === 'scheduled' && new Date(i.starts_at) > new Date(); }).length; }, 0) },
      { label: 'Offers out', value: cs.filter(function (c) { return c.stage === 'offer'; }).length }]);
    var needs = [];
    cs.forEach(function (c) { (c.interviews || []).forEach(function (i) { if (i.mine && !i.scored_by_me && i.status === 'scheduled' && new Date(i.ends_at) < new Date()) needs.push({ title: 'Score the interview: ' + c.name, meta: c.job, since: i.ends_at, actions: btn('data-rc-act="score" data-id="' + i.id + '" data-name="' + esc(c.name) + '"', 'Score', true) }); }); });
    if (d.can_manage) cs.filter(function (c) { return c.stage === 'offer' && (!c.offer || c.offer.status !== 'sent'); }).forEach(function (c) { needs.push({ title: (c.offer && c.offer.status === 'declined' ? 'Offer declined: ' : 'Make the offer letter: ') + c.name, meta: c.offer && c.offer.reason ? c.offer.reason : c.job, since: c.updated_at, actions: btn('data-rc-act="offer" data-id="' + c.id + '"', c.offer ? 'Make a new offer' : 'Make offer letter') }); });
    if (canInvite()) cs.filter(function (c) { return c.stage === 'hired' && !c.invited; }).forEach(function (c) { needs.push({ title: 'Send the staff invitation: ' + c.name, meta: 'Hired for ' + c.job, since: c.updated_at, actions: btn('data-rc-act="invite" data-id="' + c.id + '"', 'Send invitation', true) }); });
    var pipe = '<div class="lzf-kpis">' + STAGES.slice(0, 5).map(function (s) { var n = cs.filter(function (c) { return c.stage === s[0]; }).length; return '<div class="lzf-kpi"><span>' + esc(s[1]) + '</span><b>' + n + '</b></div>'; }).join('') + '</div>';
    var feed = (d.events || []).slice(0, 10).map(function (e) { return { when: e.at, ref: e.candidate || 'Jobs', what: e.event.replace(/_/g, ' '), note: e.actor || '' }; });
    return k + fr.needs(needs, 'Nothing waits: no interview to score and no invitation to send.') + fr.section('Pipeline', pipe, { open: true }) + fr.section('Latest hiring activity', fr.feed(feed, 'No activity yet.'), { open: false, count: feed.length });
  }
  function candidatesTab() {
    var fr = F(), rows = (S.data.candidates || []).map(function (c) { return Object.assign({ stage_key: c.stage, job_key: String(c.job_id) }, c); });
    return fr.table('rc-cands', [{ k: 'name', label: 'Candidate', html: function (c) { return '<b>' + esc(c.name) + '</b><span class="lzf-sub">' + esc(c.job + (c.avg ? ' · score ' + c.avg + '/5' : '')) + '</span>' + (c.offer ? '<span class="lzf-sub" style="display:block">' + esc(offerLine(c.offer)) + '</span>' : ''); }, text: function (c) { return c.name + ' ' + c.job; } },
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
  var AUTO_INV = { sent: 'Sent', pending: 'Sent, not accepted yet', accepted: 'Accepted', revoked: 'Withdrawn', not_sent: 'Not sent yet', not_needed: 'Already on staff' };
  function tick(done) { return '<span class="pill ' + (done ? 'green' : 'grey') + '" aria-label="' + (done ? 'Done' : 'Not done') + '">' + (done ? '✓' : '○') + '</span>'; }
  function obRow(done, label, extra, act) {
    return '<div class="row" style="gap:8px;align-items:center;flex-wrap:wrap;padding:6px 0;border-top:1px solid var(--line,#e6e6e6)">' + tick(done) +
      '<span style="flex:1 1 180px;min-width:0;overflow-wrap:anywhere">' + esc(label) + (extra ? '<span class="lzf-sub" style="display:block">' + esc(extra) + '</span>' : '') + '</span>' + (act || '') + '</div>';
  }
  function obCard(o) {
    var fr = F(), m = S.ob.can_manage && o.status === 'open', inv = o.invite === 'accepted' || o.invite === 'not_needed' || o.invite === 'pending' || o.invite === 'sent';
    var rows = [];
    if (o.candidate_id) rows.push(obRow(inv, 'Staff invitation sent', AUTO_INV[o.invite] || o.invite,
      m && o.invite === 'not_sent' ? (canInvite() && !o.can_invite_reason ? btn('data-rc-act="invite" data-id="' + o.candidate_id + '"', 'Send invitation', true) : '<small class="muted">' + esc(o.can_invite_reason || 'The owner sends it.') + '</small>') : ''));
    rows.push(obRow(o.joined, 'Joined HQ', o.joined ? 'Their account is active.' : 'Ticks itself when they accept the invitation.'));
    rows.push(obRow(o.contract === 'active', 'Employment contract active', o.contract === 'draft' ? 'Drafted in Employees & Contracts, not active yet.' : o.contract === 'active' ? 'Active in Employees & Contracts.' : 'Add it in Employees & Contracts once they have joined.',
      m && o.contract !== 'active' && o.joined ? btn('data-go="employees"', 'Open Employees & Contracts') : ''));
    (o.items || []).forEach(function (it) {
      var kit = it.ref_kind === 'equipment' || it.key === 'equipment', rule = it.ref_kind === 'rule';
      var extra = it.done ? [it.value && (it.key === 'email' || kit || it.ref_kind === 'address') && it.label.indexOf(it.value) < 0 ? it.value : '', it.by ? 'by ' + it.by : (it.auto ? 'ticked itself' : ''), it.done_at ? fr.when(it.done_at) : ''].filter(Boolean).join(' · ')
        : it.key === 'email' ? 'Ticks itself once they sign in with their work address.' : it.ref_kind === 'course' ? 'Ticks itself when they finish it in Learning & Skills.' : rule ? (o.mine ? 'Read it in Documents, then accept it here.' : 'Ticks itself when ' + o.name + ' accepts it.') : '';
      var act = '', jd = o.joining || null, pid = o.profile_id || '';
      if (it.key === 'joining') {
        extra = it.done ? [jd && jd.pay_method ? 'Paid by ' + (jd.pay_method === 'bank' ? 'bank account' : 'Mobile Money') : '', jd ? (jd.has_card ? 'Ghana Card photo added' : 'No Ghana Card photo yet') : '', it.done_at ? fr.when(it.done_at) : ''].filter(Boolean).join(' · ')
          : (o.mine ? 'Your Ghana Card, SSNIT, emergency contact and how you are paid. Only you, HR and the owner see them.' : 'Ticks itself when ' + o.name + ' fills them in.');
        if (o.mine && o.status === 'open') act = btn('data-rc-act="jdform"', it.done ? 'Change my details' : 'Fill in my details', !it.done) + (it.done && jd && !jd.has_card ? btn('data-rc-act="jdphoto"', 'Add Ghana Card photo', true) : '');
        else if (S.ob.can_manage && it.done && pid) act = btn('data-rc-act="jdview" data-person="' + esc(pid) + '" data-name="' + esc(o.name) + '"', 'View details') + (jd && jd.has_card ? btn('data-rc-act="jdcard" data-person="' + esc(pid) + '"', 'Card photo') : '');
        rows.push(obRow(it.done, it.label, extra, act)); return;
      }
      if (it.key === 'documents') {
        extra = it.done ? ['by ' + (it.by || 'HR'), it.done_at ? fr.when(it.done_at) : ''].filter(Boolean).join(' · ') : (o.mine ? 'HR looks at your real Ghana Card on your first day.' : jd ? 'Look at the real card and compare it with the details they gave.' : 'Waits for their joining details.');
        if (m && jd && pid && !it.done) act = btn('data-rc-act="jdcheck" data-person="' + esc(pid) + '" data-name="' + esc(o.name) + '"', 'Check ID', true);
        rows.push(obRow(it.done, it.label, extra, act)); return;
      }
      if (rule && o.mine && !it.done && o.status === 'open') act = btn('data-go="documents"', 'Open Documents') + btn('data-rc-act="ruleok" data-id="' + it.ref_id + '" data-label="' + esc(it.label.replace(/^Read and accept: /, '')) + '"', 'I have read it', true);
      else if (m && !rule) act = kit && !it.done ? btn('data-rc-act="handover" data-id="' + it.id + '" data-label="' + esc(it.label.replace(/^Hand over: /, '')) + '"', 'Hand over', true)
        : btn('data-rc-act="obtick" data-id="' + it.id + '" data-key="' + esc(it.key) + '" data-done="' + (it.done ? '1' : '') + '"', it.done ? 'Undo' : (it.key === 'email' ? 'Enter address' : 'Done'), !it.done);
      rows.push(obRow(it.done, it.label, extra, act));
    });
    var head = '<p class="muted" style="margin:0 0 6px">' + esc([o.job_title, o.start_on ? 'Starts ' + fr.when(o.start_on) : 'No start date yet', o.company_email ? 'Company email: ' + o.company_email : ''].filter(Boolean).join(' · ')) + '</p>' +
      (o.note ? '<p style="margin:0 0 6px;font-size:14px">' + esc(o.note) + '</p>' : '') +
      (o.status !== 'open' ? '<p class="muted" style="margin:0 0 6px">' + esc((o.status === 'done' ? 'Finished ' : 'Cancelled ') + fr.when(o.closed_at) + (o.close_note ? ' · ' + o.close_note : '')) + '</p>' : '');
    var acts = m ? '<div class="row" style="gap:6px;flex-wrap:wrap;margin-top:8px">' + btn('data-rc-act="obsave" data-id="' + o.id + '"', 'Start date & note') + btn('data-rc-act="obadd" data-id="' + o.id + '"', '+ Step') +
      btn('data-rc-act="obclose" data-id="' + o.id + '" data-how="done"', 'Finish', !(o.open_steps || []).length) + btn('data-rc-act="obclose" data-id="' + o.id + '" data-how="cancelled"', 'Cancel') + '</div>' : '';
    var left = (o.open_steps || []).length, label = o.status === 'open' ? (left ? left + ' open' : 'ready to finish') : o.status === 'done' ? 'finished' : 'cancelled';
    return fr.section(o.name + (o.mine ? ' (you)' : ''), head + rows.join('') + acts, { open: o.status === 'open', count: label });
  }
  function callFn(body, fn) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/' + fn, { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function lvLeft(l) { var d = Number(l.days_left); return d > 1 ? d + ' days to go' : d === 1 ? 'last day tomorrow' : d === 0 ? 'last day today' : 'left ' + day(l.last_day); }
  function lvShort(l) { return l.notice && l.notice.earliest && l.last_day < l.notice.earliest; }
  function lv(id) { var x = S.lv || {}; return [].concat(x.leaving || [], x.mine || []).find(function (l) { return String(l.id) === String(id); }); }
  function lvCard(l, mineView) {
    var fr = F(), hr = !mineView && S.lv.can_manage && l.status === 'open', rows = [];
    (l.items || []).forEach(function (it) {
      var extra = it.done ? [it.value, it.by ? 'by ' + it.by : (it.auto ? 'ticked itself' : ''), it.done_at ? fr.when(it.done_at) : ''].filter(Boolean).join(' · ') : '', act = '';
      if (it.key === 'handover' && !it.done) { extra = l.open_tasks + ' open task' + (l.open_tasks === 1 ? '' : 's') + ' still assigned to ' + (mineView ? 'you' : l.name) + '. Reassign ' + (l.open_tasks === 1 ? 'it' : 'them') + ' in Tasks.'; if (hr) act = btn('data-go="co:tasks"', 'Open Tasks') + btn('data-rc-act="lvcheck" data-id="' + l.id + '"', 'Check again'); }
      else if (it.key === 'equipment' && !it.done) { extra = 'Still with ' + (mineView ? 'you' : l.name) + ': ' + (l.equipment || []).join(', ') + '. Record the return in Fixed Assets.'; if (hr) act = btn('data-go="fixedassets"', 'Open Fixed Assets') + btn('data-rc-act="lvcheck" data-id="' + l.id + '"', 'Check again'); }
      else if (it.key === 'certificate') { if (l.certificate) act = btn('data-rc-act="lvcertview" data-id="' + l.id + '"', 'Read it'); if (hr && !it.done) act = btn('data-rc-act="lvcert" data-id="' + l.id + '"', 'Write certificate', true); if (!it.done) extra = 'HQ writes it from their dates and job title. It does not give the reason for leaving.'; }
      else if (it.key === 'contract' && !it.done) extra = 'Ticks itself after the last day: their active contract ends on ' + day(l.last_day) + '.';
      else if (it.key === 'access' && !it.done) { extra = l.days_left > 0 ? 'Leave it until after work on their last day.' : 'Their sign-in still works.';
        if (!mineView && S.lv.owner && l.status === 'open') act = l.work_address ? btn('data-rc-act="lvend" data-id="' + l.id + '"', 'End access', l.days_left <= 0) : btn('data-go="co:people"', 'Remove from staff');
        else if (!mineView) extra += ' The owner ends it.'; }
      else if (hr && (it.key === 'final_pay' || it.key === 'exit_talk')) act = btn('data-rc-act="lvtick" data-id="' + it.id + '" data-key="' + it.key + '" data-done="' + (it.done ? '1' : '') + '"', it.done ? 'Undo' : 'Done', !it.done);
      rows.push(obRow(it.done, it.label, extra, act));
    });
    var n = l.notice || {}, short = lvShort(l);
    var head = '<p class="muted" style="margin:0 0 6px">' + esc([l.job_title, WHY[l.reason] || l.reason, 'Notice given ' + day(l.notice_on), 'Last day ' + day(l.last_day) + (l.status === 'open' ? ' (' + lvLeft(l) + ')' : '')].filter(Boolean).join(' · ')) + '</p>' +
      (n.words ? '<p style="margin:0 0 6px;font-size:14px">' + (short ? '<span class="pill amber">shorter than the legal notice</span> ' : '') + esc('Legal notice: ' + n.words + ', or pay in place of notice (Labour Act 2003, section 17).' + (short ? ' The earliest last day with full notice is ' + day(n.earliest) + '.' : '')) + '</p>' : '') +
      (l.reason === 'dismissed' && !mineView ? '<p style="margin:0 0 6px;font-size:14px"><span class="pill red">check first</span> ' + esc('Ending someone\'s job must follow the Labour Act rules on fair termination (sections 62 and 63). Get advice before the last day.') + '</p>' : '') +
      (l.note && !mineView ? '<p style="margin:0 0 6px;font-size:14px">' + esc(l.note) + '</p>' : '') +
      '<p style="margin:0 0 6px;font-size:14px"><b>Handover notes:</b> ' + esc(l.handover_note || (mineView ? 'Write what your colleagues need to carry on your work.' : 'None written yet.')) + '</p>' +
      (l.status !== 'open' ? '<p class="muted" style="margin:0 0 6px">' + esc((l.status === 'done' ? 'Finished ' : 'Cancelled ') + fr.when(l.closed_at) + (l.close_note ? ' · ' + l.close_note : '')) + '</p>' : '');
    var open_ = (l.items || []).filter(function (i) { return !i.done && i.key !== 'exit_talk'; }).length;
    var acts = (mineView && l.status === 'open') ? '<div class="row" style="gap:6px;flex-wrap:wrap;margin-top:8px">' + btn('data-rc-act="lvnote" data-id="' + l.id + '"', l.handover_note ? 'Change handover notes' : 'Write handover notes', !l.handover_note) + '</div>'
      : hr ? '<div class="row" style="gap:6px;flex-wrap:wrap;margin-top:8px">' + btn('data-rc-act="lvnote" data-id="' + l.id + '"', 'Handover notes') + btn('data-rc-act="lvclose" data-id="' + l.id + '"', 'Finish', !open_) + btn('data-rc-act="lvcancel" data-id="' + l.id + '"', 'They are staying') + '</div>' : '';
    return fr.section(l.name, head + rows.join('') + acts, { open: l.status === 'open', count: l.status === 'open' ? (open_ ? open_ + ' open' : 'ready to finish') : l.status === 'done' ? 'finished' : 'cancelled' });
  }
  function leavingTab() {
    var fr = F(), x = S.lv || {};
    if (!x.can_manage) return (x.mine || []).length ? '<p class="muted" style="margin:0;font-size:13px">Your last day and what is left to do. Write handover notes so your colleagues can carry on your work.</p>' + x.mine.map(function (l) { return lvCard(l, true); }).join('') : fr.empty('Nothing here.');
    var list = x.leaving || [], open_ = list.filter(function (l) { return l.status === 'open'; }), closed = list.filter(function (l) { return l.status !== 'open'; });
    var sug = (x.suggest || []).map(function (s) { return { title: 'Not confirmed after probation: ' + s.name, meta: 'Decided ' + fr.when(s.decided_at), actions: btn('data-rc-act="lvstart" data-person="' + esc(s.profile_id) + '" data-reason="not_confirmed"', 'Start leaving steps', true) }; });
    return (sug.length ? fr.needs(sug, '') : '') +
      '<p class="muted" style="margin:0;font-size:13px">Record a leaver with "+ Someone is leaving". Handover, equipment, the certificate, the contract and HQ access tick themselves. You tick final pay and the exit interview. Nobody loses access until the owner ends it.</p>' +
      (open_.length ? open_.map(function (l) { return lvCard(l, false); }).join('') : fr.empty('Nobody is leaving right now.')) +
      (closed.length ? fr.section('Finished and cancelled', closed.map(function (l) { return lvCard(l, false); }).join(''), { open: false, count: closed.length }) : '');
  }
  function onboardingTab() {
    var fr = F(), ob = S.ob || {}, list = ob.onboarding || [];
    if (!list.length) return fr.empty(ob.can_manage ? 'No onboarding yet. A checklist starts when you mark a candidate hired, or with "+ Onboard someone on staff".' : 'Nothing here yet.');
    var open_ = list.filter(function (o) { return o.status === 'open'; }), closed = list.filter(function (o) { return o.status !== 'open'; });
    return (ob.can_manage ? '<p class="muted" style="margin:0;font-size:13px">Invitation, joining, contract, work address, training and company rules tick themselves. The position\'s starter pack (set in the Position Catalogue) adds its own steps. You tick the rest, and hand equipment over.</p>' : '') +
      open_.map(obCard).join('') + (closed.length ? fr.section('Finished and cancelled', closed.map(obCard).join(''), { open: false, count: closed.length }) : '');
  }
  function ob(id) { return ((S.ob || {}).onboarding || []).find(function (o) { return String(o.id) === String(id); }); }
  function today() { var d = new Date(); return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10); }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-rc-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    if (isHome()) return home();
    var fr = F(), d = S.data, v = fr.viewFor(d.can_view);
    var ob = S.ob || {}, mine = (ob.onboarding || []).some(function (o) { return o.mine; });
    var tabs = v === 'overseer' && d.can_view ? [['overview', 'Overview'], ['candidates', 'Candidates'], ['jobs', 'Jobs']] : [['candidates', 'My interviews']];
    if (ob.can_manage) tabs.push(['onboarding', 'Onboarding']); else if (mine) tabs.push(['onboarding', 'My first days']);
    var lvx = S.lv || {}; if (lvx.can_manage) tabs.push(['leaving', 'Leaving', (lvx.leaving || []).filter(function (l) { return l.status === 'open'; }).length]); else if ((lvx.mine || []).length) tabs.push(['leaving', 'My last days']);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'overview' ? overview() : S.tab === 'jobs' ? jobsTab() : S.tab === 'onboarding' ? onboardingTab() : S.tab === 'leaving' ? leavingTab() : candidatesTab();
    var acts = d.can_manage ? '<div class="row lzf-actions">' + btn('data-rc-act="edit"', '+ Candidate', true) + btn('data-rc-act="job"', '+ Job') +
      (ob.can_manage ? btn('data-rc-act="obstart"', '+ Onboard someone on staff') : '') + ((S.lv || {}).can_manage ? btn('data-rc-act="lvstart"', '+ Someone is leaving') : '') + '</div>' : ((S.lv || {}).can_manage ? '<div class="row lzf-actions">' + btn('data-rc-act="lvstart"', '+ Someone is leaving', true) + '</div>' : '');
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-rc-tab') + (window.LZHome && (d.can_view || d.can_manage) ? window.LZHome.backTo('Recruitment home', 'data-rc-home') : '') + acts + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Recruitment tracks jobs and candidates, books interviews into each interviewer\'s Calendar with a free video link, and collects scorecards. When someone is hired, the owner, or HR with the invitation right, sends the normal staff invitation; Recruitment never creates accounts. HR can only invite into positions below their own level that carry no rights HR does not already hold. Each hire gets an onboarding checklist, with the starter pack the owner set on the position: training, company rules to read and accept, shared inboxes and equipment. The invitation names the work address, which becomes the person\'s only HQ sign-in and opens its inbox. Candidates not hired keep their details for 12 months, then the details are removed.</p></details></div>';
  }
  function localDT(d) { var z = new Date(d.getTime() - d.getTimezoneOffset() * 60000); return z.toISOString().slice(0, 16); }
  function jdPoints(d) {
    return ['Ghana Card (also their tax number): ' + (d.ghana_card || '—'), 'SSNIT: ' + (d.ssnit || 'not given'), 'Date of birth: ' + (d.date_of_birth ? day(d.date_of_birth) : '—'), 'Home: ' + (d.home_address || '—'),
      'Emergency contact: ' + [d.emergency_name, d.emergency_relation, d.emergency_phone].filter(Boolean).join(' · '),
      'Paid into: ' + (d.pay_method === 'bank' ? [d.bank_name, d.bank_branch, d.account_name, d.account_number].filter(Boolean).join(' · ') : [d.momo_network + ' Mobile Money', d.momo_number].join(' · ')),
      d.card_path ? 'Ghana Card photo: added (tap Card photo to open it)' : 'Ghana Card photo: not added yet',
      d.id_checked_at ? 'Card checked by ' + (d.id_checked_by || 'HR') + ' on ' + day(String(d.id_checked_at).slice(0, 10)) : 'Card not checked in person yet'];
  }
  function jdForm(d, pay) {
    var f = [{ name: 'card', label: 'Ghana Card number (also your tax number)', required: true, maxlength: 20, value: d.ghana_card || '', placeholder: 'GHA-123456789-0' },
      { name: 'ssnit', label: 'SSNIT number (leave empty if you have none yet)', maxlength: 20, value: d.ssnit || '', placeholder: 'C123456789012' },
      { name: 'dob', label: 'Date of birth', type: 'date', required: true, value: d.date_of_birth || '' },
      { name: 'addr', label: 'Home address', type: 'textarea', required: true, min: 5, maxlength: 300, value: d.home_address || '' },
      { name: 'ename', label: 'Emergency contact: name', required: true, min: 2, maxlength: 120, value: d.emergency_name || '' },
      { name: 'erel', label: 'How they are related to you', required: true, min: 2, maxlength: 60, value: d.emergency_relation || '', placeholder: 'Mother, brother, wife…' },
      { name: 'ephone', label: 'Emergency contact: phone', required: true, maxlength: 20, inputmode: 'tel', value: d.emergency_phone || '' }];
    f = f.concat(pay === 'bank' ? [{ name: 'bank', label: 'Bank', required: true, maxlength: 80, value: d.bank_name || '', placeholder: 'GCB Bank' }, { name: 'branch', label: 'Branch (optional)', maxlength: 80, value: d.bank_branch || '' },
        { name: 'aname', label: 'Name on the account', required: true, maxlength: 120, value: d.account_name || '' }, { name: 'acct', label: 'Account number', required: true, maxlength: 24, inputmode: 'numeric', value: d.account_number || '' }]
      : [{ name: 'net', label: 'Mobile Money network', type: 'select', options: [['MTN', 'MTN'], ['Telecel', 'Telecel'], ['AirtelTigo', 'AirtelTigo']], value: d.momo_network || 'MTN' }, { name: 'momo', label: 'Mobile Money number', required: true, maxlength: 13, inputmode: 'tel', value: d.momo_number || '', placeholder: '0241234567' }]);
    return UI.ask({ title: 'Your joining details', body: 'HR needs these for your records, tax, SSNIT and pay. Only you, HR and the owner see them.', fields: f, action: 'Save my details',
      run: function (v) { return rpc('jd_save', { ghana_card_: v.card, ssnit_: v.ssnit || '', date_of_birth_: v.dob, home_address_: v.addr, emergency_name_: v.ename, emergency_relation_: v.erel, emergency_phone_: v.ephone, pay_method_: pay,
        bank_name_: v.bank || null, bank_branch_: v.branch || null, account_name_: v.aname || null, account_number_: v.acct || null, momo_network_: v.net || null, momo_number_: v.momo || null }); },
      done: d.has_card ? 'Details saved.' : 'Details saved. Next, add a photo of your Ghana Card.', after: refresh });
  }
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
      UI.tell({ title: c.name + ' · ' + (SL[c.stage] || c.stage), points: [c.job, [c.phone, c.email].filter(Boolean).join(' · ') || 'No contact details', c.cv_link ? 'CV: ' + c.cv_link : 'No CV link'].concat(c.offer ? [offerLine(c.offer) + (c.offer.status === 'declined' && c.offer.reason ? ' (' + c.offer.reason + ')' : '')] : []).concat(c.notes ? [c.notes] : [])
        .concat((c.interviews || []).map(function (i) { return 'Interview ' + fr.when(i.starts_at) + ' (' + i.status + ')' + (i.meeting_url ? ' · ' + i.meeting_url : '') + ' · ' + (i.panel || []).map(function (p) { return p.name + (p.scored ? ' ✓' : ''); }).join(', ') +
          ((i.scores || []).length ? ' · ' + i.scores.map(function (s) { return s.by + ': ' + REC[s.recommendation] + (s.skills ? ' (' + [s.skills, s.experience, s.attitude, s.communication].join('/') + ')' : '') + ((s.req_scores || []).length ? ' · ' + s.req_scores.map(function (q) { return q.label + ' ' + q.score + '/5'; }).join(', ') : '') + (s.comment ? ' – ' + s.comment : ''); }).join('; ') : ''); })) }); },
    interview: function (b) { var c = cand(b.dataset.id); return UI.ask({ title: 'Interview ' + (c ? c.name : ''), body: 'Each interviewer gets a private Calendar entry and is told.', fields: [
        { name: 'at', label: 'Starts', type: 'datetime-local', required: true, value: localDT(new Date(Date.now() + 86400000)) }, { name: 'mins', label: 'Minutes', type: 'number', value: 45 },
        { name: 'who', label: 'Interviewer', type: 'select', options: (S.data.staff || []).map(function (p) { return [p.id, p.name]; }) },
        { name: 'who2', label: 'Second interviewer (optional)', type: 'select', options: [['', 'None']].concat((S.data.staff || []).map(function (p) { return [p.id, p.name]; })) },
        { name: 'video', label: 'How to meet', type: 'select', options: [['jitsi', 'Free video link (Jitsi)'], ['link', 'Paste a Zoom / Meet link'], ['none', 'In person']], value: 'jitsi' },
        { name: 'url', label: 'Meeting link (if pasted)', maxlength: 1000 }, { name: 'loc', label: 'Place (if in person)', maxlength: 240 }],
        action: 'Book interview', run: function (v) { var who = [v.who].concat(v.who2 && v.who2 !== v.who ? [v.who2] : []); return rpc('rc_interview_add', { cand_: Number(b.dataset.id), starts_at_: new Date(v.at).toISOString(), minutes_: Number(v.mins || 45), interviewers_: who, video_: v.video, meeting_url_: v.url, location_: v.loc }); }, done: 'Interview booked.', after: refresh }); },
    score: function (b) { var n = [['5', '5 – excellent'], ['4', '4 – good'], ['3', '3 – fair'], ['2', '2 – weak'], ['1', '1 – poor']];
      var reqs = ((candOfInterview(b.dataset.id) || {}).requirements || []);
      return UI.ask({ title: 'Score ' + (b.dataset.name || 'the candidate'), body: reqs.length ? 'First, how well they meet each thing the position needs. Your scorecard cannot be changed once sent.' : 'Your scorecard cannot be changed once sent.', fields: reqs.map(function (r, i) { return { name: 'req' + i, label: r, type: 'select', options: n, value: '3' }; }).concat([
        { name: 'skills', label: 'Skills for the job', type: 'select', options: n, value: '3' }, { name: 'exp', label: 'Experience', type: 'select', options: n, value: '3' },
        { name: 'att', label: 'Attitude', type: 'select', options: n, value: '3' }, { name: 'com', label: 'Communication', type: 'select', options: n, value: '3' },
        { name: 'rec', label: 'Recommendation', type: 'select', options: Object.keys(REC).map(function (k) { return [k, REC[k]]; }), value: 'yes' },
        { name: 'comment', label: 'Comment', type: 'textarea', maxlength: 2000 }]),
        action: 'Send scorecard', run: function (v) { return rpc('rc_score', { interview_: Number(b.dataset.id), skills_: Number(v.skills), experience_: Number(v.exp), attitude_: Number(v.att), communication_: Number(v.com), recommendation_: v.rec, comment_: v.comment,
          req_scores_: reqs.map(function (r, i) { return { label: r, score: Number(v['req' + i]) }; }) }); }, done: 'Scorecard sent.', after: refresh }); },
    stage: function (b) { var to = b.dataset.to, c = cand(b.dataset.id);
      return UI.ask({ title: (to === 'hired' ? 'Mark ' : 'Move ') + (c ? c.name : '') + (to === 'hired' ? ' hired?' : ' to ' + SL[to] + '?'),
        points: to === 'hired' ? [canInvite() ? 'You can then send the staff invitation.' : 'The owner is asked to send the staff invitation.', 'Their onboarding checklist starts now, under Onboarding.'] : [],
        fields: [{ name: 'note', label: to === 'offer' ? 'Offer (pay, start date)' : 'Note (optional)', type: 'textarea', maxlength: 500 }].concat(to === 'hired' ? [{ name: 'start', label: 'First working day (optional)', type: 'date' }] : []),
        action: to === 'hired' ? 'Mark hired' : 'Move', run: function (v) { return rpc('rc_stage', { cand_: Number(b.dataset.id), stage_: to, note_: v.note || '' }).then(function (r) {
          return to === 'hired' && v.start && S.ob ? rpc('rc_onboard_start', { cand_: Number(b.dataset.id), profile_: null, start_on_: v.start }) : r; }); }, done: 'Updated.', after: refresh }); },
    close: function (b) { return UI.ask({ title: 'Close this application?', fields: [{ name: 'how', label: 'Outcome', type: 'select', options: [['rejected', 'Not hired'], ['withdrawn', 'Candidate withdrew']], value: 'rejected' }, { name: 'note', label: 'Why (kept with the record)', type: 'textarea', required: true, min: 3, maxlength: 500 }],
        action: 'Close', run: function (v) { return rpc('rc_stage', { cand_: Number(b.dataset.id), stage_: v.how, note_: v.note }); }, done: 'Application closed. Personal details are removed after 12 months.', after: refresh }); },
    offer: function (b) { var c = cand(b.dataset.id); if (!c) return;
      return rpc('prg_for_candidate', { cand_: c.id }).catch(function () { return null; }).then(function (pg) { return ACT.offerForm(c, pg); }); },
    offerForm: function (c, pg) {
      var months = [0, 1, 2, 3, 4, 5, 6].map(function (n) { return [String(n), n === 0 ? 'No probation' : n + (n === 1 ? ' month' : ' months')]; });
      var rg = pg && pg.range, money = function (n) { return Number(n).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); };
      var rangeLine = rg ? 'Pay range for ' + pg.position + ': ' + rg.currency + ' ' + money(rg.min) + ' to ' + money(rg.max) + ' a month.' + (pg.owner ? ' As the owner, you can offer outside it.' : ' Offers outside it need the owner.') : null;
      return UI.ask({ title: 'Offer letter for ' + c.name, body: 'HQ writes the letter from the job (' + c.job + ') and these terms, signed by you. You then send the private link by WhatsApp or email.',
        points: (rangeLine ? [rangeLine] : []).concat(['They accept by typing their name on the letter, which marks them hired.', 'Their staff invitation comes after they accept.']),
        fields: [{ name: 'pay', label: 'Pay', type: 'number', required: true, min: 1, inputmode: 'decimal', placeholder: '2500' },
          { name: 'cur', label: 'Currency', type: 'select', options: [['GHS', 'GHS (cedis)'], ['USD', 'USD'], ['NGN', 'NGN']], value: 'GHS' },
          { name: 'freq', label: 'Paid', type: 'select', options: [['monthly', 'Per month'], ['weekly', 'Per week'], ['daily', 'Per day'], ['hourly', 'Per hour']], value: 'monthly' },
          { name: 'start', label: 'Start date', type: 'date', required: true, value: addDays(14) },
          { name: 'prob', label: 'Probation', type: 'select', options: months, value: '3' },
          { name: 'leave', label: 'Annual leave (working days, at least 15)', type: 'number', value: 15 },
          { name: 'until', label: 'Last day to accept', type: 'date', required: true, value: addDays(7) }],
        action: 'Make the offer', run: function (v) { return rpc('rc_offer_make', { cand_: c.id, pay_: Number(v.pay), currency_: v.cur, frequency_: v.freq, start_on_: v.start, probation_: Number(v.prob), leave_days_: Number(v.leave || 15), expires_on_: v.until }); },
        done: 'Offer letter ready.', after: function () { return refresh().then(function () { var n = cand(c.id); if (n && n.offer && n.offer.status === 'sent') return ACT.offershare({ dataset: { id: String(c.id) } }); }); } }); },
    offershare: function (b) { var c = cand(b.dataset.id), link = offerLink(c); if (!link) return;
      var first = String(c.name).trim().split(/\s+/)[0], text = 'Hello ' + first + ', here is your offer letter from Lytmoz for the ' + c.job + ' position. Please read it and answer by ' + day(c.offer.expires_on) + ': ' + link;
      var ways = [];
      if (waNumber(c.phone)) ways.push(['wa', 'WhatsApp to ' + c.phone]);
      if (c.email) ways.push(['mail', 'Email to ' + c.email]);
      ways.push(['copy', 'Copy the link']);
      return UI.ask({ title: 'Send the offer to ' + c.name, body: 'This link opens their letter. Only send it to them.', points: [offerLine(c.offer)],
        fields: [{ name: 'how', label: 'Send by', type: 'select', options: ways, value: ways[0][0] }], action: 'Open',
        run: function (v) {
          if (v.how === 'wa') window.open('https://wa.me/' + waNumber(c.phone) + '?text=' + encodeURIComponent(text), '_blank', 'noopener');
          else if (v.how === 'mail') location.href = 'mailto:' + encodeURIComponent(c.email) + '?subject=' + encodeURIComponent('Your offer from Lytmoz') + '&body=' + encodeURIComponent(text);
          else if (navigator.clipboard) return navigator.clipboard.writeText(link).catch(function () {});
          return Promise.resolve();
        }, done: 'Done.' }); },
    offerpaper: function (b) { var c = cand(b.dataset.id); if (!c || !c.offer) return;
      return UI.ask({ title: 'Did ' + c.name + ' accept on paper?', body: 'Use this only when they signed a printed copy of the letter. Keep the signed copy in Documents.',
        fields: [{ name: 'name', label: 'The name they signed with', required: true, min: 2, maxlength: 120, value: c.name }], action: 'Record acceptance',
        run: function (v) { return rpc('rc_offer_record', { offer_: c.offer.id, name_: v.name }); }, done: 'Acceptance recorded. They are now hired.', after: refresh }); },
    offerwithdraw: function (b) { var c = cand(b.dataset.id); if (!c || !c.offer) return;
      return UI.ask({ title: 'Withdraw the offer to ' + c.name + '?', body: 'Their link stops working. You can make a new offer afterwards.', danger: true,
        fields: [{ name: 'why', label: 'Why (kept with the record)', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Withdraw offer',
        run: function (v) { return rpc('rc_offer_withdraw', { offer_: c.offer.id, why_: v.why }); }, done: 'Offer withdrawn.', after: refresh }); },
    invite: function (b) { var c = cand(b.dataset.id); return UI.ask({ title: 'Send the staff invitation to ' + (c ? c.name : '') + '?',
        points: ['The invitation goes to ' + (c && c.email ? c.email : 'their own email') + ' or their WhatsApp.', 'Their work address becomes their only HQ sign-in, and signing in opens its inbox.', 'They get the position\'s duties, rights and starter pack when they join.'],
        fields: [{ name: 'work', label: 'Work address (before @' + dom() + ')', required: true, min: 2, maxlength: 40, value: localFor(c && c.name), placeholder: 'kofi' }], action: 'Create invitation',
        run: function (v) { return rpc('rc_invite', { cand_: Number(b.dataset.id), work_local_: String(v.work || '').trim().toLowerCase().split('@')[0] }).then(function (r) { S.link = location.origin + '/join.html?t=' + r.token; S.work = r.work_email; }); },
        done: 'Invitation created.', after: function () { refresh().then(function () { if (S.link) UI.tell({ title: 'Share this join link', body: S.link, points: (S.work ? ['They sign in with ' + S.work + '.'] : []).concat([S.data.owner ? 'It also appears under People & Roles → Invitations.' : 'Send it to them by WhatsApp or email. The owner has been told.']) }); S.link = null; S.work = null; }); } }); },
    handover: function (b) { var ob_ = S.ob || {}, assets = ob_.can_assets ? (ob_.assets || []) : [];
      return UI.ask({ title: 'Hand over: ' + (b.dataset.label || 'equipment'), body: assets.length ? 'Pick the item from Fixed Assets so it records who holds it, or leave it as not listed.' : 'Tick this once it is handed over.',
        fields: assets.length ? [{ name: 'asset', label: 'Which item', type: 'select', options: [['', 'Not listed in Fixed Assets']].concat(assets.map(function (a) { return [String(a.id), a.name + ' · ' + a.reference]; })) }] : [],
        action: 'Handed over', run: function (v) { return rpc('rc_onboard_handover', { item_: Number(b.dataset.id), asset_: v && v.asset ? Number(v.asset) : null }); }, done: 'Handed over.', after: refresh }); },
    jdform: function () {
      return rpc('jd_mine').then(function (d) {
        d = d || {}; S.jdPay = null;
        return UI.ask({ title: 'How are you paid?', body: 'Lytmoz pays your salary into this account.', fields: [{ name: 'pay', label: 'Paid into', type: 'select', options: [['momo', 'Mobile Money'], ['bank', 'Bank account']], value: d.pay_method || 'momo' }],
          action: 'Next', run: function (v) { S.jdPay = v.pay; return Promise.resolve(); } }).then(function () { if (S.jdPay) return jdForm(d, S.jdPay); });
      }).catch(function (e) { UI.tell({ title: 'Could not open your details', body: friendly(e) }); });
    },
    jdphoto: function () {
      var me = S.data && S.data.me, inp = document.createElement('input');
      inp.type = 'file'; inp.accept = 'image/jpeg,image/png,image/webp,application/pdf'; inp.setAttribute('capture', 'environment');
      inp.addEventListener('change', function () {
        var f = inp.files && inp.files[0]; if (!f || !me) return;
        if (f.size > 5 * 1024 * 1024) return UI.tell({ title: 'That photo is too big', body: 'Use a photo under 5 MB.' });
        var ext = (/\.(jpe?g|png|webp|pdf)$/i.exec(f.name) || ['', 'jpg'])[1].toLowerCase(), path = me + '/ghana-card-' + Date.now() + '.' + ext;
        sb.storage.from('hq-staff-files').upload(path, f, { contentType: f.type || 'image/jpeg', upsert: false })
          .then(function (r) { if (r.error) throw r.error; return rpc('jd_card_set', { path_: path }); })
          .then(function () { UI.tell({ title: 'Ghana Card photo added', body: 'Only you, HR and the owner can open it.' }); return refresh(); })
          .catch(function (e) { UI.tell({ title: 'The photo did not upload', body: friendly(e) }); });
      });
      inp.click();
    },
    jdview: function (b) { var person = b.dataset.person, name = b.dataset.name || '';
      return rpc('jd_view', { person: person }).then(function (d) {
        if (!d || !d.submitted) return UI.tell({ title: name + ' has not filled in their details yet' });
        var nums = [['', 'Nothing, just close']].concat([['ghana_card', 'Ghana Card number'], ['ssnit', 'SSNIT number'], [d.pay_method === 'bank' ? 'account_number' : 'momo_number', d.pay_method === 'bank' ? 'Account number' : 'Mobile Money number']].filter(function (x) { return d[x[0]]; }));
        return UI.ask({ title: 'Joining details: ' + name, body: 'Numbers show their last 4 digits. Opening a full number is recorded.', points: jdPoints(d), fields: [{ name: 'open', label: 'Open a full number', type: 'select', options: nums, value: '' }],
          action: 'Done', run: function (v) { if (!v.open) return Promise.resolve(); return rpc('jd_reveal', { person: person, field_: v.open }).then(function (val) { S.jdShow = { label: (nums.find(function (x) { return x[0] === v.open; }) || ['', ''])[1], val: val }; }); },
          after: function () { if (S.jdShow) { var x = S.jdShow; S.jdShow = null; UI.tell({ title: x.label + ' for ' + name, body: x.val || 'Not given.' }); } } });
      }).catch(function (e) { UI.tell({ title: 'Could not open the details', body: friendly(e) }); });
    },
    jdcard: function (b) { var w = window.open('', '_blank');
      rpc('jd_view', { person: b.dataset.person }).then(function (d) {
        if (!d || !d.card_path) throw new Error('No Ghana Card photo yet.');
        return sb.storage.from('hq-staff-files').createSignedUrl(d.card_path, 120);
      }).then(function (r) { if (r.error) throw r.error; if (w) w.location.href = r.data.signedUrl; else location.href = r.data.signedUrl; })
        .catch(function (e) { if (w) w.close(); UI.tell({ title: 'Could not open the photo', body: friendly(e) }); });
    },
    jdcheck: function (b) { var person = b.dataset.person, name = b.dataset.name || '';
      return rpc('jd_view', { person: person }).then(function (d) {
        return UI.confirm({ title: 'Check ' + name + '\'s Ghana Card', body: 'Look at the real card. Check that the photo is them, the name matches, and the number ends in ' + String(d.ghana_card || '').replace(/^•+/, '') + '.', points: jdPoints(d).slice(0, 3),
          action: 'I checked the card', run: function () { return rpc('jd_check', { person: person }); }, done: 'ID checked.', after: refresh });
      }).catch(function (e) { UI.tell({ title: 'Could not open the details', body: friendly(e) }); });
    },
    ruleok: function (b) { return UI.confirm({ title: 'Accept ' + (b.dataset.label || 'this document') + '?', points: ['Confirm that you have read it and will follow it.', 'HR sees the date you accepted it.'], action: 'I accept',
        run: function () { return rpc('rc_rule_accept', { file_: Number(b.dataset.id) }); }, done: 'Accepted.', after: refresh }); },
    obstart: function () { var ppl = (S.ob || {}).staff || [];
      if (!ppl.length) return UI.tell({ title: 'Everyone on staff already has a checklist', body: 'Hired candidates get one automatically.' });
      return UI.ask({ title: 'Onboard someone already on staff', fields: [{ name: 'who', label: 'Person', type: 'select', options: ppl.map(function (p) { return [p.id, p.name]; }) },
        { name: 'start', label: 'First working day (optional)', type: 'date', value: today() }],
        action: 'Start checklist', run: function (v) { return rpc('rc_onboard_start', { cand_: null, profile_: v.who, start_on_: v.start || null }); }, done: 'Checklist started.', after: function () { S.tab = 'onboarding'; return refresh(); } }); },
    obsave: function (b) { var o = ob(b.dataset.id); if (!o) return;
      return UI.ask({ title: 'Onboarding: ' + o.name, fields: [{ name: 'start', label: 'First working day', type: 'date', value: o.start_on || '' }, { name: 'note', label: 'Note', type: 'textarea', maxlength: 2000, value: o.note || '' }],
        action: 'Save', run: function (v) { return rpc('rc_onboard_save', { onb_: o.id, start_on_: v.start || null, note_: v.note || '' }); }, done: 'Saved.', after: refresh }); },
    obadd: function (b) { return UI.ask({ title: 'Add a step', fields: [{ name: 'label', label: 'Step', required: true, min: 2, maxlength: 160 }],
        action: 'Add', run: function (v) { return rpc('rc_onboard_item_add', { onb_: Number(b.dataset.id), label_: v.label }); }, done: 'Step added.', after: refresh }); },
    obtick: function (b) { var id = Number(b.dataset.id), done = !b.dataset.done;
      if (done && b.dataset.key === 'email') return UI.ask({ title: 'Company email created', body: 'Enter the address only once the mailbox exists. Nothing is created from here.',
        fields: [{ name: 'addr', label: 'Company email address', type: 'email', required: true, maxlength: 200, placeholder: 'name@lytmoz.com' }],
        action: 'Save', run: function (v) { return rpc('rc_onboard_tick', { item_: id, done_: true, value_: v.addr }); }, done: 'Company email saved.', after: refresh });
      if (!done) return UI.confirm({ title: 'Mark this step as not done?', action: 'Undo', run: function () { return rpc('rc_onboard_tick', { item_: id, done_: false, value_: '' }); }, done: 'Step reopened.', after: refresh });
      return rpc('rc_onboard_tick', { item_: id, done_: true, value_: '' }).then(function () { UI.ok('Step done.'); return refresh(); }, function (e) { UI.fail(e); }); },
    obclose: function (b) { var o = ob(b.dataset.id); if (!o) return; var fin = b.dataset.how === 'done', left = o.open_steps || [];
      return UI.ask({ title: (fin ? 'Finish onboarding for ' : 'Cancel onboarding for ') + o.name + '?', points: fin && left.length ? ['Still open: ' + left.join(', ') + '.'] : [],
        fields: fin && !left.length ? [] : [{ name: 'why', label: fin ? 'Why finish with steps open' : 'Why cancel (for example, they did not start)', type: 'textarea', required: true, min: 3, maxlength: 500 }],
        action: fin ? 'Finish' : 'Cancel onboarding', run: function (v) { return rpc('rc_onboard_close', { onb_: o.id, how_: b.dataset.how, why_: v.why || '' }); }, done: fin ? 'Onboarding finished.' : 'Onboarding cancelled.', after: refresh }); }
  };
  function afterLv() { S.tab = 'leaving'; S.home = false; return refresh(); }
  ACT.lvstart = function (b) { var x = S.lv || {}, who = (x.staff || []).concat((x.suggest || []).map(function (s) { return { id: s.profile_id, name: s.name }; }));
    return UI.ask({ title: 'Someone is leaving', body: 'HQ starts their leaving checklist and tells them their last day. Their access stays on until the owner ends it.', fields: [
      { name: 'who', label: 'Who', type: 'select', options: who.map(function (p) { return [p.id, p.name]; }), value: b.dataset.person || '' },
      { name: 'why', label: 'Why', type: 'select', options: Object.keys(WHY).map(function (k) { return [k, WHY[k]]; }), value: b.dataset.reason || 'resigned' },
      { name: 'on', label: 'Day notice was given (their letter, or yours)', type: 'date', required: true, value: today() },
      { name: 'last', label: 'Last working day', type: 'date', required: true, value: '' },
      { name: 'note', label: 'Note (needed for a dismissal)', type: 'textarea', maxlength: 2000 }],
      action: 'Start leaving steps', run: function (v) { return rpc('lv_start', { profile_: v.who, reason_: v.why, notice_on_: v.on, last_day_: v.last, note_: v.note || '' }); },
      done: function (r) { return r && r.short ? 'Leaving steps started. The last day is shorter than the legal notice of ' + r.notice.words.replace(/ \(.*/, '') + ': pay in place of the rest, or move the last day.' : 'Leaving steps started.'; }, after: afterLv }); };
  ACT.lvtick = function (b) { var undo = !!b.dataset.done, pay = b.dataset.key === 'final_pay';
    if (undo) return UI.confirm({ title: 'Mark this step as not done?', action: 'Undo', run: function () { return rpc('lv_tick', { item_: Number(b.dataset.id), done_: false, value_: '' }); }, done: 'Step reopened.', after: afterLv });
    return UI.ask({ title: pay ? 'Final pay' : 'Exit interview', body: pay ? 'Work it out in Payroll: days worked up to the last day, unused leave, and any pay in place of notice.' : 'Ask why they are leaving and what we can do better. Keep it short; only HR and the owner see it.',
      fields: [{ name: 'v', label: pay ? 'What the final pay covers, and when it is paid' : 'What they said (optional)', type: 'textarea', required: pay, min: pay ? 5 : 0, maxlength: 500 }],
      action: 'Mark done', run: function (v) { return rpc('lv_tick', { item_: Number(b.dataset.id), done_: true, value_: v.v || '' }); }, done: 'Step done.', after: afterLv }); };
  ACT.lvcheck = function (b) { return rpc('lv_check', { leaving_: Number(b.dataset.id) }).then(afterLv, function (e) { UI.tell({ title: 'Could not check', points: [friendly(e)] }); }); };
  ACT.lvnote = function (b) { var l = lv(b.dataset.id); return UI.ask({ title: 'Handover notes', body: 'What colleagues need to carry on: open work, clients, passwords to change, where files are.', fields: [{ name: 'n', label: 'Notes', type: 'textarea', rows: 6, maxlength: 4000, value: l ? l.handover_note : '' }],
      action: 'Save', run: function (v) { return rpc('lv_handover', { leaving_: Number(b.dataset.id), note_: v.n || '' }); }, done: 'Handover notes saved.', after: afterLv }); };
  ACT.lvcert = function (b) { var l = lv(b.dataset.id); return UI.confirm({ title: 'Write the certificate of service for ' + (l ? l.name : '') + '?', points: ['It says they worked at Lytmoz, their job title and their dates. It does not give the reason for leaving.', 'You can read it here and give it to them on their last day.'],
      action: 'Write it', run: function () { return rpc('lv_certificate', { leaving_: Number(b.dataset.id) }); }, done: 'Certificate written.', after: afterLv }); };
  ACT.lvcertview = function (b) { var l = lv(b.dataset.id); if (l && l.certificate) UI.tell({ title: 'Certificate of service · ' + l.name, points: l.certificate.split('\n').map(function (t) { return t.replace(/^## /, ''); }).filter(function (t) { return t.trim(); }) }); };
  ACT.lvend = function (b) { var l = lv(b.dataset.id); if (!l) return; var early = Number(l.days_left) > 0;
    return UI.confirm({ title: 'End ' + l.work_address + '?', danger: true, points: (early ? ['Their last day is ' + day(l.last_day) + '. Ending now stops their work before then.'] : []).concat([l.name + ' can no longer sign in to HQ, from now on.', 'Their positions, rights and shared inboxes end. Their mail and history stay in HQ, and new mail to ' + l.work_address + ' comes to you.']),
      action: 'End access', run: function () { return callFn({ action: 'end', person: l.profile_id }, 'staff-access'); }, done: 'Access ended.', after: afterLv }); };
  ACT.lvclose = function (b) { var l = lv(b.dataset.id); return UI.ask({ title: 'Finish leaving steps for ' + (l ? l.name : '') + '?', fields: [{ name: 'n', label: 'Note (optional)', maxlength: 500 }],
      action: 'Finish', run: function (v) { return rpc('lv_close', { leaving_: Number(b.dataset.id), note_: v.n || '' }); }, done: 'Leaving steps finished.', after: afterLv }); };
  ACT.lvcancel = function (b) { var l = lv(b.dataset.id); return UI.ask({ title: (l ? l.name : 'They') + ' is staying?', body: 'This cancels the leaving steps and tells them. If their contract was already ended, set it again in Employees & Contracts.', fields: [{ name: 'n', label: 'Why (for example, resignation withdrawn)', required: true, min: 5, maxlength: 500 }],
      action: 'Cancel leaving steps', run: function (v) { return rpc('lv_cancel', { leaving_: Number(b.dataset.id), note_: v.n }); }, done: 'Leaving steps cancelled.', after: afterLv }); };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-rc-tab],[data-rc-act],[data-rc-retry],[data-rc-home]'); if (!b || !b.closest('[data-panel="recruitment"]')) return;
    if (b.dataset.rcTab) { S.tab = b.dataset.rcTab; S.home = false; paint(); window.scrollTo(0, 0); return; }
    if (b.hasAttribute('data-rc-home')) { S.home = true; paint(); window.scrollTo(0, 0); return; }
    if (b.dataset.rcRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.rcAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZRecruitment = { open: open };
})();
