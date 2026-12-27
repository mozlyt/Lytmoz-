// ai-build: turns a client brief into a single-file HTML prototype with Claude (Anthropic), OpenAI or
// Google Gemini, and tests the six connections (Anthropic, OpenAI, Gemini, GitHub, Supabase, Cloudflare).
// Keys never leave the server: they are read from Supabase Vault through integration_secret(),
// which only the service role may call.
import { createClient } from "jsr:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return {
    "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0],
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

const SYSTEM = `You are the prototype designer at Lytmoz, a web agency in Ghana. From a client's brief you produce ONE complete, self-contained HTML file: a polished first draft of their website that Lytmoz builders will check and then build properly.

Rules:
- Output the HTML document first, starting with <!DOCTYPE html> and ending with </html>. Inline all CSS and JavaScript. No external scripts. Google Fonts links are allowed.
- Mobile first and responsive; most visitors use Android phones. Fast, accessible (alt text, labels, contrast), semantic HTML.
- Use only facts from the brief. Never invent testimonials, reviews, client names, staff names, awards, statistics, prices, addresses, phone numbers or email addresses.
- Wherever a fact is missing, write a visible placeholder like [confirm: opening hours] so builders can find it.
- For images use simple CSS shapes, gradients or inline SVG, or placeholders marked [image: what it should show]. Do not hotlink photos.
- Put a small fixed label "Draft prototype · Lytmoz" in a corner.
- Forms must not submit anywhere: use action="#" and onsubmit="return false".
- After </html>, write a line "NOTES:" followed by a short bullet list of everything the builders must confirm with the client.`;

type Settings = {
  default_provider: string; anthropic_model: string; openai_model: string; gemini_model: string;
  anthropic_in_cents: number | null; anthropic_out_cents: number | null;
  openai_in_cents: number | null; openai_out_cents: number | null;
  gemini_in_cents: number | null; gemini_out_cents: number | null;
  monthly_limit_cents: number | null; max_output_tokens: number;
};

const AI_PROVIDERS = ["anthropic", "openai", "gemini"];
const AI_LABEL: Record<string, string> = { anthropic: "Claude", openai: "OpenAI", gemini: "Gemini" };
function modelFor(s: Settings, provider: string): string {
  return provider === "anthropic" ? s.anthropic_model : provider === "gemini" ? (s.gemini_model || "gemini-3.8-flash") : s.openai_model;
}

function json(req: Request, body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } });
}

function costCents(s: Settings, provider: string, inT: number, outT: number): number | null {
  const pin = provider === "anthropic" ? s.anthropic_in_cents : provider === "gemini" ? s.gemini_in_cents : s.openai_in_cents;
  const pout = provider === "anthropic" ? s.anthropic_out_cents : provider === "gemini" ? s.gemini_out_cents : s.openai_out_cents;
  if (pin == null || pout == null) return null;
  return Math.round(((inT * Number(pin) + outT * Number(pout)) / 1_000_000) * 10000) / 10000;
}

function splitOutput(text: string) {
  let t = text.replace(/^```(?:html)?\s*/i, "");
  const start = t.search(/<!DOCTYPE html|<html/i);
  const end = t.toLowerCase().lastIndexOf("</html>");
  if (start < 0 || end < 0) return { html: null, notes: null };
  const html = t.slice(start, end + 7);
  const rest = t.slice(end + 7).replace(/^\s*```/, "");
  const m = rest.match(/NOTES:\s*([\s\S]*)/i);
  return { html, notes: m ? m[1].trim().slice(0, 4000) : null };
}

// Free Gemini models tried, in order, when the chosen one is busy (Google AI Studio pricing page, Dec 25 2026).
const GEMINI_FALLBACKS = ["gemini-3.6-flash", "gemini-3.5-flash-lite"];
type GeminiError = Error & { busy?: boolean };
async function geminiOnce(model: string, key: string, system: string, msgs: Msg[], maxOut: number, signal: AbortSignal) {
  // Google's Interactions API, stateless (store: false) so Google keeps no conversation history.
  // Earlier chat turns are sent as plain text, because Gemini needs its own signed steps to replay them.
  const input = msgs.length === 1 ? msgs[0].content
    : "Conversation so far:\n\n" + msgs.map((m) => (m.role === "user" ? "Team member: " : "You: ") + m.content).join("\n\n") +
      "\n\nReply to the team member's last message.";
  const r = await fetch("https://generativelanguage.googleapis.com/v1beta/interactions", {
    method: "POST", signal,
    headers: { "x-goog-api-key": key, "Api-Revision": "2026-05-20", "content-type": "application/json" },
    // Thinking tokens count toward the output limit on Gemini, so a short chat answer gets more room.
    body: JSON.stringify({ model, system_instruction: system, input, store: false, generation_config: { max_output_tokens: Math.max(maxOut, 8000) } }),
  });
  const d = await r.json().catch(() => ({}));
  const fail = (msg: string) => {
    const e = new Error("Gemini: " + msg) as GeminiError;
    e.busy = [429, 500, 502, 503, 504].includes(r.status) || /UNAVAILABLE|RESOURCE_EXHAUSTED/.test(String(d?.error?.status || "")) ||
      /high demand|overloaded|try again later|temporarily unavailable/i.test(msg);
    return e;
  };
  if (!r.ok) throw fail(String(d?.error?.message || r.status));
  if (d.status === "failed") throw fail(String(d?.error?.message || "the answer failed"));
  const text = (d.steps || []).filter((st: { type: string }) => st.type === "model_output")
    .flatMap((st: { content?: { type: string; text?: string }[] }) => st.content || [])
    .filter((c: { type: string }) => c.type === "text").map((c: { text?: string }) => c.text || "").join("");
  const u = d.usage || {};
  return { text, inT: u.total_input_tokens || 0, outT: (u.total_output_tokens || 0) + (u.total_thought_tokens || 0), cut: d.status === "incomplete" || d.status === "requires_continuation" };
}

type Msg = { role: "user" | "assistant"; content: string };
async function callAI(provider: string, model: string, key: string, system: string, user: string | Msg[], maxOut: number, timeoutMs = 140_000) {
  const signal = AbortSignal.timeout(timeoutMs);
  const msgs: Msg[] = Array.isArray(user) ? user : [{ role: "user", content: user }];
  if (provider === "anthropic") {
    const r = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST", signal,
      headers: { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model, max_tokens: maxOut, system, messages: msgs }),
    });
    const d = await r.json();
    if (!r.ok) throw new Error("Claude: " + (d?.error?.message || r.status));
    const text = (d.content || []).filter((c: { type: string }) => c.type === "text").map((c: { text: string }) => c.text).join("");
    return { text, inT: d.usage?.input_tokens || 0, outT: d.usage?.output_tokens || 0, cut: d.stop_reason === "max_tokens", model };
  }
  if (provider === "gemini") {
    // When Google says a model is busy ("high demand", 429/503) or it doesn't answer in time, try again, then try
    // the other free Gemini models in turn. Each try gets its own share of the time, so one slow model can't use
    // it all up. Paid AIs are never used as a fallback.
    const deadline = Date.now() + timeoutMs;
    const share = Math.round(timeoutMs * 0.35);
    const tries = [model, model, ...GEMINI_FALLBACKS.filter((m) => m !== model)];
    for (let i = 0; i < tries.length; i++) {
      if (i === 1) await new Promise((res) => setTimeout(res, 2000));
      const left = deadline - Date.now();
      if (left < 3000) break;
      const own = AbortSignal.timeout(Math.min(share, left - 1000));
      try {
        return { ...(await geminiOnce(tries[i], key, system, msgs, maxOut, AbortSignal.any([signal, own]))), model: tries[i] };
      } catch (e) {
        const err = e as GeminiError;
        if (signal.aborted) throw e;                    // the whole request ran out of time
        if (own.aborted) { if (i === 0) i++; continue; } // this model is too slow right now: skip its retry, try the next one
        // A real problem with the chosen model (a bad key, a bad request) is shown as it is.
        // A fallback model that is busy or missing is skipped.
        if (i < 2 && !err.busy) throw e;
      }
    }
    throw new Error("Gemini is very busy right now and no free Gemini model could answer. Try again in a minute.");
  }
  const r = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST", signal,
    headers: { Authorization: "Bearer " + key, "content-type": "application/json" },
    body: JSON.stringify({ model, max_completion_tokens: maxOut, messages: [{ role: "system", content: system }, ...msgs] }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error("OpenAI: " + (d?.error?.message || r.status));
  const ch = d.choices?.[0];
  return { text: ch?.message?.content || "", inT: d.usage?.prompt_tokens || 0, outT: d.usage?.completion_tokens || 0, cut: ch?.finish_reason === "length", model };
}

async function testProvider(provider: string, key: string, ref: string | null): Promise<string> {
  const signal = AbortSignal.timeout(20_000);
  const ok = async (r: Response, label: (d: any) => string) => {
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(d?.error?.message || d?.message || d?.errors?.[0]?.message || "status " + r.status);
    return label(d);
  };
  if (provider === "anthropic") return ok(await fetch("https://api.anthropic.com/v1/models?limit=5", { signal, headers: { "x-api-key": key, "anthropic-version": "2023-06-01" } }), () => "Key works.");
  if (provider === "openai") return ok(await fetch("https://api.openai.com/v1/models", { signal, headers: { Authorization: "Bearer " + key } }), () => "Key works.");
  if (provider === "gemini") return ok(await fetch("https://generativelanguage.googleapis.com/v1beta/models?pageSize=5", { signal, headers: { "x-goog-api-key": key } }), () => "Key works.");
  if (provider === "github") return ok(await fetch("https://api.github.com/user", { signal, headers: { Authorization: "Bearer " + key, "User-Agent": "lytmoz-hq", Accept: "application/vnd.github+json" } }), (d) => "Signed in as " + d.login + ".");
  if (provider === "supabase") return ok(await fetch("https://api.supabase.com/v1/projects", { signal, headers: { Authorization: "Bearer " + key } }), (d) => "Sees " + (Array.isArray(d) ? d.length : 0) + " project(s).");
  if (provider === "cloudflare") {
    const u = ref ? "https://api.cloudflare.com/client/v4/accounts/" + encodeURIComponent(ref) + "/tokens/verify" : "https://api.cloudflare.com/client/v4/user/tokens/verify";
    let r = await fetch(u, { signal, headers: { Authorization: "Bearer " + key } });
    if (!r.ok && ref) r = await fetch("https://api.cloudflare.com/client/v4/user/tokens/verify", { signal, headers: { Authorization: "Bearer " + key } });
    return ok(r, (d) => "Token is " + (d?.result?.status || "active") + ".");
  }
  throw new Error("Unknown service");
}

// The Owner's desk (27 Dec 2026): owner_desk() as plain lines, so Ask AI answers "what needs me today?" from the same
// live counts the desk shows. Only counts and the owner's own note go in; no customer names, emails or messages.
function ownerDeskText(d: any): string {
  const n = (x: unknown) => Number(x || 0);
  const ticks: string[] = Array.isArray(d?.ticks) ? d.ticks : [];
  const done = (k: string) => ticks.includes(k) ? " (ticked done today)" : "";
  const late = (o: any) => n(o?.overdue) ? ", " + n(o.overdue) + " overdue" : "";
  const quote = (t: unknown) => '"' + String(t || "").replace(/\s+/g, " ").slice(0, 500) + '"';
  const lines = [
    "What needs the owner today (live from HQ at " + String(d?.as_of || "").slice(11, 16) + " Accra time, " + String(d?.day || "") + "). The morning routine, in order:",
    "1. Bell and Approvals: " + n(d?.approvals) + " waiting for the owner's decision; " + n(d?.bell?.unread) + " unread alerts (" + n(d?.bell?.urgent) + " high priority). Open Owner, Approvals, and the bell." + done("bell"),
    "2. Sales: " + n(d?.sales?.open) + " MOZLYT customer orders open" + late(d?.sales) + " (overdue after 4 hours). Open Sales." + done("sales"),
    "3. Appointments: " + n(d?.bookings?.open) + " MOZLYT bookings need a person" + late(d?.bookings) + " (overdue after 1 hour). Open Appointments." + done("bookings"),
    "4. Email & Inbox: " + n(d?.mail?.open) + " open email conversations (" + n(d?.mail?.open_nobody) + " not taken by anyone, " + n(d?.mail?.unread) + " unread emails); " + n(d?.chats?.open) + " MOZLYT live chats waiting" + late(d?.chats) + "; " + n(d?.mail?.handed) + " chats the AI handed to a person. Open Email & Inbox." + done("inbox"),
    "5. Partners & Franchises: " + n(d?.franchise?.open) + " franchise requests open" + late(d?.franchise) + ". Open Partners & Franchises." + done("franchise"),
    "Evening: " + n(d?.evening?.since_morning) + " alerts since this morning (" + n(d?.evening?.unread) + " unread)" + done("evening_bell") + "; note for tomorrow: " + (d?.note ? quote(d.note) : "not written yet") + done("tomorrow") + ".",
  ];
  if (d?.last_note?.note) lines.push("The owner's note from " + String(d.last_note.day) + " for today: " + quote(d.last_note.note));
  return lines.join("\n");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);

  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return json(req, { error: "Please sign in again" }, 401);
  const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } } });
  const admin = createClient(URL_, SERVICE);
  const { data: u } = await asUser.auth.getUser();
  if (!u?.user) return json(req, { error: "Please sign in again" }, 401);
  const { data: access, error: accErr } = await asUser.rpc("ai_access");
  if (accErr || !access) return json(req, { error: "Could not check your access" }, 403);

  let body: any;
  try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const action = String(body?.action || "");

  // ---- connection test (owner only) ----
  if (action === "test") {
    if (!access.owner) return json(req, { error: "Only the owner can test connections" }, 403);
    const provider = String(body.provider || "");
    const { data: row } = await admin.from("integrations").select("account_ref").eq("provider", provider).maybeSingle();
    const { data: key } = await admin.rpc("integration_secret", { provider_: provider });
    if (!row || !key) return json(req, { error: "Not connected yet" }, 400);
    let status = "ok", note = "";
    try { note = await testProvider(provider, key as string, row.account_ref); }
    catch (e) { status = "failed"; note = String((e as Error).message || e).slice(0, 300); }
    await admin.from("integrations").update({ status, status_note: note, checked_at: new Date().toISOString() }).eq("provider", provider);
    return json(req, { status, note });
  }

  // ---- AI assistant chat (owner and staff) ----
  if (action === "chat") {
    if (!access.chat) return json(req, { error: "The AI assistant is not turned on for you. Ask the owner." }, 403);
    const { data: s0 } = await admin.from("ai_settings").select("*").eq("id", 1).single();
    const cs = s0 as Settings;
    const ready: string[] = access.ai_ready || [];
    if (!ready.length) return json(req, { error: "No AI is connected yet. The owner connects Gemini, Claude or OpenAI in AI & Integrations." }, 400);
    const prov = ready.includes(cs.default_provider) ? cs.default_provider : ready[0];
    const raw = Array.isArray(body.messages) ? body.messages.slice(-20) : [];
    const msgs: Msg[] = raw.filter((m: any) => (m?.role === "user" || m?.role === "assistant") && typeof m.content === "string" && m.content.trim())
      .map((m: any) => ({ role: m.role, content: String(m.content).slice(0, 8000) }));
    while (msgs.length && msgs[0].role !== "user") msgs.shift();
    if (!msgs.length || msgs[msgs.length - 1].role !== "user") return json(req, { error: "Type a message" }, 400);
    if (msgs.reduce((a, m) => a + m.content.length, 0) > 60000) return json(req, { error: "This chat is too long. Start a new chat." }, 400);
    const minute = new Date(Date.now() - 60_000).toISOString();
    const { count: recent } = await admin.from("ai_usage").select("id", { count: "exact", head: true }).eq("created_by", u.user.id).eq("kind", "chat").gte("created_at", minute);
    if ((recent || 0) >= 8) return json(req, { error: "Too many messages in a minute. Wait a moment." }, 429);
    if (cs.monthly_limit_cents != null) {
      const since = new Date(); since.setUTCDate(1); since.setUTCHours(0, 0, 0, 0);
      const { data: rows } = await admin.from("ai_usage").select("cost_cents").gte("created_at", since.toISOString());
      const spent = (rows || []).reduce((a: number, r: any) => a + Number(r.cost_cents || 0), 0);
      if (spent >= cs.monthly_limit_cents) return json(req, { error: "This month's AI limit is reached. The owner can raise it in AI & Integrations." }, 402);
    }
    const { data: key } = await admin.rpc("integration_secret", { provider_: prov });
    if (!key) return json(req, { error: "The AI key is missing. Ask the owner to reconnect it." }, 400);
    const { data: me } = await admin.from("profiles").select("name").eq("id", u.user.id).maybeSingle();
    const { data: tasks } = await asUser.from("work_items").select("title, instructions, status, due_on").eq("assignee", u.user.id)
      .in("status", ["assigned", "in_progress", "returned"]).order("due_on", { ascending: true, nullsFirst: false }).limit(8);
    const taskText = (tasks || []).map((t: any) => "- " + t.title + " (" + t.status.replace("_", " ") + (t.due_on ? ", due " + t.due_on : "") + ")" + (t.instructions ? ": " + String(t.instructions).slice(0, 300) : "")).join("\n");
    let deskText = "";
    if (access.owner) { const { data: desk, error: deskErr } = await asUser.rpc("owner_desk"); if (!deskErr && desk) deskText = ownerDeskText(desk); }
    const system = `You are the Lytmoz work assistant inside Lytmoz HQ. Lytmoz is a web, app and business-systems agency in Accra, Ghana. Lytmoz builds client sites with one GitHub repository per client, Cloudflare Pages hosting and Supabase as the backend.
You are talking with ${me?.name || "a Lytmoz team member"}${access.owner ? " (the owner)" : ""}. Today is ${new Date().toISOString().slice(0, 10)}.
${taskText ? "Their open tasks:\n" + taskText : "They have no open tasks right now."}${deskText ? "\n" + deskText : ""}
Help them do their work well: plan tasks, write and improve client messages, proposals and website copy, explain technical steps, review and write code (HTML, CSS, JavaScript, SQL), and think through problems.
Rules:
- Never invent facts about clients, prices, deadlines or Lytmoz policies. If you do not know, say so and suggest asking their manager or the owner.
- Never ask for, store or repeat passwords, API keys, card numbers or Mobile Money PINs. If someone pastes one, tell them to remove it and change it.
- You cannot send messages, change HQ data or open websites. Give the steps or the text instead.
- Keep answers clear, practical and short unless asked for detail. Use simple English suitable for Ghana.${deskText ? "\n- When the owner asks what needs them today (in any words), answer from \"What needs the owner today\": go through the routine in order, give each count, say what is overdue first, name the HQ app to open, and say plainly when a step is all clear or already ticked. Never invent counts; if a count may have changed, suggest tapping Refresh on the Owner's desk." : ""}`;
    try {
      const r = await callAI(prov, modelFor(cs, prov), key as string, system, msgs, 2000, 60_000);
      const cost = costCents(cs, prov, r.inT, r.outT);
      await admin.from("ai_usage").insert({ kind: "chat", provider: prov, model: r.model, input_tokens: r.inT, output_tokens: r.outT, cost_cents: cost, created_by: u.user.id });
      return json(req, { reply: r.text || "(No answer. Try again.)", cut: r.cut, provider: prov });
    } catch (e) {
      const m = (e as Error).name === "TimeoutError" ? "The AI took too long. Try again." : String((e as Error).message || e).slice(0, 300);
      return json(req, { error: m }, 502);
    }
  }

  // ---- generate / revise ----
  if (action !== "generate" && action !== "revise") return json(req, { error: "Unknown action" }, 400);
  if (!access.owner && !access.generate) return json(req, { error: "You do not have the Generate prototypes permission" }, 403);

  const { data: s } = await admin.from("ai_settings").select("*").eq("id", 1).single();
  const settings = s as Settings;
  let parent: any = null;
  if (action === "revise") {
    const { data: p } = await asUser.from("ai_builds").select("*").eq("id", Number(body.build_id)).maybeSingle();
    if (!p || !p.html) return json(req, { error: "Choose a finished prototype to revise" }, 400);
    parent = p;
  }
  // A screen that names an AI (AI Studio) gets that AI. Otherwise (Website Builder, revisions) use the earlier
  // prototype's AI or the Default AI, and if that one is not connected, fall back to one that is, like the chat does.
  const readyAI: string[] = access.ai_ready || [];
  let provider = String(body.provider || "");
  if (!provider) {
    const wanted = String(parent?.provider || settings.default_provider);
    provider = readyAI.includes(wanted) || !readyAI.length ? wanted
      : readyAI.includes(settings.default_provider) ? settings.default_provider : readyAI[0];
  }
  if (!AI_PROVIDERS.includes(provider)) return json(req, { error: "Choose Gemini, Claude or OpenAI" }, 400);
  const model = modelFor(settings, provider);
  const title = String(body.title || parent?.title || "").trim().slice(0, 160);
  const brief = String(parent ? parent.brief : body.brief || "").trim();
  const instruction = String(body.instruction || "").trim().slice(0, 4000);
  if (!title) return json(req, { error: "Give the prototype a name" }, 400);
  if (brief.length < 20) return json(req, { error: "Write a fuller brief (at least a few sentences)" }, 400);
  if (brief.length > 20000) return json(req, { error: "The brief is too long" }, 400);
  if (parent && instruction.length < 3) return json(req, { error: "Say what should change" }, 400);

  // budget
  if (settings.monthly_limit_cents != null) {
    const since = new Date(); since.setUTCDate(1); since.setUTCHours(0, 0, 0, 0);
    const { data: rows } = await admin.from("ai_usage").select("cost_cents").gte("created_at", since.toISOString());
    const spent = (rows || []).reduce((a: number, r: any) => a + Number(r.cost_cents || 0), 0);
    if (spent >= settings.monthly_limit_cents) return json(req, { error: "This month's AI limit is reached. The owner can raise it in AI & Integrations." }, 402);
  }
  // only one build running per person at a time
  const { count: running } = await admin.from("ai_builds").select("id", { count: "exact", head: true })
    .eq("created_by", u.user.id).in("status", ["queued", "running"]).gte("created_at", new Date(Date.now() - 10 * 60_000).toISOString());
  if ((running || 0) > 0) return json(req, { error: "Your last prototype is still being made. Wait for it to finish." }, 429);

  const { data: key } = await admin.rpc("integration_secret", { provider_: provider });
  if (!key) return json(req, { error: AI_LABEL[provider] + " is not connected. The owner connects it in AI & Integrations." }, 400);

  let clientId: string | null = null, projectId: number | null = null;
  if (!parent && body.project_id) {
    const { data: pr } = await admin.from("projects").select("id, client_id").eq("id", Number(body.project_id)).maybeSingle();
    if (pr) { projectId = pr.id; clientId = pr.client_id; }
  }
  const { data: build, error: insErr } = await admin.from("ai_builds").insert({
    title, brief, provider, model, status: "running", created_by: u.user.id,
    client_id: parent ? parent.client_id : clientId, project_id: parent ? parent.project_id : projectId,
    parent_id: parent ? parent.id : null, revision_note: parent ? instruction : null,
  }).select("id").single();
  if (insErr || !build) return json(req, { error: insErr?.message || "Could not start" }, 500);

  const userMsg = parent
    ? "Client brief:\n" + brief + "\n\nCurrent prototype:\n" + parent.html + "\n\nChange it as follows, keep everything else, and return the full updated file plus NOTES:\n" + instruction
    : "Client brief:\n" + brief + "\n\nMake the prototype.";

  const work = (async () => {
    try {
      const r = await callAI(provider, model, key as string, SYSTEM, userMsg, settings.max_output_tokens || 12000);
      const cost = costCents(settings, provider, r.inT, r.outT);
      await admin.from("ai_usage").insert({ build_id: build.id, provider, model: r.model, input_tokens: r.inT, output_tokens: r.outT, cost_cents: cost, created_by: u.user.id });
      const out = splitOutput(r.text);
      if (!out.html) {
        await admin.from("ai_builds").update({ status: "failed", error: r.cut ? "The answer was cut off. Raise the output limit in AI & Integrations, or shorten the brief." : "The AI did not return a web page. Try again.", input_tokens: r.inT, output_tokens: r.outT, cost_cents: cost, updated_at: new Date().toISOString() }).eq("id", build.id);
        return;
      }
      await admin.from("ai_builds").update({ status: "ready", model: r.model, html: out.html, notes: out.notes, input_tokens: r.inT, output_tokens: r.outT, cost_cents: cost, updated_at: new Date().toISOString() }).eq("id", build.id);
    } catch (e) {
      const m = (e as Error).name === "TimeoutError" ? "The AI took too long. Try again, or shorten the brief." : String((e as Error).message || e).slice(0, 400);
      await admin.from("ai_builds").update({ status: "failed", error: m, updated_at: new Date().toISOString() }).eq("id", build.id);
    }
  })();
  // @ts-ignore EdgeRuntime exists in Supabase Edge Functions
  if (typeof EdgeRuntime !== "undefined") EdgeRuntime.waitUntil(work); else await work;
  return json(req, { id: build.id, status: "running" });
});
