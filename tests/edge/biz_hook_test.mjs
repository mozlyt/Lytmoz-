// Tests for supabase/functions/biz-hook/logic.ts. The door is the real MOZLYT door on a private copy (database fm_mz,
// built as tests/README.md says), and the cards go into a private copy of HQ (database fm_hq) through the real wr_sync,
// so the franchise manager routing runs for real. Both databases are throw-away; rows written here are not rolled back.
// Run: node --experimental-strip-types --no-warnings tests/edge/biz_hook_test.mjs
import { execFileSync } from "node:child_process";
import { handle } from "../../supabase/functions/biz-hook/logic.ts";

let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const sql = (db, q) => execFileSync("psql", ["-h", "/var/run/postgresql", "-U", "postgres", "-d", db, "-At", "-v", "ON_ERROR_STOP=1"], { input: q, encoding: "utf8" }).trim();
const HOOK = "k-0123456789012345678901234567890123456789-chat";   // the key the HQ stand-in's fingerprint matches
const DOOR = "door-e2e-key-0123456789-0123456789-0123456789-abcd";
const req = (body, key = HOOK, method = "POST") => new Request("https://x/functions/v1/biz-hook", { method, headers: { "Content-Type": "application/json", "x-hook-key": key }, body: method === "POST" ? JSON.stringify(body) : undefined });
const calls = [];
const deps = {
  hookOk: async (b, k) => sql("fm_hq", `select public.bz_hook_ok('${b}', '${k.replace(/'/g, "''")}')`) === "t",
  part: async (b, p) => { const r = sql("fm_hq", `select coalesce(public.bz_hook_part('${b}','${p}')::text,'')`); return r ? JSON.parse(r) : null; },
  secret: async () => DOOR,
  sync: async (b, p, items) => Number(sql("fm_hq", `select public.wr_sync('${b}','${p}', $j$${JSON.stringify(items)}$j$::jsonb, true)`)),
  fetch: async (url, init) => { // the MOZLYT door, called the way PostgREST would: /rest/v1/rpc/<fn> with JSON arguments
    calls.push(url); const fn = url.split("/rpc/")[1], a = JSON.parse(init.body);
    try { const out = sql("fm_mz", `select public.${fn}('${String(a.p_key).replace(/'/g, "''")}', ${a.p_status == null ? "null" : `'${a.p_status}'`})::text`); return { ok: true, status: 200, json: async () => JSON.parse(out) }; }
    catch (e) { return { ok: false, status: 400, json: async () => ({ message: String(e.stderr || e.message).split("\n")[0] }) }; }
  },
};

// setup: the MOZLYT door with a franchise and a request; HQ with that franchise and Ama as its manager
sql("fm_mz", `update public.lytmoz_link set key_hash = encode(sha256(convert_to('${DOOR}','UTF8')),'hex'), enabled = true;
 insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000ff01','gh@mozlyt.test') on conflict do nothing;
 insert into public.profiles (id, full_name, store_name, franchise, franchise_country, franchise_code) values ('00000000-0000-0000-0000-00000000ff01','Kojo','MOZLYT GH',true,'GH','19285D') on conflict (id) do nothing;
 insert into public.marketing_requests (franchise_id, service_title, what_to_promote) values ('00000000-0000-0000-0000-00000000ff01','Advertising for your recruit link','My recruit link');`);
sql("fm_hq", `insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-000000000d01','Ama Mensah','s1@example.com','staff') on conflict do nothing;
 insert into public.staff (profile_id) values ('00000000-0000-0000-0000-000000000d01') on conflict do nothing;
 insert into public.permission_grants (permission, profile_id) values ('content.manage','00000000-0000-0000-0000-000000000d01');
 select public.wr_sync('mozlyt','franchises',$j$[{"id":"00000000-0000-0000-0000-00000000ff01","name":"MOZLYT GH","code":"19285D","country":"GH","status":"active"}]$j$::jsonb,true);
 update public.hq_partners set manager_id = '00000000-0000-0000-0000-000000000d01' where connected_ref = '00000000-0000-0000-0000-00000000ff01';`);

let r = await handle(req({ business: "mozlyt", part: "marketing" }, "wrong-key-0123456789012345678901234567890123"), deps);
ok("a wrong key is refused", r.status === 401);
ok("and nothing was read from the door", calls.length === 0);
r = await handle(req({ business: "mozlyt", part: "marketing" }, HOOK, "GET"), deps);
ok("only POST", r.status === 405);
r = await handle(req({ business: "MOZLYT; drop", part: "marketing" }), deps);
ok("a malformed business name is refused before the key is checked", r.status === 400);
r = await handle(req({ business: "mozlyt", part: "orders" }), deps);
ok("a part that does not belong to a franchise is skipped", r.status === 200 && (await r.json()).skipped);
r = await handle(req({ business: "mozlyt", part: "marketing" }), deps);
const body = await r.json();
ok("the right key reads the marketing list from the door and syncs it", r.status === 200 && body.ok && body.items >= 1, JSON.stringify(body));
ok("it called MOZLYT's own list function", calls.some((u) => u === "https://ziaoopnwhmmrtnmeotia.supabase.co/rest/v1/rpc/lytmoz_marketing_requests"), calls.join());
ok("the card went straight to the franchise's manager", sql("fm_hq", `select assigned_to from public.wr_cards where part='marketing' order by id desc limit 1`) === "00000000-0000-0000-0000-000000000d01");
ok("and she has a phone alert waiting", sql("fm_hq", `select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-000000000d01' and title like 'New from MOZLYT GH:%'`) === "1");
r = await handle(req({ business: "mozlyt", part: "marketing" }), deps);
ok("a second call for the same request does not alert twice", sql("fm_hq", `select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-000000000d01' and title like 'New from MOZLYT GH:%'`) === "1");
const bad = { ...deps, secret: async () => "wrong-door-key-0123456789-0123456789-0123456789" };
r = await handle(req({ business: "mozlyt", part: "marketing" }), bad);
ok("if the door refuses its key, HQ says so and changes nothing", r.status === 502, String(r.status));

console.log(`${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
