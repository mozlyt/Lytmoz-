// MOZLYT deliveries in Shipping & Delivery (1 Jan 2027): source checks of the MOZLYT door part, the HQ migration and
// where the work shows in HQ.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const read = (p) => readFile(new URL(p, import.meta.url), "utf8");

test("Deliveries door: every function checks the door key, and only the three door functions are open to callers", async () => {
  const sql = await read("../supabase/bridges/mozlyt/deliveries-desk.sql");
  assert.match(sql, /MIGRATION FOR THE MOZLYT DATABASE/);
  assert.doesNotMatch(sql, /\bdrop (table|function|column)\b/i);
  for (const fn of ["lytmoz_deliveries", "lytmoz_delivery_send", "lytmoz_delivery_handled"]) {
    const at = sql.indexOf("function public." + fn + "(");
    assert.ok(at > 0, fn + " exists");
    assert.match(sql.slice(at, sql.indexOf("end $$;", at)), /perform public\.lytmoz_open\(p_key\);/, fn + " checks the key");
  }
  const grant = sql.slice(sql.indexOf("grant execute"));
  assert.doesNotMatch(grant, /lytmoz_delivery_(row|needs|note|desk_notify)\(/);
  assert.match(sql, /revoke all on function public\.lytmoz_delivery_needs\(public\.deliveries\)/);
});

test("Deliveries door: sending keeps the franchise page's checks, and HQ cannot cancel", async () => {
  const sql = await read("../supabase/bridges/mozlyt/deliveries-desk.sql");
  const send = sql.slice(sql.indexOf("function public.lytmoz_delivery_send("), sql.indexOf("end $$;", sql.indexOf("function public.lytmoz_delivery_send(")));
  assert.match(send, /d\.status not in \('new', 'offered', 'accepted', 'to_pickup'\)/);
  assert.match(send, /coalesce\(d\.fee, 0\) <= 0/);
  assert.match(send, /r\.franchise_id = d\.franchise_id and r\.status = 'approved'/);
  assert.match(send, /if many > 1 then raise exception/);
  assert.match(send, /lytmoz_log\(p_actor, 'delivery\.sent_to_rider'/);
  assert.doesNotMatch(sql, /status = 'cancelled' where|set status = 'cancelled'/);
  const handled = sql.slice(sql.indexOf("function public.lytmoz_delivery_handled("));
  assert.match(handled, /if d\.issue is null then raise exception/);
  assert.match(handled, /char_length\(t\) < 3/);
});

test("Deliveries door: the notice to HQ never blocks a delivery and fires only on real changes", async () => {
  const sql = await read("../supabase/bridges/mozlyt/deliveries-desk.sql");
  assert.match(sql, /exception when others then raise warning 'notice to HQ not sent/);
  assert.match(sql, /new\.status is not distinct from old\.status and \(new\.issue is null\) = \(old\.issue is null\)/);
  assert.match(sql, /after insert or update of status, issue on public\.deliveries/);
  assert.match(sql, /'part', 'deliveries'/);
});

test("HQ: MOZLYT's description and the migration agree, and the work opens Shipping & Delivery", async () => {
  const desc = JSON.parse(await read("../supabase/bridges/mozlyt/description.json"));
  const part = desc.parts.find((p) => p.key === "deliveries");
  assert.ok(part, "the description has the deliveries part");
  assert.equal(part.kind, "deliveries");
  assert.deepEqual(part.item.open, { field: "needs_person", in: ["true"] });
  assert.deepEqual(part.actions.map((a) => a.key), ["send", "handled"]);
  const mig = await read("../supabase/migrations/20270101080000_mozlyt_deliveries.sql");
  const inMig = JSON.parse(mig.slice(mig.indexOf("$json$") + 6, mig.lastIndexOf("$json$")));
  assert.deepEqual(inMig, part);
  assert.match(mig, /when 66 then 'shippingdelivery'/);
  assert.doesNotMatch(mig, /\bdrop (table|function|column)\b/i);
  const html = await read("../admin.html");
  assert.match(html, /<div id="sd-cw" class="stack" style="gap:14px"><\/div><div id="sd-root"/);
  assert.match(html, /tab === 'shippingdelivery' && window\.LZWork\) LZWork\.mount\(\$\('sd-cw'\), 66, \{ quiet: true/);
});
