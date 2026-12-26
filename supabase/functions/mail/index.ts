// mail: Email & Inbox (app 69). Sends company email through Resend, and opens files of received email.
// Received email arrives one of two ways: HQ's own inbox (Cloudflare Email Routing -> mail-in function, live,
// files in the private hq-mail bucket), or the older way, copied in from Resend Receiving when the Inbox opens.
// The person's own rights are checked by database functions that run as them; the Resend key is read from
// Supabase Vault through integration_secret(), which only the service role may call, and never leaves the server.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { send, sync, attachment, test } from "./mail.ts";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
const KEYS = ["resend", "resend_mozlyt"]; // Resend keys: the main one, and MOZLYT's for @mozlyt.com mail

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return { "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0], "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS", "Vary": "Origin" };
}
function json(req: Request, body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return json(req, { error: "Sign in first" }, 401);
  let body: any; try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const action = String(body?.action || "");
  if (!["send", "sync", "attachment", "test", "notify"].includes(action)) return json(req, { error: "Unknown action" }, 400);

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  // A team member wrote to a client in the portal: email the client a copy with a "Reply in your portal" link.
  // The database decides whether an email is due (not while the client is in the portal, at most one per conversation
  // every 10 minutes) and checks the sender's rights. Any staff member may ask, so this runs before the inbox rights check.
  if (action === "notify") {
    const kind = body?.kind === "desk" ? "desk" : body?.kind === "chat" ? "chat" : "";
    const client = typeof body?.client === "string" && /^[0-9a-f-]{36}$/i.test(body.client) ? body.client : null;
    const thread = Number.isInteger(body?.thread) ? body.thread : null;
    if (!kind) return json(req, { error: "Unknown conversation" }, 400);
    const { data: d, error } = await asUser.rpc("client_notify_prepare", { kind_: kind, client_: client, thread_: thread });
    if (error) return json(req, { error: error.message }, 400);
    if (!d) return json(req, { ok: true, skipped: true });
    const { data: key } = await admin.rpc("integration_secret", { provider_: "resend" });
    if (!key) { await admin.rpc("mail_sent", { id_: d.id, ok_: false, provider_id_: null, error_: "Email is not connected yet." }); return json(req, { ok: true, skipped: true }); }
    const r = await send(fetch as any, key as string, d);
    await admin.rpc("mail_sent", { id_: d.id, ok_: r.ok, provider_id_: r.id || null, error_: r.error || null });
    return r.ok ? json(req, { ok: true, id: d.id }) : json(req, { error: r.error, id: d.id }, 502);
  }
  const { data: ctx, error: cErr } = await asUser.rpc("mail_context");
  if (cErr || !ctx) return json(req, { error: cErr?.message || "You cannot use Email & Inbox" }, 403);
  const own = ctx.route === "cloudflare";
  // Opening files of mail that came through HQ's own inbox needs no Resend key.
  if (action === "attachment" && (ctx.can?.read || ctx.can?.member)) {
    const id = Number(body.id), att = typeof body.attachment === "string" ? body.attachment.slice(0, 100) : "";
    if (Number.isInteger(id) && att) {
      const { data: m } = await asUser.from("hq_mail").select("provider_id, direction, attachments").eq("id", id).maybeSingle();
      if (m && m.direction === "in" && String(m.provider_id || "").startsWith("cf:")) {
        const a = (Array.isArray(m.attachments) ? m.attachments : []).find((x: any) => String(x?.id) === att);
        if (!a || typeof a.path !== "string" || !a.path.startsWith("in/")) return json(req, { error: a?.skipped || "That file was not kept." }, 404);
        const { data: link, error: lErr } = await admin.storage.from("hq-mail").createSignedUrl(a.path, 300, { download: String(a.filename || "file") });
        if (lErr || !link?.signedUrl) return json(req, { error: "Could not open the file. Try again." }, 502);
        return json(req, { url: link.signedUrl, filename: a.filename || "file" });
      }
    }
  }
  // With HQ's own inbox, mail arrives by itself: nothing to copy in from Resend.
  if (action === "sync" && own) {
    if (!ctx.can?.read && !ctx.can?.member) return json(req, { error: "You cannot read the inbox" }, 403);
    return json(req, { ok: true, added: 0, more: false, receiving: true, live: true });
  }
  // A company domain other than the main one (mozlyt.com) sends with its own Resend key: the owner tests it here.
  if (action === "test" && typeof body.provider === "string" && body.provider !== "resend") {
    if (!ctx.can?.owner) return json(req, { error: "Only the owner tests the connection" }, 403);
    const dom = (Array.isArray(ctx.domains) ? ctx.domains : []).find((x: any) => x && x.provider === body.provider && !x.main);
    if (!dom) return json(req, { error: "Unknown email domain" }, 400);
    const { data: k2 } = await admin.rpc("integration_secret", { provider_: dom.provider });
    if (!k2) return json(req, { error: "Add the " + dom.brand + " Resend key first." }, 400);
    const t = await test(fetch as any, k2 as string);
    const has = t.ok && new RegExp("\\b" + String(dom.domain).replace(/\./g, "\\.") + " \\(verified\\)").test(t.note);
    const note = !t.ok ? t.note : has ? t.note : t.note + " " + dom.domain + " is not verified in this Resend account yet.";
    await admin.rpc("mail_domain_key_tested", { provider_: dom.provider, ok_: has, note_: note.slice(0, 300) });
    return has ? json(req, { ok: true, note }) : json(req, { error: note }, 400);
  }
  // Sending picks the key of the From address's domain (mail_new says which); everything else uses the main key.
  if (action === "send") {
    const str = (v: unknown, n: number) => (typeof v === "string" ? v.slice(0, n) : "");
    const list = (v: unknown) => (Array.isArray(v) ? v.slice(0, 25).map((x) => str(x, 300)) : []);
    const { data: d, error } = await asUser.rpc("mail_new", { to_: list(body.to), cc_: list(body.cc), subject_: str(body.subject, 300), body_: str(body.text, 100000),
      reply_to_id_: Number.isInteger(body.reply_to) ? body.reply_to : null, from_alias_: Number.isInteger(body.from_alias) ? body.from_alias : null });
    if (error || !d) return json(req, { error: error?.message || "Could not send" }, 400);
    const prov = KEYS.includes(d.provider) ? d.provider : "resend";
    const { data: sk } = await admin.rpc("integration_secret", { provider_: prov });
    if (!sk) { await admin.rpc("mail_sent", { id_: d.id, ok_: false, provider_id_: null, error_: "Email is not connected yet." }); return json(req, { error: "Email is not connected yet.", id: d.id }, 400); }
    const r = await send(fetch as any, sk as string, d);
    await admin.rpc("mail_sent", { id_: d.id, ok_: r.ok, provider_id_: r.id || null, error_: r.error || null });
    return r.ok ? json(req, { ok: true, id: d.id }) : json(req, { error: r.error, id: d.id }, 502);
  }

  const { data: key } = await admin.rpc("integration_secret", { provider_: "resend" });
  if (!key) return json(req, { error: "Email is not connected yet. The owner adds the Resend key in Settings, AI & Integrations." }, 400);

  if (action === "test") {
    if (!ctx.can?.owner) return json(req, { error: "Only the owner tests the connection" }, 403);
    const t = await test(fetch as any, key as string);
    await admin.from("integrations").update({ status: t.ok ? "ok" : "failed", status_note: t.note.slice(0, 300), checked_at: new Date().toISOString() }).eq("provider", "resend");
    return t.ok ? json(req, { ok: true, note: t.note }) : json(req, { error: t.note }, 400);
  }

  if (!ctx.can?.read && !ctx.can?.member) return json(req, { error: "You cannot read the inbox" }, 403);

  if (action === "attachment") {
    const id = Number(body.id), att = typeof body.attachment === "string" ? body.attachment.slice(0, 100) : "";
    if (!Number.isInteger(id) || !att) return json(req, { error: "Choose a file" }, 400);
    const { data: m } = await asUser.from("hq_mail").select("provider_id, direction").eq("id", id).maybeSingle();
    if (!m || m.direction !== "in" || !m.provider_id) return json(req, { error: "That email is not in the inbox" }, 404);
    const a = await attachment(fetch as any, key as string, m.provider_id, att);
    return a.error ? json(req, { error: a.error }, 502) : json(req, a);
  }

  // sync
  const s: any = await sync(fetch as any, key as string, async (ids) => {
    const { data } = await admin.from("hq_mail").select("provider_id").in("provider_id", ids);
    return new Set((data || []).map((x: any) => String(x.provider_id)));
  });
  if (s.error) { await admin.rpc("mail_sync_failed", { error_: s.error }); return json(req, { error: s.error }, 502); }
  const { data: n, error } = await admin.rpc("mail_store_in", { items: s.items, receiving_: s.receiving });
  if (error) return json(req, { error: error.message }, 500);
  return json(req, { ok: true, added: n || 0, more: s.more, receiving: s.receiving });
});
