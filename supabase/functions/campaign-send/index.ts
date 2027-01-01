// campaign-send: Email Marketing (app 58). Sends campaign emails through Resend and reads back delivery, open and bounce results.
// Two callers, each checked here (the function is deployed without the platform's JWT check so the database can call it):
//   the database job, every 10 minutes and when the owner presses Send: {action:"run"} with the shared secret from the Vault;
//   the sender, from HQ: {action:"test", campaign_id} with their own sign-in. The test goes only to their own email.
// Each company (lytmoz.com, mozlyt.com) sends with its own Resend key and brand kit. The run also sends order updates.
// Who may send and to whom is decided by database functions; only people marked as agreed are ever handed out.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { sendAll, sendOne, readEvents, sendOrders, byProvider } from "./campaign.ts";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
const pause = (ms: number) => new Promise((r) => setTimeout(r, ms));
// A campaign picture stays in the private hq-design bucket; each email links to it with a signed link that lasts two years.
const PIC_SECONDS = 60 * 60 * 24 * 365 * 2;
async function addPictures(items: any[]) {
  const urls = new Map<string, string | null>();
  for (const it of items) {
    const p = typeof it?.picture_path === "string" ? it.picture_path : "";
    if (!p) continue;
    if (!urls.has(p)) { const { data } = await admin.storage.from("hq-design").createSignedUrl(p, PIC_SECONDS); urls.set(p, data?.signedUrl || null); }
    it.picture = urls.get(p);
  }
  return items;
}

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return { "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0], "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS", "Vary": "Origin" };
}
function json(req: Request, body: unknown, status = 200) { return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } }); }
function same(a: string, b: string) {
  if (!a || !b || a.length !== b.length) return false;
  let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  let body: any; try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const action = String(body?.action || "");

  if (action === "run") {
    const { data: hook } = await admin.rpc("em_hook");
    if (!same(req.headers.get("x-campaign-hook") || "", String(hook || ""))) return json(req, { error: "Not allowed" }, 401);
    // Each company sends with its own Resend key (Lytmoz: "resend", MOZLYT: "resend_mozlyt").
    const keys = new Map<string, string | null>();
    const keyFor = async (p: string) => { if (!keys.has(p)) { const { data } = await admin.rpc("integration_secret", { provider_: p }); keys.set(p, (data as string) || null); } return keys.get(p)!; };
    const { data: claim, error } = await admin.rpc("em_claim", { max_: 50 });
    if (error) return json(req, { error: error.message }, 500);
    const items = await addPictures(Array.isArray(claim?.items) ? claim.items : []);
    const results: any[] = [];
    for (const [p, list] of byProvider(items)) {
      const key = await keyFor(p);
      if (!key) { list.forEach((x: any) => results.push({ send_id: x.send_id, ok: false, retry: true, error: "This company's email is not connected." })); continue; }
      results.push(...await sendAll(fetch as any, key, list, pause));
    }
    if (results.length) await admin.rpc("em_sent", { results });
    // Order updates for buyers (only while the owner has them switched on; the database decides).
    const { data: orders } = await admin.rpc("ou_claim", { max_: 20 });
    const oitems = Array.isArray(orders) ? orders : [];
    const oresults: any[] = [];
    for (const [p, list] of byProvider(oitems)) {
      const key = await keyFor(p);
      if (!key) { list.forEach((x: any) => oresults.push({ update_id: x.update_id, ok: false, retry: true, error: "This company's email is not connected." })); continue; }
      oresults.push(...await sendOrders(fetch as any, key, list, pause));
    }
    if (oresults.length) await admin.rpc("ou_sent", { results: oresults });
    const { data: toCheck } = await admin.rpc("em_to_check", { max_: 30 });
    const events: any[] = [];
    for (const [p, list] of byProvider(Array.isArray(toCheck) ? toCheck : [])) {
      const key = await keyFor(p); if (key) events.push(...await readEvents(fetch as any, key, list, pause));
    }
    if (events.length) await admin.rpc("em_events", { results: events });
    const sent = results.filter((r) => r.ok).length, osent = oresults.filter((r) => r.ok).length;
    await admin.rpc("em_run_note", { note_: "Sent " + sent + " of " + items.length + " campaign emails and " + osent + " of " + oitems.length + " order updates; read " + events.length + " results." });
    return json(req, { ok: true, sent, tried: items.length, orders_sent: osent, checked: events.length });
  }

  if (action === "test") {
    const auth = req.headers.get("Authorization") || "";
    if (!auth.startsWith("Bearer ")) return json(req, { error: "Sign in first" }, 401);
    const id = Number(body.campaign_id);
    if (!Number.isInteger(id)) return json(req, { error: "Choose a campaign" }, 400);
    const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
    const { data: t, error } = await asUser.rpc("em_test_ticket", { campaign_id_: id });
    if (error || !t) return json(req, { error: error?.message || "Could not prepare the test" }, 400);
    const prov = /^[a-z_]{2,40}$/.test(String(t.provider || "")) ? String(t.provider) : "resend";
    const { data: key } = await admin.rpc("integration_secret", { provider_: prov });
    if (!key) return json(req, { error: "This company's email is not connected yet. The owner adds its Resend key." }, 400);
    const [tt] = await addPictures([{ ...t }]);
    const r = await sendOne(fetch as any, key as string, { ...tt, send_id: 0, subject: "[Test] " + t.subject });
    await admin.rpc("em_test_done", { campaign_id_: id, to_: t.to, ok_: r.ok, provider_id_: r.provider_id || null, error_: r.error || null });
    return r.ok ? json(req, { ok: true, to: t.to }) : json(req, { error: r.error }, 502);
  }
  return json(req, { error: "Unknown action" }, 400);
});
