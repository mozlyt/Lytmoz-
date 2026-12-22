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
      '<button type="button" id="ai-fab" class="ai-fab" aria-haspopup="dialog" aria-controls="ai-panel">' + IC('bolt') + '<span>Ask AI</span></button>' +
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
      : '<div class="ai-empty"><strong>How can I help with your work today?</strong>' + ['Plan my tasks for today', 'Write a polite WhatsApp reply to a client asking for an update', 'Explain how to put a website on Cloudflare Pages', 'Check this HTML for mistakes'].map(function (q) { return '<button type="button" data-ai-q="' + esc(q) + '">' + esc(q) + '</button>'; }).join('') + '</div>';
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

  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if (t.closest('#ai-fab')) return show(!A.open);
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
        var a = res.data || {}; A.ok = !!a.chat;
        if (!A.ok) { var f = $('ai-fab'); if (f) f.hidden = true; return; }
        mount(); restore(); $('ai-fab').hidden = false;
      });
    }).catch(function () {});
  }
  window.LZAssist = { start: start };
})();
