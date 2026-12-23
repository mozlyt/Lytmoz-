// Work for the site-domain function, kept apart so it can be tested with a pretend internet (tests/edge/site_domain_test.mjs).
// Cloudflare: add the client's www address to the website's Pages project, read its status, or remove it.
// Internet: is the www record in place (public DNS over HTTPS), does the padlock work, does the bare domain forward to www.
// Host names come from the database (pf_domain_parts), so they are plain domain names, never IP addresses.

export type Ticket = { action: "add" | "check" | "remove"; host: string; apex: string | null; project: string };
export type Result = {
  pages_host?: string; cf_status?: string | null; record_ok?: boolean | null; ssl_ok?: boolean | null;
  forward_ok?: boolean | null; error?: string | null; removed?: boolean;
};
type Fetch = (url: string, init?: Record<string, unknown>) => Promise<any>;

const CF = "https://api.cloudflare.com/client/v4";
const HOST_RE = /^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;

export function safeHost(h: unknown): string | null {
  const s = String(h || "").toLowerCase();
  return HOST_RE.test(s) ? s : null;
}

function cfError(d: any, status: number): string {
  const e = d?.errors?.[0];
  if (status === 401 || status === 403 || e?.code === 10000) return "Cloudflare refused the token. In AI & Integrations, check that the Cloudflare token has Pages Edit and the Account ID is right.";
  return e?.message ? "Cloudflare: " + String(e.message).slice(0, 200) : "Cloudflare answered " + status + ".";
}

async function cf(net: Fetch, key: string, path: string, method = "GET", body?: unknown) {
  const r = await net(CF + path, { method, signal: AbortSignal.timeout(15_000),
    headers: { Authorization: "Bearer " + key, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
  const d = await r.json().catch(() => ({}));
  return { ok: r.ok && d?.success !== false, status: r.status, d };
}

// The CNAME the client added, read from public DNS (Cloudflare's resolver, JSON form).
export async function cnameOf(net: Fetch, host: string): Promise<string[] | null> {
  try {
    const r = await net("https://cloudflare-dns.com/dns-query?name=" + encodeURIComponent(host) + "&type=CNAME",
      { headers: { Accept: "application/dns-json" }, signal: AbortSignal.timeout(8_000) });
    if (!r.ok) return null;
    const d = await r.json();
    return (d.Answer || []).filter((a: any) => a.type === 5).map((a: any) => String(a.data || "").toLowerCase().replace(/\.$/, ""));
  } catch { return null; }
}

// Padlock: the www address answers over https (any answer below 500 means the certificate worked).
export async function padlock(net: Fetch, host: string): Promise<boolean> {
  try { const r = await net("https://" + host + "/", { redirect: "manual", signal: AbortSignal.timeout(10_000) }); return r.status > 0 && r.status < 500; }
  catch { return false; }
}

// The bare domain sends visitors to the www address (registrar forwarding), over https or http.
export async function forwards(net: Fetch, apex: string, host: string): Promise<boolean> {
  for (const scheme of ["https://", "http://"]) {
    try {
      const r = await net(scheme + apex + "/", { redirect: "manual", signal: AbortSignal.timeout(10_000) });
      if (r.status >= 300 && r.status < 400) {
        const loc = r.headers?.get?.("location") || "";
        let to = "";
        try { to = new URL(loc, scheme + apex + "/").hostname.toLowerCase(); } catch { /* bad address */ }
        if (to === host) return true;
      }
    } catch { /* try the other */ }
  }
  return false;
}

export async function runDomain(net: Fetch, t: Ticket, key: string | null, account: string | null): Promise<Result> {
  const host = safeHost(t.host), apex = t.apex ? safeHost(t.apex) : null;
  if (!host) return { error: "The domain is not valid." };
  if (!key || !account) return { error: "Cloudflare is not connected yet. The owner saves a Cloudflare token (with Pages Edit) and the Account ID in AI & Integrations." };
  const base = "/accounts/" + encodeURIComponent(account) + "/pages/projects/" + encodeURIComponent(t.project);

  if (t.action === "remove") {
    const r = await cf(net, key, base + "/domains/" + encodeURIComponent(host), "DELETE");
    if (r.ok || r.status === 404) return { removed: true };
    return { error: cfError(r.d, r.status) };
  }

  const proj = await cf(net, key, base);
  if (proj.status === 404) return { error: "Cloudflare has no Pages project called " + t.project + ". Publish the website first, or check the name." };
  if (!proj.ok) return { error: cfError(proj.d, proj.status) };
  const pagesHost = safeHost(proj.d?.result?.subdomain) || (t.project + ".pages.dev");

  // add (or add again, if it was never added or was removed in Cloudflare), then read its status
  const path = base + "/domains/" + encodeURIComponent(host);
  let dom = await cf(net, key, path);
  if (dom.status === 404 || (!dom.ok && t.action === "add")) {
    const add = await cf(net, key, base + "/domains", "POST", { name: host });
    const already = !add.ok && /already/i.test(JSON.stringify(add.d?.errors || []));
    if (!add.ok && !already) return { pages_host: pagesHost, error: cfError(add.d, add.status) };
    dom = await cf(net, key, path);
  }
  if (!dom.ok) return { pages_host: pagesHost, error: cfError(dom.d, dom.status) };
  const cfStatus = String(dom.d?.result?.status || "pending");
  const names = await cnameOf(net, host);
  const recordOk = names === null ? null : names.includes(pagesHost) || (cfStatus === "active" && names.length === 0);
  const ssl = cfStatus === "active" ? await padlock(net, host) : false;
  const fwd = apex ? await forwards(net, apex, host) : null;
  const vErr = dom.d?.result?.verification_data?.error_message || dom.d?.result?.validation_data?.error_message || null;
  return { pages_host: pagesHost, cf_status: cfStatus, record_ok: recordOk, ssl_ok: ssl, forward_ok: fwd,
    error: cfStatus === "error" || cfStatus === "blocked" ? String(vErr || "Cloudflare could not set up the domain.").slice(0, 300) : null };
}
