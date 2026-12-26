// Email & Inbox (app 69): talks to Resend. No Supabase here, so it can be tested with a pretend Resend.
// Sending: POST /emails. Reading: GET /emails/receiving (list) and /emails/receiving/:id (one email).
export type Fetch = (url: string, init?: any) => Promise<{ ok: boolean; status: number; json: () => Promise<any> }>;
export const API = "https://api.resend.com";
const MAX_NEW = 15;           // new emails copied in per sync, so one sync stays quick
const MAX_HTML = 1_000_000;   // bytes; bigger HTML is dropped and the text is kept

function headers(key: string) { return { Authorization: "Bearer " + key, "Content-Type": "application/json", "User-Agent": "lytmoz-hq/1.0" }; }

export function resendError(d: any, status: number): string {
  const m = d && (d.message || d.error || (d.name && String(d.name).replace(/_/g, " ")));
  if (status === 401 || status === 403) return "Resend refused the key. Check it in Settings, AI & Integrations (it needs Full access).";
  if (status === 429) return "Resend says too many emails right now. Try again in a minute.";
  return String(m || ("Resend answered " + status)).slice(0, 300);
}

export type Draft = { from: string; to: string[]; cc: string[]; subject: string; text: string; in_reply_to?: string | null; reply_to?: string | null };
export function sendBody(d: Draft) {
  const b: any = { from: d.from, to: d.to, subject: d.subject, text: d.text };
  if (d.cc && d.cc.length) b.cc = d.cc;
  if (d.in_reply_to) b.headers = { "In-Reply-To": d.in_reply_to, References: d.in_reply_to };
  if (d.reply_to) b.reply_to = d.reply_to;  // client message emails: a reply goes back into the portal conversation
  return b;
}

export async function send(f: Fetch, key: string, d: Draft): Promise<{ ok: boolean; id?: string; error?: string }> {
  let r;
  try { r = await f(API + "/emails", { method: "POST", headers: headers(key), body: JSON.stringify(sendBody(d)) }); }
  catch (_) { return { ok: false, error: "Could not reach Resend. Try again." }; }
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.id) return { ok: false, error: resendError(j, r.status) };
  return { ok: true, id: String(j.id) };
}

// One received email in the shape mail_store_in expects.
export function toItem(e: any) {
  const html = typeof e.html === "string" && new TextEncoder().encode(e.html).length <= MAX_HTML ? e.html : null;
  const text = typeof e.text === "string" && e.text.trim() ? e.text : html ? htmlToText(html) : "";
  return {
    id: String(e.id), from: String(e.headers?.from || e.from || ""), to: Array.isArray(e.to) ? e.to : [], cc: Array.isArray(e.cc) ? e.cc : [],
    subject: String(e.subject || ""), text: text.slice(0, 200000), html, message_id: e.message_id || null, created_at: e.created_at || null,
    attachments: (Array.isArray(e.attachments) ? e.attachments : []).slice(0, 50).map((a: any) => ({ id: String(a.id), filename: String(a.filename || "file").slice(0, 200), size: Number(a.size) || 0, content_type: String(a.content_type || "").slice(0, 100), inline: a.content_disposition === "inline" })),
  };
}

export function htmlToText(h: string): string {
  return h.replace(/<(script|style|head)[\s\S]*?<\/\1>/gi, " ").replace(/<br\s*\/?>/gi, "\n").replace(/<\/(p|div|li|tr|h[1-6])>/gi, "\n")
    .replace(/<[^>]+>/g, " ").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'")
    .replace(/[ \t]+/g, " ").replace(/ *\n */g, "\n").replace(/\n{3,}/g, "\n\n").trim();
}

// Lists the newest received emails and fetches the ones HQ does not have yet.
// known(ids) answers which ids HQ already stored. receiving=false means Resend has no receiving set up or no mail yet.
export async function sync(f: Fetch, key: string, known: (ids: string[]) => Promise<Set<string>>) {
  let r;
  try { r = await f(API + "/emails/receiving?limit=50", { headers: headers(key) }); }
  catch (_) { return { error: "Could not reach Resend. Try again." }; }
  const j = await r.json().catch(() => ({}));
  if (!r.ok) return { error: resendError(j, r.status) };
  const list: any[] = Array.isArray(j.data) ? j.data : [];
  if (!list.length) return { items: [], more: false, receiving: false };
  const have = await known(list.map((e) => String(e.id)));
  const fresh = list.filter((e) => !have.has(String(e.id)));
  const items: any[] = [];
  for (const e of fresh.slice(0, MAX_NEW)) {
    try {
      const one = await f(API + "/emails/receiving/" + encodeURIComponent(e.id) + "?html_format=cid", { headers: headers(key) });
      const d = await one.json().catch(() => ({}));
      items.push(toItem(one.ok ? d : e));
    } catch (_) { items.push(toItem(e)); }
  }
  return { items, more: fresh.length > MAX_NEW, receiving: true };
}

// A short-lived download link for one attachment of a received email.
export async function attachment(f: Fetch, key: string, emailId: string, attId: string) {
  let r;
  try { r = await f(API + "/emails/receiving/" + encodeURIComponent(emailId) + "/attachments?limit=100", { headers: headers(key) }); }
  catch (_) { return { error: "Could not reach Resend. Try again." }; }
  const j = await r.json().catch(() => ({}));
  if (!r.ok) return { error: resendError(j, r.status) };
  const a = (Array.isArray(j.data) ? j.data : []).find((x: any) => String(x.id) === attId);
  if (!a || typeof a.download_url !== "string" || !/^https:\/\//.test(a.download_url)) return { error: "That file is no longer available. Resend keeps files for 30 days on the free plan." };
  return { url: a.download_url, filename: a.filename || "file" };
}

// Owner's Test button: the key works and which domains Resend has.
export async function test(f: Fetch, key: string) {
  let r;
  try { r = await f(API + "/domains", { headers: headers(key) }); }
  catch (_) { return { ok: false, note: "Could not reach Resend." }; }
  const j = await r.json().catch(() => ({}));
  if (!r.ok) return { ok: false, note: resendError(j, r.status) };
  const ds = (Array.isArray(j.data) ? j.data : []).map((d: any) => String(d.name) + " (" + String(d.status || "unknown") + ")");
  return { ok: true, note: ds.length ? "Key works. Domains: " + ds.join(", ") + "." : "Key works, but Resend has no domain yet. Add lytmoz.com in Resend, Domains." };
}
