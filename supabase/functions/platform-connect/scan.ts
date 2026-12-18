// platform-connect scan logic (pure; the fetch function is passed in so it can be tested without the internet).
// Reads an existing site without changing it: checks it answers, looks for the Lytmoz verification tag on the
// home page, and, once ownership is proven, lists its pages from the sitemap and detects its technology
// (WordPress, a WordPress blog, Shopify or WooCommerce catalogues, Wix, Squarespace, Webflow).

export type Fetch = (url: string, init?: { method?: string; signal?: AbortSignal; headers?: Record<string, string>; redirect?: "manual" }) => Promise<{ status: number; ok: boolean; url?: string; headers: { get(n: string): string | null }; text(): Promise<string> }>;

export type ScanResult = {
  reachable: boolean; status_code: number | null; ms: number | null; verified: boolean; title: string | null;
  tech: Record<string, unknown>; pages: { url: string; title: string | null }[]; error: string | null;
};

const MAX_BYTES = 2_000_000, MAX_PAGES = 500, MAX_SITEMAPS = 6;

export function safeUrl(u: string): URL | null {
  let x: URL;
  try { x = new URL(u); } catch { return null; }
  if (x.protocol !== "https:") return null;
  const h = x.hostname.toLowerCase();
  if (!/^[a-z0-9.-]+\.[a-z]{2,}$/.test(h)) return null;            // no IP addresses, no single names
  if (h === "localhost" || h.endsWith(".local") || h.endsWith(".internal") || h.endsWith("lytmoz.com")) return null;
  if (x.username || x.password || (x.port && x.port !== "443")) return null;
  return x;
}

// The same site: the same https host, or that host with/without "www." (site.com <-> www.site.com).
export function sameSite(a: URL, b: URL): boolean {
  const h = (u: URL) => u.hostname.toLowerCase().replace(/^www\./, "");
  return a.protocol === b.protocol && a.port === b.port && h(a) === h(b);
}

export function hasToken(html: string, token: string): boolean {
  if (!token || !/^[a-z0-9-]{10,80}$/.test(token)) return false;
  const metas = html.match(/<meta\b[^>]*>/gi) || [];
  return metas.some((m) => /name\s*=\s*["']?lytmoz-site-verification["']?/i.test(m) && new RegExp(`content\\s*=\\s*["']?${token}["']?(\\s|/|>)`, "i").test(m));
}

export function pageTitle(html: string): string | null {
  const m = html.match(/<title[^>]*>([^<]{1,300})<\/title>/i);
  return m ? m[1].replace(/\s+/g, " ").trim().slice(0, 300) || null : null;
}

export function detectTech(html: string): Record<string, unknown> {
  const t: Record<string, unknown> = {};
  if (/wp-content\/|wp-includes\/|<meta[^>]+generator[^>]+WordPress/i.test(html)) t.platform = "wordpress";
  else if (/cdn\.shopify\.com|Shopify\.theme/i.test(html)) t.platform = "shopify";
  else if (/static\.wixstatic\.com|_wixCssImports|wix\.com/i.test(html)) t.platform = "wix";
  else if (/squarespace\.com|static1\.squarespace/i.test(html)) t.platform = "squarespace";
  else if (/webflow\.(com|io)|data-wf-site/i.test(html)) t.platform = "webflow";
  else t.platform = "custom";
  if (/woocommerce/i.test(html)) t.woocommerce = true;
  return t;
}

export function sitemapLocs(xml: string): string[] {
  return Array.from(xml.matchAll(/<loc>\s*([^<\s]+)\s*<\/loc>/gi)).map((m) => m[1].replace(/&amp;/g, "&"));
}

async function get(f: Fetch, url: string, ms = 10_000) {
  const c = new AbortController(); const t = setTimeout(() => c.abort(), ms);
  const start = safeUrl(url);
  if (!start) throw new Error("Unsafe website address.");
  let current = start;
  try {
    // Fetch redirects manually. Automatic redirect following could contact a private host
    // before the final URL is inspected, which is too late to prevent SSRF.
    for (let hop = 0; hop <= 5; hop++) {
      if (!safeUrl(current.href) || !sameSite(current, start)) {
        throw new Error("Unsafe website redirect.");
      }
      const r = await f(current.href, {
        signal: c.signal,
        redirect: "manual",
        headers: { "User-Agent": "LytmozHQ-ConnectionCheck/1.0 (+https://lytmoz.com)" }
      });
      const location = r.headers.get("location");
      if ([301, 302, 303, 307, 308].includes(r.status) && location) {
        if (hop === 5) throw new Error("Too many website redirects.");
        let next: URL;
        try { next = new URL(location, current); } catch { throw new Error("Unsafe website redirect."); }
        if (!safeUrl(next.href) || !sameSite(next, start)) throw new Error("Unsafe website redirect.");
        current = next;
        continue;
      }
      const finalUrl = r.url || current.href;
      const final = safeUrl(finalUrl);
      if (!final || !sameSite(final, start)) throw new Error("Unsafe website redirect.");
      const body = (await r.text()).slice(0, MAX_BYTES);
      return { status: r.status, ok: r.ok, body, type: r.headers.get("content-type") || "", finalUrl };
    }
    throw new Error("Too many website redirects.");
  } finally { clearTimeout(t); }
}

export async function scanSite(f: Fetch, siteUrl: string, token: string, verifiedBefore: boolean, now: () => number = Date.now): Promise<ScanResult> {
  const out: ScanResult = { reachable: false, status_code: null, ms: null, verified: false, title: null, tech: {}, pages: [], error: null };
  const base = safeUrl(siteUrl);
  if (!base) { out.error = "The address is not a public https site."; return out; }
  let origin = base.origin;
  let home;
  const t0 = now();
  try { home = await get(f, base.href); }
  catch (e) {
    const message = (e as Error).message || "";
    out.error = (e as Error).name === "AbortError" ? "The site did not answer within 10 seconds."
      : message.startsWith("Unsafe website") || message.startsWith("Too many website") ? "The site redirected to an address that is not a permitted public https address."
      : "The site could not be reached.";
    return out;
  }
  out.ms = Math.max(0, Math.round(now() - t0));
  out.status_code = home.status;
  out.reachable = true;
  const finalOk = safeUrl(home.finalUrl);
  if (!finalOk) { out.error = "The site redirected to an address that is not a public https site."; return out; }
  origin = finalOk.origin;   // e.g. site.com -> www.site.com: read the pages where the site actually lives
  out.title = pageTitle(home.body);
  out.verified = hasToken(home.body, token);
  if (!out.verified && !verifiedBefore) return out;          // nothing more is read until ownership is proven

  out.tech = detectTech(home.body);
  const probe = async (path: string) => { try { const r = await get(f, origin + path, 8000); return r.ok && /json/i.test(r.type) ? r.body : null; } catch { return null; } };
  if (out.tech.platform === "wordpress") {
    if (await probe("/wp-json/wp/v2/posts?per_page=1&_fields=id")) out.tech.blog = { type: "wordpress", api: origin + "/wp-json/wp/v2/" };
    if (out.tech.woocommerce && await probe("/wp-json/wc/store/v1/products?per_page=1")) out.tech.shop = { type: "woocommerce", api: origin + "/wp-json/wc/store/v1/" };
  }
  if (out.tech.platform === "shopify" && await probe("/products.json?limit=1")) out.tech.shop = { type: "shopify", api: origin + "/products.json" };

  // pages from the sitemap (robots.txt may name it)
  const queue: string[] = [];
  try { const rb = await get(f, origin + "/robots.txt", 8000); if (rb.ok) for (const m of rb.body.matchAll(/^\s*sitemap:\s*(\S+)/gim)) queue.push(m[1]); } catch { /* none */ }
  if (!queue.length) queue.push(origin + "/sitemap.xml");
  const seen = new Set<string>(); let fetched = 0;
  while (queue.length && fetched < MAX_SITEMAPS && out.pages.length < MAX_PAGES) {
    const sm = queue.shift()!; const su = safeUrl(sm);
    if (!su || su.origin !== origin || seen.has(su.href)) continue;
    seen.add(su.href); fetched++;
    let r; try { r = await get(f, su.href, 8000); } catch { continue; }
    if (!r.ok) continue;
    const locs = sitemapLocs(r.body);
    if (/<sitemapindex/i.test(r.body)) { queue.push(...locs); continue; }
    for (const l of locs) {
      const pu = safeUrl(l);
      if (pu && pu.origin === origin && !out.pages.some((p) => p.url === pu.href)) out.pages.push({ url: pu.href, title: null });
      if (out.pages.length >= MAX_PAGES) break;
    }
  }
  out.tech.sitemap = out.pages.length > 0;
  return out;
}
