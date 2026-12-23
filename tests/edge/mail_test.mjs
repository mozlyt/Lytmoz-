// Tests for supabase/functions/mail/mail.ts with a pretend Resend (no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/mail_test.mjs
import { send, sync, attachment, test, sendBody, toItem, htmlToText, resendError } from "../../supabase/functions/mail/mail.ts";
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
// send
{ const log = []; const f = net({ ["POST " + A + "/emails"]: { body: { id: "e1" } } }, log);
  const r = await send(f, "re_k", { from: "Lytmoz <info@lytmoz.com>", to: ["a@x.com"], cc: [], subject: "Hi", text: "Body", in_reply_to: "<m1@ex>" });
  ok("send ok", r.ok && r.id === "e1"); const b = JSON.parse(log[0].init.body);
  ok("auth header", log[0].init.headers.Authorization === "Bearer re_k"); ok("reply headers", b.headers["In-Reply-To"] === "<m1@ex>"); ok("no cc key when empty", !("cc" in b)); }
{ const r = await send(net({ ["POST " + A + "/emails"]: { status: 403, body: { message: "bad key" } } }), "k", { from: "a", to: ["b@c.d"], cc: [], subject: "s", text: "t" });
  ok("send refused key", !r.ok && /Full access/.test(r.error)); }
{ const r = await send(net({ ["POST " + A + "/emails"]: "down" }), "k", { from: "a", to: ["b@c.d"], cc: [], subject: "s", text: "t" }); ok("send down", !r.ok && /reach/.test(r.error)); }
ok("cc kept", sendBody({ from: "a", to: ["b"], cc: ["c"], subject: "s", text: "t" }).cc[0] === "c");
// sync
{ const routes = {
    ["GET " + A + "/emails/receiving?limit=50"]: { body: { data: [{ id: "n1", from: "x@y.com", to: ["info@lytmoz.com"], subject: "New" }, { id: "old", from: "z@y.com", to: ["info@lytmoz.com"] }] } },
    ["GET " + A + "/emails/receiving/n1?html_format=cid"]: { body: { id: "n1", from: "x@y.com", to: ["info@lytmoz.com"], subject: "New", text: null, html: "<p>Hello <b>there</b></p><script>bad()</script>", headers: { from: "X Y <x@y.com>" }, attachments: [{ id: "a", filename: "f.pdf", size: 3, content_disposition: "attachment" }] } } };
  const r = await sync(net(routes), "k", async (ids) => new Set(ids.filter((i) => i === "old")));
  ok("sync one new", r.items.length === 1 && r.items[0].id === "n1"); ok("text from html", r.items[0].text === "Hello there"); ok("name from headers", r.items[0].from === "X Y <x@y.com>");
  ok("attachment meta", r.items[0].attachments[0].filename === "f.pdf" && r.items[0].attachments[0].inline === false); ok("receiving true", r.receiving === true); }
{ const r = await sync(net({ ["GET " + A + "/emails/receiving?limit=50"]: { body: { data: [] } } }), "k", async () => new Set()); ok("empty means not receiving yet", r.receiving === false && r.items.length === 0); }
{ const r = await sync(net({ ["GET " + A + "/emails/receiving?limit=50"]: { status: 401, body: {} } }), "k", async () => new Set()); ok("sync bad key", /Full access/.test(r.error)); }
{ const many = Array.from({ length: 20 }, (_, i) => ({ id: "m" + i, from: "a@b.c", to: ["i@l.com"] }));
  const r = await sync(net({ ["GET " + A + "/emails/receiving?limit=50"]: { body: { data: many } } }), "k", async () => new Set());
  ok("capped per sync", r.items.length === 15 && r.more === true); }
ok("big html dropped", toItem({ id: "b", html: "x".repeat(1_000_001), text: "t" }).html === null);
ok("html to text keeps lines", htmlToText("<p>a</p><p>b</p>") === "a\nb");
// attachment
{ const r = await attachment(net({ ["GET " + A + "/emails/receiving/e9/attachments?limit=100"]: { body: { data: [{ id: "a1", filename: "x.pdf", download_url: "https://cdn.resend.app/x" }] } } }), "k", "e9", "a1");
  ok("attachment url", r.url === "https://cdn.resend.app/x"); }
{ const r = await attachment(net({ ["GET " + A + "/emails/receiving/e9/attachments?limit=100"]: { body: { data: [{ id: "a1", download_url: "javascript:alert(1)" }] } } }), "k", "e9", "a1");
  ok("attachment bad url refused", !!r.error); }
// test
{ const r = await test(net({ ["GET " + A + "/domains"]: { body: { data: [{ name: "lytmoz.com", status: "verified" }] } } }), "k"); ok("test lists domains", r.ok && /lytmoz.com \(verified\)/.test(r.note)); }
ok("429 message", /too many/.test(resendError({}, 429)));
console.log("mail edge tests:", pass, "passed,", fail, "failed"); if (fail) process.exit(1);
