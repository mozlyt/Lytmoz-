// site-publish: puts a Website Builder website on its own Cloudflare Pages project (or the "not available" page while it is
// paused or unpublished). pf_deploy_ticket runs as the person, so only people who may manage the website can publish it;
// the Cloudflare token is read from Supabase Vault through integration_secret(), which only the service role may call,
// and never leaves the server. The result is saved by pf_deploy_record with the service role.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { deploy, siteFiles, offlineFiles } from "./publish.ts";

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
  if (body?.action !== "sync") return json(req, { error: "Unknown action" }, 400);
  const id = Number(body.platform_id);
  if (!Number.isInteger(id) || id <= 0) return json(req, { error: "Choose a website" }, 400);

  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { data: row } = await admin.from("integrations").select("account_ref").eq("provider", "cloudflare").maybeSingle();
  const { data: key } = await admin.rpc("integration_secret", { provider_: "cloudflare" });
  const account = String(row?.account_ref || "").trim().toLowerCase();
  if (!key || !account) return json(req, { error: "Connect Cloudflare first: the owner adds the token and Account ID in Settings, AI & Integrations." }, 400);

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const { data: t, error: tErr } = await asUser.rpc("pf_deploy_ticket", { pid: id, project_: typeof body.project === "string" ? body.project.slice(0, 80) : null });
  if (tErr || !t) return json(req, { error: tErr?.message || "You cannot publish this website" }, 403);

  const files = t.kind === "site" ? siteFiles(String(t.html || ""), String(t.slug || "")) : offlineFiles(String(t.name || ""));
  const r = await deploy(fetch as any, key as string, account, String(t.project), files);
  const { data: saved, error: sErr } = await admin.rpc("pf_deploy_record", { deploy_id_: t.deploy_id, ok_: r.ok, host_: r.host || null, deployment_: r.deployment || null, error_: r.error || null });
  if (sErr) return json(req, { error: sErr.message }, 500);
  return r.ok ? json(req, { ok: true, kind: t.kind, url: r.url, host: saved?.host || r.host }) : json(req, { error: r.error }, 502);
});
