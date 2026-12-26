// Tests for supabase/functions/campaign-send/campaign.ts with a pretend Resend (no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/campaign_send_test.mjs
import { sendAll, sendOne, readEvents, payload, bodyHtml, emailHtml, resendError, sendOrders, byProvider } from "../../supabase/functions/campaign-send/campaign.ts";
let pass = 0, fail = 0;
const ok = (name, cond, info = "") => { if (cond) pass++; else { fail++; console.log("FAIL", name, info); } };
function net(routes, log = []) {
  return async (url, init = {}) => {
    const m = (init.method || "GET") + " " + url; log.push({ m, init });
    let r = routes[m]; if (typeof r === "function") r = r(init);
    if (r === "down") throw new Error("down");
    if (!r) return { ok: false, status: 404, json: async () => ({ message: "Not found" }) };
    const st = r.status || 200; return { ok: st < 400, status: st, json: async () => r.body ?? {} };
  };
}
const A = "https://api.resend.com";
const it = (n, to = "p" + n + "@x.com") => ({ send_id: n, to, from: "Lytmoz <hello@lytmoz.com>", subject: "News", preview: "Short", body: "Hi Ama,\n\nSee https://lytmoz.com/blog.\nThanks", text: "Hi Ama", unsubscribe: "https://lytmoz.com/unsubscribe/?t=abc", org: "Lytmoz" });

// the email itself
{ const p = payload(it(1));
  ok("one recipient", p.to.length === 1 && p.to[0] === "p1@x.com");
  ok("unsubscribe header", p.headers["List-Unsubscribe"] === "<https://lytmoz.com/unsubscribe/?t=abc>");
  ok("html has unsubscribe link", p.html.includes('href="https://lytmoz.com/unsubscribe/?t=abc"'));
  ok("html says why", /agreed to hear from Lytmoz/.test(p.html));
  ok("preview hidden", p.html.includes("display:none") && p.html.includes("Short"));
  ok("text kept", p.text === "Hi Ama"); }
{ const h = bodyHtml("<script>x</script>\n\nLine one\nLine two");
  ok("escaped", !h.includes("<script>") && h.includes("&lt;script&gt;"));
  ok("paragraphs", (h.match(/<p /g) || []).length === 2 && h.includes("Line one<br>Line two")); }
{ const h = bodyHtml("Visit https://lytmoz.com/blog. Now");
  ok("link without the full stop", h.includes('href="https://lytmoz.com/blog"') && h.includes("</a>. Now")); }
ok("no html from a link", !bodyHtml('https://x.com/"><img src=x>').includes("<img"));
ok("org escaped", emailHtml({ ...it(1), org: "<b>A</b>" }).includes("&lt;b&gt;A&lt;/b&gt;"));

// batch sending
{ const log = []; const f = net({ ["POST " + A + "/emails/batch"]: { body: { data: [{ id: "a" }, { id: "b" }] } } }, log);
  const r = await sendAll(f, "re_k", [it(1), it(2)]);
  ok("batch ok", r.length === 2 && r.every((x) => x.ok) && r[1].provider_id === "b");
  ok("one call", log.length === 1);
  ok("guard key", log[0].init.headers["Idempotency-Key"] === "em-batch-1.2");
  ok("batch body is a list", JSON.parse(log[0].init.body).length === 2); }
{ const many = Array.from({ length: 130 }, (_, i) => it(i + 1)); const log = [];
  const f = net({ ["POST " + A + "/emails/batch"]: (init) => ({ body: { data: JSON.parse(init.body).map((_, k) => ({ id: "i" + k })) } }) }, log);
  const r = await sendAll(f, "k", many);
  ok("split in hundreds", log.length === 2 && JSON.parse(log[0].init.body).length === 100 && JSON.parse(log[1].init.body).length === 30);
  ok("all sent", r.length === 130 && r.every((x) => x.ok)); }
{ const log = []; const f = net({ ["POST " + A + "/emails/batch"]: { status: 422, body: { message: "Invalid to" } },
    ["POST " + A + "/emails"]: (init) => JSON.parse(init.body).to[0] === "bad" ? { status: 422, body: { message: "Invalid `to` field" } } : { body: { id: "solo" } } }, log);
  const r = await sendAll(f, "k", [it(1), it(2, "bad"), it(3)]);
  ok("bad batch tried one by one", log.filter((x) => x.m.endsWith("/emails")).length === 3);
  ok("good ones sent", r[0].ok && r[2].ok && r[0].provider_id === "solo");
  ok("bad one failed for good", !r[1].ok && !r[1].retry && /Invalid/.test(r[1].error)); }
{ const r = await sendAll(net({ ["POST " + A + "/emails/batch"]: { status: 429, body: {} } }), "k", [it(1), it(2)]);
  ok("busy goes back in the queue", r.every((x) => !x.ok && x.retry)); }
{ const r = await sendAll(net({ ["POST " + A + "/emails/batch"]: "down" }), "k", [it(1)]);
  ok("unreachable goes back in the queue", !r[0].ok && r[0].retry); }
{ const r = await sendAll(net({ ["POST " + A + "/emails/batch"]: { status: 403, body: {} } }), "k", [it(1)]);
  ok("refused key is not retried", !r[0].ok && !r[0].retry && /Full access/.test(r[0].error)); }
{ const r = await sendAll(net({ ["POST " + A + "/emails/batch"]: { status: 500, body: {} } }), "k", [it(1)]);
  ok("server error retried", r[0].retry); }

// one email (the test)
{ const log = []; const r = await sendOne(net({ ["POST " + A + "/emails"]: { body: { id: "t1" } } }, log), "k", { ...it(0) });
  ok("test sent", r.ok && r.provider_id === "t1"); ok("test has no guard key", !("Idempotency-Key" in log[0].init.headers)); }
{ const log = []; await sendOne(net({ ["POST " + A + "/emails"]: { body: { id: "t1" } } }, log), "k", it(7)); ok("guard key for a person", log[0].init.headers["Idempotency-Key"] === "em-7"); }

// results
{ const f = net({ ["GET " + A + "/emails/r1"]: { body: { last_event: "opened" } }, ["GET " + A + "/emails/r2"]: { body: { last_event: "bounced" } } });
  const r = await readEvents(f, "k", [{ send_id: 1, provider_id: "r1" }, { send_id: 2, provider_id: "r2" }, { send_id: 3, provider_id: "gone" }]);
  ok("events read", r.length === 3 && r[0].event === "opened" && r[1].event === "bounced" && r[2].event === ""); }
{ const log = []; const f = net({ ["GET " + A + "/emails/r1"]: { status: 429, body: {} } }, log);
  const r = await readEvents(f, "k", [{ send_id: 1, provider_id: "r1" }, { send_id: 2, provider_id: "r2" }]);
  ok("stops when busy", r.length === 0 && log.length === 1); }
{ const log = []; await readEvents(net({}, log), "k", [{ send_id: 1, provider_id: "a/b" }]); ok("id is escaped in the address", log[0].m.endsWith("/emails/a%2Fb")); }
ok("rate message", /next round/.test(resendError({}, 429)));

// brand kits and order updates (27 Dec 2026)
{ const p = payload({ ...it(1), html: "<!doctype html><html>MOZLYT kit</html>" });
  ok("the brand kit's email is sent as written", p.html === "<!doctype html><html>MOZLYT kit</html>");
  ok("anything else falls back to the plain layout", payload({ ...it(1), html: "<script>x</script>" }).html.includes("agreed to hear from")); }
{ const m = byProvider([{ provider: "resend_mozlyt", n: 1 }, { n: 2 }, { provider: "resend", n: 3 }, { provider: "bad key!", n: 4 }]);
  ok("grouped by key", m.get("resend_mozlyt").length === 1 && m.get("resend").length === 3); }
{ const log = []; const f = net({ ["POST " + A + "/emails"]: (init) => JSON.parse(init.body).to[0] === "bad@x.com" ? { status: 422, body: { message: "Invalid to" } } : { body: { id: "o1" } } }, log);
  const r = await sendOrders(f, "re_m", [{ update_id: 5, to: "ama@x.com", from: "MOZLYT Support <support@mozlyt.com>", subject: "We have your order #2", text: "t", html: "<!doctype html>h" },
    { update_id: 6, to: "bad@x.com", from: "MOZLYT Support <support@mozlyt.com>", subject: "s", text: "t", html: "h" }]);
  ok("order update sent with its guard key", r[0].ok && r[0].provider_id === "o1" && log[0].init.headers["Idempotency-Key"] === "ou-5");
  ok("order update body", JSON.parse(log[0].init.body).html === "<!doctype html>h" && JSON.parse(log[0].init.body).from.includes("support@mozlyt.com"));
  ok("a refused address fails without retry", !r[1].ok && !r[1].retry && /Invalid/.test(r[1].error)); }
{ const r = await sendOrders(net({ ["POST " + A + "/emails"]: "down" }), "k", [{ update_id: 9, to: "a@x.com", from: "f", subject: "s", text: "t", html: "h" }]);
  ok("Resend down: try again later", !r[0].ok && r[0].retry); }

console.log(pass + " passed, " + fail + " failed"); if (fail) process.exit(1);
