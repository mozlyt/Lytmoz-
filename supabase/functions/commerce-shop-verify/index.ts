import { createClient } from "jsr:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];

function cors(req: Request) {
  const origin = req.headers.get("origin") || "";
  return {
    "Access-Control-Allow-Origin": ORIGINS.includes(origin) ? origin : ORIGINS[0],
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}
function json(req: Request, body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  const authorization = req.headers.get("Authorization") || "";
  if (!authorization.startsWith("Bearer ")) return json(req, { error: "Sign in first" }, 401);

  let body: any;
  try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const shopId = Number(body && body.shop_id);
  if (!Number.isSafeInteger(shopId) || shopId <= 0) return json(req, { error: "Choose a registered shop." }, 400);

  const asUser = createClient(URL_, ANON, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false },
  });
  const { data: challenge, error: challengeError } = await asUser.rpc("ec_shop_verification_info", { shop_id: shopId });
  if (challengeError || !challenge) return json(req, { error: challengeError?.message || "Not allowed" }, 403);
  if (challenge.status === "verified") return json(req, { ok: true, status: "verified", verified_at: challenge.verified_at });
  const domain = String(challenge.domain || "").toLowerCase();
  if (!/^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/.test(domain)) {
    return json(req, { error: "The registered domain is invalid." }, 400);
  }

  const resolver = new URL("https://cloudflare-dns.com/dns-query");
  resolver.searchParams.set("name", String(challenge.dns_name));
  resolver.searchParams.set("type", "TXT");
  let dns: any;
  try {
    const response = await fetch(resolver, { headers: { accept: "application/dns-json" }, signal: AbortSignal.timeout(8000) });
    if (!response.ok) return json(req, { error: "The DNS resolver could not be reached. Try again shortly." }, 502);
    dns = await response.json();
  } catch {
    return json(req, { error: "Could not check DNS right now. Try again shortly." }, 502);
  }
  const expected = String(challenge.dns_value || "");
  const answers = Array.isArray(dns?.Answer) ? dns.Answer : [];
  const found = answers.some((answer: any) => Number(answer.type) === 16 &&
    String(answer.data || "").replace(/^"|"$/g, "").replace(/"\s+"/g, "") === expected);
  if (!found) return json(req, { ok: false, verified: false, dns_name: challenge.dns_name, dns_value: expected,
    error: "The TXT record was not found yet. Add the exact record, wait for DNS to update, then check again." }, 200);

  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { data, error } = await admin.rpc("ec_shop_mark_verified", {
    shop_id: shopId,
    token: expected.replace("lytmoz-shop-verification=", ""),
  });
  if (error) return json(req, { error: "DNS proof was found, but the shop status could not be updated: " + error.message }, 500);
  return json(req, { ok: true, verified: true, shop: data });
});
