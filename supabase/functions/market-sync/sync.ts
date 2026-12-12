// market-sync (pure part): reads a marketplace source's catalogue and normalises it into listings
// {ref, name, description, price, photo, category, buy_url, hidden}. Sources and their addresses come only from
// mk_sync_ticket (checked in the database): a proven shop's own site, or a connected business's registered door.
// No passwords: Shopify products.json, the WooCommerce Store API and a business's public catalogue function.

export type Fetch = (url: string, init?: { method?: string; headers?: Record<string, string>; body?: string; signal?: AbortSignal }) =>
  Promise<{ ok: boolean; status: number; headers?: { get(n: string): string | null }; text(): Promise<string> }>;
export type Ticket = { source: number; kind: "shop" | "connected"; type?: "shopify" | "woocommerce"; site?: string; door_url?: string; public_key?: string;
  fn?: string; args?: Record<string, unknown>; map?: Record<string, unknown>; currency?: string; buy_url?: string | null };
export type Listing = { ref: string; name: string; description: string | null; price: string | null; photo: string | null; category: string | null; buy_url: string | null; hidden: boolean };

const MAX_BYTES = 6 * 1024 * 1024, MAX_ITEMS = 2000, PAGE_MS = 15000;

export function safeBase(u: string | undefined): URL | null {
  if (!u) return null;
  try {
    const x = new URL(u);
    if (x.protocol !== "https:" || x.username || x.password || x.port) return null;
    const h = x.hostname.toLowerCase();
    if (!/^[a-z0-9.-]+\.[a-z]{2,}$/.test(h) || /^(localhost|.*\.local|.*\.internal)$/.test(h) || /^[0-9.]+$/.test(h)) return null;
    return x;
  } catch { return null; }
}
export function text(html: unknown, max = 4000): string | null {
  if (html === null || html === undefined) return null;
  const t = String(html).replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ").replace(/<br\s*\/?>/gi, "\n").replace(/<\/p>/gi, "\n").replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#0?39;/g, "'")
    .replace(/[ \t]+/g, " ").split("\n").map((l) => l.trim()).filter(Boolean).join("\n");
  return !t || t === "None" || t === "null" ? null : t.slice(0, max);
}
function money(v: unknown): string | null {
  if (v === null || v === undefined || v === "") return null;
  const n = Number(v);
  return Number.isFinite(n) && n >= 0 && n < 1e12 ? (Math.round(n * 100) / 100).toFixed(2) : null;
}
function https(v: unknown, base?: URL | null): string | null {
  if (typeof v !== "string" || !v.trim() || v === "None") return null;
  try { const u = new URL(v.trim(), base || undefined); return u.protocol === "https:" ? u.href.slice(0, 1000) : null; } catch { return null; }
}

async function get(f: Fetch, url: string, init: Parameters<Fetch>[1] = {}): Promise<unknown> {
  const ctl = new AbortController(), t = setTimeout(() => ctl.abort(), PAGE_MS);
  try {
    const r = await f(url, { ...init, signal: ctl.signal });
    if (!r.ok) throw new Error("answered " + r.status);
    const body = await r.text();
    if (body.length > MAX_BYTES) throw new Error("sent too much data");
    return JSON.parse(body);
  } catch (e) {
    throw new Error(ctl.signal.aborted ? "did not answer in time" : String((e as Error).message || e).slice(0, 160));
  } finally { clearTimeout(t); }
}

export function shopify(products: any[], origin: URL): Listing[] {
  return products.map((p) => ({
    ref: String(p.id), name: String(p.title || "").trim(), description: text(p.body_html),
    price: money(p.variants && p.variants[0] && p.variants[0].price), photo: https(p.images && p.images[0] && p.images[0].src),
    category: (String(p.product_type || "").trim() || null), buy_url: p.handle ? new URL("/products/" + encodeURIComponent(p.handle), origin).href : null,
    hidden: Array.isArray(p.variants) && p.variants.length > 0 && p.variants.every((v: any) => v.available === false),
  }));
}
export function woo(products: any[]): Listing[] {
  return products.map((p) => {
    const pr = p.prices || {}, minor = Number(pr.currency_minor_unit ?? 2);
    const raw = pr.price !== undefined && pr.price !== "" ? Number(pr.price) / Math.pow(10, Number.isFinite(minor) ? minor : 2) : null;
    return { ref: String(p.id), name: text(p.name, 160) || "", description: text(p.short_description || p.description),
      price: money(raw), photo: https(p.images && p.images[0] && p.images[0].src), category: (p.categories && p.categories[0] && text(p.categories[0].name, 60)) || null,
      buy_url: https(p.permalink), hidden: p.is_purchasable === false || p.is_in_stock === false };
  });
}
// A buy link may hold {id}: each listing then links to its own page at the business (e.g. shop.html?p={id}).
export function linkFor(buyUrl: string | null | undefined, ref: string): string | null {
  if (!buyUrl) return null;
  const u = safeBase(buyUrl.indexOf("{id}") >= 0 ? buyUrl.split("{id}").join(encodeURIComponent(ref)) : buyUrl);
  return u ? u.href.slice(0, 1000) : null;
}
export function mapped(rows: any[], map: Record<string, unknown>, buyUrl: string | null | undefined): Listing[] {
  const f = (k: string) => (typeof map[k] === "string" ? (map[k] as string) : null);
  const hide = Array.isArray(map.hidden) ? (map.hidden as unknown[]).map(String) : [];
  const base = safeBase(buyUrl ? buyUrl.split("{id}").join("x") : undefined);
  const root = base ? new URL("/", base) : null;
  return rows.map((r0) => {
    // a plain list of names (e.g. a business's list of services): each name is its own reference
    const r = typeof r0 === "string" ? { [f("id") || "id"]: r0, [f("name") || "name"]: r0 } : (r0 || {});
    const ref = String(r[f("id") || "id"] ?? "");
    return {
      ref, name: text(r[f("name") || "name"], 160) || "", description: f("description") ? text(r[f("description")!]) : null,
      price: f("price") ? money(r[f("price")!]) : null, photo: f("photo") ? https(r[f("photo")!], root) : null,
      category: f("category") ? text(r[f("category")!], 60) : null, buy_url: ref ? linkFor(buyUrl, ref) : null,
      hidden: f("status") ? hide.includes(String(r[f("status")!])) : false,
    };
  });
}

// reads one source; returns listings or throws a short, plain reason
export async function read(f: Fetch, t: Ticket): Promise<Listing[]> {
  let out: Listing[] = [];
  if (t.kind === "shop") {
    const site = safeBase(t.site);
    if (!site) throw new Error("The shop's address is not allowed.");
    const origin = new URL(site.origin);
    if (t.type === "shopify") {
      for (let page = 1; page <= 8 && out.length < MAX_ITEMS; page++) {
        const j: any = await get(f, new URL("/products.json?limit=250&page=" + page, origin).href, { headers: { accept: "application/json" } });
        const ps = Array.isArray(j && j.products) ? j.products : [];
        out = out.concat(shopify(ps, origin));
        if (ps.length < 250) break;
      }
    } else if (t.type === "woocommerce") {
      for (let page = 1; page <= 20 && out.length < MAX_ITEMS; page++) {
        const j: any = await get(f, new URL("/wp-json/wc/store/v1/products?per_page=100&page=" + page, origin).href, { headers: { accept: "application/json" } });
        const ps = Array.isArray(j) ? j : [];
        out = out.concat(woo(ps));
        if (ps.length < 100) break;
      }
    } else throw new Error("Unknown kind of shop.");
  } else if (t.kind === "connected") {
    const door = safeBase(t.door_url);
    if (!door || !/\.supabase\.co$/.test(door.hostname) || !t.public_key || !/^[a-z][a-z0-9_]{2,62}$/.test(t.fn || "")) throw new Error("The business's catalogue is not set up.");
    const j = await get(f, door.origin + "/rest/v1/rpc/" + t.fn, { method: "POST",
      headers: { "content-type": "application/json", apikey: t.public_key, authorization: "Bearer " + t.public_key }, body: JSON.stringify(t.args || {}) });
    if (!Array.isArray(j)) throw new Error("The business's catalogue did not return a list.");
    out = mapped(j, t.map || {}, t.buy_url);
  } else throw new Error("This source needs no sync.");
  return out.filter((x) => x.ref && x.name).slice(0, MAX_ITEMS);
}
