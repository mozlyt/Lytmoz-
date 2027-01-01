// biz-hook hands MOZLYT's head-office product list and confirmed franchise stock orders to Inventory, never to the Work
// Router (1 Jan 2027), with pretend parts (no database, no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/biz_hook_stock_test.mjs
import { handle } from "../../supabase/functions/biz-hook/logic.ts";
let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const req = (body, key = "k") => new Request("https://x/functions/v1/biz-hook", { method: "POST", headers: { "Content-Type": "application/json", "x-hook-key": key }, body: JSON.stringify(body) });
const list = [{ id: 7, name: "Massage gun", status: "available", wholesale: 150, work: false }];
const make = (seen, opts = {}) => ({
  hookOk: async (b, k) => k === "k",
  part: async (b, p) => ({ door_url: "https://door", door_public_key: "pk", fn: "lytmoz_" + p, name: "MOZLYT" }),
  secret: async () => "s",
  sync: async (b, p, items) => { seen.push(["sync", p]); return items.length; },
  fetch: async (url) => { seen.push(["fetch", url]); return { ok: true, status: 200, json: async () => list }; },
  ...(opts.noStock ? {} : { stock: {
    products: async (b, items) => { seen.push(["products", b, items]); return 1; },
    stockOut: async (b, items) => { seen.push(["stockOut", b, items]); return 2; } } }),
});
{ const seen = []; const r = await (await handle(req({ business: "mozlyt", part: "products" }), make(seen))).json();
  ok("products: the door list goes to Inventory", seen.some((x) => x[0] === "products" && x[1] === "mozlyt" && x[2][0].id === 7), JSON.stringify(seen));
  ok("products: never to the Work Router", !seen.some((x) => x[0] === "sync"));
  ok("products: reads lytmoz_products through the door", seen.some((x) => x[0] === "fetch" && x[1] === "https://door/rest/v1/rpc/lytmoz_products"));
  ok("products: answer counts changes", r.ok && r.stock === 1 && r.items === 1, JSON.stringify(r)); }
{ const seen = []; const r = await (await handle(req({ business: "mozlyt", part: "stock_out" }), make(seen))).json();
  ok("stock_out: goes to the stock-out step", seen.some((x) => x[0] === "stockOut") && !seen.some((x) => x[0] === "sync") && r.stock === 2); }
{ const seen = []; await handle(req({ business: "mozlyt", part: "deliveries" }), make(seen));
  ok("other parts still go to the Work Router only", seen.some((x) => x[0] === "sync") && !seen.some((x) => x[0] === "products" || x[0] === "stockOut")); }
{ const seen = []; const res = await handle(req({ business: "mozlyt", part: "products" }, "bad"), make(seen));
  ok("a wrong hook key changes nothing", res.status === 401 && seen.length === 0); }
{ const seen = []; const r = await (await handle(req({ business: "mozlyt", part: "products" }), make(seen, { noStock: true }))).json();
  ok("without the stock step the list is skipped, not made into cards", r.skipped && !seen.some((x) => x[0] === "sync")); }
console.log(pass + " passed, " + fail + " failed"); if (fail) process.exit(1);
