// Email Marketing (app 58): campaign emails through Resend. No Supabase here, so it can be tested with a pretend Resend.
// Sending: POST /emails/batch (up to 100 in one call) or POST /emails. Results: GET /emails/:id gives last_event.
export type Fetch = (url: string, init?: any) => Promise<{ ok: boolean; status: number; json: () => Promise<any> }>;
export const API = "https://api.resend.com";

export type Item = { send_id: number; to: string; from: string; subject: string; preview?: string | null; body: string; text: string; unsubscribe: string; org: string;
  html?: string; provider?: string; picture_path?: string | null; picture?: string | null };
// An order update for a buyer (the database writes the whole email in the company's brand kit).
export type OrderItem = { update_id: number; to: string; from: string; subject: string; text: string; html: string; provider?: string };
export type Result = { send_id: number; ok: boolean; provider_id?: string; retry?: boolean; error?: string };

function headers(key: string, idem?: string) {
  const h: Record<string, string> = { Authorization: "Bearer " + key, "Content-Type": "application/json", "User-Agent": "lytmoz-hq/1.0" };
  if (idem) h["Idempotency-Key"] = idem.slice(0, 256);
  return h;
}
export function resendError(d: any, status: number): string {
  const m = d && (d.message || d.error || (d.name && String(d.name).replace(/_/g, " ")));
  if (status === 401 || status === 403) return "Resend refused the key. Check it in Settings, AI & Integrations (it needs Full access).";
  if (status === 429) return "Resend says too many emails right now. They will go in the next round.";
  return String(m || ("Resend answered " + status)).slice(0, 300);
}
const retryable = (status: number) => status === 429 || status >= 500;

export function esc(s: string) { return String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!)); }
// The message as written, as simple HTML: paragraphs, line breaks and clickable web links. Nothing else from the text becomes HTML.
export function bodyHtml(text: string) {
  return String(text || "").replace(/\r\n/g, "\n").split(/\n{2,}/).map((p) => p.trim()).filter(Boolean).map((p) => {
    const linked = esc(p).replace(/https?:\/\/[^\s<>"']+[^\s<>"'.,;:!?)]/g, (u) => '<a href="' + u + '" style="color:#7a4b1e">' + u + "</a>");
    return '<p style="margin:0 0 16px;line-height:1.6">' + linked.replace(/\n/g, "<br>") + "</p>";
  }).join("");
}
export function emailHtml(it: Item) {
  const pre = it.preview ? '<div style="display:none;max-height:0;overflow:hidden;opacity:0">' + esc(it.preview) + "</div>" : "";
  return '<!doctype html><html><body style="margin:0;background:#f6f1e7;font-family:Arial,Helvetica,sans-serif;color:#2b2118">' + pre +
    '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f6f1e7"><tr><td align="center" style="padding:24px 12px">' +
    '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:14px"><tr><td style="padding:28px 24px;font-size:16px">' +
    bodyHtml(it.body) + "</td></tr></table>" +
    '<p style="max-width:560px;font-size:12px;color:#7d6f60;line-height:1.5;margin:16px auto 0">You get this email because you agreed to hear from ' + esc(it.org) +
    '.<br><a href="' + esc(it.unsubscribe) + '" style="color:#7d6f60">Unsubscribe</a></p></td></tr></table></body></html>';
}
// A campaign can carry one approved Design Studio picture (1 Jan 2027). The database leaves a marker where it goes; the
// marker becomes the picture when there is a signed https link for it, and is taken out when there is none.
export const PIC = "<!--LZPIC-->";
export function withPicture(html: string, url?: string | null) {
  if (!html.includes(PIC)) return html;
  const ok = typeof url === "string" && /^https:\/\/[^\s"'<>]+$/.test(url);
  return html.replace(PIC, ok ? '<img src="' + esc(url!) + '" alt="" width="512" style="display:block;width:100%;max-width:512px;height:auto;border:0;border-radius:12px;margin:0 0 18px">' : "");
}
// The database now writes each campaign email in its company's brand kit (it.html); the plain layout is the fallback.
export function payload(it: Item) {
  const html = withPicture(typeof it.html === "string" && it.html.startsWith("<!doctype html>") ? it.html : emailHtml(it), it.picture);
  return { from: it.from, to: [it.to], subject: it.subject, text: it.text, html, headers: { "List-Unsubscribe": "<" + it.unsubscribe + ">" } };
}

// Groups the items by the Resend key that sends them ("resend" when none is named).
export function byProvider<T extends { provider?: string }>(items: T[]): Map<string, T[]> {
  const m = new Map<string, T[]>();
  for (const it of items) { const p = /^[a-z_]{2,40}$/.test(String(it.provider || "")) ? String(it.provider) : "resend"; if (!m.has(p)) m.set(p, []); m.get(p)!.push(it); }
  return m;
}

// Order updates go one by one (there are few), each with its own guard so a retry never sends it twice.
export async function sendOrders(f: Fetch, key: string, items: OrderItem[], pause = (_ms: number) => Promise.resolve()) {
  const out: { update_id: number; ok: boolean; provider_id?: string; retry?: boolean; error?: string }[] = [];
  for (const it of items) {
    if (out.length) await pause(600);
    let r;
    try { r = await f(API + "/emails", { method: "POST", headers: headers(key, "ou-" + it.update_id), body: JSON.stringify({ from: it.from, to: [it.to], subject: it.subject, text: it.text, html: it.html }) }); }
    catch (_) { out.push({ update_id: it.update_id, ok: false, retry: true, error: "Could not reach Resend." }); continue; }
    const j = await r.json().catch(() => ({}));
    if (r.ok && j?.id) out.push({ update_id: it.update_id, ok: true, provider_id: String(j.id) });
    else out.push({ update_id: it.update_id, ok: false, retry: retryable(r.status), error: resendError(j, r.status) });
  }
  return out;
}

export async function sendOne(f: Fetch, key: string, it: Item): Promise<Result> {
  let r;
  try { r = await f(API + "/emails", { method: "POST", headers: headers(key, it.send_id > 0 ? "em-" + it.send_id : undefined), body: JSON.stringify(payload(it)) }); }
  catch (_) { return { send_id: it.send_id, ok: false, retry: true, error: "Could not reach Resend." }; }
  const j = await r.json().catch(() => ({}));
  if (r.ok && j?.id) return { send_id: it.send_id, ok: true, provider_id: String(j.id) };
  return { send_id: it.send_id, ok: false, retry: retryable(r.status), error: resendError(j, r.status) };
}

// Sends in batches of up to 100. If Resend turns a batch down for something in it (a 4xx), each email is tried alone,
// so one bad address does not stop the rest. A busy or unreachable Resend puts the batch back in the queue.
export async function sendAll(f: Fetch, key: string, items: Item[], pause = (_ms: number) => Promise.resolve()): Promise<Result[]> {
  const out: Result[] = [];
  for (let i = 0; i < items.length; i += 100) {
    const part = items.slice(i, i + 100);
    if (i) await pause(600);
    let r;
    try { r = await f(API + "/emails/batch", { method: "POST", headers: headers(key, "em-batch-" + part.map((x) => x.send_id).join(".")), body: JSON.stringify(part.map(payload)) }); }
    catch (_) { part.forEach((x) => out.push({ send_id: x.send_id, ok: false, retry: true, error: "Could not reach Resend." })); continue; }
    const j = await r.json().catch(() => ({}));
    const ids = Array.isArray(j?.data) ? j.data : null;
    if (r.ok && ids && ids.length === part.length) { part.forEach((x, k) => out.push({ send_id: x.send_id, ok: !!ids[k]?.id, provider_id: ids[k]?.id ? String(ids[k].id) : undefined, error: ids[k]?.id ? undefined : "Resend gave no id." })); continue; }
    if (r.status === 401 || r.status === 403 || retryable(r.status) || (r.ok && !ids)) {
      const e = resendError(j, r.status); part.forEach((x) => out.push({ send_id: x.send_id, ok: false, retry: r.status !== 401 && r.status !== 403, error: e })); continue;
    }
    for (const x of part) { await pause(600); out.push(await sendOne(f, key, x)); }
  }
  return out;
}

// What Resend last saw for each email: sent, delivered, delivery_delayed, opened, clicked, bounced, complained.
export async function readEvents(f: Fetch, key: string, list: { send_id: number; provider_id: string }[], pause = (_ms: number) => Promise.resolve()) {
  const out: { send_id: number; event: string }[] = [];
  for (const x of list) {
    if (out.length) await pause(550);
    let r; try { r = await f(API + "/emails/" + encodeURIComponent(x.provider_id), { method: "GET", headers: headers(key) }); } catch (_) { break; }
    if (r.status === 429) break;
    const j = await r.json().catch(() => ({}));
    if (r.ok && j?.last_event) out.push({ send_id: x.send_id, event: String(j.last_event).slice(0, 40) });
    else if (r.status === 404) out.push({ send_id: x.send_id, event: "" });
  }
  return out;
}
