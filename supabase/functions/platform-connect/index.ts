// platform-connect: checks an existing site connected in Website Builder (or an existing shop in eCommerce).
// The person must be allowed to manage the platform (checked in the database by pf_scan_ticket as them);
// the result is written by pf_record_scan with the service role. The site is only read, never changed.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { scanSite } from "./scan.ts";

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
  if (body?.action !== "check") return json(req, { error: "Unknown action" }, 400);
  const id = Number(body.platform_id);
  if (!Number.isInteger(id) || id <= 0) return json(req, { error: "Choose a platform" }, 400);

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const { data: ticket, error: tErr } = await asUser.rpc("pf_scan_ticket", { pid: id });
  if (tErr || !ticket) return json(req, { error: tErr?.message || "You cannot check this site" }, 403);

  const result = await scanSite(fetch as any, ticket.url, ticket.token, !!ticket.verified);
  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { data, error } = await admin.rpc("pf_record_scan", { pid: id, r: result });
  if (error) return json(req, { error: error.message }, 500);
  return json(req, data);
});
