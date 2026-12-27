// App 43 Documents and App 37 Sign.
// Documents: folders (all staff, chosen departments, or the owner only) holding files in private storage, 25 MB each,
// with versions and a link to a staff member, client, supplier or project. Every upload, opening, move, bin and restore
// is recorded. The bin keeps files 30 days; a documents manager then empties it (Needs you reminds them).
// Sign: send a document to 1–10 people to sign in order; see who has signed; open the signed record. The To sign tab
// also holds the person's own saved signature ("My signature", sign-pad.js).
// The signing pad itself is in sign-pad.js (shared with the client portal).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, F = function () { return LZ.frame; };
  var UD = LZ.ui.for('Documents', 'doc'), US = LZ.ui.for('Sign', 'signature');
  var D = { data: null, error: null, tab: null }, G = { data: null, error: null, tab: null };
  var MAX = 26214400, ACCESS = { staff: 'All staff', departments: 'Chosen departments', owner: 'Owner only' };
  var LINK = { staff: 'Staff', client: 'Client', supplier: 'Supplier', project: 'Project' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Documents and Sign need their database update before they can be used.'; return m; }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function size(n) { n = Number(n || 0); return n >= 1048576 ? (n / 1048576).toFixed(1) + ' MB' : n >= 1024 ? Math.round(n / 1024) + ' KB' : n + ' B'; }
  function row(acts) { return '<div class="row" style="gap:6px;flex-wrap:wrap">' + acts.join('') + '</div>'; }

  // ======================================================================= Documents
  function droot() { return document.getElementById('dc-root'); }
  function dload() { return rpc('dc_context').then(function (d) { D.data = d; D.error = null; }, function (e) { D.error = friendly(e); }); }
  function dpaint() { var r = droot(); if (r) r.innerHTML = drender(); }
  function dopen(sub) { if (sub && /^[a-z]+$/.test(sub)) D.tab = sub; var r = droot(); if (r && !D.data) r.innerHTML = '<p class="muted">Loading documents…</p>'; dload().then(dpaint); }
  function drefresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return dload().then(dpaint); }
  function file(id) { return (D.data.files || []).find(function (f) { return String(f.id) === String(id); }); }
  function folder(id) { return (D.data.folders || []).find(function (f) { return String(f.id) === String(id); }); }
  function linkName(t, id) { var l = ((D.data.links || {})[t] || []).find(function (x) { return String(x.id) === String(id); }); return l ? LINK[t] + ': ' + l.name : LINK[t] || ''; }
  function linkOptions() { var o = [['', 'Nothing']], L = D.data.links || {};
    Object.keys(LINK).forEach(function (t) { (L[t] || []).forEach(function (x) { o.push([t + ':' + x.id, LINK[t] + ': ' + x.name]); }); }); return o; }
  function splitLink(v) { if (!v) return [null, null]; var i = v.indexOf(':'); return [v.slice(0, i), v.slice(i + 1)]; }
  function fileRow(f) {
    var v = f.version || {}, a = [], can = D.data.manager || f.mine;
    if (f.status === 'bin') return { title: f.title, meta: (v.filename || '') + ' · ' + size(v.size) + ' · in the bin since ' + F().when(f.binned_at), since: f.binned_at, actions: row([btn('data-dc-act="restore" data-id="' + f.id + '"', 'Restore', true)]) };
    a.push(btn('data-dc-act="open" data-id="' + f.id + '"', 'Open', true));
    if (can && !f.locked) a.push(btn('data-dc-act="version" data-id="' + f.id + '"', 'New version'));
    if (can) a.push(btn('data-dc-act="edit" data-id="' + f.id + '"', 'Details'));
    if (D.data.can_sign && f.signing !== 'sent') a.push(btn('data-dc-act="send" data-id="' + f.id + '"', 'Send to sign'));
    if (can && !f.locked) a.push(btn('data-dc-act="bin" data-id="' + f.id + '"', 'Bin'));
    var older = (f.versions || []).slice(1);
    return { title: f.title, meta: [v.filename, size(v.size), (f.versions || []).length > 1 ? 'version ' + v.version : '', f.link_type ? linkName(f.link_type, f.link_id) : '', 'by ' + (f.by || ''),
        f.signing ? ({ sent: 'out for signature', completed: 'signed', declined: 'not signed', cancelled: 'signing cancelled' })[f.signing] : ''].filter(Boolean).join(' · '),
      detail: (f.note ? f.note + ' ' : '') + (older.length ? 'Older versions: ' + older.map(function (o) { return 'v' + o.version + ' ' + o.filename + ' (' + F().when(o.at) + ')'; }).join('; ') : ''),
      actions: row(a.concat(older.map(function (o) { return btn('data-dc-act="open" data-id="' + f.id + '" data-v="' + o.id + '"', 'Open v' + o.version); }))) };
  }
  function drender() {
    if (D.error) return '<p class="msg err">' + esc(D.error) + '</p><button class="btn ghost" data-dc-retry>Try again</button>';
    if (!D.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = D.data, files = d.files || [], live = files.filter(function (f) { return f.status === 'active'; }), bin = files.filter(function (f) { return f.status === 'bin'; });
    var tabs = [['files', 'Files', live.length]]; if (d.manager) { tabs.push(['bin', 'Bin', bin.length]); tabs.push(['history', 'History']); }
    if (!tabs.some(function (t) { return t[0] === D.tab; })) D.tab = 'files';
    var acts = []; if ((d.folders || []).some(function (f) { return f.active; })) acts.push(btn('data-dc-act="upload"', '+ Upload', true)); if (d.manager) acts.push(btn('data-dc-act="folder"', '+ Folder'));
    var body;
    if (D.tab === 'bin') body = (d.bin_due ? '<p class="msg">' + d.bin_due + ' file(s) have been in the bin 30 days. ' + btn('data-dc-act="purge"', 'Empty them now', true) + '</p>' : '') +
      fr.list(bin.map(fileRow), 'The bin is empty. Files put in the bin stay here 30 days, then a documents manager empties it.');
    else if (D.tab === 'history') body = fr.list((d.events || []).map(function (e) { return { title: ({ uploaded: 'Uploaded', new_version: 'New version', opened: 'Opened', changed: 'Details changed', moved: 'Moved', binned: 'Put in the bin', restored: 'Restored', purged: 'Removed from storage', folder_saved: 'Folder saved', sent_for_signature: 'Sent to sign' })[e.event] || e.event,
      meta: [e.file || e.folder, e.actor, fr.when(e.at)].filter(Boolean).join(' · ') }; }), 'Nothing yet.');
    else {
      var k = d.manager ? fr.kpis([{ label: 'Files', value: live.length }, { label: 'Folders', value: (d.folders || []).length }, { label: 'Storage used', value: size(d.used_bytes) }, { label: 'In the bin', value: bin.length, tone: d.bin_due ? 'warn' : '' }]) : '';
      body = k + ((d.folders || []).length ? (d.folders || []).map(function (fo, i) {
        var xs = live.filter(function (f) { return f.folder_id === fo.id; });
        var extra = '<p class="muted" style="margin:0 0 8px;font-size:13px">' + esc(ACCESS[fo.access]) + (fo.access === 'departments' ? ': ' + esc((fo.departments || []).map(function (id) { var x = (d.departments || []).find(function (y) { return y.id === id; }); return x ? x.name : ''; }).join(', ')) : '') +
          (fo.active ? '' : ' · closed to new files') + (fo.note ? ' · ' + esc(fo.note) : '') + (d.manager && (fo.access !== 'owner' || d.owner) ? ' ' + btn('data-dc-act="folder" data-id="' + fo.id + '"', 'Edit folder') : '') + '</p>';
        return fr.section(fo.name, fr.list(xs.map(fileRow), 'No files in this folder yet.'), { open: xs.length > 0 || (i === 0 && !live.length), count: xs.length, extra: extra });
      }).join('') : fr.empty(d.manager ? 'No folders yet. Tap "+ Folder" to make the first one, for example "Policies" or "Contracts".' : 'No folders are open to you yet.'));
    }
    return '<div class="lzf">' + fr.tabs(tabs, D.tab, 'data-dc-tab') + (acts.length ? '<div class="row lzf-actions">' + acts.join('') + '</div>' : '') + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Files are kept in private storage (up to 25 MB each). Only people the folder is open to can see them; the owner sees every folder. Each upload, opening and change is recorded with who and when. A file being signed, or already signed, is locked: it cannot get a new version or go in the bin. Files in the bin stay 30 days; then a documents manager empties the bin and the file is removed from storage, while its record stays.</p></details></div>';
  }
  function pickFile(cb) {
    var i = document.createElement('input'); i.type = 'file'; i.hidden = true; document.body.appendChild(i);
    i.addEventListener('change', function () { var f = i.files && i.files[0]; i.remove(); if (!f) return; if (f.size > MAX) return UD.tell({ title: 'File too large', body: f.name + ' is ' + size(f.size) + '. Files can be at most 25 MB.' }); if (!f.size) return UD.tell({ title: 'Empty file', body: 'That file is empty.' }); cb(f); });
    i.click();
  }
  function send(f, start) {
    return LZ.signPad.sha256(f).then(function (h) {
      return rpc('dc_upload_start', start).then(function (s) {
        return sb.storage.from(s.bucket).upload(s.path, f, { contentType: f.type || 'application/octet-stream', upsert: false }).then(function (r) { if (r.error) throw r.error; })
          .then(function () { return rpc('dc_upload_done', { version_: s.version_id, sha256_: h }); });
      });
    });
  }
  var DACT = {
    upload: function () {
      pickFile(function (f) {
        var fs = (D.data.folders || []).filter(function (x) { return x.active; }), t = f.name.replace(/\.[^.]+$/, '').slice(0, 160);
        UD.ask({ title: 'Upload ' + f.name, body: size(f.size), fields: [{ name: 't', label: 'Title', required: true, min: 2, maxlength: 160, value: t },
          { name: 'fo', label: 'Folder', type: 'select', options: fs.map(function (x) { return [String(x.id), x.name + ' · ' + ACCESS[x.access]]; }) },
          { name: 'l', label: 'Linked to', type: 'select', options: linkOptions() }, ], action: 'Upload', working: 'Uploading…',
          run: function (v) { var l = splitLink(v.l); return send(f, { folder_: Number(v.fo), file_: null, title_: v.t, filename_: f.name, size_: f.size, mime_: f.type, link_type_: l[0], link_id_: l[1] }); },
          done: 'Uploaded.', after: drefresh });
      });
    },
    version: function (b) { var x = file(b.dataset.id);
      pickFile(function (f) { UD.ask({ title: 'New version of ' + x.title, body: f.name + ' · ' + size(f.size) + '. The current version stays available.', action: 'Upload', working: 'Uploading…',
        run: function () { return send(f, { folder_: null, file_: x.id, title_: null, filename_: f.name, size_: f.size, mime_: f.type, link_type_: null, link_id_: null }); }, done: 'New version uploaded.', after: drefresh }); });
    },
    open: function (b) {
      var w = window.open('', '_blank'); b.disabled = true;
      rpc('dc_open', { file_: Number(b.dataset.id), version_: b.dataset.v ? Number(b.dataset.v) : null }).then(function (o) {
        return sb.storage.from(o.bucket).createSignedUrl(o.path, 300).then(function (r) { if (r.error) throw r.error; if (w) w.location = r.data.signedUrl; else location.href = r.data.signedUrl; });
      }).then(function () { b.disabled = false; }, function (e) { b.disabled = false; if (w) w.close(); UD.tell({ title: 'Could not open the file', body: friendly(e) }); });
    },
    edit: function (b) { var x = file(b.dataset.id);
      UD.ask({ title: 'Details: ' + x.title, fields: [{ name: 't', label: 'Title', required: true, min: 2, maxlength: 160, value: x.title },
        { name: 'n', label: 'Note', type: 'textarea', maxlength: 1000, value: x.note },
        { name: 'fo', label: 'Folder', type: 'select', value: String(x.folder_id), options: (D.data.folders || []).filter(function (f) { return f.active || f.id === x.folder_id; }).map(function (f) { return [String(f.id), f.name]; }) },
        { name: 'l', label: 'Linked to', type: 'select', value: x.link_type ? x.link_type + ':' + x.link_id : '', options: linkOptions() }], action: 'Save',
        run: function (v) { var l = splitLink(v.l); return rpc('dc_file_update', { file_: x.id, title_: v.t, note_: v.n, folder_: Number(v.fo), link_type_: l[0], link_id_: l[1] }); }, done: 'Saved.', after: drefresh }); },
    bin: function (b) { var x = file(b.dataset.id);
      UD.confirm({ title: 'Put "' + x.title + '" in the bin?', body: 'It stays in the bin 30 days and a documents manager can restore it. After that it is removed from storage.', action: 'Put in the bin', danger: true,
        run: function () { return rpc('dc_bin', { file_: x.id, restore_: false }); }, done: 'In the bin.', after: drefresh }); },
    restore: function (b) { return rpc('dc_bin', { file_: Number(b.dataset.id), restore_: true }).then(function () { UD.ok('Restored.'); drefresh(); }, function (e) { UD.tell({ title: 'Could not restore', body: friendly(e) }); }); },
    purge: function () {
      UD.confirm({ title: 'Empty the bin?', body: D.data.bin_due + ' file(s) kept in the bin 30 days or more will be removed from storage. Their record and history stay.', irreversible: true, danger: true, action: 'Empty the bin', working: 'Removing…',
        run: function () { return rpc('dc_purge_start').then(function (p) { var ps = p.paths || [];
          return (ps.length ? sb.storage.from(p.bucket).remove(ps).then(function (r) { if (r.error) throw r.error; }) : Promise.resolve()).then(function () { return rpc('dc_purge_done'); }); }); },
        done: 'The bin was emptied.', after: drefresh }); },
    folder: function (b) {
      var x = b.dataset.id ? folder(b.dataset.id) : null, deps = D.data.departments || [], cur = x ? x.departments || [] : [];
      var acc = [['staff', 'All staff'], ['departments', 'Chosen departments']]; if (D.data.owner) acc.push(['owner', 'Owner only']);
      var f = [{ name: 'n', label: 'Folder name', required: true, min: 2, maxlength: 80, value: x ? x.name : '' }, { name: 'a', label: 'Who can see it', type: 'select', value: x ? x.access : 'staff', options: acc }];
      for (var i = 0; i < Math.min(4, deps.length); i++) f.push({ name: 'd' + i, label: 'Department ' + (i + 1), hint: i ? '' : 'Used only when "Chosen departments" is picked.', type: 'select', value: cur[i] != null ? String(cur[i]) : '', options: [['', '—']].concat(deps.map(function (d) { return [String(d.id), d.name]; })) });
      f.push({ name: 'note', label: 'Note', maxlength: 300, value: x ? x.note : '' });
      if (x) f.push({ name: 'act', label: 'New files', type: 'select', value: x.active ? 'yes' : 'no', options: [['yes', 'Open for new files'], ['no', 'Closed to new files']] });
      UD.ask({ title: x ? 'Edit folder' : 'New folder', fields: f, action: 'Save',
        run: function (v) { var ds = []; for (var i = 0; i < 4; i++) if (v['d' + i]) ds.push(Number(v['d' + i]));
          return rpc('dc_folder_save', { folder_: x ? x.id : null, name_: v.n, access_: v.a, departments_: ds, note_: v.note, active_: v.act ? v.act === 'yes' : true }); }, done: 'Folder saved.', after: drefresh }); },
    send: function (b) { sendToSign(file(b.dataset.id)); }
  };

  // ======================================================================= Sign
  function sroot() { return document.getElementById('sg-root'); }
  function sload() { return rpc('sg_context').then(function (d) { G.data = d; G.error = null; }, function (e) { G.error = friendly(e); }); }
  function spaint() { var r = sroot(); if (!r) return; r.innerHTML = srender(); var m = r.querySelector('[data-sg-mine-slot]'); if (m && LZ.signPad && LZ.signPad.mineCard) LZ.signPad.mineCard(m); }
  function sopen(sub) { if (sub && /^[a-z]+$/.test(sub)) G.tab = sub; var r = sroot(); if (r && !G.data) r.innerHTML = '<p class="muted">Loading…</p>'; sload().then(spaint); }
  function srefresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); var a = sload().then(spaint); if (D.data) drefresh(); return a; }
  function req(id) { return (G.data.requests || []).find(function (r) { return String(r.id) === String(id); }); }
  var STATUS = { sent: 'waiting for signatures', completed: 'signed by everyone', declined: 'not signed', cancelled: 'cancelled' };
  function who(r) { return (r.signers || []).map(function (s) { return s.position + '. ' + s.name + ' — ' + ({ waiting: 'waiting', current: 'asked now', signed: 'signed', declined: 'declined' })[s.status]; }).join('; '); }
  function sreqRow(r) {
    var a = [];
    if (r.my_turn) a.push(btn('data-sg-act="sign" data-id="' + r.id + '"', 'Open and sign', true));
    a.push(btn('data-sg-act="record" data-id="' + r.id + '"', r.status === 'completed' ? 'Signed record' : 'Record so far'));
    if (r.status === 'sent' && (r.mine || G.data.owner)) a.push(btn('data-sg-act="cancel" data-id="' + r.id + '"', 'Cancel'));
    var done = (r.signers || []).filter(function (s) { return s.status === 'signed'; }).length;
    return { title: r.title + ' · ' + STATUS[r.status], meta: r.ref + ' · ' + (r.file ? r.file.filename : '') + ' · ' + done + ' of ' + (r.signers || []).length + ' signed · from ' + (r.sent_by || ''),
      detail: who(r) + (r.cancel_reason ? ' · Cancelled: ' + r.cancel_reason : ''), since: r.status === 'sent' ? r.created_at : null, actions: row(a) };
  }
  function srender() {
    if (G.error) return '<p class="msg err">' + esc(G.error) + '</p><button class="btn ghost" data-sg-retry>Try again</button>';
    if (!G.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = G.data, rs = d.requests || [], mine = rs.filter(function (r) { return r.my_turn; }), sent = rs.filter(function (r) { return r.mine; }), closed = rs.filter(function (r) { return r.status !== 'sent'; });
    var tabs = [['tosign', 'To sign', mine.length]]; if (d.can_send || sent.length) tabs.push(['sent', 'Sent by me', sent.filter(function (r) { return r.status === 'sent'; }).length]); if (d.owner) tabs.push(['all', 'All']); tabs.push(['done', 'Finished']);
    if (!tabs.some(function (t) { return t[0] === G.tab; })) G.tab = 'tosign';
    var acts = d.can_send ? [btn('data-sg-act="new"', '+ Send to sign', true)] : [];
    var list = G.tab === 'sent' ? sent : G.tab === 'all' ? rs : G.tab === 'done' ? closed : mine;
    var empty = { tosign: 'Nothing is waiting for your signature.', sent: 'You have not sent anything to sign. Use "+ Send to sign", or "Send to sign" on a file in Documents.', all: 'No signature requests yet.', done: 'Nothing finished yet.' }[G.tab];
    return '<div class="lzf">' + fr.tabs(tabs, G.tab, 'data-sg-tab') + (acts.length ? '<div class="row lzf-actions">' + acts.join('') + '</div>' : '') + fr.list(list.map(sreqRow), empty) +
      (G.tab === 'tosign' ? '<div data-sg-mine-slot style="margin-top:14px"></div>' : '') +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>People sign in the order you choose. Each signer opens the document, types their full name, draws a signature and agrees. HQ records who, when, from which account, and the file\'s fingerprint, and checks it is the file that was sent. The document is locked from the moment it is sent. If it is linked to an employment or service contract, that contract\'s "signed on" date is filled in when everyone has signed. This is a record of agreement kept in HQ, not a certified electronic signature from an outside provider.</p></details></div>';
  }
  function sendToSign(f) {
    var go = function (ctx) {
      var people = ctx.people || [], files = f ? [f] : ((D.data && D.data.files) || []).filter(function (x) { return x.status === 'active' && x.signing !== 'sent'; });
      if (!f && !D.data) return dload().then(function () { if (D.error) return US.tell({ title: 'Could not load documents', body: D.error }); go(ctx); });
      if (!files.length) return US.tell({ title: 'No documents to send', body: 'Upload the document in Documents first.' });
      var opts = [['', '—']].concat(people.map(function (p) { return [p.id, p.name + (p.kind === 'client' ? ' (client)' : '')]; })), fields = [];
      if (!f) fields.push({ name: 'f', label: 'Document', type: 'select', options: files.map(function (x) { return [String(x.id), x.title]; }) });
      fields.push({ name: 't', label: 'Title for the signers', required: true, min: 2, maxlength: 160, value: f ? f.title : '' }, { name: 'm', label: 'Message', type: 'textarea', maxlength: 1000 });
      for (var i = 0; i < 6; i++) fields.push({ name: 's' + i, label: 'Signer ' + (i + 1), required: !i, hint: i ? '' : 'People sign in this order.', type: 'select', options: opts });
      var c = ctx.contracts, co = [['', 'No contract']];
      if (c) { (c.employment || []).forEach(function (x) { var p = people.find(function (y) { return y.id === x.profile_id; }); co.push(['employment_contract:' + x.id, 'Employment: ' + (p ? p.name : '') + ' · ' + x.title + (x.signed_on ? ' (signed ' + x.signed_on + ')' : '')]); });
        (c.service || []).forEach(function (x) { var p = people.find(function (y) { return y.id === x.client_id; }); co.push(['service_contract:' + x.id, 'Service: ' + (p ? p.name + ' · ' : '') + x.title + (x.signed_on ? ' (signed ' + x.signed_on + ')' : '')]); }); }
      if (co.length > 1) fields.push({ name: 'c', label: 'Contract this signs', type: 'select', hint: 'Its "signed on" date is filled in when everyone has signed. The person must be one of the signers.', options: co });
      US.ask({ title: f ? 'Send to sign: ' + f.title : 'Send to sign', body: 'The document is locked once it is sent: no new versions until the request is cancelled or declined.', fields: fields, action: 'Send',
        run: function (v) { var ss = []; for (var i = 0; i < 6; i++) if (v['s' + i]) ss.push(v['s' + i]); var l = splitLink(v.c);
          return rpc('sg_send', { file_: f ? f.id : Number(v.f), title_: v.t, message_: v.m, signers_: ss, link_type_: l[0], link_id_: l[1] ? Number(l[1]) : null }); },
        done: 'Sent. The first signer has been asked.', after: srefresh });
    };
    rpc('sg_context').then(go, function (e) { US.tell({ title: 'Could not start', body: friendly(e) }); });
  }
  var SACT = {
    new: function () { sendToSign(null); },
    sign: function (b) { LZ.signPad.open(req(b.dataset.id), { after: srefresh }); },
    record: function (b) { LZ.signPad.record(req(b.dataset.id)); },
    cancel: function (b) { var r = req(b.dataset.id);
      US.confirm({ title: 'Cancel "' + r.title + '"?', body: 'Nobody else will be asked to sign. Signatures already given stay on the record. The document is unlocked unless it was signed before.', danger: true,
        fields: [{ name: 'r', label: 'Why', required: true, min: 3, maxlength: 300 }], action: 'Cancel request',
        run: function (v) { return rpc('sg_cancel', { request_: r.id, reason_: v.r }); }, done: 'Cancelled.', after: srefresh }); }
  };

  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-dc-tab],[data-dc-act],[data-dc-retry],[data-sg-tab],[data-sg-act],[data-sg-retry]'); if (!b) return;
    if (b.closest('[data-panel="documents"]')) {
      if (b.dataset.dcTab) { D.tab = b.dataset.dcTab; dpaint(); return; }
      if (b.dataset.dcRetry !== undefined) { dopen(D.tab); return; }
      var f = DACT[b.dataset.dcAct]; if (f) { e.preventDefault(); f(b); }
    } else if (b.closest('[data-panel="sign"]')) {
      if (b.dataset.sgTab) { G.tab = b.dataset.sgTab; spaint(); return; }
      if (b.dataset.sgRetry !== undefined) { sopen(G.tab); return; }
      var g = SACT[b.dataset.sgAct]; if (g) { e.preventDefault(); g(b); }
    }
  });
  window.LZDocuments = { open: dopen, openSign: sopen };
})();
