// Shared helpers for the HQ dashboard and client portal (Supabase).
(function () {
  var cfg = window.LYTMOZ || {};
  var sb = window.supabase.createClient(cfg.supabaseUrl, cfg.supabaseKey, {
    auth: { persistSession: true, autoRefreshToken: true, storageKey: 'lytmoz-auth' }
  });

  function check(res) {
    if (res.error) {
      var m = res.error.message || 'Something went wrong';
      if (/Invalid login/i.test(m)) m = 'Wrong email or password';
      throw new Error(m);
    }
    return res.data;
  }
  function fn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(cfg.supabaseUrl + '/functions/v1/hq-users', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function me() {
    return sb.auth.getUser().then(function (r) {
      if (!r.data.user) return null;
      return sb.from('profiles').select('*').eq('id', r.data.user.id).single().then(function (p) { return p.data || null; });
    });
  }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function money(cents, cur) {
    var sym = { USD: '$', GHS: 'GH₵', NGN: '₦' }[cur || 'USD'] || '';
    return sym + (cents / 100).toLocaleString('en-US', { maximumFractionDigits: 2 });
  }
  function when(iso) {
    if (!iso) return '';
    var d = new Date(iso), days = Math.floor((Date.now() - d) / 864e5);
    if (days <= 0) return 'Today';
    if (days === 1) return 'Yesterday';
    if (days < 7) return days + ' days ago';
    return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
  }
  function setMsg(el, text, kind) { el.textContent = text || ''; el.className = 'msg' + (kind ? ' ' + kind : ''); }

  // Show / hide button on every password field
  function addPasswordToggles() {
    document.querySelectorAll('input[type="password"]').forEach(function (inp) {
      if (inp.dataset.toggle) return; inp.dataset.toggle = '1';
      var wrap = document.createElement('span'); wrap.className = 'pw-wrap';
      inp.parentNode.insertBefore(wrap, inp); wrap.appendChild(inp);
      var b = document.createElement('button'); b.type = 'button'; b.className = 'pw-eye'; b.textContent = 'Show';
      b.setAttribute('aria-label', 'Show password'); b.setAttribute('aria-pressed', 'false');
      b.addEventListener('click', function () {
        var show = inp.type === 'password'; inp.type = show ? 'text' : 'password';
        b.textContent = show ? 'Hide' : 'Show'; b.setAttribute('aria-label', show ? 'Hide password' : 'Show password'); b.setAttribute('aria-pressed', show ? 'true' : 'false');
        inp.focus();
      });
      wrap.appendChild(b);
      if (inp.form) inp.form.addEventListener('submit', function () { inp.type = 'password'; b.textContent = 'Show'; b.setAttribute('aria-pressed', 'false'); });
    });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', addPasswordToggles); else addPasswordToggles();

  // Sessions: end them on the server, never only on the phone.
  // "Already gone": Supabase says this session no longer exists (it was ended
  // elsewhere, or by the owner). That is a finished sign-out, not a failure.
  function gone(err) {
    if (!err) return false;
    if (err.name === 'AuthSessionMissingError' || err.code === 'session_not_found' || err.code === 'refresh_token_not_found') return true;
    return err.name === 'AuthApiError' && (err.status === 401 || err.status === 403 || err.status === 404);
  }
  // Remove a dead session from this browser only (there is nothing left to end on the server).
  function forget() {
    try { Object.keys(localStorage).forEach(function (k) { if (k.indexOf('lytmoz-auth') === 0) localStorage.removeItem(k); }); } catch (e) {}
  }
  // signOut: ends the session with Supabase. If Supabase cannot be reached, the
  // session stays on this device, so we say so instead of pretending.
  function signOut(scope) {
    return sb.auth.signOut(scope ? { scope: scope } : undefined).then(function (r) {
      if (r && r.error) {
        if (gone(r.error)) return forget();
        throw new Error('We could not reach the server, so you are still signed in. Check your connection and tap Log out again.');
      }
    });
  }
  // signIn: if another account is still signed in on this browser, require
  // Supabase to confirm the previous session's revocation before switching.
  // A session Supabase no longer has counts as already ended.
  function signIn(creds) {
    var stop = 'We could not confirm that your previous session was ended on the server. A new sign-in was not started. Check your connection and try again.';
    return sb.auth.getSession().then(function (r) {
      if (!r || (r.error && !gone(r.error))) {
        throw new Error('We could not check your current sign-in. Check your connection and try again.');
      }
      var s = r.data && r.data.session;
      if (!s) return;
      // Do not switch accounts unless Supabase confirms the previous session
      // was revoked (or no longer exists). A network failure stops the new sign-in.
      return sb.auth.signOut({ scope: 'local' }).then(function (out) {
        if (out && out.error) {
          if (gone(out.error)) return forget();
          throw new Error(stop);
        }
      }, function (err) {
        if (gone(err)) return forget();
        throw new Error(stop);
      });
    }).then(function () { return sb.auth.signInWithPassword(creds); });
  }

  window.LZ = { cfg: cfg, sb: sb, check: check, fn: fn, me: me, esc: esc, money: money, when: when, setMsg: setMsg,
    signOut: signOut, signIn: signIn,
    stages: ['Request received', 'Assessment', 'Quotation', 'Approved', 'In progress', 'Review', 'Delivered', 'Monthly care'] };
})();
