// Tests for supabase/functions/biz-bridge/routes.ts, end to end against real doors on private copies:
// MOZLYT's door (database mozlyt_e2e) and a pretend farm's door (database farm_e2e). The bridge is given each
// business's description exactly as bz_ticket hands it out; it has no business names in its code.
// Run: node --experimental-strip-types tests/bridge/biz_bridge_test.mjs
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { handle, build, Bad } from "../../supabase/functions/biz-bridge/routes.ts";

let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const env = { ...process.env, PGHOST: "/tmp/pgtest", PGPORT: "5499", PGUSER: "postgres" };
const DESC = { mozlyt: JSON.parse(readFileSync("supabase/bridges/mozlyt/description.json", "utf8")), farm: JSON.parse(readFileSync("tests/bridge/farm_description.json", "utf8")) };
const DB = { mozlyt: "mozlyt_e2e", farm: "farm_e2e" };
const KEYS = { mozlyt: "lytmoz-e2e-key-0123456789abcdef0123456789abcdef0123456789", farm: "lytmoz-farm-key-0123456789abcdef0123456789abcdef0123" };
const URLS = { mozlyt: "https://ziaoopnwhmmrtnmeotia.supabase.co", farm: "https://farmtest0000.supabase.co" };
const PG = { int: "bigint", text: "text", uuid: "uuid", bool: "boolean", choice: "text" };
const lit = (v) => v === null || v === undefined ? "null" : "'" + String(typeof v === "object" ? JSON.stringify(v) : v).replace(/'/g, "''") + "'";

// bz_ticket as the database gives it: the described function and argument types (jobs: which parts a person works)
const JOBS = { order: ["mozlyt.orders", "farm.produce_orders"], finance: ["mozlyt.stock_orders"], reception: ["mozlyt.support"], dispatch: ["farm.pickups"], owner: ["*"], none: [] };
function ticket(person) {
  return async (business, part, action) => {
    const j = JOBS[person];
    if (!(j.includes("*") || j.includes(business + "." + part))) throw new Error("You do not have this job. Ask the owner.");
    const d = DESC[business], p = d.parts.find((x) => x.key === part);
    if (!p) throw new Error("That part is not described.");
    let spec;
    if (action === "list") spec = { fn: p.list.fn, args: p.list.args || {}, changes: false };
    else if (action === "summary") spec = { fn: d.summary.fn, args: {}, changes: false, keys: d.parts.filter((x) => j.includes("*") || j.includes(business + "." + x.key)).flatMap((x) => x.summary || []) };
    else { const a = (p.actions || []).find((x) => x.key === action); if (!a) throw new Error("That action is not allowed."); spec = { fn: a.fn, args: a.args || {}, changes: a.changes !== false }; }
    return { business, name: d.name, door_url: URLS[business], door_public_key: "sb_publishable_TEST", actor: { name: person + " person", role: person + " · via Lytmoz HQ", ref: "hq-" + person }, person: "uuid-" + person, spec };
  };
}
// a stand-in for PostgREST on each business's own Supabase: POST /rest/v1/rpc/<fn> with named arguments, as anon
const calls = [];
async function postgrest(url, init) {
  calls.push({ url, init });
  const business = Object.keys(URLS).find((k) => url.startsWith(URLS[k] + "/"));
  if (!business) return { ok: false, status: 404, json: async () => ({ message: "No such host" }) };
  if (init.headers.apikey !== "sb_publishable_TEST") return { ok: false, status: 401, json: async () => ({ message: "Invalid API key" }) };
  const fn = url.split("/rpc/")[1], body = JSON.parse(init.body);
  const types = Object.fromEntries(DESC[business].parts.flatMap((p) => [p.list, ...(p.actions || [])]).filter((x) => x.fn === fn).flatMap((x) => Object.entries(x.args || {}).map(([k, a]) => [k, PG[a.type]])));
  types.p_key = "text"; types.p_actor = "jsonb";
  const args = Object.entries(body).map(([k, v]) => k + " => " + lit(v) + "::" + types[k]).join(", ");
  try {
    const out = execFileSync("psql", ["-d", DB[business], "-At", "-v", "ON_ERROR_STOP=1", "-c", "set role anon; select coalesce(to_jsonb(public." + fn + "(" + args + "))::text, 'null')"], { env, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
    return { ok: true, status: 200, json: async () => JSON.parse(out.trim().split("\n").pop()) };
  } catch (e) {
    const msg = String(e.stderr || "").split("\n")[0].replace(/^ERROR:\s*/, "");
    return { ok: false, status: /42501|switched off|key is wrong|Closed/.test(msg) ? 403 : 400, json: async () => ({ message: msg }) };
  }
}
const sql = (db, q) => execFileSync("psql", ["-d", db, "-At", "-c", q], { env, encoding: "utf8" }).trim();
const records = [], syncs = [];
const deps = (person, extra = {}) => ({ ticket: ticket(person), secret: async (b) => KEYS[b], record: async (...a) => { records.push(a); }, sync: async (...a) => { syncs.push(a); }, fetch: postgrest, ...extra });
const call = (person, business, part, action, args = {}, item) => handle(deps(person), { business, part, action, args, item });

// ---- values are checked against the described types ----
const spec = { fn: "x_fn", changes: true, args: { p_id: { type: "int", from: "id" }, p_s: { type: "choice", choices: ["a", "b"] }, p_t: { type: "text", max: 5, optional: true }, p_u: { type: "uuid", optional: true }, p_b: { type: "bool", optional: true } } };
ok("int from the item, choice, text cut to its length", JSON.stringify(build(spec, { p_s: "a", p_t: "  hello world " }, "42")) === JSON.stringify({ p_id: 42, p_s: "a", p_t: "hello", p_u: null, p_b: null }));
const bad = (args, item) => { try { build(spec, args, item); return ""; } catch (e) { return e instanceof Bad ? e.message : "other"; } };
ok("a choice not described is refused", bad({ p_s: "c" }, "1") === "Choose a valid s.");
ok("a number that is not a whole number is refused", bad({ p_s: "a" }, "1; drop table") === "Check id.");
ok("a bad uuid is refused", bad({ p_s: "a", p_u: "x" }, "1") === "Check u.");
ok("yes/no must be true or false", bad({ p_s: "a", p_b: "yes" }, "1") === "Choose yes or no for b.");
ok("a required value missing is refused", bad({}, "1") === "Fill in s.");
ok("arguments not described are never passed", !("p_evil" in build(spec, { p_s: "a", p_evil: "x" }, "1")));

// ---- MOZLYT ----
let r = await call("order", "mozlyt", "orders", "list", {});
ok("order desk lists MOZLYT orders", r.status === 200 && r.body.data.length === 2, JSON.stringify(r).slice(0, 200));
ok("the call went to MOZLYT's door with MOZLYT's public key", calls.at(-1).url === URLS.mozlyt + "/rest/v1/rpc/lytmoz_orders" && JSON.parse(calls.at(-1).init.body).p_key === KEYS.mozlyt);
ok("an unfiltered list updates the Work Router's cards as complete", JSON.stringify(syncs.at(-1).slice(0, 2)) === '["mozlyt","orders"]' && syncs.at(-1)[3] === true && syncs.at(-1)[2].length === 2);
r = await call("order", "mozlyt", "orders", "list", { p_status: "new" });
ok("a filtered list updates cards without closing others", r.status === 200 && syncs.at(-1)[3] === false);
const yaw = r.body.data.find((o) => o.customer_name === "Yaw").id;
r = await call("order", "mozlyt", "orders", "set", { p_status: "confirmed" }, yaw);
ok("confirming an order through the described action", r.status === 200 && r.body.data.status === "confirmed", JSON.stringify(r));
ok("the worker's name and role went with it", JSON.parse(calls.at(-1).init.body).p_actor.role === "order · via Lytmoz HQ");
ok("HQ records it against the item", JSON.stringify(records.at(-1)) === JSON.stringify(["mozlyt", "orders", "set", "orders/" + yaw, "uuid-order", true, { args: "id=" + yaw + " status=confirmed note=null" }, String(yaw)]), JSON.stringify(records.at(-1)));
ok("MOZLYT records it too", sql("mozlyt_e2e", "select actor_name||'|'||action from public.lytmoz_actions order by id desc limit 1") === "order person|order.confirmed");
r = await call("order", "mozlyt", "orders", "set", { p_status: "cancelled", p_note: "" }, yaw);
ok("MOZLYT's own refusal comes back (cancel without a reason)", r.status === 400 && /Say why/.test(r.body.error), JSON.stringify(r));
ok("and is recorded as not done", records.at(-1)[5] === false);
r = await call("order", "mozlyt", "orders", "set", { p_status: "new" }, yaw);
ok("a step the description does not offer never reaches MOZLYT", r.status === 400 && r.body.error === "Choose a valid status.");
r = await call("order", "mozlyt", "orders", "drop_everything", {}, yaw);
ok("an action the description does not have is refused", r.status === 403);
r = await call("order", "mozlyt", "stock_orders", "list");
ok("the order desk cannot open franchise stock orders", r.status === 403 && /do not have this job/.test(r.body.error));
r = await call("finance", "mozlyt", "stock_orders", "list", { p_status: "pending" });
const ms = r.body.data[0].id;
r = await call("finance", "mozlyt", "stock_orders", "decide", { p_confirm: true }, ms);
ok("finance confirms a franchise order through MOZLYT's own confirm", r.status === 200 && r.body.data === "confirmed" && sql("mozlyt_e2e", "select capital_amount::int from public.profiles where full_name='Kojo'") === "1000", JSON.stringify(r));
r = await call("reception", "mozlyt", "support", "list");
ok("reception lists chats; a waiting chat says so", r.status === 200 && r.body.data[0].waiting === true && r.body.data[0].name === "Kwame Buyer", JSON.stringify(r).slice(0, 200));
const who = r.body.data[0].user_id;
r = await call("reception", "mozlyt", "support", "reply", { p_body: "  It leaves today.  " }, who);
ok("replying; the conversation comes back with the reply in it", r.status === 200 && sql("mozlyt_e2e", "select body from public.support_messages where from_admin") === "It leaves today." && r.body.data.at(-1).body === "It leaves today." && r.body.data.at(-1).from_admin === true, JSON.stringify(r).slice(0, 200));
r = await call("reception", "mozlyt", "support", "list");
ok("once answered, the chat is no longer waiting (its card will close)", r.body.data[0].waiting === false);
r = await call("reception", "mozlyt", "support", "reply", { p_body: "   " }, who);
ok("an empty reply is stopped", r.status === 400 && r.body.error === "Fill in body.");
r = await call("reception", "mozlyt", "support", "summary");
ok("reception's counts show chats only", r.status === 200 && JSON.stringify(Object.keys(r.body.data)) === '["chats_unread"]', JSON.stringify(r));

// ---- the farm: a business HQ has never seen, taken on from its description alone ----
r = await call("order", "farm", "produce_orders", "list");
ok("the same order desk lists the farm's produce orders", r.status === 200 && r.body.data.length === 2 && r.body.data[0].buyer === "Adwoa Market Stall", JSON.stringify(r).slice(0, 200));
ok("through the farm's own door and key", calls.at(-1).url === URLS.farm + "/rest/v1/rpc/farm_orders" && JSON.parse(calls.at(-1).init.body).p_key === KEYS.farm);
r = await call("order", "farm", "produce_orders", "step", { p_step: "packed" }, "1");
ok("moving a produce order with the farm's own words", r.status === 200 && r.body.data.stage === "packed", JSON.stringify(r));
ok("the farm records who did it", sql("farm_e2e", "select who||'|'||what from public.farm_log order by id desc limit 1") === "order person (order · via Lytmoz HQ)|order 1 packed");
r = await call("order", "farm", "produce_orders", "step", { p_step: "packed" }, "1");
ok("the farm's own rule refusals come back", r.status === 400 && /Cannot go from packed to packed/.test(r.body.error), JSON.stringify(r));
r = await call("order", "farm", "pickups", "list");
ok("the order desk cannot see pickups (that is dispatch)", r.status === 403);
r = await call("dispatch", "farm", "pickups", "move", { p_state: "on_the_way", p_rider: "Kojo" }, "PK-1");
ok("dispatch moves a pickup, text id from the item", r.status === 200 && sql("farm_e2e", "select state||'|'||rider from public.pickups where code='PK-1'") === "on_the_way|Kojo", JSON.stringify(r));

// ---- closed doors and missing set-up ----
sql("farm_e2e", "update public.farm_link set enabled = false");
r = await call("order", "farm", "produce_orders", "list");
ok("when the farm shuts its door, HQ says so", r.status === 403, JSON.stringify(r));
sql("farm_e2e", "update public.farm_link set enabled = true");
r = await handle(deps("order", { secret: async () => null }), { business: "mozlyt", part: "orders", action: "list" });
ok("no key yet: a clear message", r.status === 503 && /not set up/.test(r.body.error));
r = await handle(deps("order"), { business: "mozlyt", part: "../x", action: "list" });
ok("odd names are refused before anything else", r.status === 400 && r.body.error === "Unknown job.");
const fnCount = (db, fns) => fns.every((fn) => sql(db, "select count(*) from pg_proc where proname='" + fn + "'") === "1");
ok("every door function in both descriptions exists in that business's door", ["mozlyt", "farm"].every((b) => fnCount(DB[b], DESC[b].parts.flatMap((p) => [p.list.fn, ...(p.actions || []).map((a) => a.fn)]).concat(DESC[b].summary ? [DESC[b].summary.fn] : []))));
ok("the bridge's code names no business", !/mozlyt|farm|lytmoz_/i.test(readFileSync("supabase/functions/biz-bridge/routes.ts", "utf8").replace(/^\/\/.*$/gm, "")));

console.log(`${pass} of ${pass + fail} passed`);
process.exit(fail ? 1 : 0);
