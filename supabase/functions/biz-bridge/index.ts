// biz-bridge: carries a worker's action from Lytmoz HQ to a connected business's own door, as that business's
// accepted description says. HQ decides who may do it (bz_ticket, as the worker); the door key comes from the
// Vault (bz_secret, service role) and never reaches the browser; lists keep the Work Router's cards in step
// (wr_sync); every action that changes something is recorded (bz_record) with who did it.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handle } from "./routes.ts";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];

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

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const out = await handle({
    ticket: async (business, part, action) => { const { data, error } = await asUser.rpc("bz_ticket", { business_: business, part_: part, action_: action }); if (error || !data) throw new Error(error?.message || "Not allowed"); return data; },
    secret: async (business) => { const { data } = await admin.rpc("bz_secret", { business_: business }); return (data as string) || null; },
    record: async (business, part, action, target, person, ok, detail, sourceId) => { await admin.rpc("bz_record", { business_: business, part_: part, action_: action, target_: target, person_: person, ok_: ok, detail_: detail, source_id_: sourceId }); },
    sync: async (business, part, items, complete) => { await admin.rpc("wr_sync", { business_: business, part_: part, items_: items, complete_: complete }); },
    fetch: (url, init) => fetch(url, init),
  }, body || {});
  return json(req, out.body, out.status);
});
