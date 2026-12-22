// 2-step sign-in for administrators: the staff side (HQ architecture plan step 5).
// A member of staff who holds an administrator role sees a card above My Workspace that sets up a sign-in code with an
// authenticator app on their phone. The owner switches the rule on in Governance → Security; until then the card only
// recommends it. Signing in with the code is handled by the existing code step (LZOwner.gate) for anyone with a code.
// The database decides whether the rule applies (gov_my_admin_code); this file never grants or removes anything.
(function () {
  if (!window.LZ || !window.LZ.sb) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var S = { me: null, enrol: null, asked: false };
  var $ = function (id) { return document.getElementById(id); };

  function slot() {
    var v = $('ws-view'); if (!v || !v.parentNode) return null;
    var b = $('ac-card'); if (!b) { b = document.createElement('div'); b.id = 'ac-card'; v.parentNode.insertBefore(b, v); }
    return b;
  }
  function msg(t, kind) { var m = $('ac-msg'); if (m) { LZ.setMsg(m, t, kind); m.hidden = !t; } }
  function paint() {
    var b = slot(); if (!b) return;
    var m = S.me;
    if (!m || m.owner || !m.holds_role || (m.has_code && !S.enrol)) {
      b.innerHTML = m && m.holds_role && !m.owner && m.require && m.has_code && !m.session_has_code
        ? '<section class="card stack" style="gap:8px"><strong>Sign in again with your code</strong><p style="margin:0;font-size:14px;line-height:1.55">Your administrator powers need a session started with your sign-in code. Log out, then sign in again and enter the code from your authenticator app.</p></section>' : '';
      return;
    }
    if (S.enrol) {
      b.innerHTML = '<form id="ac-enrol" class="card stack" style="gap:10px"><strong>Scan this with the authenticator app on your phone</strong>' +
        '<img id="ac-qr" alt="QR code to scan" width="200" height="200" style="background:#fff;border-radius:12px;padding:8px;align-self:flex-start">' +
        '<span class="muted" style="font-size:13px">Cannot scan? Type this key into the app instead: <code style="user-select:all;overflow-wrap:anywhere">' + esc(S.enrol.secret) + '</code></span>' +
        '<label>The 6-digit code the app shows<input name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required></label>' +
        '<p id="ac-msg" class="msg" hidden></p><div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn" type="submit">Confirm</button><button class="btn ghost" type="button" data-ac-cancel>Cancel</button></div></form>';
      $('ac-qr').src = S.enrol.qr;
      return;
    }
    b.innerHTML = '<section class="card stack" style="gap:8px"><strong>Set up your sign-in code</strong>' +
      '<p style="margin:0;font-size:14px;line-height:1.55">You hold an administrator role. ' +
      (m.require ? 'The owner requires a sign-in code for administrator powers, so yours are paused until you set one up. Your everyday work is not affected.'
        : 'A sign-in code from an authenticator app on your phone keeps your account safe. The owner may make it required for administrators.') + '</p>' +
      '<p class="muted" style="margin:0;font-size:13.5px">You need a free authenticator app, such as Google Authenticator or Microsoft Authenticator.</p>' +
      '<p id="ac-msg" class="msg" hidden></p><div><button type="button" class="btn" data-ac-start>Set up my code</button></div></section>';
  }
  function load() {
    return sb.rpc('gov_my_admin_code').then(check).then(function (d) { S.me = d; paint(); }, function () { S.me = null; paint(); });
  }
  // Load once per sign-in, when the staff workspace appears.
  function watch() {
    var on = document.body.classList.contains('staff-mode');
    if (on && !S.asked) { S.asked = true; load(); }
    if (!on) { S.asked = false; S.me = null; S.enrol = null; var b = $('ac-card'); if (b) b.innerHTML = ''; }
  }
  if (window.MutationObserver) new MutationObserver(watch).observe(document.body, { attributes: true, attributeFilter: ['class'] });
  watch();

  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-ac-start]'))) {
      x.disabled = true;
      return void sb.auth.mfa.enroll({ factorType: 'totp', friendlyName: 'Phone ' + new Date().toISOString().slice(0, 10) }).then(check)
        .then(function (d) { S.enrol = { id: d.id, qr: d.totp.qr_code, secret: d.totp.secret }; paint(); })
        .catch(function (err) { x.disabled = false; msg(err.message, 'err'); });
    }
    if (t.closest('[data-ac-cancel]')) {
      var cid = S.enrol && S.enrol.id; S.enrol = null; if (cid) sb.auth.mfa.unenroll({ factorId: cid }).catch(function () {});
      return void paint();
    }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'ac-enrol') return;
    e.preventDefault(); var b = f.querySelector('button[type=submit]'); b.disabled = true;
    sb.auth.mfa.challengeAndVerify({ factorId: S.enrol.id, code: f.elements.code.value.trim() }).then(check)
      .then(function () { S.enrol = null; return sb.auth.refreshSession(); })
      .then(load).then(function () { var c = slot(); if (c) c.innerHTML = '<section class="card stack" style="gap:6px"><strong>Your sign-in code is set up</strong><p style="margin:0;font-size:14px">From now on you enter a code from the app each time you sign in.</p></section>'; })
      .catch(function (err) { b.disabled = false; msg('That code did not work. Check the time on your phone is set automatically, then try the newest code. (' + err.message + ')', 'err'); });
  });
})();
