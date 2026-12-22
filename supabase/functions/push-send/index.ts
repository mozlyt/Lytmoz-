// push-send: delivers a bell alert to the recipient's phones as a push notification (Web Push, free).
// Called only by the database (trigger on hq_notifications) with a shared secret from the Vault; never by a browser.
// The first call makes the alert key pair and stores the private key in the Vault; nobody ever sees it.
// Body: { id }          send notification id to every phone its recipient switched alerts on for.
//       { setup: true } make the key pair if it does not exist yet.
//       { probe: {endpoint, p256dh, auth} }  send a test push to one address (used to check the sending path).
import { createClient } from "jsr:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const SUBJECT = "mailto:info@lytmoz.com";
const db = createClient(URL_, SERVICE, { auth: { persistSession: false } });

function json(body: unknown, status = 200) { return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } }); }
async function secrets() { const { data, error } = await db.rpc("push_secrets"); if (error) throw error; return (data || {}) as { public?: string; private?: string; hook?: string }; }
function same(a: string, b: string) { // constant-time compare
  if (!a || !b || a.length !== b.length) return false;
  let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Use POST" }, 405);
  let s = await secrets();
  if (!same(req.headers.get("x-push-hook") || "", s.hook || "")) return json({ error: "Not allowed" }, 401);
  let body: any; try { body = await req.json(); } catch { return json({ error: "Bad request" }, 400); }

  if (!s.public || !s.private) {
    const k = webpush.generateVAPIDKeys();
    await db.rpc("push_set_keys", { public_: k.publicKey, private_: k.privateKey });
    s = await secrets();
  }
  if (body.setup) return json({ ok: true, public: s.public });
  webpush.setVapidDetails(SUBJECT, s.public!, s.private!);

  if (body.probe) {
    try { const r = await webpush.sendNotification({ endpoint: body.probe.endpoint, keys: { p256dh: body.probe.p256dh, auth: body.probe.auth } }, JSON.stringify({ title: "Test", body: "Test" }), { TTL: 60 });
      return json({ ok: true, status: r.statusCode }); }
    catch (e: any) { return json({ ok: false, status: e?.statusCode || null, error: String(e?.message || e).slice(0, 300) }); }
  }

  const id = Number(body.id); if (!id) return json({ error: "No notification" }, 400);
  const { data: t, error } = await db.rpc("push_targets", { nid: id });
  if (error || !t) return json({ ok: true, sent: 0 });
  const payload = JSON.stringify({ title: t.title, body: String(t.body || "").slice(0, 240), link: t.link || null, tag: "hq-" + id });
  let sent = 0;
  for (const sub of (t.subs || []) as any[]) {
    try {
      await webpush.sendNotification({ endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } }, payload,
        { TTL: 86400, urgency: t.priority === "normal" ? "normal" : "high" });
      sent++; await db.rpc("push_result", { sub_id: sub.id, ok: true, gone: false });
    } catch (e: any) {
      const gone = e?.statusCode === 404 || e?.statusCode === 410; // the phone turned alerts off or the address expired
      await db.rpc("push_result", { sub_id: sub.id, ok: false, gone });
    }
  }
  return json({ ok: true, sent });
});
