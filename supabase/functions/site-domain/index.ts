// site-domain: connects a client's own domain to their website's Cloudflare Pages project (Website Builder, step 5).
// The person must be allowed to manage the website (pf_domain_ticket runs as them); the Cloudflare token is read
// from Supabase Vault through integration_secret(), which only the service role may call, and never leaves the server.
// The result is saved by pf_domain_record with the service role.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { runDomain } from "./domain.ts";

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
  const action = String(body?.action || "");
  if (!["add", "check", "remove"].includes(action)) return json(req, { error: "Unknown action" }, 400);
  const id = Number(body.platform_id);
  if (!Number.isInteger(id) || id <= 0) return json(req, { error: "Choose a website" }, 400);

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const { data: ticket, error: tErr } = await asUser.rpc("pf_domain_ticket", { pid: id, action_: action,
    domain_: typeof body.domain === "string" ? body.domain.slice(0, 300) : null, project_: typeof body.project === "string" ? body.project.slice(0, 80) : null });
  if (tErr || !ticket) return json(req, { error: tErr?.message || "You cannot change this website" }, 403);

  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { data: row } = await admin.from("integrations").select("account_ref").eq("provider", "cloudflare").maybeSingle();
  const { data: key } = await admin.rpc("integration_secret", { provider_: "cloudflare" });
  const result = await runDomain(fetch as any, ticket, (key as string) || null, row?.account_ref || null);
  const { data, error } = await admin.rpc("pf_domain_record", { pid: id, r: result });
  if (error) return json(req, { error: error.message }, 500);
  return json(req, data);
});
