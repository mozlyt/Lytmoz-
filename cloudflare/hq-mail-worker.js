// HQ's own inbox for Lytmoz (app 69, Email & Inbox).
// Cloudflare Email Routing sends every email for @lytmoz.com to this Email Worker. The worker hands the email,
// untouched, to HQ's mail-in function, which stores it in the Email & Inbox app. It keeps no copy itself.
//
// Set up in the Cloudflare dashboard (free):
//   1. Workers & Pages > Create > Start with Hello World > name it hq-mail > Deploy > Edit code.
//   2. Replace all the code with this file, then Deploy.
//   3. Settings > Variables and Secrets > Add > type Secret, name HQ_MAIL_KEY, value: the HQ inbox key
//      made in HQ > Email & Inbox. Optional: a plain variable BACKUP_TO with an address that Email Routing
//      has verified, to get a copy whenever HQ cannot take an email.
//   4. Email Routing > Routing rules > Catch-all address > Send to a Worker > hq-mail.
const HQ = "https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/mail-in";
const MAX = 25 * 1024 * 1024;

export default {
  async email(message, env) {
    if (message.rawSize > MAX) {
      message.setReject("This email is larger than 25 MB. Please send big files another way.");
      return;
    }
    let ok = false;
    if (env.HQ_MAIL_KEY) {
      const raw = await new Response(message.raw).arrayBuffer();
      for (let i = 0; i < 2 && !ok; i++) {
        try {
          const r = await fetch(HQ, {
            method: "POST",
            headers: { "Content-Type": "message/rfc822", "x-hq-key": env.HQ_MAIL_KEY, "x-hq-to": message.to, "x-hq-from": message.from },
            body: raw,
          });
          ok = r.ok;
          if (!ok && r.status >= 400 && r.status < 500) break; // wrong key or a bad email: trying again will not help
        } catch (_) { /* network trouble: try once more */ }
      }
    }
    if (ok) return;
    if (env.BACKUP_TO) {
      try { await message.forward(env.BACKUP_TO); return; } catch (_) { /* fall through */ }
    }
    message.setReject("Lytmoz HQ could not take this email just now. Please send it again later.");
  },
};
