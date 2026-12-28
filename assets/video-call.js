// Video calls inside HQ (owner's request, 27 Dec 2026). "Join call in HQ" on a meeting opens this screen: camera,
// microphone, mute, camera off, switch camera and leave. The call runs on Lytmoz's own Cloudflare Realtime app; the
// browser talks to it only through the video-call edge function, which holds the secret and checks that the person is
// invited. Who is in the call comes from vc_beat (every few seconds), which also adds up the month's estimated data.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Meetings & Video', 'live');
  var C = null;   // the call in progress (one at a time)

  function fn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/video-call', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'The call could not connect.'); return d; }); });
    });
  }
  function rpc(n, a) { return sb.rpc(n, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function rand() { return Math.random().toString(36).slice(2, 8); }
  function initials(n) { return String(n || '?').trim().split(/\s+/).slice(0, 2).map(function (w) { return w[0]; }).join('').toUpperCase(); }
  function gathered(pc) { // wait (briefly) for the network addresses to be in the description
    return pc.iceGatheringState === 'complete' ? Promise.resolve() : new Promise(function (res) {
      var t = setTimeout(res, 1500); pc.addEventListener('icegatheringstatechange', function () { if (pc.iceGatheringState === 'complete') { clearTimeout(t); res(); } });
    });
  }
  function queue(job) { C.q = C.q.then(function () { return C && !C.ended ? job() : null; }).catch(function (e) { if (C && !C.ended) note(friendly(e)); }); return C.q; }
  function friendly(e) { var m = e && e.message || String(e || ''); if (/NotAllowed|Permission/i.test(m)) return 'Allow the camera and microphone for lytmoz.com, then join again.'; return m || 'The call could not connect.'; }

  // ---------------------------------------------------------------- the screen
  function style() {
    if (document.getElementById('vc-style')) return;
    var s = document.createElement('style'); s.id = 'vc-style';
    s.textContent = '.vc-wrap{position:fixed;inset:0;z-index:9000;background:#F4EFE7;color:#1B1714;display:flex;flex-direction:column;font:15px/1.4 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}' +
      '.vc-top{padding:14px 16px 8px;display:flex;flex-direction:column;gap:2px}.vc-top b{font-size:17px}.vc-top small{color:#6E655C;font-size:13px}' +
      '.vc-note{margin:0 16px 6px;padding:8px 12px;border-radius:12px;background:#FBEBD3;color:#8A5411;font-size:13.5px}.vc-note[hidden]{display:none}' +
      '.vc-grid{flex:1;display:grid;gap:10px;padding:6px 12px;overflow:auto;grid-template-columns:1fr;align-content:start}.vc-grid.two{grid-template-columns:1fr 1fr}' +
      '.vc-tile{position:relative;border-radius:18px;overflow:hidden;background:#2A2522;aspect-ratio:4/3}.vc-tile video{width:100%;height:100%;object-fit:cover;display:block}.vc-tile.mirror video{transform:scaleX(-1)}' +
      '.vc-tile .vc-av{position:absolute;inset:0;display:none;align-items:center;justify-content:center}.vc-tile.nocam .vc-av{display:flex}.vc-tile.nocam video{visibility:hidden}' +
      '.vc-av span{width:72px;height:72px;border-radius:50%;background:#C98A5E;color:#fff;font-weight:700;font-size:26px;display:flex;align-items:center;justify-content:center}' +
      '.vc-name{position:absolute;left:10px;bottom:10px;padding:4px 10px;border-radius:999px;background:rgba(0,0,0,.55);color:#fff;font-size:13px}' +
      '.vc-bar{display:flex;justify-content:center;gap:10px;padding:12px 12px calc(14px + env(safe-area-inset-bottom));flex-wrap:wrap}' +
      '.vc-bar button{min-width:76px;padding:11px 14px;border-radius:999px;border:1px solid #D8CCBC;background:#fff;color:#1B1714;font:600 14px/1 system-ui,sans-serif}' +
      '.vc-bar button[aria-pressed="true"]{background:#1B1714;color:#fff;border-color:#1B1714}.vc-bar .vc-leave{background:#A3352A;color:#fff;border-color:#A3352A}';
    document.head.appendChild(s);
  }
  function screen(title) {
    style();
    var w = document.createElement('div'); w.className = 'vc-wrap'; w.setAttribute('role', 'dialog'); w.setAttribute('aria-modal', 'true'); w.setAttribute('aria-label', 'Call: ' + title);
    w.innerHTML = '<div class="vc-top"><b>' + esc(title) + '</b><small id="vc-count">Connecting…</small></div><p class="vc-note" id="vc-note" hidden></p>' +
      '<div class="vc-grid" id="vc-grid"></div><div class="vc-bar">' +
      '<button type="button" data-vc="mic" aria-pressed="false">Mute</button><button type="button" data-vc="cam" aria-pressed="false">Camera off</button>' +
      '<button type="button" data-vc="flip">Switch camera</button><button type="button" class="vc-leave" data-vc="leave">Leave</button></div>';
    document.body.appendChild(w); document.documentElement.classList.add('lz-dlg-open');
    return w;
  }
  function note(t) { var n = document.getElementById('vc-note'); if (!n) return; n.textContent = t || ''; n.hidden = !t; }
  function tile(pid, name, me) {
    var g = document.getElementById('vc-grid'), id = 'vc-t-' + pid, t = document.getElementById(id);
    if (!t) {
      t = document.createElement('div'); t.className = 'vc-tile' + (me ? ' me mirror' : ''); t.id = id; t.dataset.pid = pid;
      t.innerHTML = '<video autoplay playsinline' + (me ? ' muted' : '') + '></video><div class="vc-av"><span>' + esc(initials(name)) + '</span></div><span class="vc-name"></span>';
      if (me) g.insertBefore(t, g.firstChild); else g.appendChild(t);
    }
    return t;
  }
  function label(t, name, p) { t.querySelector('.vc-name').textContent = name + (p.mic === false ? ' · muted' : ''); t.classList.toggle('nocam', p.cam === false || !p.hasVideo); }
  function layout() { var g = document.getElementById('vc-grid'); if (g) g.classList.toggle('two', g.children.length > 2); }

  // ---------------------------------------------------------------- joining
  function open(m) {
    if (C) return UI.info('You are already in a call. Leave it first.');
    var w = screen(m.title || 'Call');
    C = { meeting: m.id, title: m.title, w: w, q: Promise.resolve(), pc: null, session: null, local: null, pub: [], senders: {}, owner: {}, streams: {}, pulled: {}, mic: true, cam: true, facing: 'user', ended: false };
    w.addEventListener('click', onClick);
    var media = rpc('vc_ticket', { meeting_id_: m.id }).then(function () {
      if (!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia)) throw new Error('This browser cannot make calls. Use the Jitsi link instead.');
      return navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true }, video: { facingMode: 'user', width: { ideal: 640 }, height: { ideal: 360 }, frameRate: { max: 15 } } })
        .catch(function (e) { if (/NotAllowed|Permission/i.test(String(e && (e.name || e.message)))) throw e; return navigator.mediaDevices.getUserMedia({ audio: true }); });
    });
    media.then(function (stream) {
      if (!C || C.ended) { stream.getTracks().forEach(function (t) { t.stop(); }); return; }
      C.local = stream; var me = tile('me', 'You', true); me.querySelector('video').srcObject = stream;
      label(me, 'You', { mic: true, cam: true, hasVideo: stream.getVideoTracks().length > 0 }); layout();
      return fn({ action: 'session', meeting_id: m.id });
    }).then(function (r) {
      if (!r || !C || C.ended) return;
      C.session = r.sessionId;
      var pc = C.pc = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.cloudflare.com:3478' }], bundlePolicy: 'max-bundle' });
      pc.addEventListener('track', onTrack);
      pc.addEventListener('connectionstatechange', function () { if (C && C.pc === pc && pc.connectionState === 'failed') note('The connection dropped. Leave and join again, or use the Jitsi link.'); });
      var tag = rand(), trs = C.local.getTracks().map(function (t) { var tr = pc.addTransceiver(t, { direction: 'sendonly' }); C.senders[t.kind] = tr.sender; return { tr: tr, kind: t.kind, name: tag + '-' + t.kind }; });
      return queue(function () {
        return pc.createOffer().then(function (o) { return pc.setLocalDescription(o); }).then(function () {
          return fn({ action: 'push', meeting_id: C.meeting, session_id: C.session, sdp: pc.localDescription.sdp, tracks: trs.map(function (x) { return { mid: x.tr.mid, trackName: x.name }; }) });
        }).then(function (a) {
          C.pub = trs.map(function (x) { return { trackName: x.name, kind: x.kind }; });
          return pc.setRemoteDescription(a.sessionDescription);
        });
      }).then(function () { beat(); C.timer = setInterval(beat, 4000); });
    }).catch(function (e) {
      if (C && !C.session) { var t = friendly(e); leave(); UI.fail(new Error(t)); return; }   // could not join: close the screen and say why
      note(friendly(e)); var c = document.getElementById('vc-count'); if (c) c.textContent = 'Not connected';
    });
    window.addEventListener('pagehide', leave);
  }
  function onTrack(e) {
    var pid = C && C.owner[e.transceiver.mid]; if (!pid) return;
    var s = C.streams[pid] || (C.streams[pid] = new MediaStream()); s.addTrack(e.track);
    var t = document.getElementById('vc-t-' + pid); if (t) { var v = t.querySelector('video'); if (v.srcObject !== s) v.srcObject = s; v.play().catch(function () {}); }
  }
  function beat() {
    if (!C || C.ended || !C.session) return;
    rpc('vc_beat', { meeting_id_: C.meeting, session_id_: C.session, tracks_: C.pub, mic_: C.mic, cam_: C.cam }).then(function (r) {
      if (!C || C.ended) return;
      var people = r.people || [], others = people.filter(function (p) { return !p.me; }), want = [], here = {};
      var c = document.getElementById('vc-count'); if (c) c.textContent = people.length + (people.length === 1 ? ' person' : ' people') + ' in the call' + (others.length ? '' : '. Waiting for the others to join.');
      others.forEach(function (p) {
        here[p.id] = true;
        var t = tile(p.id, p.name, false); label(t, p.name, { mic: p.mic, cam: p.cam, hasVideo: (p.tracks || []).some(function (x) { return x.kind === 'video'; }) });
        (p.tracks || []).forEach(function (x) { var k = p.session_id + ':' + x.trackName; if (!C.pulled[k]) { C.pulled[k] = { pid: p.id, pending: true }; want.push({ sessionId: p.session_id, trackName: x.trackName, pid: p.id, key: k }); } });
      });
      // people who left: take their tiles away and stop receiving them
      var gone = [];
      Object.keys(C.pulled).forEach(function (k) { var x = C.pulled[k]; if (!here[x.pid]) { if (x.mid) gone.push(x.mid); delete C.pulled[k]; } });
      document.querySelectorAll('#vc-grid .vc-tile:not(.me)').forEach(function (t) { if (!here[t.dataset.pid]) { delete C.streams[t.dataset.pid]; t.remove(); } });
      layout();
      if (gone.length) queue(function () { return fn({ action: 'close', meeting_id: C.meeting, session_id: C.session, mids: gone }); });
      if (want.length) queue(function () { return pull(want); });
      var u = r.usage || {}; if (u.stopped) note('Calls are paused for this month to stay free. This call can finish.');
    }).catch(function (e) { note(friendly(e)); });
  }
  function pull(list) {
    var pc = C.pc;
    return fn({ action: 'pull', meeting_id: C.meeting, session_id: C.session, tracks: list.map(function (x) { return { sessionId: x.sessionId, trackName: x.trackName }; }) }).then(function (r) {
      (r.tracks || []).forEach(function (t, i) {
        var x = list.find(function (y) { return y.trackName === t.trackName && (!t.sessionId || y.sessionId === t.sessionId); }) || list[i];
        if (!x) return;
        if (t.errorCode || t.mid == null) delete C.pulled[x.key];          // not ready yet: try again on the next beat
        else { C.owner[t.mid] = x.pid; C.pulled[x.key] = { pid: x.pid, mid: t.mid }; }
      });
      if (!r.requiresImmediateRenegotiation || !r.sessionDescription) return;
      return pc.setRemoteDescription(r.sessionDescription).then(function () { return pc.createAnswer(); }).then(function (a) { return pc.setLocalDescription(a); })
        .then(function () { return gathered(pc); })
        .then(function () { return fn({ action: 'renegotiate', meeting_id: C.meeting, session_id: C.session, sdp: pc.localDescription.sdp }); });
    }, function (e) { list.forEach(function (x) { delete C.pulled[x.key]; }); throw e; });
  }

  // ---------------------------------------------------------------- buttons
  function onClick(e) {
    var b = e.target.closest && e.target.closest('[data-vc]'); if (!b || !C) return;
    var k = b.dataset.vc;
    if (k === 'mic') { C.mic = !C.mic; (C.local ? C.local.getAudioTracks() : []).forEach(function (t) { t.enabled = C.mic; }); b.setAttribute('aria-pressed', String(!C.mic)); b.textContent = C.mic ? 'Mute' : 'Unmute'; label(tile('me', 'You', true), 'You', { mic: C.mic, cam: C.cam, hasVideo: hasCam() }); beat(); }
    if (k === 'cam') { C.cam = !C.cam; (C.local ? C.local.getVideoTracks() : []).forEach(function (t) { t.enabled = C.cam; }); b.setAttribute('aria-pressed', String(!C.cam)); b.textContent = C.cam ? 'Camera off' : 'Camera on'; label(tile('me', 'You', true), 'You', { mic: C.mic, cam: C.cam, hasVideo: hasCam() }); beat(); }
    if (k === 'flip') flip();
    if (k === 'leave') leave();
  }
  function hasCam() { return !!(C.local && C.local.getVideoTracks().length); }
  function flip() {
    if (!hasCam()) return;
    var next = C.facing === 'user' ? 'environment' : 'user';
    navigator.mediaDevices.getUserMedia({ video: { facingMode: next, width: { ideal: 640 }, height: { ideal: 360 }, frameRate: { max: 15 } } }).then(function (s) {
      var nt = s.getVideoTracks()[0], old = C.local.getVideoTracks()[0]; nt.enabled = C.cam;
      return (C.senders.video ? C.senders.video.replaceTrack(nt) : Promise.resolve()).then(function () {
        C.local.removeTrack(old); old.stop(); C.local.addTrack(nt); C.facing = next;
        var me = document.getElementById('vc-t-me'); if (me) { me.classList.toggle('mirror', next === 'user'); me.querySelector('video').srcObject = C.local; }
      });
    }).catch(function () { note('This phone has only one camera, or it is in use.'); });
  }
  function leave() {
    if (!C || C.ended) return;
    var c = C; c.ended = true; clearInterval(c.timer); window.removeEventListener('pagehide', leave);
    if (c.local) c.local.getTracks().forEach(function (t) { t.stop(); });
    if (c.pc) try { c.pc.close(); } catch (e) {}
    rpc('vc_leave', { meeting_id_: c.meeting }).catch(function () {});
    c.w.remove(); document.documentElement.classList.remove('lz-dlg-open'); C = null;
  }
  // The "Join call in HQ" button: shown on a scheduled meeting from 15 minutes before it starts until 2 hours after it ends.
  // The server decides who may join (the owner, the organiser and invited staff); anyone else is told why.
  function canShow(m) { var now = Date.now(); return m && m.status === 'scheduled' && now >= new Date(m.starts_at).getTime() - 15 * 60000 && now <= new Date(m.ends_at).getTime() + 2 * 3600000; }
  function button(m, primary) { return canShow(m) ? '<button type="button" class="btn small' + (primary === false ? ' ghost' : '') + '" data-vc-join="' + esc(m.id) + '" data-vc-title="' + esc(m.title || 'Meeting') + '">Join call in HQ</button>' : ''; }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-vc-join]'); if (!b) return;
    e.preventDefault(); open({ id: Number(b.dataset.vcJoin), title: b.dataset.vcTitle });
  });
  window.LZVideoCall = { open: open, leave: leave, button: button, canShow: canShow, active: function () { return !!C; } };
})();
