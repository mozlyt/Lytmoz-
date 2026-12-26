// chat-ai: HQ's assistant answers customers in the mozlyt.com live chat (Email & Inbox, Live chats).
// MOZLYT's database posts here when a customer writes (supabase/bridges/mozlyt/chat-ai.sql), with the chat key.
// Deploy with JWT verification OFF: MOZLYT's database has no HQ sign-in, and the chat key is the check.
// The service role reads the settings, the MOZLYT door key (Vault) and the Gemini key (Vault); nothing reaches a browser.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handle } from "./logic.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const ACTOR = { name: "MOZLYT assistant (AI)", role: "HQ live chat assistant", ref: "chat-ai" };
const GEMINI_FALLBACKS = ["gemini-3.6-flash", "gemini-3.5-flash-lite"];

async function door(fn: string, args: Record<string, unknown>, withKey = true) {
  const { data: b } = await admin.from("connected_businesses").select("door_url, door_public_key, enabled").eq("key", "mozlyt").maybeSingle();
  if (!b || !b.enabled || !b.door_public_key) throw new Error("MOZLYT is not connected.");
  let body = args;
  if (withKey) {
    const { data: key } = await admin.rpc("bz_secret", { business_: "mozlyt" });
    if (!key) throw new Error("MOZLYT is not connected.");
    body = { p_key: key, ...args };
  }
  const r = await fetch(b.door_url + "/rest/v1/rpc/" + fn, {
    method: "POST", signal: AbortSignal.timeout(15_000),
    headers: { "Content-Type": "application/json", apikey: b.door_public_key, Authorization: "Bearer " + b.door_public_key },
    body: JSON.stringify(body),
  });
  const d = await r.json().catch(() => null);
  if (!r.ok) throw new Error((d && d.message) || "MOZLYT answered " + r.status);
  return d;
}

let cache: { at: number; data: { products: any[]; rates: any[] } } | null = null;
async function catalog() {
  if (cache && Date.now() - cache.at < 10 * 60_000) return cache.data;
  const [products, rates] = await Promise.all([door("get_country_catalog", { p_country: "GH" }, false), door("country_delivery_rates", { p_country: "GH" }, false)]);
  cache = { at: Date.now(), data: { products: Array.isArray(products) ? products : [], rates: Array.isArray(rates) ? rates : [] } };
  return cache.data;
}

// Gemini (the owner's free key in AI & Integrations), stateless, with the free fallback models when Google is busy.
async function ai(system: string, input: string) {
  const { data: key } = await admin.rpc("integration_secret", { provider_: "gemini" });
  if (!key) throw new Error("No Gemini key in AI & Integrations.");
  const { data: s } = await admin.from("ai_settings").select("gemini_model").eq("id", 1).maybeSingle();
  const first = (s && s.gemini_model) || "gemini-3.8-flash";
  const tries = [first, ...GEMINI_FALLBACKS.filter((m) => m !== first)];
  let last: Error | null = null;
  for (const model of tries) {
    const r = await fetch("https://generativelanguage.googleapis.com/v1beta/interactions", {
      method: "POST", signal: AbortSignal.timeout(30_000),
      headers: { "x-goog-api-key": String(key), "Api-Revision": "2026-05-20", "content-type": "application/json" },
      body: JSON.stringify({ model, system_instruction: system, input, store: false, generation_config: { max_output_tokens: 4000 } }),
    });
    const d = await r.json().catch(() => ({}));
    if (r.ok && d.status !== "failed") {
      const text = (d.steps || []).filter((st: { type: string }) => st.type === "model_output")
        .flatMap((st: { content?: { type: string; text?: string }[] }) => st.content || [])
        .filter((c: { type: string }) => c.type === "text").map((c: { text?: string }) => c.text || "").join("");
      return { text, model };
    }
    last = new Error(String(d?.error?.message || r.status));
    const busy = [429, 500, 502, 503, 504].includes(r.status) || /UNAVAILABLE|RESOURCE_EXHAUSTED/.test(String(d?.error?.status || ""));
    if (!busy) break;
  }
  throw last || new Error("Gemini did not answer.");
}

Deno.serve((req) => handle(req, {
  hookOk: async (key) => { const { data, error } = await admin.rpc("chat_ai_hook_ok", { key_: key }); if (error) throw error; return data === true; },
  begin: async (customer, msgId) => { const { data, error } = await admin.rpc("chat_ai_begin", { customer_: customer, msg_id_: msgId }); if (error) throw error; return data; },
  peek: async (customer) => { const d = await door("lytmoz_support_peek", { p_user: customer }); return { name: (d && d.name) || "", messages: (d && d.messages) || [] }; },
  catalog,
  ai,
  reply: async (customer, after, body) => { const d = await door("lytmoz_support_ai_reply", { p_actor: ACTOR, p_user: customer, p_after: after, p_body: body }); return { sent: !!(d && d.sent) }; },
  done: async (customer, name, asked, answer, handed, reason, model) => {
    const { error } = await admin.rpc("chat_ai_done", { customer_: customer, name_: name, asked_: asked, answer_: answer, handed_: handed, reason_: reason, model_: model });
    if (error) throw error;
  },
}));
