// chat-ai wiring: the MOZLYT door, the MOZLYT catalogue and Gemini, used by index.ts.
// The service role reads the MOZLYT door key (Vault) and the Gemini key (Vault); nothing reaches a browser.
import { createClient } from "jsr:@supabase/supabase-js@2";

export const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
export const ACTOR = { name: "MOZLYT assistant (AI)", role: "HQ live chat assistant", ref: "chat-ai" };
// Speed: a chat reply should come in seconds. On the free plan the bigger Gemini models allow only a few questions a
// minute (gemini-3.8-flash: 5) and were slow, so chat uses the fast Flash-Lite model first and falls back to the
// model chosen in AI & Integrations. Each try gets 9 seconds, the models skip long "thinking", and the lookups below
// are kept for a few minutes while the function is warm. (26 Dec test: Flash-Lite answered in about 1.3 seconds.)
const CHAT_FIRST = "gemini-3.5-flash-lite";
const GEMINI_FALLBACKS = ["gemini-3.6-flash"];
const TRY_MS = 9_000;

const keep = new Map<string, { at: number; v: unknown }>();
async function kept<T>(name: string, ms: number, get: () => Promise<T>): Promise<T> {
  const k = keep.get(name);
  if (k && Date.now() - k.at < ms) return k.v as T;
  const v = await get(); keep.set(name, { at: Date.now(), v }); return v;
}

export async function door(fn: string, args: Record<string, unknown>, withKey = true) {
  const b: any = await kept("biz", 5 * 60_000, async () => (await admin.from("connected_businesses").select("door_url, door_public_key, enabled").eq("key", "mozlyt").maybeSingle()).data);
  if (!b || !b.enabled || !b.door_public_key) { keep.delete("biz"); throw new Error("MOZLYT is not connected."); }
  let body = args;
  if (withKey) {
    const key = await kept("doorkey", 5 * 60_000, async () => (await admin.rpc("bz_secret", { business_: "mozlyt" })).data);
    if (!key) { keep.delete("doorkey"); throw new Error("MOZLYT is not connected."); }
    body = { p_key: key, ...args };
  }
  const r = await fetch(b.door_url + "/rest/v1/rpc/" + fn, {
    method: "POST", signal: AbortSignal.timeout(15_000),
    headers: { "Content-Type": "application/json", apikey: b.door_public_key, Authorization: "Bearer " + b.door_public_key },
    body: JSON.stringify(body),
  });
  const d = await r.json().catch(() => null);
  if (!r.ok) { if (r.status === 401 || r.status === 403) keep.delete("doorkey"); throw new Error((d && d.message) || "MOZLYT answered " + r.status); }
  return d;
}

let cache: { at: number; data: { products: any[]; rates: any[] } } | null = null;
export async function catalog() {
  if (cache && Date.now() - cache.at < 10 * 60_000) return cache.data;
  const [products, rates] = await Promise.all([door("get_country_catalog", { p_country: "GH" }, false), door("country_delivery_rates", { p_country: "GH" }, false)]);
  cache = { at: Date.now(), data: { products: Array.isArray(products) ? products : [], rates: Array.isArray(rates) ? rates : [] } };
  return cache.data;
}

// Gemini (the owner's free key in AI & Integrations), stateless, with the free fallback models when Google is busy.
export async function ai(system: string, input: string, only?: string[]) {
  const key = await kept("gkey", 5 * 60_000, async () => (await admin.rpc("integration_secret", { provider_: "gemini" })).data);
  if (!key) { keep.delete("gkey"); throw new Error("No Gemini key in AI & Integrations."); }
  const s: any = await kept("gmodel", 5 * 60_000, async () => (await admin.from("ai_settings").select("gemini_model").eq("id", 1).maybeSingle()).data);
  const first = (s && s.gemini_model) || "gemini-3.8-flash";
  const tries = only && only.length ? only : [...new Set([CHAT_FIRST, first, ...GEMINI_FALLBACKS])];
  let last: Error | null = null;
  for (const model of tries) {
    let r: Response, d: any;
    try {
      const send = (cfg: Record<string, unknown>) => fetch("https://generativelanguage.googleapis.com/v1beta/interactions", {
        method: "POST", signal: AbortSignal.timeout(TRY_MS),
        headers: { "x-goog-api-key": String(key), "Api-Revision": "2026-05-20", "content-type": "application/json" },
        body: JSON.stringify({ model, system_instruction: system, input, store: false, generation_config: { max_output_tokens: 800, ...cfg } }),
      });
      r = await send({ thinking_level: "minimal", thinking_summaries: "none" });
      d = await r.json().catch(() => ({}));
      if (r.status === 400 && /thinking/i.test(String(d?.error?.message || ""))) { r = await send({}); d = await r.json().catch(() => ({})); }
    } catch (e) { last = e as Error; continue; }   // too slow: try the next model
    if (r.status === 401 || r.status === 403) keep.delete("gkey");
    if (r.ok && d.status !== "failed") {
      const text = (d.steps || []).filter((st: { type: string }) => st.type === "model_output")
        .flatMap((st: { content?: { type: string; text?: string }[] }) => st.content || [])
        .filter((c: { type: string }) => c.type === "text").map((c: { text?: string }) => c.text || "").join("");
      return { text, model };
    }
    last = new Error(String(d?.error?.message || r.status));
    const busy = [404, 429, 500, 502, 503, 504].includes(r.status) || /UNAVAILABLE|RESOURCE_EXHAUSTED/.test(String(d?.error?.status || ""));
    if (!busy) break;
  }
  throw last || new Error("Gemini did not answer.");
}

