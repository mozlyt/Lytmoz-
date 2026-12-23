// Tests for supabase/functions/site-domain/domain.ts with a pretend Cloudflare and internet (no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/site_domain_test.mjs
import { runDomain, cnameOf, forwards, padlock, safeHost } from "../../supabase/functions/site-domain/domain.ts";

let pass = 0, fail = 0;
const ok = (name, cond, info = "") => { if (cond) pass++; else { fail++; console.log("FAIL", name, info); } };
const ACC = "acc123", KEY = "tok";
const P = "https://api.cloudflare.com/client/v4/accounts/acc123/pages/projects/ama-bakes";
function net(routes, log = []) {
  return async (url, init = {}) => {
    const m = (init.method || "GET") + " " + url; log.push(m);
    let r = routes[m] ?? routes[url];
    if (typeof r === "function") r = r(init);
    if (r === "down") throw new Error("connection refused");
    if (!r) return { ok: false, status: 404, json: async () => ({ success: false, errors: [{ code: 8000007, message: "not found" }] }), headers: { get: () => null } };
    const st = r.status || 200;
    return { ok: st < 400, status: st, json: async () => r.body ?? {}, headers: { get: (n) => (n.toLowerCase() === "location" ? r.location || null : null) } };
  };
}
const project = { body: { success: true, result: { name: "ama-bakes", subdomain: "ama-bakes-7x2.pages.dev" } } };
const domain = (status, extra = {}) => ({ body: { success: true, result: { name: "www.amabakes.com", status, ...extra } } });
const dns = (target) => ({ body: { Status: 0, Answer: target ? [{ name: "www.amabakes.com.", type: 5, data: target + "." }] : [] } });
const DNS = "https://cloudflare-dns.com/dns-query?name=www.amabakes.com&type=CNAME";
const T = { action: "add", host: "www.amabakes.com", apex: "amabakes.com", project: "ama-bakes" };

// safety
ok("plain names pass", safeHost("www.amabakes.com") === "www.amabakes.com");
ok("IP addresses and odd names are refused", !safeHost("10.0.0.1") && !safeHost("localhost") && !safeHost("a b.com"));

// not connected
let r = await runDomain(net({}), T, null, null);
ok("no Cloudflare token: says what the owner must do, calls nothing", /AI & Integrations/.test(r.error) && !r.cf_status);

// project missing
r = await runDomain(net({}), T, KEY, ACC);
ok("unknown Pages project is named in the message", /no Pages project called ama-bakes/.test(r.error), r.error);

// token refused
r = await runDomain(net({ [P]: { status: 403, body: { success: false, errors: [{ code: 10000, message: "Authentication error" }] } } }), T, KEY, ACC);
ok("refused token points to Pages Edit", /Pages Edit/.test(r.error), r.error);

// first add: domain not there yet -> POST -> pending, no record yet
let log = [], added = false;
r = await runDomain(net({ [P]: project,
  ["GET " + P + "/domains/www.amabakes.com"]: () => (added ? domain("pending") : null),
  ["POST " + P + "/domains"]: (init) => { added = JSON.parse(init.body).name === "www.amabakes.com"; return { body: { success: true, result: {} } }; },
  [DNS]: dns(null) }, log), T, KEY, ACC);
ok("adds www.<domain> to the project", added && log.includes("POST " + P + "/domains"));
ok("pending, record not there yet, no padlock checked", r.cf_status === "pending" && r.record_ok === false && r.ssl_ok === false && !r.error, JSON.stringify(r));
ok("uses the project's real pages.dev name", r.pages_host === "ama-bakes-7x2.pages.dev");
ok("forwarding checked on the bare domain", r.forward_ok === false);

// check: record now in place, Cloudflare active, padlock works, bare domain forwards
log = [];
r = await runDomain(net({ [P]: project, ["GET " + P + "/domains/www.amabakes.com"]: domain("active"), [DNS]: dns("ama-bakes-7x2.pages.dev"),
  "https://www.amabakes.com/": { status: 200 }, "https://amabakes.com/": { status: 301, location: "https://www.amabakes.com/" } }, log), { ...T, action: "check" }, KEY, ACC);
ok("live: record, padlock and forwarding all ok", r.cf_status === "active" && r.record_ok && r.ssl_ok && r.forward_ok && !r.error, JSON.stringify(r));
ok("check does not add again when it is there", !log.some((x) => x.startsWith("POST")));

// wrong record target
r = await runDomain(net({ [P]: project, ["GET " + P + "/domains/www.amabakes.com"]: domain("pending"), [DNS]: dns("ama-bakes.netlify.app") }), { ...T, action: "check" }, KEY, ACC);
ok("a record pointing elsewhere is not ok", r.record_ok === false);

// check re-adds a domain removed in Cloudflare
added = false;
r = await runDomain(net({ [P]: project, ["GET " + P + "/domains/www.amabakes.com"]: () => (added ? domain("initializing") : null),
  ["POST " + P + "/domains"]: () => { added = true; return { body: { success: true } }; }, [DNS]: dns(null) }), { ...T, action: "check" }, KEY, ACC);
ok("check adds it again if Cloudflare lost it", added && r.cf_status === "initializing");

// "already exists" on add is fine
r = await runDomain(net({ [P]: project, ["GET " + P + "/domains/www.amabakes.com"]: { status: 500, body: { success: false, errors: [{ message: "x" }] } },
  ["POST " + P + "/domains"]: { status: 409, body: { success: false, errors: [{ code: 8000018, message: "The custom domain already exists" }] } } }), T, KEY, ACC);
ok("already on the project is not treated as a failure to add", !/already/.test(r.error || ""), r.error);

// Cloudflare error status passes its reason on
r = await runDomain(net({ [P]: project, ["GET " + P + "/domains/www.amabakes.com"]: domain("error", { verification_data: { error_message: "CNAME record not found" } }), [DNS]: dns(null) }), { ...T, action: "check" }, KEY, ACC);
ok("Cloudflare's own reason is shown", r.error === "CNAME record not found");

// subdomain only: no forwarding question
r = await runDomain(net({ [P]: project, ["GET " + P + "/domains/shop.amabakes.com"]: domain("pending"), "https://cloudflare-dns.com/dns-query?name=shop.amabakes.com&type=CNAME": dns(null) }),
  { action: "check", host: "shop.amabakes.com", apex: null, project: "ama-bakes" }, KEY, ACC);
ok("a subdomain has no forwarding check", r.forward_ok === null);

// remove
log = [];
r = await runDomain(net({ ["DELETE " + P + "/domains/www.amabakes.com"]: { body: { success: true } } }, log), { ...T, action: "remove" }, KEY, ACC);
ok("remove deletes it from the project", r.removed === true && log[0] === "DELETE " + P + "/domains/www.amabakes.com");
r = await runDomain(net({}), { ...T, action: "remove" }, KEY, ACC);
ok("remove is fine when Cloudflare no longer has it", r.removed === true);

// helpers
ok("DNS lookup failure gives unknown, not false", (await cnameOf(net({ [DNS]: "down" }), "www.amabakes.com")) === null);
ok("padlock false when https fails", (await padlock(net({ "https://www.amabakes.com/": "down" }), "www.amabakes.com")) === false);
ok("http forwarding counts", await forwards(net({ "https://amabakes.com/": "down", "http://amabakes.com/": { status: 302, location: "https://www.amabakes.com" } }), "amabakes.com", "www.amabakes.com"));
ok("forwarding somewhere else does not count", !(await forwards(net({ "https://amabakes.com/": { status: 301, location: "https://parked.example.net/" } }), "amabakes.com", "www.amabakes.com")));

console.log(`site-domain: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
