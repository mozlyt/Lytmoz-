// market-sync (pure part): reads a marketplace source's catalogue and normalises it into listings
// {ref, name, description, price, photo, category, buy_url, hidden}. Sources and their addresses come only from
// mk_sync_ticket (checked in the database): a proven shop's own site, or a connected business's registered door.
// No passwords: Shopify products.json, the WooCommerce Store API, a business's public catalogue function, and a custom
// product list (feed) that a registered shop publishes on its own verified website: Lytmoz's JSON list or the CSV product
// feed Google and Facebook shops use.

export type Fetch = (url: string, init?: { method?: string; headers?: Record<string, string>; body?: string; signal?: AbortSignal; redirect?: "follow" | "error" | "manual" }) =>
  Promise<{ ok: boolean; status: number; headers?: { get(n: string): string | null }; text(): Promise<string> }>;
export type Ticket = { source: number; kind: "shop" | "connected" | "feed"; type?: "shopify" | "woocommerce"; site?: string; url?: string; door_url?: string; public_key?: string;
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


// ---------- custom product lists (feeds) ----------
function onSite(u: URL, site: URL): boolean { const h = u.hostname.toLowerCase(), d = site.hostname.toLowerCase(); return h === d || h.endsWith("." + d); }
async function getText(f: Fetch, url: string): Promise<string> {
  const ctl = new AbortController(), t = setTimeout(() => ctl.abort(), PAGE_MS);
  try {
    // no redirects: the list must come from the address that was checked
    const r = await f(url, { headers: { accept: "application/json, text/csv, text/tab-separated-values, text/plain" }, signal: ctl.signal, redirect: "error" });
    if (!r.ok) throw new Error("answered " + r.status);
    const body = await r.text();
    if (body.length > MAX_BYTES) throw new Error("sent too much data");
    return body;
  } catch (e) {
    throw new Error(ctl.signal.aborted ? "did not answer in time" : String((e as Error).message || e).slice(0, 160));
  } finally { clearTimeout(t); }
}
// "1,200.50 GHS", "GHS 45", 45 -> "1200.50", "45.00"
export function feedPrice(v: unknown): string | null {
  if (typeof v === "number") return money(v);
  const m = String(v ?? "").replace(/\s/g, "").match(/[0-9][0-9,]*(\.[0-9]+)?/);
  return m ? money(m[0].replace(/,/g, "")) : null;
}
// one CSV or TSV text into rows of {header: value}; quoted fields may hold commas, quotes ("") and new lines
export function csvRows(textIn: string): Record<string, string>[] {
  const t = textIn.replace(/^\uFEFF/, ""), firstLine = t.split(/\r?\n/, 1)[0] || "";
  const sep = firstLine.includes("\t") && !firstLine.includes(",") ? "\t" : firstLine.split("\t").length > firstLine.split(",").length ? "\t" : ",";
  const rows: string[][] = []; let row: string[] = [], cell = "", q = false;
  for (let i = 0; i < t.length; i++) {
    const c = t[i];
    if (q) { if (c === '"') { if (t[i + 1] === '"') { cell += '"'; i++; } else q = false; } else cell += c; continue; }
    if (c === '"' && cell === "") q = true;
    else if (c === sep) { row.push(cell); cell = ""; }
    else if (c === "\n" || c === "\r") { if (c === "\r" && t[i + 1] === "\n") i++; row.push(cell); cell = ""; if (row.some((x) => x.trim())) rows.push(row); row = []; }
    else cell += c;
    if (rows.length > MAX_ITEMS + 1) break;
  }
  row.push(cell); if (row.some((x) => x.trim())) rows.push(row);
  if (rows.length < 2) return [];
  const head = rows[0].map((h) => h.trim().toLowerCase().replace(/^g:/, "").replace(/\s+/g, "_"));
  return rows.slice(1).map((r) => { const o: Record<string, string> = {}; head.forEach((h, i) => { if (h) o[h] = (r[i] ?? "").trim(); }); return o; });
}
function pick(r: Record<string, unknown>, keys: string[]): unknown { for (const k of keys) if (r[k] !== undefined && r[k] !== null && String(r[k]).trim() !== "") return r[k]; return null; }
function outOfStock(v: unknown): boolean {
  if (v === false) return true;
  const s = String(v ?? "").trim().toLowerCase().replace(/[\s-]+/g, "_");
  return ["out_of_stock", "false", "no", "0", "discontinued", "sold_out", "hidden"].includes(s);
}
export function feed(body: string, site: URL): Listing[] {
  const t = body.trim();
  let rows: Record<string, unknown>[];
  if (t.startsWith("[") || t.startsWith("{")) {
    let j: any; try { j = JSON.parse(t); } catch { throw new Error("The product list is not valid JSON."); }
    const list = Array.isArray(j) ? j : Array.isArray(j && j.products) ? j.products : Array.isArray(j && j.items) ? j.items : null;
    if (!list) throw new Error("The product list must be a JSON list, or an object with a products list.");
    rows = list.filter((x: unknown) => x && typeof x === "object").map((x: any) => { const o: Record<string, unknown> = {}; for (const k of Object.keys(x)) o[k.toLowerCase()] = x[k]; return o; });
  } else {
    rows = csvRows(t);
    if (!rows.length) throw new Error("The product list is empty, or it is not JSON or CSV with a header row.");
  }
  return rows.slice(0, MAX_ITEMS).map((r) => {
    const link = https(pick(r, ["link", "url", "buy_url", "product_url"]), site);
    let buy: string | null = null;
    if (link) { try { if (onSite(new URL(link), site)) buy = link; } catch { buy = null; } }
    const sale = pick(r, ["sale_price"]);
    return {
      ref: String(pick(r, ["id", "sku", "ref", "item_group_id"]) ?? "").slice(0, 120),
      name: text(pick(r, ["name", "title"]), 160) || "",
      description: text(pick(r, ["description", "summary"])),
      price: feedPrice(sale ?? pick(r, ["price"])),
      photo: https(pick(r, ["photo", "image", "image_link", "image_url"]), site),
      category: text(pick(r, ["category", "product_type", "google_product_category"]), 60),
      buy_url: buy,
      hidden: outOfStock(pick(r, ["available", "availability", "in_stock", "status"])),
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
  } else if (t.kind === "feed") {
    const site = safeBase(t.site), url = safeBase(t.url);
    if (!site || !url || !onSite(url, site)) throw new Error("The product list must be on the shop's own website.");
    out = feed(await getText(f, url.href), new URL(site.origin));
  } else throw new Error("This source needs no sync.");
  return out.filter((x) => x.ref && x.name).slice(0, MAX_ITEMS);
}
