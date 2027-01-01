// App 18 · CRM. The public consultation request from lytmoz.com is the intake record; CRM stages, owner,
// follow-up and notes go through permission-checked database functions. Assigning a lead notifies the new owner.
// Mark as won (1 Jan 2027): one form makes the business, adds the person to Contacts and starts their subscription
// (crm_lead_win). It sends nothing to the client and makes no invoice. Stages sit in a dropdown, not a row of tabs.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var root = function () { return document.getElementById(M.target || 'leads'); };
  var stages = [
    ['new_prospect','New prospect'],['contacted','Contacted'],['engaged','Engaged'],
    ['qualified','Qualified'],['proposal_requested','Proposal requested'],
    ['proposal_sent','Proposal sent'],['won','Won'],['lost','Lost'],['nurture','Nurture']
  ];
  var M = { rows: [], q: '', stage: 'all', due: 'all', open: null, notes: [], busy: false, err: null, user: null, loaded: false, target: 'leads', team: [], view: 'home', wins: {}, win: null };
  function rpc(name, args) { return sb.rpc(name, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function msg(t, kind) { var e = document.getElementById('crm-msg'); if (e) { LZ.setMsg(e, t, kind); e.hidden = !t; } }
  function friendly(e) {
    var s = e && e.message || 'Something went wrong. Try again.';
    if (/schema cache|Could not find the function/i.test(s)) return 'CRM needs its database update before it can be used.';
    if (/permission|consultations.manage|42501/i.test(s)) return 'Your account does not have permission to manage CRM leads.';
    return s;
  }
  function day(v) { return v ? new Date(v).toLocaleDateString(undefined, { day:'numeric', month:'short', year:'numeric' }) : '—'; }
  function dateValue(v) {
    if (!v) return '';
    var d = new Date(v); if (isNaN(d.getTime())) return '';
    return d.getFullYear() + '-' + ('0'+(d.getMonth()+1)).slice(-2) + '-' + ('0'+d.getDate()).slice(-2) + 'T' + ('0'+d.getHours()).slice(-2) + ':' + ('0'+d.getMinutes()).slice(-2);
  }
  function stageName(v) { var x = stages.filter(function (s) { return s[0] === v; })[0]; return x ? x[1] : v || 'New prospect'; }
  function stageOptions(v) { return stages.map(function (s) { return '<option value="'+s[0]+'"'+(s[0]===v?' selected':'')+'>'+s[1]+'</option>'; }).join(''); }
  function dueLabel(v) {
    if (!v) return 'No follow-up scheduled';
    var n = new Date(v), now = new Date();
    if (n < now) return 'Overdue · ' + n.toLocaleString(undefined,{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'});
    return 'Follow up · ' + n.toLocaleString(undefined,{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'});
  }
  function load() {
    M.err = null;
    return Promise.all([
      rpc('crm_leads_list', { q_: null, stage_: null, due_: null }),
      sb.auth.getUser().then(function (r) { if (r.error) throw r.error; return r.data.user; }),
      rpc('crm_team').catch(function () { return []; }),
      rpc('crm_lead_wins').catch(function () { return []; })
    ]).then(function (r) { M.rows = r[0] || []; M.user = r[1]; M.team = r[2] || []; M.wins = {}; (r[3] || []).forEach(function (w) { M.wins[w.lead_id] = w; }); M.loaded = true; }, function (e) { M.err = friendly(e); });
  }
  function visible() {
    var q = M.q.trim().toLowerCase();
    return M.rows.filter(function (l) {
      var text = [l.name,l.whatsapp,l.website,l.message,l.source,l.next_action,l.assigned_name].join(' ').toLowerCase();
      if (q && text.indexOf(q) < 0) return false;
      if (M.stage !== 'all' && l.stage !== M.stage) return false;
      if (M.due === 'overdue' && !(l.next_action_at && new Date(l.next_action_at) < new Date())) return false;
      if (M.due === 'today') {
        if (!l.next_action_at) return false;
        var d = new Date(l.next_action_at), n = new Date();
        if (d.toDateString() !== n.toDateString()) return false;
      }
      if (M.due === 'unscheduled' && l.next_action_at) return false;
      return true;
    });
  }
  function counts() {
    var o = { all:M.rows.length };
    stages.forEach(function (s) { o[s[0]] = M.rows.filter(function (r) { return r.stage === s[0]; }).length; });
    return o;
  }
  // ---------- mark as won ----------
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function nextRenewal(per) { var d = new Date(); if (per === 'year') d.setFullYear(d.getFullYear() + 1); else d.setMonth(d.getMonth() + 1); return iso(d); }
  // A gig order from lytmoz.com/gigs carries its gig, price and email; the form starts from them.
  function guess(l) {
    var m = String(l.message || ''), g = /^Gig:\s*(.+)$/m.exec(m), p = /^Plan:\s*(Monthly|Yearly)\D*([\d,]+(?:\.\d+)?)/mi.exec(m), e = /^Email:\s*(\S+)$/m.exec(m);
    return { plan: g ? g[1].trim().slice(0, 120) : '', per: p && /year/i.test(p[1]) ? 'year' : 'month', amount: p ? p[2].replace(/,/g, '') : '', email: e ? e[1] : '' };
  }
  function money(c, cur) { return LZ.money ? LZ.money(c, cur) : (cur || 'GHS') + ' ' + (Number(c || 0) / 100).toFixed(2); }
  function wonBox(l) {
    var w = M.wins[l.lead_id];
    if (w) return '<div class="crm-won"><strong>Won</strong><p>' + esc(w.plan) + ' for ' + esc(w.business || 'the client') + ' \u00b7 ' + esc(money(w.amount_cents, w.currency)) + (w.interval === 'year' ? ' a year' : ' a month') +
      (w.renews_on ? ' \u00b7 renews ' + esc(day(w.renews_on + 'T12:00:00')) : '') + '</p><div class="row mk-xrow lz-scrollrow crm-row"><button class="btn small ghost" type="button" data-go="sx:subs">Open in Subscriptions</button><button class="btn small ghost" type="button" data-go="sx:contacts">Open in Contacts</button></div></div>';
    if (M.win !== l.lead_id) return '<div class="row mk-xrow lz-scrollrow crm-row"><button class="btn small" type="button" data-crm-win="' + l.lead_id + '">Mark as won</button>' +
      (window.LZQuotes ? '<button class="btn small ghost" type="button" data-crm-quote="' + l.lead_id + '" data-go="sl:quotes">Make a quote</button>' : '') + '</div>';
    var g = guess(l);
    return '<form class="crm-winform" data-crm-won="' + l.lead_id + '"><h3>Mark ' + esc(l.name || 'this lead') + ' as won</h3>' +
      '<div class="crm-fields"><label>Business name<input name="business" required minlength="2" maxlength="160" value="' + esc(l.name || '') + '"><small>Used again if the business is already in HQ.</small></label>' +
      '<label>Plan or gig<input name="plan" required minlength="2" maxlength="120" value="' + esc(g.plan) + '" placeholder="Shop gig \u00b7 Standard"></label>' +
      '<label>Amount<input name="amount" type="number" min="0" step="0.01" required inputmode="decimal" value="' + esc(g.amount) + '"></label>' +
      '<label>Currency<select name="currency"><option>GHS</option><option>USD</option><option>NGN</option></select></label>' +
      '<label>Billed<select name="per"><option value="month"' + (g.per === 'month' ? ' selected' : '') + '>Monthly</option><option value="year"' + (g.per === 'year' ? ' selected' : '') + '>Yearly</option></select></label>' +
      '<label>Next renewal<input name="renews" type="date" required value="' + nextRenewal(g.per) + '"></label>' +
      '<label class="wide">Client email (optional)<input name="email" type="email" maxlength="254" value="' + esc(g.email) + '"></label></div>' +
      '<p class="muted crm-small">This adds the business and the person to Contacts and starts the subscription today. Nothing is sent to the client and no invoice is made.</p>' +
      '<div class="row mk-xrow lz-scrollrow crm-row"><button class="btn small" type="submit">Mark won and start plan</button><button class="btn small ghost" type="button" data-crm-wincancel>Cancel</button></div></form>';
  }
  function card(l) {
    var open = M.open === l.lead_id;
    var wa = String(l.whatsapp || '').replace(/[^\d]/g,'');
    var contact = wa ? '<a href="https://wa.me/'+esc(wa)+'" target="_blank" rel="noopener">WhatsApp</a>' : '';
    var site = l.website && !/\s/.test(l.website) ? '<a href="'+esc(/^https?:\/\//i.test(l.website)?l.website:'https://'+l.website)+'" target="_blank" rel="noopener">Website</a>' : '';
    var panel = open ? '<div class="crm-detail">' + wonBox(l) + '<form class="crm-edit" data-crm-save="'+l.lead_id+'"><div class="crm-fields">' +
      '<label>Pipeline stage<select name="stage">'+stageOptions(l.stage)+'</select></label>' +
      '<label>Lead owner<select name="owner"><option value="none"'+(l.assigned_to?'':' selected')+'>Unassigned</option>'+M.team.map(function(p){return '<option value="'+esc(p.profile_id)+'"'+(p.profile_id===l.assigned_to?' selected':'')+'>'+esc(p.name)+(M.user&&p.profile_id===M.user.id?' (me)':'')+'</option>';}).join('')+'</select><small>The new owner is notified and sees the follow-up in My Day.</small></label>' +
      '<label>Lead source<input name="source" maxlength="80" value="'+esc(l.source||'website')+'"></label>' +
      '<label>Next action<input name="next_action" maxlength="500" value="'+esc(l.next_action||'')+'" placeholder="Call to understand the project need"></label>' +
      '<label>Follow-up date and time<input type="datetime-local" name="next_action_at" value="'+dateValue(l.next_action_at)+'"></label>' +
      '<label class="wide">Qualification notes<textarea name="qualification_note" rows="3" maxlength="4000" placeholder="Need, urgency, decision-maker, budget/timing fit">'+esc(l.qualification_note||'')+'</textarea></label>' +
      '<label class="wide">Reason lost <input name="lost_reason" maxlength="1000" value="'+esc(l.lost_reason||'')+'" placeholder="Required when stage is Lost"></label>' +
      '</div><div class="row crm-actions"><button class="btn" type="submit">Save lead</button><button class="btn ghost" type="button" data-crm-close="'+l.lead_id+'">Close</button></div></form>' +
      '<form class="crm-note" data-crm-note="'+l.lead_id+'"><label>Add activity note<textarea name="note" rows="2" maxlength="4000" required placeholder="Record a call, decision or important update"></textarea></label><button class="btn small ghost" type="submit">Add note</button></form>' +
      '<div class="crm-history"><strong>Recent activity</strong>'+(M.notes.length?M.notes.map(function(n){return '<div class="crm-event"><span>'+esc(n.activity_type.replace(/_/g,' '))+'</span><p>'+esc(n.body)+'</p><small>'+esc(n.actor_name||'Team member')+' · '+esc(new Date(n.created_at).toLocaleString())+'</small></div>';}).join(''):'<p class="muted">No activity recorded yet.</p>')+'</div></div>' : '';
    return '<article class="crm-card" data-crm-card="'+l.lead_id+'"><div class="crm-card-top"><div class="crm-person"><span class="crm-avatar">'+esc((l.name||'?').trim().charAt(0).toUpperCase())+'</span><div><strong>'+esc(l.name||'Unnamed prospect')+'</strong><small>'+esc(l.whatsapp||'No WhatsApp number')+' · Added '+day(l.created_at)+'</small></div></div><span class="pill">'+esc(stageName(l.stage))+'</span></div>' +
      '<p class="crm-message">'+esc(l.message||'No enquiry message provided.')+'</p><div class="crm-meta">'+(contact?contact+' · ':'')+(site?site+' · ':'')+'<span>'+esc(l.source||'website')+'</span><span>'+esc(l.assigned_name||'Unassigned')+'</span><span>'+esc(dueLabel(l.next_action_at))+'</span></div>' +
      (l.next_action?'<p class="crm-next"><strong>Next:</strong> '+esc(l.next_action)+'</p>':'') +
      '<button class="btn small ghost" type="button" data-crm-open="'+l.lead_id+'">'+(open?'Hide details':'Manage lead')+'</button>'+panel+'</article>';
  }
  // ---------- home (cream design, 23 Dec 2026): only on the CRM app itself, not inside a staff workspace ----------
  function isHome() { return M.view === 'home' && M.target === 'leads' && !!window.LZHome; }
  function tone(st) { return st === 'won' ? 'green' : st === 'lost' ? 'red' : st === 'new_prospect' ? 'amber' : /^(qualified|proposal_requested|proposal_sent)$/.test(st) ? 'blue' : ''; }
  function home() {
    var H = window.LZHome, c = counts(), now = new Date();
    var dueToday = M.rows.filter(function (l) { return l.next_action_at && new Date(l.next_action_at).toDateString() === now.toDateString(); }).length;
    var overdue = M.rows.filter(function (l) { return l.next_action_at && new Date(l.next_action_at) < now; }).length;
    var recent = M.rows.slice().sort(function (a, b) { return String(b.created_at).localeCompare(String(a.created_at)); }).slice(0, 6);
    return H.page({
      title: 'CRM', action: { label: 'Open pipeline', attrs: 'data-crm-view="all"' },
      lead: 'Follow up every enquiry from lytmoz.com until it becomes a client.',
      starts: [
        { attrs: 'data-crm-view="due:today"', icon: 'clock', title: 'Follow up today', help: 'Leads whose next call or message is due today.', count: dueToday },
        { attrs: 'data-crm-view="stage:new_prospect"', icon: 'inbox', title: 'New enquiries', help: 'People who just asked for a consultation.', count: c.new_prospect || 0 },
        { attrs: 'data-crm-view="stage:proposal_requested"', icon: 'doc', title: 'Proposals to send', help: 'Clients waiting for the proposal they asked for.', count: c.proposal_requested || 0 }],
      msgId: 'crm-msg',
      sections: [
        { title: 'Recent leads', link: M.rows.length ? { label: 'See all', attrs: 'data-crm-view="all"' } : null,
          html: recent.length ? H.list(recent.map(function (l) {
            return { attrs: 'data-crm-view="lead:' + l.lead_id + '"', title: l.name || 'Unnamed prospect', pill: H.pill(stageName(l.stage), tone(l.stage)),
              sub: 'Added ' + day(l.created_at) + ' · ' + (l.assigned_name || 'Unassigned') + ' · ' + dueLabel(l.next_action_at) };
          })) : H.empty('inbox', 'No leads yet.', 'Consultation requests from lytmoz.com will appear here.') },
        { title: 'At a glance', html: H.stats([
          { label: 'All leads', value: String(c.all), attrs: 'data-crm-view="all"' },
          { label: 'Overdue follow-ups', value: String(overdue), tone: overdue ? 'warn' : '', attrs: 'data-crm-view="due:overdue"' },
          { label: 'Qualified', value: String(c.qualified || 0), attrs: 'data-crm-view="stage:qualified"' },
          { label: 'Won', value: String(c.won || 0), tone: c.won ? 'good' : '', attrs: 'data-crm-view="stage:won"' }]) }],
      foot: 'New leads come from the consultation form on lytmoz.com. Every change is kept in the lead\'s history.'
    });
  }
  function render() {
    var b = root(); if (!b) return;
    if (M.target === 'leads' && window.LZHome) window.LZHome.head('leads', !isHome() || !!M.err);
    if (!M.err && isHome()) { b.innerHTML = home(); return; }
    if (M.err) { b.innerHTML = '<p id="crm-msg" class="msg err">'+esc(M.err)+'</p><button class="btn ghost" type="button" data-crm-retry>Try again</button>'; return; }
    var c = counts(), list = visible();
    var tabs = [['all','All leads'],['new_prospect','New'],['contacted','Contacted'],['engaged','Engaged'],['qualified','Qualified'],['proposal_requested','Proposal requested'],['proposal_sent','Proposal sent'],['won','Won'],['lost','Lost'],['nurture','Nurture']];
    b.innerHTML = '<style>.crm-wrap{display:grid;gap:12px}.crm-toolbar{display:flex;gap:8px;flex-wrap:wrap}.crm-toolbar input{flex:1;min-width:180px}.crm-list{display:grid;gap:10px}.crm-card{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:14px;display:grid;gap:9px}.crm-card-top,.crm-person,.crm-meta,.crm-actions{display:flex;align-items:center;gap:9px;flex-wrap:wrap}.crm-card-top{justify-content:space-between}.crm-person{flex:1;min-width:180px}.crm-person small{display:block;color:var(--muted)}.crm-avatar{width:34px;height:34px;border-radius:50%;display:grid;place-items:center;background:var(--bg);border:1px solid var(--line2);color:var(--copper2);font-weight:700}.crm-message{margin:0;white-space:pre-wrap;overflow-wrap:anywhere;color:var(--soft)}.crm-meta{font-size:12px;color:var(--muted)}.crm-meta a{color:var(--copper2)}.crm-next{margin:0;font-size:13px}.crm-detail{border-top:1px solid var(--line);padding-top:12px;display:grid;gap:12px}.crm-fields{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:10px}.crm-fields label,.crm-note label{display:grid;gap:5px;font-size:13px;font-weight:600}.crm-fields input,.crm-fields select,.crm-fields textarea,.crm-note textarea{width:100%;min-width:0}.crm-fields .wide{grid-column:1/-1}.crm-fields small{font-weight:400;color:var(--muted)}.crm-note{display:grid;gap:8px}.crm-history{display:grid;gap:8px}.crm-event{border-left:2px solid var(--line2);padding-left:10px}.crm-event p{margin:3px 0}.crm-event small{color:var(--muted)}.crm-empty{padding:18px;text-align:center;color:var(--muted)}.crm-row{display:flex;gap:8px;align-items:center;flex-wrap:nowrap;overflow-x:auto}.crm-row select{width:auto!important;max-width:60vw;min-width:0;flex:0 0 auto}.crm-won{border:1px solid var(--line2);border-radius:12px;padding:10px 12px;display:grid;gap:6px;background:var(--bg)}.crm-won p{margin:0;font-size:13px}.crm-winform{display:grid;gap:10px;border:1px solid var(--line2);border-radius:12px;padding:12px;background:var(--bg)}.crm-winform h3{margin:0;font-size:15px}.crm-small{margin:0;font-size:12px}@media(max-width:560px){.crm-fields{grid-template-columns:1fr}.crm-card{padding:12px}}</style>' +
      '<div class="crm-wrap">' + (M.target === 'leads' && window.LZHome ? window.LZHome.backTo('CRM home', 'data-crm-home') : '') + '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:8px"><div class="card"><small class="muted">Total leads</small><h3>'+c.all+'</h3></div><div class="card"><small class="muted">Qualified</small><h3>'+c.qualified+'</h3></div><div class="card"><small class="muted">Proposals</small><h3>'+(c.proposal_requested+c.proposal_sent)+'</h3></div><div class="card"><small class="muted">Won</small><h3>'+c.won+'</h3></div><div class="card"><small class="muted">Lost</small><h3>'+c.lost+'</h3></div></div>' +
      '<div class="crm-toolbar"><input type="search" id="crm-search" value="'+esc(M.q)+'" placeholder="Search name, WhatsApp, website or enquiry"></div><div class="row mk-xrow lz-scrollrow crm-row"><select id="crm-stage" aria-label="Pipeline stage">'+tabs.map(function(t){return '<option value="'+t[0]+'"'+(M.stage===t[0]?' selected':'')+'>'+t[1]+' ('+(c[t[0]]||0)+')</option>';}).join('')+'</select><select id="crm-due" aria-label="Follow-up"><option value="all">All follow-ups</option><option value="overdue"'+(M.due==='overdue'?' selected':'')+'>Overdue</option><option value="today"'+(M.due==='today'?' selected':'')+'>Due today</option><option value="unscheduled"'+(M.due==='unscheduled'?' selected':'')+'>Unscheduled</option></select><button type="button" class="btn small ghost" data-crm-refresh>Refresh</button></div>' +
      '<p id="crm-msg" class="msg" role="status" hidden></p><div class="crm-list">'+(list.length?list.map(card).join(''):'<div class="crm-empty">No leads match this view. Try another stage or search.</div>')+'</div></div>';
  }
  function refresh() { return load().then(function(){ M.open=null; M.notes=[]; render(); }); }
  function open(target) { if(target) M.target=target; if(M.target==='leads'){M.view='home';M.open=null;M.notes=[];} var b=root(); if(!b)return; if(!M.loaded)b.innerHTML='<p class="muted">Loading CRM…</p>'; return load().then(render); }
  // a start card, a recent lead or a figure on the home screen opens the pipeline already filtered to it
  function view(v) {
    M.view = 'list'; M.stage = 'all'; M.due = 'all'; M.q = ''; M.open = null; M.notes = [];
    var p = String(v).split(':');
    if (p[0] === 'stage') M.stage = p[1];
    if (p[0] === 'due') M.due = p[1];
    if (p[0] === 'lead') M.open = +p[1];
    render(); window.scrollTo(0, 0);
    if (M.open) { notes(M.open); var c = document.querySelector('[data-crm-card="' + M.open + '"]'); if (c && c.scrollIntoView) c.scrollIntoView({ block: 'start' }); }
  }
  function notes(id) { return rpc('crm_lead_notes',{lead_id_:id}).then(function(n){M.notes=n||[];render();},function(e){msg(friendly(e),'err');}); }
  function update(id, form) {
    if(M.busy)return; M.busy=true;
    var old=M.rows.filter(function(x){return x.lead_id===id;})[0]; if(!old){M.busy=false;return;}
    var owner=form.owner.value==='none'?null:form.owner.value;
    var raw=form.next_action_at.value, iso=raw?new Date(raw).toISOString():null;
    return rpc('crm_lead_update',{
      lead_id_:id,stage_:form.stage.value,assigned_to_:owner,source_:form.source.value.trim(),
      next_action_:form.next_action.value.trim()||null,next_action_at_:iso,
      qualification_note_:form.qualification_note.value.trim()||null,lost_reason_:form.lost_reason.value.trim()||null
    }).then(function(){M.busy=false;return refresh().then(function(){msg('Lead updated.','ok');});},function(e){M.busy=false;msg(friendly(e),'err');});
  }
  // Make a quote (1 Jan 2027): fill the new quote from this lead before Sales > Quotes opens (capture runs before data-go).
  document.addEventListener('click',function(e){
    var q=e.target.closest&&e.target.closest('[data-crm-quote]');if(!q||!window.LZQuotes)return;
    var l=(M.rows||[]).filter(function(x){return x.lead_id===+q.dataset.crmQuote;})[0];if(!l)return;var g=guess(l);
    LZQuotes.startFor({lead_id:l.lead_id,name:l.name||'',whatsapp:l.whatsapp||'',email:g.email,title:g.plan});
  },true);
  document.addEventListener('click',function(e){
    var t=e.target.closest&&e.target.closest('[data-crm-open],[data-crm-close],[data-crm-stage],[data-crm-refresh],[data-crm-retry],[data-crm-view],[data-crm-home],[data-crm-win],[data-crm-wincancel]');
    if(!t)return;
    if(t.hasAttribute('data-crm-view'))return view(t.dataset.crmView);
    if(t.hasAttribute('data-crm-home')){M.view='home';M.open=null;M.notes=[];render();window.scrollTo(0,0);return;}
    if(t.hasAttribute('data-crm-win')){M.win=+t.dataset.crmWin;render();var wf=document.querySelector('[data-crm-won]');if(wf&&wf.scrollIntoView)wf.scrollIntoView({block:'start'});return;}
    if(t.hasAttribute('data-crm-wincancel')){M.win=null;render();return;}
    if(t.hasAttribute('data-crm-open')){var id=+t.dataset.crmOpen;M.open=M.open===id?null:id;M.notes=[];render();if(M.open)notes(id);}
    if(t.hasAttribute('data-crm-close')){M.open=null;M.notes=[];render();}
    if(t.hasAttribute('data-crm-stage')){M.stage=t.dataset.crmStage;M.open=null;render();}
    if(t.hasAttribute('data-crm-refresh')||t.hasAttribute('data-crm-retry'))refresh();
  });
  document.addEventListener('input',function(e){if(e.target.id==='crm-search'){M.q=e.target.value;var pos=e.target.selectionStart;render();var x=document.getElementById('crm-search');if(x){x.focus();x.setSelectionRange(pos,pos);}}});
  document.addEventListener('change',function(e){if(e.target.id==='crm-due'){M.due=e.target.value;render();}if(e.target.id==='crm-stage'){M.stage=e.target.value;M.open=null;render();}});
  document.addEventListener('submit',function(e){
    var f=e.target;
    if(f.matches('[data-crm-save]')){e.preventDefault();return update(+f.dataset.crmSave,f);}
    if(f.matches('[data-crm-won]')){e.preventDefault();if(M.busy)return;var wid=+f.dataset.crmWon,amt=Math.round(parseFloat(f.amount.value||'')*100);
      if(!(amt>=0))return msg('Write the amount.','err');
      M.busy=true;f.querySelectorAll('button,input,select').forEach(function(x){x.disabled=true;});
      return rpc('crm_lead_win',{lead_id_:wid,business_:f.business.value.trim(),plan_:f.plan.value.trim(),amount_cents_:amt,currency_:f.currency.value,interval_:f.per.value,renews_on_:f.renews.value,email_:f.email.value.trim()||null})
        .then(function(){M.busy=false;M.win=null;return load().then(function(){M.open=wid;render();notes(wid);msg('Won. The business is in Contacts and the subscription has started.','ok');});},
          function(er){M.busy=false;f.querySelectorAll('button,input,select').forEach(function(x){x.disabled=false;});msg(friendly(er),'err');});}
    if(f.matches('[data-crm-note]')){e.preventDefault();var id=+f.dataset.crmNote, note=f.note.value.trim();if(note.length<2)return msg('Write a note of at least two characters.','err');if(M.busy)return;M.busy=true;rpc('crm_lead_note',{lead_id_:id,note_:note}).then(function(){M.busy=false;f.reset();return notes(id).then(function(){msg('Activity note added.','ok');});},function(er){M.busy=false;msg(friendly(er),'err');});}
  });
  window.LZCRM={open:open,refresh:refresh};
})();