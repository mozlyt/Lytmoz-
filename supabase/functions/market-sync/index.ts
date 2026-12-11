// market-sync: reads a marketplace source (a proven shop or a connected business's public catalogue) and records
// its listings. The database decides who may sync and what may be read (mk_sync_ticket, as the person asking);
// listings are written by the service role only (mk_sync_record). No passwords are used or stored.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { read } from "./sync.ts";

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
  const sid = Number(body && body.source);
  if (!Number.isSafeInteger(sid) || sid <= 0) return json(req, { error: "Choose a source." }, 400);

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { data: ticket, error } = await asUser.rpc("mk_sync_ticket", { sid });
  if (error || !ticket) return json(req, { error: error?.message || "Not allowed" }, 403);
  let items: unknown[] | null = null, reason: string | null = null;
  try { items = await read((u, i) => fetch(u, i as RequestInit) as any, ticket); }
  catch (e) { reason = String((e as Error).message || e).slice(0, 280); }
  const { data, error: e2 } = await admin.rpc("mk_sync_record", { sid, items: items || [], ok_: items !== null, error_: reason });
  if (e2) return json(req, { error: e2.message }, 500);
  return items === null ? json(req, { error: "Could not read the catalogue: " + reason }, 502) : json(req, data);
});
