// Entry-point tests for supabase/functions/market-sync/index.ts (a person syncing; the daily run), with a stand-in database.
// Run: sh tests/edge/market-sync-entry/run.sh
const log = (globalThis.__log = globalThis.__log || []);
let handler; globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: "https://hq.supabase.co", SUPABASE_ANON_KEY: "anon", SUPABASE_SERVICE_ROLE_KEY: "svc" })[k] }, serve: (h) => { handler = h; } };
const TOK = "a".repeat(64);
globalThis.fetch = async (u, i) => ({ ok: true, status: 200, text: async () => JSON.stringify(u.includes("provider_service_list") ? ["Shiatsu massage"] : [{ id: 1, name: "Mat" }]) });
const T1 = { source: 7, kind: "connected", door_url: "https://abc.supabase.co", public_key: "k", fn: "get_x", map: { id: "id", name: "name" }, buy_url: "https://m.com/s.html?p={id}", by: "Efe Shop" };
globalThis.__rpc = (fn, a, key, auth) => {
  if (fn === "mk_cron_ok") return { data: a.token === TOK };
  if (fn === "mk_sync_due") return { data: [{ ...T1, by: "Daily sync" }, { source: 8, kind: "skip", reason: "no key", by: "Daily sync" }] };
  if (fn === "mk_sync_ticket") return auth === "Bearer good" ? { data: T1 } : { data: null, error: { message: "permission denied for function mk_sync_ticket" } };
  if (fn === "mk_sync_record") return { data: { ok: a.ok_, seen: a.items.length, added: a.items.length, gone: 0 } };
  return { error: { message: "unexpected " + fn } };
};
await import(process.argv[2]);
let pass = 0, fail = 0; const ok = (n, c, i = "") => { c ? pass++ : (fail++, console.log("FAIL", n, i)); };
const call = (h, b) => handler(new Request("https://hq.supabase.co/functions/v1/market-sync", { method: "POST", headers: { "content-type": "application/json", ...h }, body: JSON.stringify(b) }));
let r = await call({}, { source: 7 }); ok("signed out: 401", r.status === 401);
r = await call({ "x-market-cron": "wrong" }, { scheduled: true }); ok("daily run with a wrong token: 401", r.status === 401);
ok("and nothing was read", !log.some((x) => x.fn === "mk_sync_due"));
log.length = 0; r = await call({ "x-market-cron": TOK }, { scheduled: true }); let j = await r.json();
ok("daily run with the token reads what is due", r.status === 200 && j.ran === 2, JSON.stringify(j));
const rec = log.filter((x) => x.fn === "mk_sync_record");
ok("records each, named Daily sync, with the service key", rec.length === 2 && rec.every((x) => x.args.by_ === "Daily sync" && x.key === "svc"));
ok("a skipped source is recorded as failed with its reason", rec[1].args.sid === 8 && rec[1].args.ok_ === false && rec[1].args.error_ === "no key");
ok("items carry their own links", rec[0].args.items[0].buy_url === "https://m.com/s.html?p=1", JSON.stringify(rec[0].args.items));
log.length = 0; r = await call({ Authorization: "Bearer bad" }, { source: 7 }); ok("a person without access: 403", r.status === 403);
log.length = 0; r = await call({ Authorization: "Bearer good" }, { source: 7 }); j = await r.json();
ok("a person with access syncs", r.status === 200 && j.seen === 1);
ok("the ticket is asked as that person; the record says who", log[0].fn === "mk_sync_ticket" && log[0].auth === "Bearer good" && log[1].args.by_ === "Efe Shop");
r = await call({ Authorization: "Bearer good" }, { source: "x" }); ok("a bad source id: 400", r.status === 400);
console.log(`${pass} of ${pass + fail} passed`); process.exit(fail ? 1 : 0);
