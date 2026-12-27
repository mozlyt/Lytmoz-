// "Ask AI" assistant for Lytmoz HQ: a floating button that opens a chat with Gemini, Claude or OpenAI
// (whichever the owner connected). The chat stays on this device; only usage is logged on the server.
(function () {
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var A = { ok: false, msgs: [], busy: false, uid: null, open: false };
  var IC = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };

  function storeKey() { return 'lz-ai-chat-' + A.uid; }
  function save() { try { localStorage.setItem(storeKey(), JSON.stringify(A.msgs.slice(-40))); } catch (e) {} }
  function restore() { try { A.msgs = JSON.parse(localStorage.getItem(storeKey()) || '[]') || []; } catch (e) { A.msgs = []; } }

  // Small, safe formatting: everything is escaped first, then code blocks, inline code, bold, lists and line breaks.
  function fmt(t) {
    var parts = String(t).split('```'), out = '';
    parts.forEach(function (p, i) {
      if (i % 2) { out += '<pre class="ai-code"><code>' + esc(p.replace(/^[a-z0-9]*\n/i, '')) + '</code></pre>'; return; }
      var h = esc(p).replace(/`([^`\n]+)`/g, '<code>$1</code>').replace(/\*\*([^*\n]+)\*\*/g, '<strong>$1</strong>')
        .replace(/^#{1,4} (.+)$/gm, '<strong>$1</strong>').replace(/^\s*[-*] (.+)$/gm, '• $1');
      out += h.replace(/\n/g, '<br>');
    });
    return out;
  }

  function mount() {
    if ($('ai-fab')) return;
    document.body.insertAdjacentHTML('beforeend',
      '<button type="button" id="ai-fab" class="ai-fab" aria-haspopup="dialog" aria-controls="ai-panel" title="Tap to ask. Hold and drag to move.">' + IC('bolt') + '<span>Ask AI</span></button>' +
      '<section id="ai-panel" class="ai-panel" role="dialog" aria-modal="false" aria-label="AI assistant" hidden>' +
        '<header class="ai-head">' + IC('bolt') + '<div><strong>Lytmoz AI assistant</strong><small>Plans, writing, code and questions about your work</small></div>' +
        '<button type="button" class="ai-x" id="ai-new" title="Start a new chat">New</button><button type="button" class="ai-x" id="ai-close" aria-label="Close">✕</button></header>' +
        '<div id="ai-log" class="ai-log" aria-live="polite"></div>' +
        '<form id="ai-form" class="ai-form"><textarea name="q" rows="1" maxlength="8000" placeholder="Ask anything about your work…" aria-label="Message"></textarea><button type="submit" class="btn small" aria-label="Send">' + IC('send') + '</button></form>' +
        '<p class="ai-note">The AI can make mistakes; check facts before sending anything to a client. Never paste passwords, API keys or card numbers.</p>' +
      '</section>');
  }
  function paint() {
    var log = $('ai-log'); if (!log) return;
    log.innerHTML = A.msgs.length ? A.msgs.map(function (m, i) {
      return '<div class="ai-msg ' + (m.role === 'user' ? 'me' : 'bot') + (m.err ? ' err' : '') + '">' + (m.role === 'user' ? esc(m.content).replace(/\n/g, '<br>') : fmt(m.content)) +
        (m.role === 'assistant' && !m.err ? '<button type="button" class="ai-copy" data-ai-copy-i="' + i + '">Copy</button>' : '') + '</div>';
    }).join('') + (A.busy ? '<div class="ai-msg bot ai-typing"><span></span><span></span><span></span></div>' : '')
      : '<div class="ai-empty"><strong>How can I help with your work today?</strong>' + (A.owner ? ['What needs me today?'] : []).concat(['Plan my tasks for today', 'Write a polite WhatsApp reply to a client asking for an update', 'Explain how to put a website on Cloudflare Pages', 'Check this HTML for mistakes']).map(function (q) { return '<button type="button" data-ai-q="' + esc(q) + '">' + esc(q) + '</button>'; }).join('') + '</div>';
    log.scrollTop = log.scrollHeight;
  }
  function show(on) {
    var p = $('ai-panel'); if (!p) return;
    if (on === A.open) return; A.open = on; p.hidden = !on; $('ai-fab').setAttribute('aria-expanded', on ? 'true' : 'false');
    document.body.classList.toggle('ai-open', on);
    if (on) { paint(); try { history.pushState(Object.assign({}, history.state, { ai: 1 }), ''); } catch (e) {} setTimeout(function () { var q = $('ai-form').q; if (q) q.focus(); }, 50); }
    else if (history.state && history.state.ai) { A.skipPop = true; history.back(); }
  }
  function send(text) {
    text = String(text || '').trim(); if (!text || A.busy) return;
    A.msgs.push({ role: 'user', content: text }); A.busy = true; save(); paint();
    var hist = A.msgs.filter(function (m) { return !m.err; }).map(function (m) { return { role: m.role, content: m.content }; });
    sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/ai-build', { method: 'POST', headers: h, body: JSON.stringify({ action: 'chat', messages: hist }) });
    }).then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); })
      .then(function (d) { if (!d || typeof d.reply !== 'string') throw new Error('No answer came back. Try again.'); A.msgs.push({ role: 'assistant', content: d.reply + (d.cut ? '\n\n(The answer was cut short. Ask me to continue.)' : '') }); })
      .catch(function (err) { A.msgs.push({ role: 'assistant', content: err.message, err: true }); })
      .then(function () { A.busy = false; save(); paint(); });
  }

  // The Ask AI button can be dragged anywhere on the screen. Where it is left is kept on this device,
  // as a share of the free space, so it stays in the same spot after turning the phone or resizing.
  var POS_KEY = 'lz-ai-fab-pos', drag = null, dragged = false;
  function moveFab(x, y) {
    var f = $('ai-fab'); if (!f) return null;
    var m = 8, w = f.offsetWidth, h = f.offsetHeight, top = fabTop() + m;
    if (top > innerHeight - h - m) top = m;
    x = Math.max(m, Math.min(x, innerWidth - w - m)); y = Math.max(top, Math.min(y, innerHeight - h - m));
    f.style.left = x + 'px'; f.style.top = y + 'px'; f.style.right = 'auto'; f.style.bottom = 'auto';
    return { x: x, y: y, w: w, h: h };
  }
  // Never over the top bar (name and Log out) or the phone menu bar, which stays at the top of the screen: the button
  // keeps below where they sit when the page is at its top (27 Dec 2026).
  var navRest = 0;
  function fabTop() {
    var y = window.scrollY || 0, t = 0, hd = document.querySelector('header.top'), nv = document.querySelector('.hq-nav'), ns;
    if (hd && hd.offsetHeight && getComputedStyle(hd).display !== 'none') t = hd.getBoundingClientRect().bottom + y;
    if (nv && nv.offsetHeight && (ns = getComputedStyle(nv)).display !== 'none' && ns.position === 'sticky' && ns.flexDirection === 'row') {
      if (y < 2) navRest = nv.getBoundingClientRect().bottom;
      t = Math.max(t + nv.offsetHeight, navRest);
    }
    return t;
  }
  function placeFab() {
    var f = $('ai-fab'), p = null; if (!f || f.hidden || !f.offsetWidth) return;
    try { p = JSON.parse(localStorage.getItem(POS_KEY) || 'null'); } catch (e) {}
    if (!p || typeof p.x !== 'number' || typeof p.y !== 'number') return;
    moveFab(p.x * (innerWidth - f.offsetWidth), p.y * (innerHeight - f.offsetHeight));
  }
  function endDrag(e) {
    if (!drag || (e && e.pointerId !== drag.id)) return;
    var d = drag; drag = null; var f = $('ai-fab'); if (f) f.classList.remove('dragging');
    if (!d.moving || !f) return;
    dragged = true; setTimeout(function () { dragged = false; }, 400); // the tap that ends a drag does not open the chat
    var r = f.getBoundingClientRect(), fw = Math.max(1, innerWidth - r.width), fh = Math.max(1, innerHeight - r.height);
    try { localStorage.setItem(POS_KEY, JSON.stringify({ x: Math.min(1, Math.max(0, r.left / fw)), y: Math.min(1, Math.max(0, r.top / fh)) })); } catch (x) {}
  }
  document.addEventListener('pointerdown', function (e) {
    var f = e.target.closest && e.target.closest('#ai-fab'); if (!f || e.button > 0) return;
    var r = f.getBoundingClientRect();
    drag = { id: e.pointerId, sx: e.clientX, sy: e.clientY, dx: e.clientX - r.left, dy: e.clientY - r.top, moving: false };
    try { f.setPointerCapture(e.pointerId); } catch (x) {}
  });
  document.addEventListener('pointermove', function (e) {
    if (!drag || e.pointerId !== drag.id) return;
    if (!drag.moving) {
      if (Math.abs(e.clientX - drag.sx) + Math.abs(e.clientY - drag.sy) < 10) return; // a small wobble is still a tap
      drag.moving = true; $('ai-fab').classList.add('dragging');
    }
    e.preventDefault(); moveFab(e.clientX - drag.dx, e.clientY - drag.dy);
  }, { passive: false });
  document.addEventListener('pointerup', endDrag);
  document.addEventListener('pointercancel', endDrag);
  window.addEventListener('resize', placeFab);

  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if (t.closest('#ai-fab')) { if (dragged) { dragged = false; e.preventDefault(); return; } return show(!A.open); }
    if (t.closest('#ai-close')) return show(false);
    if (t.closest('#ai-new')) { var fresh = function () { A.msgs = []; save(); paint(); }; if (!A.msgs.length) fresh(); else LZ.ui.for('Assistant', 'bolt').confirm({ title: 'Start a new chat?', points: ['This chat is cleared from this device.'], action: 'Start new chat', cancel: 'Keep this chat' }).then(function (y) { if (y) fresh(); }); return; }
    if ((x = t.closest('[data-ai-q]'))) return send(x.dataset.aiQ);
    if ((x = t.closest('[data-ai-copy-i]'))) { var m = A.msgs[+x.dataset.aiCopyI]; if (m && navigator.clipboard) navigator.clipboard.writeText(m.content).then(function () { x.textContent = 'Copied'; setTimeout(function () { x.textContent = 'Copy'; }, 1500); }); return; }
  });
  document.addEventListener('submit', function (e) {
    if (e.target.id !== 'ai-form') return; e.preventDefault();
    var q = e.target.q; send(q.value); q.value = ''; q.style.height = '';
  });
  document.addEventListener('input', function (e) { if (e.target.closest && e.target.closest('#ai-form')) { var q = e.target; q.style.height = ''; q.style.height = Math.min(q.scrollHeight, 160) + 'px'; } });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && A.open) show(false);
    if (e.key === 'Enter' && !e.shiftKey && e.target.closest && e.target.closest('#ai-form') && window.matchMedia('(pointer:fine)').matches) { e.preventDefault(); $('ai-form').requestSubmit(); }
  });
  // Phone back button closes the chat first.
  window.addEventListener('popstate', function () { if (A.skipPop) { A.skipPop = false; return; } if (A.open) { A.open = false; $('ai-panel').hidden = true; document.body.classList.remove('ai-open'); } });

  function start() {
    return sb.auth.getUser().then(function (r) {
      A.uid = r.data.user && r.data.user.id; if (!A.uid) return;
      return sb.rpc('ai_access').then(function (res) {
        var a = res.data || {}; A.ok = !!a.chat; A.owner = !!a.owner;
        if (!A.ok) { var f = $('ai-fab'); if (f) f.hidden = true; return; }
        mount(); restore(); $('ai-fab').hidden = false; placeFab(); setTimeout(placeFab, 1500); setTimeout(placeFab, 4000);
      });
    }).catch(function () {});
  }
  // ask(q): opens the chat and asks q (the Owner's desk uses it for "What needs me today?"). False when Ask AI is off.
  function ask(q) { if (!A.ok || !$('ai-panel')) return false; show(true); send(q); return true; }
  window.LZAssist = { start: start, ask: ask };
})();
