// biz-hook: a connected business tells HQ that something a franchise sent (a request, a stock order) needs HQ now.
// HQ checks the business's hook key, reads that part's latest list through the business's door, and keeps the Work
// Router's cards in step (wr_sync). The database then gives each new card to the franchise's manager and sends the
// phone alert (fm_route). Nothing in the call is trusted beyond "look at this part again": the list comes from the door.
// For customer orders it also hands the list to ou_queue, which emails buyers about new stages when switched on.
// Two parts are never work (1 Jan 2027): "products" (the head-office product list) keeps Inventory's products in step,
// and "stock_out" (confirmed franchise stock orders) takes head-office stock out. They skip the Work Router.
export type Deps = {
  hookOk: (business: string, key: string) => Promise<boolean>;
  part: (business: string, part: string) => Promise<{ door_url: string; door_public_key: string | null; fn: string; name: string } | null>;
  secret: (business: string) => Promise<string | null>;
  sync: (business: string, part: string, items: unknown[]) => Promise<number>;
  fetch: (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{ ok: boolean; status: number; json(): Promise<any> }>;
  // Order updates for buyers: the database queues an email for each new stage of an order (only when the owner has
  // switched them on for that business). A failure here never stops the cards from syncing.
  orderUpdates?: (business: string, items: unknown[]) => Promise<number>;
  // Head-office stock in Inventory: keep the linked products in step, and take confirmed franchise stock orders out.
  stock?: { products: (business: string, items: unknown[]) => Promise<number>; stockOut: (business: string, items: unknown[]) => Promise<number> };
};
const STOCK_PARTS: Record<string, "products" | "stockOut"> = { products: "products", stock_out: "stockOut" };
const NAME = /^[a-z][a-z0-9_]{1,62}$/;
function json(body: unknown, status = 200) { return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } }); }

export async function handle(req: Request, d: Deps): Promise<Response> {
  if (req.method !== "POST") return json({ error: "Use POST" }, 405);
  let body: any; try { body = await req.json(); } catch { return json({ error: "Bad request" }, 400); }
  const business = String(body?.business || ""), part = String(body?.part || "");
  if (!/^[a-z0-9_]{2,30}$/.test(business) || !/^[a-z_]{2,40}$/.test(part)) return json({ error: "Bad request" }, 400);
  const key = (req.headers.get("x-hook-key") || "").trim();
  let ok = false;
  try { ok = !!key && await d.hookOk(business, key); } catch { return json({ error: "Could not check the key" }, 503); }
  if (!ok) return json({ error: "Wrong key" }, 401);
  const p = await d.part(business, part);
  if (!p || !NAME.test(p.fn || "")) return json({ skipped: "not a part HQ routes" });
  if (!p.door_public_key) return json({ error: p.name + " is not set up yet." }, 503);
  const secret = await d.secret(business);
  if (!secret) return json({ error: p.name + " is not set up yet." }, 503);
  const r = await d.fetch(p.door_url + "/rest/v1/rpc/" + p.fn, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: p.door_public_key, Authorization: "Bearer " + p.door_public_key },
    body: JSON.stringify({ p_key: secret, p_status: null }),
  });
  let data: any = null; try { data = await r.json(); } catch { data = null; }
  if (!r.ok || !Array.isArray(data)) return json({ error: (data && data.message) || p.name + " did not answer." }, 502);
  const sp = STOCK_PARTS[part];
  if (sp) {
    if (!d.stock) return json({ skipped: "stock is not set up here" });
    const changed = await d.stock[sp](business, data);
    return json({ ok: true, items: data.length, stock: changed });
  }
  const n = await d.sync(business, part, data);
  let updates = 0;
  if (part === "orders" && d.orderUpdates) { try { updates = await d.orderUpdates(business, data); } catch { updates = 0; } }
  return json({ ok: true, items: n, order_updates: updates });
}
