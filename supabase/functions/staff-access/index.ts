// staff-access: the owner's controls for staff who sign in with a work address (kofi@lytmoz.com).
//   signin_link: makes a one-time sign-in link for someone who forgot their password. No email is sent (mail to a work
//                address can only be read after signing in); HQ shows the link to the owner to pass on by WhatsApp.
//   end:         someone left. Their sign-in stops at once (account blocked, staff access off), their address is freed
//                for the next person, and its mail stays in HQ, where new mail now reaches the owner.
// The owner is checked by staff_access_target(), which runs as them and asks for their authenticator code step.
import { createClient } from "jsr:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
const BACK_TO = "https://lytmoz.com/admin.html";

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return { "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0], "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS", "Vary": "Origin" };
}
function json(req: Request, body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } });
}
function hex(n: number) { return Array.from(crypto.getRandomValues(new Uint8Array(n)), (b) => b.toString(16).padStart(2, "0")).join(""); }

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return json(req, { error: "Sign in first" }, 401);
  let body: any; try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const action = String(body?.action || ""), person = String(body?.person || "");
  if (!["signin_link", "end"].includes(action)) return json(req, { error: "Unknown action" }, 400);
  if (!/^[0-9a-f-]{36}$/i.test(person)) return json(req, { error: "Choose a person" }, 400);

  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
  const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
  const { data: t, error: tErr } = await asUser.rpc("staff_access_target", { person });
  if (tErr || !t) return json(req, { error: tErr?.message || "Only the owner can do this" }, 403);
  const { data: me } = await asUser.auth.getUser();

  if (action === "signin_link") {
    if (t.status !== "active") return json(req, { error: t.name + "'s access is paused, so a sign-in link would not work." }, 400);
    const { data, error } = await admin.auth.admin.generateLink({ type: "recovery", email: t.email, options: { redirectTo: BACK_TO } });
    const link = data?.properties?.action_link;
    if (error || !link) return json(req, { error: "Could not make the link. Try again." }, 502);
    return json(req, { ok: true, link, name: t.name, email: t.email, phone: t.phone || null });
  }

  // end: block the account and free the address first, then record it in HQ; undo the first step if the second fails.
  const freed = "left." + hex(6) + "@ended.lytmoz.com";
  const { error: uErr } = await admin.auth.admin.updateUserById(person, { email: freed, email_confirm: true, ban_duration: "876000h" });
  if (uErr) return json(req, { error: "Could not stop the sign-in. Nothing was changed." }, 502);
  const { data: done, error: dErr } = await admin.rpc("staff_address_end", { person, by_: me?.user?.id || null, freed_email: freed });
  if (dErr) {
    await admin.auth.admin.updateUserById(person, { email: t.email, email_confirm: true, ban_duration: "none" });
    return json(req, { error: "Could not end the address. Nothing was changed." }, 500);
  }
  return json(req, { ok: true, address: done?.address || t.email, name: t.name });
});
