// market-sync: reads a marketplace source (a proven shop or a connected business's public catalogue) and records
// its listings. Two ways in:
//   - a person in HQ: the database decides who may sync and what may be read (mk_sync_ticket, as that person);
//   - the daily run (pg_cron): proves itself with the token kept in Vault (mk_cron_ok) and reads the sources that
//     are due (mk_sync_due).
// Listings are written by the service role only (mk_sync_record), with who synced. No passwords are used or stored.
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
type Admin = ReturnType<typeof createClient>;

// read one source and record the result; returns the record's answer or a plain reason
async function syncOne(admin: Admin, ticket: any): Promise<{ ok: boolean; data?: any; reason?: string; stored?: boolean }> {
  let items: unknown[] | null = null, reason: string | null = null;
  try { items = await read((u, i) => fetch(u, i as RequestInit) as any, ticket); }
  catch (e) { reason = String((e as Error).message || e).slice(0, 280); }
  const { data, error } = await admin.rpc("mk_sync_record", { sid: ticket.source, items: items || [], ok_: items !== null, error_: reason, by_: ticket.by || null });
  if (error) return { ok: false, reason: error.message, stored: false };
  return items === null ? { ok: false, reason: reason || "Could not read the catalogue", stored: true } : { ok: true, data, stored: true };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });

  // the daily run
  const cron = req.headers.get("x-market-cron");
  if (cron !== null) {
    const { data: okTok } = await admin.rpc("mk_cron_ok", { token: cron });
    if (okTok !== true) return json(req, { error: "Not allowed" }, 401);
    const { data: due, error } = await admin.rpc("mk_sync_due");
    if (error) return json(req, { error: error.message }, 500);
    const started = Date.now(), done: unknown[] = [];
    for (const t of (Array.isArray(due) ? due : [])) {
      if (Date.now() - started > 110000) { done.push({ source: t.source, skipped: "out of time; next run" }); continue; }
      if (t.kind === "skip") { await admin.rpc("mk_sync_record", { sid: t.source, items: [], ok_: false, error_: t.reason, by_: t.by }); done.push({ source: t.source, ok: false }); continue; }
      const r = await syncOne(admin, t);
      done.push({ source: t.source, ok: r.ok });
    }
    return json(req, { ran: done.length, results: done });
  }

  // a person in HQ
  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return json(req, { error: "Sign in first" }, 401);
  let body: any; try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const sid = Number(body && body.source);
  if (!Number.isSafeInteger(sid) || sid <= 0) return json(req, { error: "Choose a source." }, 400);
  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const { data: ticket, error } = await asUser.rpc("mk_sync_ticket", { sid });
  if (error || !ticket) return json(req, { error: error?.message || "Not allowed" }, 403);
  const r = await syncOne(admin, ticket);
  if (r.ok) return json(req, r.data);
  return r.stored ? json(req, { error: "Could not read the catalogue: " + r.reason }, 502) : json(req, { error: r.reason }, 500);
});
