// design-ai: the AI helpers of Design Studio (part of App 47).
//   copy  — writes three headlines, captions or hashtag sets with the connected text AI (Gemini first: it has a free
//           tier), and never invents prices, facts or health claims.
//   image — makes one background picture with Cloudflare Workers AI (FLUX-1 schnell), inside Cloudflare's free daily
//           allowance and the owner's daily cap, and saves it in the private hq-design bucket.
//   script, blog, campaign — Creative House: a drama or whiteboard script, a blog article draft, a plan of posts.
//   test  — the owner checks the Cloudflare Workers AI token.
// Keys never leave the server: they are read from Supabase Vault through integration_secret(), which only the service
// role may call. Google's paid image models are not used here.
import { createClient } from "jsr:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
export const FLUX = "@cf/black-forest-labs/flux-1-schnell";
export const HARD_IMAGE_CAP = 160; // Cloudflare's free 10,000 neurons a day cover about 170 square FLUX-1 schnell pictures

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return {
    "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0],
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}
function json(req: Request, body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "content-type": "application/json" } });
}

const GOALS: Record<string, string> = {
  headline: "three short headlines (at most 8 words each) to print on the picture",
  caption: "three social media captions (2 to 4 short sentences each, ending with a clear call to action)",
  hashtags: "three sets of 6 to 10 relevant hashtags (each set on one line, separated by spaces)",
};

export function copySystem(goal: string, platform: string, tone: string, language: string) {
  return `You write marketing words for Lytmoz, a web, app and business-systems agency in Accra, Ghana, and for the businesses it serves (MOZLYT wellness and fitness, and client businesses).
Write ${GOALS[goal] || GOALS.headline} for a ${platform || "social media"} post. Tone: ${tone || "friendly and confident"}. Language: ${language || "English"}.
Rules:
- Use only facts given by the team member. Never invent prices, discounts, dates, phone numbers, addresses, awards, numbers, reviews or testimonials. If a fact would help but is missing, write [confirm: what] instead.
- No health or medical claims: never say a product or service cures, treats, heals, prevents or guarantees anything, and never promise results.
- Plain, warm words that people in Ghana use. No emoji unless the tone asks for them.
- Answer with JSON only, exactly: {"options":["…","…","…"]}`;
}

export function parseOptions(text: string): string[] {
  const m = text.match(/\{[\s\S]*\}/);
  if (m) {
    try {
      const d = JSON.parse(m[0]);
      if (Array.isArray(d.options)) return d.options.map((x: unknown) => String(x).trim()).filter(Boolean).slice(0, 3).map((s: string) => s.slice(0, 1200));
    } catch { /* fall through */ }
  }
  return text.split(/\n+/).map((s) => s.replace(/^\s*(?:[-*•]|\d+[.)])\s*/, "").trim()).filter(Boolean).slice(0, 3).map((s) => s.slice(0, 1200));
}

// Creative House writing tasks: each answers with one JSON object, checked again below.
export function creativeSystem(task: string, opts: { tone?: string; language?: string; length?: string; keyword?: string; scenes?: number; days?: number; platforms?: string; style?: string }) {
  const base = `You write for Lytmoz, a web, app and business-systems agency in Accra, Ghana, and for the businesses it serves (MOZLYT wellness and fitness, real estate clients and other client businesses).
Tone: ${opts.tone || "friendly and confident"}. Language: ${opts.language || "English"}.
Rules:
- Use only facts given by the team member. Never invent prices, discounts, dates, phone numbers, addresses, awards, numbers, statistics, reviews or testimonials. If a fact would help but is missing, write [confirm: what] instead.
- No health or medical claims: never say a product or service cures, treats, heals, prevents or guarantees anything, and never promise results.
- Plain, warm words that people in Ghana use. No emoji unless the tone asks for them.
- Answer with one JSON object only, no other text.`;
  if (task === "script") {
    const n = Math.min(Math.max(opts.scenes || 5, 2), 12);
    if (opts.style === "whiteboard") {
      return base + `
Write a whiteboard explainer in ${n} scenes. Each scene has a short heading that is drawn on the board (at most 7 words), one to three simple drawings chosen from this list: house, phone, shop, person, people, money, clock, check, cross, arrow, star, chart, globe, heart, idea, chat, laptop, calendar, location, gift, and the narration that is spoken (one or two sentences).
JSON: {"title":"…","scenes":[{"heading":"…","icons":["…"],"narration":"…"}]}`;
    }
    return base + `
Write a short story-driven drama video in ${n} scenes for social media (about 6 to 9 seconds per scene). Entertaining first, helpful second, the product or service only near the end. Use two or three fictional characters and keep each character's look the same in every scene.
JSON: {"title":"…","characters":[{"name":"…","look":"…"}],"scenes":[{"place":"…","picture":"a description for a background picture, no text in it","line":"the words shown on screen (at most 12 words)","narration":"what the voice says"}]}`;
  }
  if (task === "blog") {
    return base + `
Write a blog article of about ${opts.length || "800"} words${opts.keyword ? ` that people searching for "${opts.keyword}" will find useful` : ""}. Use short paragraphs and ## headings. Markdown only in body.
JSON: {"title":"…","excerpt":"a summary under 280 characters","body":"…","tags":["…"]}`;
  }
  const d = Math.min(Math.max(opts.days || 7, 1), 14);
  return base + `
Plan ${d} days of social media posts${opts.platforms ? ` for ${opts.platforms}` : ""}. Vary the kinds: tips, behind the scenes, questions, offers (only offers the team gave), stories and proof (only proof the team gave).
JSON: {"title":"…","posts":[{"day":1,"platform":"…","format":"image|video|carousel|story|text","headline":"at most 8 words","caption":"2 to 4 sentences with a call to action","hashtags":"6 to 10 hashtags","picture":"what the picture or video shows"}]}`;
}

export function parseJSON(text: string): any {
  const m = String(text || "").match(/\{[\s\S]*\}/);
  if (!m) return null;
  try { return JSON.parse(m[0]); } catch { return null; }
}

const clip = (v: unknown, n: number) => String(v ?? "").trim().slice(0, n);
export function cleanCreative(task: string, d: any) {
  if (!d || typeof d !== "object") return null;
  if (task === "script") {
    const scenes = (Array.isArray(d.scenes) ? d.scenes : []).slice(0, 12).map((s: any) => ({
      heading: clip(s.heading, 80), icons: (Array.isArray(s.icons) ? s.icons : []).slice(0, 3).map((i: unknown) => clip(i, 20).toLowerCase()),
      place: clip(s.place, 120), picture: clip(s.picture, 500), line: clip(s.line, 140), narration: clip(s.narration, 600),
    }));
    if (!scenes.length) return null;
    const characters = (Array.isArray(d.characters) ? d.characters : []).slice(0, 4).map((c: any) => ({ name: clip(c.name, 40), look: clip(c.look, 300) }));
    return { title: clip(d.title, 120), characters, scenes };
  }
  if (task === "blog") {
    const body = clip(d.body, 40000);
    if (!body) return null;
    return { title: clip(d.title, 160), excerpt: clip(d.excerpt, 300), body, tags: (Array.isArray(d.tags) ? d.tags : []).slice(0, 8).map((t: unknown) => clip(t, 40)) };
  }
  const posts = (Array.isArray(d.posts) ? d.posts : []).slice(0, 14).map((p: any, i: number) => ({
    day: Number(p.day) || i + 1, platform: clip(p.platform, 40), format: ["image", "video", "carousel", "story", "text"].includes(p.format) ? p.format : "image",
    headline: clip(p.headline, 100), caption: clip(p.caption, 2000), hashtags: clip(p.hashtags, 300), picture: clip(p.picture, 400),
  }));
  if (!posts.length) return null;
  return { title: clip(d.title, 120), posts };
}

async function textAI(provider: string, model: string, key: string, system: string, user: string) {
  const signal = AbortSignal.timeout(60_000);
  if (provider === "gemini") {
    const r = await fetch("https://generativelanguage.googleapis.com/v1beta/interactions", {
      method: "POST", signal,
      headers: { "x-goog-api-key": key, "Api-Revision": "2026-05-20", "content-type": "application/json" },
      body: JSON.stringify({ model, system_instruction: system, input: user, store: false, generation_config: { max_output_tokens: 8000 } }),
    });
    const d = await r.json().catch(() => ({}));
    if (!r.ok || d.status === "failed") throw new Error("Gemini: " + (d?.error?.message || r.status));
    const text = (d.steps || []).filter((st: { type: string }) => st.type === "model_output")
      .flatMap((st: { content?: { type: string; text?: string }[] }) => st.content || [])
      .filter((c: { type: string }) => c.type === "text").map((c: { text?: string }) => c.text || "").join("");
    const u = d.usage || {};
    return { text, inT: u.total_input_tokens || 0, outT: (u.total_output_tokens || 0) + (u.total_thought_tokens || 0) };
  }
  if (provider === "anthropic") {
    const r = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST", signal,
      headers: { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model, max_tokens: 6000, system, messages: [{ role: "user", content: user }] }),
    });
    const d = await r.json();
    if (!r.ok) throw new Error("Claude: " + (d?.error?.message || r.status));
    const text = (d.content || []).filter((c: { type: string }) => c.type === "text").map((c: { text: string }) => c.text).join("");
    return { text, inT: d.usage?.input_tokens || 0, outT: d.usage?.output_tokens || 0 };
  }
  const r = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST", signal,
    headers: { Authorization: "Bearer " + key, "content-type": "application/json" },
    body: JSON.stringify({ model, max_completion_tokens: 6000, messages: [{ role: "system", content: system }, { role: "user", content: user }] }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error("OpenAI: " + (d?.error?.message || r.status));
  return { text: d.choices?.[0]?.message?.content || "", inT: d.usage?.prompt_tokens || 0, outT: d.usage?.completion_tokens || 0 };
}

function b64ToBytes(b64: string) {
  const bin = atob(b64); const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return json(req, { error: "Please sign in again" }, 401);
  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } } });
  const admin = createClient(URL_, SERVICE);
  const { data: u } = await asUser.auth.getUser();
  if (!u?.user) return json(req, { error: "Please sign in again" }, 401);
  const { data: canUse, error: e1 } = await asUser.rpc("ds_can", { k: "use" });
  if (e1) return json(req, { error: "Could not check your access" }, 403);

  let body: any;
  try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const action = String(body?.action || "");

  // ---- owner: check the Cloudflare Workers AI token ----
  if (action === "test") {
    const { data: owner } = await asUser.rpc("is_admin");
    if (!owner) return json(req, { error: "Only the owner can test connections" }, 403);
    const { data: row } = await admin.from("integrations").select("account_ref").eq("provider", "cloudflare_ai").maybeSingle();
    const { data: key } = await admin.rpc("integration_secret", { provider_: "cloudflare_ai" });
    if (!row || !key || !row.account_ref) return json(req, { error: "Save the token and the Account ID first" }, 400);
    let status = "ok", note = "";
    try {
      const r = await fetch("https://api.cloudflare.com/client/v4/accounts/" + encodeURIComponent(row.account_ref) + "/ai/models/search?per_page=1", {
        signal: AbortSignal.timeout(20_000), headers: { Authorization: "Bearer " + key },
      });
      const d = await r.json().catch(() => ({}));
      if (!r.ok || d.success === false) throw new Error((d?.errors?.[0]?.message) || ("Cloudflare answered " + r.status));
      note = "Token works for Workers AI.";
    } catch (e) { status = "failed"; note = String((e as Error).message || e).slice(0, 300); }
    await admin.from("integrations").update({ status, status_note: note, checked_at: new Date().toISOString() }).eq("provider", "cloudflare_ai");
    return json(req, { status, note });
  }

  if (!canUse) return json(req, { error: "Design Studio is not open to you. Ask the owner." }, 403);

  // ---- words for a design ----
  if (action === "copy" || action === "script" || action === "blog" || action === "campaign") {
    const goal = String(body.goal || "headline");
    if (action === "copy" && !GOALS[goal]) return json(req, { error: "Choose headline, caption or hashtags" }, 400);
    const about = String(body.about || "").trim();
    if (about.length < 5) return json(req, { error: "Say what it is about" }, 400);
    if (about.length > 4000) return json(req, { error: "Keep it under 4,000 characters" }, 400);
    const minute = new Date(Date.now() - 60_000).toISOString();
    const { count: recent } = await admin.from("ai_usage").select("id", { count: "exact", head: true }).eq("created_by", u.user.id).eq("kind", "design_text").gte("created_at", minute);
    if ((recent || 0) >= 10) return json(req, { error: "Too many requests in a minute. Wait a moment." }, 429);
    const { data: s } = await admin.from("ai_settings").select("*").eq("id", 1).single();
    const { data: ints } = await admin.from("integrations").select("provider").in("provider", ["gemini", "anthropic", "openai"]).not("secret_id", "is", null);
    const ready = (ints || []).map((x: { provider: string }) => x.provider);
    // Gemini first, because it has a free tier; otherwise the default AI, otherwise any connected one.
    const prov = ready.includes("gemini") ? "gemini" : ready.includes(s?.default_provider) ? s.default_provider : ready[0];
    if (!prov) return json(req, { error: "No AI is connected yet. The owner adds a free Gemini key in AI & Integrations." }, 400);
    if (s?.monthly_limit_cents != null) {
      const since = new Date(); since.setUTCDate(1); since.setUTCHours(0, 0, 0, 0);
      const { data: rows } = await admin.from("ai_usage").select("cost_cents").gte("created_at", since.toISOString());
      const spent = (rows || []).reduce((a: number, r: any) => a + Number(r.cost_cents || 0), 0);
      if (spent >= s.monthly_limit_cents) return json(req, { error: "This month's AI limit is reached. The owner can raise it in AI & Integrations." }, 402);
    }
    const { data: key } = await admin.rpc("integration_secret", { provider_: prov });
    if (!key) return json(req, { error: "The AI key is missing. Ask the owner to reconnect it." }, 400);
    const model = prov === "gemini" ? (s?.gemini_model || "gemini-3.8-flash") : prov === "anthropic" ? s.anthropic_model : s.openai_model;
    const tone = String(body.tone || "").slice(0, 60), language = String(body.language || "").slice(0, 40);
    const sys = action === "copy" ? copySystem(goal, String(body.platform || "").slice(0, 40), tone, language)
      : creativeSystem(action, { tone, language, length: String(body.length || "").slice(0, 10), keyword: String(body.keyword || "").slice(0, 80),
          scenes: Number(body.scenes) || 0, days: Number(body.days) || 0, platforms: String(body.platforms || "").slice(0, 120), style: String(body.style || "").slice(0, 20) });
    try {
      const out = await textAI(prov, model, key as string, sys, about);
      const pin = prov === "gemini" ? s?.gemini_in_cents : prov === "anthropic" ? s?.anthropic_in_cents : s?.openai_in_cents;
      const pout = prov === "gemini" ? s?.gemini_out_cents : prov === "anthropic" ? s?.anthropic_out_cents : s?.openai_out_cents;
      const cost = pin == null || pout == null ? null : Math.round(((out.inT * Number(pin) + out.outT * Number(pout)) / 1_000_000) * 10000) / 10000;
      await admin.from("ai_usage").insert({ provider: prov, model, input_tokens: out.inT, output_tokens: out.outT, cost_cents: cost, created_by: u.user.id, kind: "design_text" });
      if (action !== "copy") {
        const result = cleanCreative(action, parseJSON(out.text));
        if (!result) return json(req, { error: "The AI gave no usable answer. Try again." }, 502);
        return json(req, { result, provider: prov });
      }
      const options = parseOptions(out.text);
      if (!options.length) return json(req, { error: "The AI gave no usable answer. Try again." }, 502);
      return json(req, { options, provider: prov });
    } catch (e) {
      return json(req, { error: String((e as Error).message || e).slice(0, 300) }, 502);
    }
  }

  // ---- a background picture ----
  if (action === "image") {
    const prompt = String(body.prompt || "").trim();
    if (prompt.length < 3) return json(req, { error: "Describe the picture" }, 400);
    if (prompt.length > 600) return json(req, { error: "Keep the description under 600 characters" }, 400);
    const { data: set } = await admin.from("design_settings").select("image_daily_cap").eq("id", 1).single();
    const cap = Math.min(Number(set?.image_daily_cap ?? 0), HARD_IMAGE_CAP);
    const day = new Date(); day.setUTCHours(0, 0, 0, 0);
    const { count: today } = await admin.from("ai_usage").select("id", { count: "exact", head: true }).eq("kind", "design_image").gte("created_at", day.toISOString());
    if ((today || 0) >= cap) return json(req, { error: cap === 0 ? "AI backgrounds are switched off. The owner can switch them on in Design Studio settings." : "Today's free AI backgrounds are used up. More tomorrow (the count starts again at midnight GMT)." }, 429);
    const hour = new Date(Date.now() - 3600_000).toISOString();
    const { count: mine } = await admin.from("ai_usage").select("id", { count: "exact", head: true }).eq("kind", "design_image").eq("created_by", u.user.id).gte("created_at", hour);
    if ((mine || 0) >= 20) return json(req, { error: "You made 20 backgrounds in the last hour. Wait a little." }, 429);
    const { data: row } = await admin.from("integrations").select("account_ref").eq("provider", "cloudflare_ai").maybeSingle();
    const { data: key } = await admin.rpc("integration_secret", { provider_: "cloudflare_ai" });
    if (!row?.account_ref || !key) return json(req, { error: "AI backgrounds are not connected yet. The owner connects Cloudflare Workers AI in Design Studio settings." }, 400);
    let b64 = "";
    try {
      const r = await fetch("https://api.cloudflare.com/client/v4/accounts/" + encodeURIComponent(row.account_ref) + "/ai/run/" + FLUX, {
        method: "POST", signal: AbortSignal.timeout(60_000),
        headers: { Authorization: "Bearer " + key, "content-type": "application/json" },
        body: JSON.stringify({ prompt, steps: 4 }),
      });
      const d = await r.json().catch(() => ({}));
      if (!r.ok || d.success === false) throw new Error((d?.errors?.[0]?.message) || ("Cloudflare answered " + r.status));
      b64 = d?.result?.image || "";
      if (!b64) throw new Error("Cloudflare sent no picture");
    } catch (e) {
      return json(req, { error: "The picture could not be made: " + String((e as Error).message || e).slice(0, 200) }, 502);
    }
    const bytes = b64ToBytes(b64);
    const path = "m/" + crypto.randomUUID() + ".jpg";
    const up = await admin.storage.from("hq-design").upload(path, bytes, { contentType: "image/jpeg", upsert: false });
    if (up.error) return json(req, { error: "The picture could not be saved: " + up.error.message }, 500);
    await admin.from("design_media").insert({ path, kind: "ai", mime: "image/jpeg", bytes: bytes.length, status: "active", uploaded_by: u.user.id, note: prompt.slice(0, 600) });
    await admin.from("ai_usage").insert({ provider: "cloudflare_ai", model: FLUX, input_tokens: 0, output_tokens: 0, cost_cents: null, created_by: u.user.id, kind: "design_image" });
    return json(req, { path, left: Math.max(0, cap - (today || 0) - 1), cap });
  }

  return json(req, { error: "Unknown action" }, 400);
});
