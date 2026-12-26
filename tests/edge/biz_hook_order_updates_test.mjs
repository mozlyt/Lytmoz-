// biz-hook hands customer orders to ou_queue (order updates for buyers), with pretend parts (no database, no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/biz_hook_order_updates_test.mjs
import { handle } from "../../supabase/functions/biz-hook/logic.ts";
let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const req = (body) => new Request("https://x/functions/v1/biz-hook", { method: "POST", headers: { "Content-Type": "application/json", "x-hook-key": "k" }, body: JSON.stringify(body) });
const list = [{ id: 7, status: "new", customer_email: "ama@example.com", created_at: "2026-12-27T10:00:00Z" }];
const make = (seen, opts = {}) => ({
  hookOk: async () => true,
  part: async (b, p) => ({ door_url: "https://door", door_public_key: "pk", fn: "lytmoz_" + p, name: "MOZLYT" }),
  secret: async () => "s",
  sync: async (b, p, items) => items.length,
  fetch: async () => ({ ok: true, status: 200, json: async () => list }),
  orderUpdates: async (b, items) => { seen.push([b, items]); if (opts.fail) throw new Error("db down"); return 1; },
});
{ const seen = []; const r = await (await handle(req({ business: "mozlyt", part: "orders" }), make(seen))).json();
  ok("orders: the list goes to ou_queue", seen.length === 1 && seen[0][0] === "mozlyt" && seen[0][1][0].id === 7);
  ok("orders: answer counts the updates", r.ok && r.items === 1 && r.order_updates === 1); }
{ const seen = []; const r = await (await handle(req({ business: "mozlyt", part: "bookings" }), make(seen))).json();
  ok("other parts: no order updates", seen.length === 0 && r.order_updates === 0); }
{ const seen = []; const r = await (await handle(req({ business: "mozlyt", part: "orders" }), make(seen, { fail: true }))).json();
  ok("a failure in order updates never stops the cards", r.ok && r.items === 1 && r.order_updates === 0); }
console.log(pass + " passed, " + fail + " failed"); if (fail) process.exit(1);
