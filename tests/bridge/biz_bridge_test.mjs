// Tests for supabase/functions/biz-bridge/routes.ts. The "MOZLYT" it talks to is the real door
// (supabase/bridges/mozlyt/door.sql) on a private copy (database mozlyt_e2e), called the way PostgREST calls it.
// Run: node --experimental-strip-types tests/bridge/biz_bridge_test.mjs
import { execFileSync } from "node:child_process";
import { handle, ROUTES } from "../../supabase/functions/biz-bridge/routes.ts";

let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const KEY = "lytmoz-e2e-key-0123456789abcdef0123456789abcdef0123456789";
const env = { ...process.env, PGHOST: "/tmp/pgtest", PGPORT: "5499", PGUSER: "postgres" };
const TYPES = { p_key: "text", p_status: "text", p_note: "text", p_id: "bigint", p_confirm: "boolean", p_user: "uuid", p_body: "text", p_actor: "jsonb" };
const lit = (v) => v === null || v === undefined ? "null" : "'" + String(typeof v === "object" ? JSON.stringify(v) : v).replace(/'/g, "''") + "'";
// a stand-in for PostgREST: POST /rest/v1/rpc/<fn> with named arguments, run as the anon role
const calls = [];
async function postgrest(url, init) {
  calls.push({ url, init });
  const fn = url.split("/rpc/")[1];
  const body = JSON.parse(init.body);
  if (init.headers.apikey !== "sb_publishable_TEST") return { ok: false, status: 401, json: async () => ({ message: "Invalid API key" }) };
  const args = Object.entries(body).map(([k, v]) => k + " => " + lit(v) + "::" + TYPES[k]).join(", ");
  try {
    const out = execFileSync("psql", ["-d", "mozlyt_e2e", "-At", "-v", "ON_ERROR_STOP=1", "-c", "set role anon; select coalesce(to_jsonb(public." + fn + "(" + args + "))::text, 'null')"], { env, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
    const line = out.trim().split("\n").pop();
    return { ok: true, status: 200, json: async () => JSON.parse(line) };
  } catch (e) {
    const msg = String(e.stderr || "").replace(/^ERROR:\s*/m, "").split("\n")[0].replace(/^ERROR:\s*/, "");
    return { ok: false, status: /42501|switched off|key is wrong/.test(msg) ? 403 : 400, json: async () => ({ message: msg }) };
  }
}
const sql = (q) => execFileSync("psql", ["-d", "mozlyt_e2e", "-At", "-c", q], { env, encoding: "utf8" }).trim();
const records = [];
function deps(person) {
  const jobs = { order: ["orders"], finance: ["stock_orders"], reception: ["support"], owner: ["orders", "stock_orders", "support"], none: [] }[person];
  return {
    ticket: async (b, p, a) => { if (!jobs.includes(p)) throw new Error("You do not have this job in MOZLYT. Ask the owner."); return { business: b, name: "MOZLYT", door_url: "https://ziaoopnwhmmrtnmeotia.supabase.co", door_public_key: "sb_publishable_TEST", actor: { name: person + " person", role: person + " · via Lytmoz HQ", ref: "hq-" + person }, person: "uuid-" + person }; },
    parts: async () => jobs.map((p) => ({ business: "mozlyt", part: p })),
    secret: async () => KEY,
    record: async (...a) => { records.push(a); },
    fetch: postgrest,
  };
}
const call = (person, part, action, args) => handle(deps(person), { business: "mozlyt", part, action, args });

// ---- orders ----
let r = await call("order", "orders", "list", { status: "new" });
ok("order desk lists new MOZLYT orders", r.status === 200 && r.body.data.length === 2 && r.body.data[0].customer_name === "Abena", JSON.stringify(r).slice(0, 200));
ok("the request went to MOZLYT's door with its public key, never HQ's", calls.at(-1).url === "https://ziaoopnwhmmrtnmeotia.supabase.co/rest/v1/rpc/lytmoz_orders" && calls.at(-1).init.headers.apikey === "sb_publishable_TEST");
ok("the key is sent to the door only, in the body", JSON.parse(calls.at(-1).init.body).p_key === KEY);
const yaw = r.body.data[1].id;
r = await call("order", "orders", "set", { id: yaw, status: "confirmed" });
ok("confirming an order", r.status === 200 && r.body.data.status === "confirmed", JSON.stringify(r));
ok("the worker's name and role went with it", JSON.parse(calls.at(-1).init.body).p_actor.role === "order · via Lytmoz HQ");
ok("HQ records it", JSON.stringify(records.at(-1)) === JSON.stringify(["mozlyt", "orders", "set:confirmed", "orders/" + yaw, "uuid-order", true, {}]), JSON.stringify(records.at(-1)));
ok("MOZLYT records it too, with the worker's name", sql("select actor_name||'|'||action from public.lytmoz_actions order by id desc limit 1") === "order person|order.confirmed");
r = await call("order", "orders", "set", { id: yaw, status: "cancelled", note: "" });
ok("cancelling without a reason: MOZLYT's own refusal comes back", r.status === 400 && /Say why/.test(r.body.error), JSON.stringify(r));
ok("a refused action is recorded as not done", records.at(-1)[5] === false && /Say why/.test(records.at(-1)[6].error));
r = await call("order", "orders", "set", { id: yaw, status: "new" });
ok("a step HQ does not offer is stopped before MOZLYT is asked", r.status === 400 && r.body.error === "Unknown step.");
r = await call("order", "orders", "set", { id: "abc", status: "paid" });
ok("a bad order number is stopped", r.status === 400 && r.body.error === "Choose an order.");
r = await call("order", "orders", "list", { status: "lost" });
ok("an unknown status is stopped", r.status === 400);
r = await call("order", "orders", "drop", {});
ok("an unknown job is refused", r.status === 400 && r.body.error === "Unknown job.");
r = await call("order", "stock_orders", "list", {});
ok("the order desk cannot open franchise stock orders", r.status === 403 && /do not have this job/.test(r.body.error));
r = await call("order", "support", "threads", {});
ok("or customer chats", r.status === 403);

// ---- franchise stock orders ----
r = await call("finance", "stock_orders", "list", { status: "pending" });
ok("finance sees the pending franchise order", r.status === 200 && r.body.data[0].reference === "MS200A");
const ms = r.body.data[0].id;
r = await call("finance", "stock_orders", "decide", { id: ms, confirm: "yes" });
ok("confirm must be a clear yes or no", r.status === 400 && r.body.error === "Choose confirm or reject.");
r = await call("finance", "stock_orders", "decide", { id: ms, confirm: true });
ok("confirming through MOZLYT's own confirm", r.status === 200 && r.body.data === "confirmed", JSON.stringify(r));
ok("the franchise's capital is credited in MOZLYT", sql("select capital_amount::int from public.profiles where full_name='Kojo'") === "1000");
ok("recorded as confirm", records.at(-1)[2] === "decide:confirm");

// ---- chats ----
r = await call("reception", "support", "threads", {});
ok("reception sees the customer's chat", r.status === 200 && r.body.data[0].name === "Kwame Buyer" && r.body.data[0].unread === 1, JSON.stringify(r).slice(0, 200));
const who = r.body.data[0].user_id;
r = await call("reception", "support", "thread", { user: who });
ok("opening it shows the messages and marks them read", r.status === 200 && r.body.data.length === 1 && sql("select count(*) from public.support_messages where not seen") === "0");
r = await call("reception", "support", "reply", { user: who, body: "  It leaves today.  " });
ok("replying", r.status === 200 && sql("select body from public.support_messages where from_admin") === "It leaves today.");
r = await call("reception", "support", "reply", { user: who, body: "   " });
ok("an empty reply is stopped", r.status === 400 && r.body.error === "Write a reply first.");
r = await call("reception", "support", "reply", { user: "not-a-uuid", body: "hi" });
ok("a bad conversation id is stopped", r.status === 400);

// ---- badges ----
r = await call("reception", null, "summary", {});
ok("reception's badge counts show chats only", r.status === 200 && JSON.stringify(Object.keys(r.body)) === JSON.stringify(["chats_unread"]), JSON.stringify(r));
r = await call("owner", null, "summary", {});
ok("the owner sees every count", r.status === 200 && r.body.orders_new === 1 && r.body.stock_orders_pending === 0 && "chats_unread" in r.body, JSON.stringify(r));
r = await call("none", null, "summary", {});
ok("someone with no jobs gets no counts", r.status === 403);

// ---- door closed ----
sql("update public.lytmoz_link set enabled = false");
r = await call("order", "orders", "list", {});
ok("when MOZLYT switches its door off, HQ says so", r.status === 403 && /switched off/.test(r.body.error), JSON.stringify(r));
sql("update public.lytmoz_link set enabled = true");
r = await handle({ ...deps("order"), secret: async () => null }, { business: "mozlyt", part: "orders", action: "list", args: {} });
ok("no key yet: a clear message", r.status === 503 && /not set up/.test(r.body.error));
r = await handle(deps("order"), { business: "acme", part: "orders", action: "list" });
ok("an unknown business is refused", r.status === 400);
ok("every door function the routes use exists in MOZLYT's door", Object.values(ROUTES.mozlyt).flatMap((p) => Object.values(p).map((x) => x.fn)).every((fn) => sql("select count(*) from pg_proc where proname='" + fn + "'") === "1"));

console.log(`${pass} of ${pass + fail} passed`);
process.exit(fail ? 1 : 0);
