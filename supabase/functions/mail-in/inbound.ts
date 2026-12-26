// mail-in: HQ's own inbox (app 69). The Cloudflare Email Worker posts each received email here, raw.
// This file has no Supabase or network code, so it can be tested with a pretend database and a pretend parser.
// The worker proves itself with the HQ inbox key (header x-hq-key); the database keeps only the key's SHA-256.
export const MAX_RAW = 25 * 1024 * 1024;        // Cloudflare Email Routing takes emails up to 25 MB
export const MAX_FILE = 10 * 1024 * 1024;       // one file kept in the hq-mail bucket
export const MAX_FILES_TOTAL = 20 * 1024 * 1024; // all files of one email
export const MAX_FILES = 30;
const MAX_HTML = 1_000_000;

export type Addr = { name?: string; address?: string; group?: Addr[] };
export type Parsed = {
  headers?: { key?: string; value?: string }[];
  from?: Addr; to?: Addr[]; cc?: Addr[]; subject?: string; messageId?: string; text?: string; html?: string;
  attachments?: { filename?: string | null; mimeType?: string; disposition?: string | null; contentId?: string; related?: boolean; content: ArrayBuffer | Uint8Array | string }[];
};
export type Deps = {
  checkKey: (key: string) => Promise<boolean>;
  parse: (raw: Uint8Array) => Promise<Parsed>;
  upload: (path: string, bytes: Uint8Array, type: string) => Promise<void>;
  store: (item: Record<string, unknown>) => Promise<number>;
  // Optional: hands a client's email to their portal conversation (client_mail_bridge). Never blocks storing.
  bridge?: (to: string, from: string, text: string) => Promise<unknown>;
};

const EMAIL = /^[^@\s<>,;"]{1,64}@[^@\s<>,;"]{1,190}\.[a-z]{2,}$/i;
export function cleanAddr(v: unknown): string | null {
  const s = String(v || "").trim().toLowerCase();
  return s.length <= 254 && EMAIL.test(s) ? s : null;
}
function flat(list: Addr[] | undefined): Addr[] {
  const out: Addr[] = [];
  for (const a of list || []) { if (a && Array.isArray(a.group)) out.push(...flat(a.group)); else if (a) out.push(a); }
  return out;
}
export function addrList(list: Addr[] | undefined): string[] {
  return flat(list).map((a) => cleanAddr(a.address)).filter((x): x is string => !!x).slice(0, 50);
}
// "Name <a@b.com>", the shape mail_store_in reads the sender's name from.
export function fromLine(a: Addr | undefined, fallback: string): string {
  const ad = cleanAddr(a?.address) || cleanAddr(fallback) || "unknown@unknown.invalid";
  const nm = String(a?.name || "").replace(/[<>"\r\n]/g, "").trim().slice(0, 200);
  return nm ? nm + " <" + ad + ">" : ad;
}
export function safeName(v: unknown): string {
  const s = String(v || "").replace(/[\/\\\u0000-\u001f]/g, "_").replace(/\.\.+/g, ".").trim().slice(0, 150);
  return s || "file";
}
function storeName(v: string): string {
  return v.normalize("NFKD").replace(/[^A-Za-z0-9._-]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 80) || "file";
}
export function bytesOf(c: ArrayBuffer | Uint8Array | string): Uint8Array {
  if (c instanceof Uint8Array) return c;
  if (typeof c === "string") return new TextEncoder().encode(c);
  return new Uint8Array(c);
}
export async function sha256hex(...parts: Uint8Array[]): Promise<string> {
  const len = parts.reduce((n, p) => n + p.length, 0), all = new Uint8Array(len);
  let o = 0; for (const p of parts) { all.set(p, o); o += p.length; }
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", all));
  return Array.from(h, (b) => b.toString(16).padStart(2, "0")).join("");
}
export function htmlToText(h: string): string {
  return h.replace(/<(script|style|head)[\s\S]*?<\/\1>/gi, " ").replace(/<br\s*\/?>/gi, "\n").replace(/<\/(p|div|li|tr|h[1-6])>/gi, "\n")
    .replace(/<[^>]+>/g, " ").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'")
    .replace(/[ \t]+/g, " ").replace(/ *\n */g, "\n").replace(/\n{3,}/g, "\n\n").trim();
}
// The new part of a reply, without the quoted earlier email ("On ... wrote:", "> ..." lines, "-----Original Message-----").
export function replyText(text: string): string {
  const out: string[] = [];
  for (const line of String(text || "").replace(/\r\n?/g, "\n").split("\n")) {
    const l = line.trim();
    if (/^On .{4,200} wrote:$/i.test(l) || /^-{2,}\s*Original Message\s*-{2,}$/i.test(l) || /^From: .+/i.test(l) && out.length > 0
        || /^_{8,}$/.test(l) || /^Sent from my /i.test(l)) break;
    if (/^>/.test(l)) continue;
    out.push(line);
  }
  return out.join("\n").replace(/\n{3,}/g, "\n\n").trim().slice(0, 4000);
}

// Did the sender's own mail server sign this email? Cloudflare Email Routing writes its checks into
// Authentication-Results / ARC-Authentication-Results. Only a signed email may be posted into a client's portal
// conversation, so a stranger cannot write there by faking a client's address.
export function senderVerified(headers: Parsed["headers"], from: string): boolean {
  const dom = String(from || "").split("@")[1] || "";
  if (!dom) return false;
  for (const h of headers || []) {
    const k = String(h?.key || "").toLowerCase();
    if (k !== "authentication-results" && k !== "arc-authentication-results") continue;
    const v = String(h?.value || "").toLowerCase();
    const dmarc = v.match(/\bdmarc=pass\b[^;]*?header\.from=([a-z0-9.-]+)/);
    if (dmarc && dmarc[1] === dom) return true;
    for (const m of v.matchAll(/\bdkim=pass\b[^;]*?header\.(?:d|i)=@?([a-z0-9.-]+)/g)) if (m[1] === dom || dom.endsWith("." + m[1])) return true;
  }
  return false;
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

export async function handle(req: Request, d: Deps): Promise<Response> {
  if (req.method !== "POST") return json({ error: "Use POST" }, 405);
  const key = (req.headers.get("x-hq-key") || "").trim();
  let ok = false;
  try { ok = !!key && await d.checkKey(key); } catch (_) { return json({ error: "Could not check the key" }, 503); }
  if (!ok) return json({ error: "Wrong HQ inbox key" }, 401);
  const rcpt = cleanAddr(req.headers.get("x-hq-to"));
  const envFrom = cleanAddr(req.headers.get("x-hq-from")) || "";
  if (!rcpt) return json({ error: "Missing the address it was sent to" }, 400);
  const declared = Number(req.headers.get("content-length") || 0);
  if (declared > MAX_RAW) return json({ error: "Email is too large" }, 413);
  const raw = new Uint8Array(await req.arrayBuffer());
  if (!raw.length) return json({ error: "Empty email" }, 400);
  if (raw.length > MAX_RAW) return json({ error: "Email is too large" }, 413);

  let p: Parsed;
  try { p = await d.parse(raw); } catch (_) { return json({ error: "Could not read the email" }, 422); }
  // One copy per delivered-to address, so each company address gets its own; the same delivery sent twice is kept once.
  const hash = await sha256hex(raw, new TextEncoder().encode("\n" + rcpt));
  const html = typeof p.html === "string" && new TextEncoder().encode(p.html).length <= MAX_HTML ? p.html : null;
  const text = typeof p.text === "string" && p.text.trim() ? p.text : html ? htmlToText(html) : "";

  const files: Record<string, unknown>[] = [];
  let total = 0;
  for (const [i, a] of (p.attachments || []).slice(0, 50).entries()) {
    const bytes = bytesOf(a.content), filename = safeName(a.filename), type = String(a.mimeType || "application/octet-stream").slice(0, 100);
    const inline = a.disposition === "inline" && !!a.contentId && /^image\//i.test(type);
    const f: Record<string, unknown> = { id: String(i), filename, size: bytes.length, content_type: type, inline };
    if (inline) { files.push(f); continue; }  // pictures inside the email body: the locked reader does not show them, so they are not kept
    if (files.filter((x) => x.path).length >= MAX_FILES || bytes.length > MAX_FILE || total + bytes.length > MAX_FILES_TOTAL) {
      f.skipped = "Too large to keep. Ask the sender for it another way.";
    } else {
      const path = "in/" + hash.slice(0, 40) + "/" + i + "-" + storeName(filename);
      try { await d.upload(path, bytes, type); f.path = path; total += bytes.length; }
      catch (_) { f.skipped = "This file could not be saved."; }
    }
    files.push(f);
  }

  const item = {
    id: "cf:" + hash, mailbox: rcpt,
    from: fromLine(p.from, envFrom), to: addrList(p.to), cc: addrList(p.cc),
    subject: String(p.subject || "").slice(0, 300), text: text.slice(0, 200000), html,
    message_id: p.messageId ? String(p.messageId).slice(0, 500) : null,
    created_at: new Date().toISOString(), attachments: files,
  };
  if (!(item.to as string[]).length) (item.to as string[]).push(rcpt);
  let n = 0;
  try { n = await d.store(item); }
  catch (_) { return json({ error: "Could not save the email" }, 500); }
  // A client's email also goes into their portal conversation (once: a repeated delivery adds nothing).
  // The database checks the sender is that client.
  if (d.bridge && n > 0) {
    const from = cleanAddr(p.from?.address) || envFrom, said = replyText(text);
    if (from && said && senderVerified(p.headers, from)) { try { await d.bridge(rcpt, from, said); } catch (_) { /* the email is already safe in the inbox */ } }
  }
  return json({ ok: true, added: n || 0 });
}
