// Tests for supabase/functions/social-publish/meta.ts with a pretend Graph API (no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/social_publish_test.mjs
import { connectPlan, postFacebook, postInstagram, metaError, check, igRatioOk, GRAPH } from "../../supabase/functions/social-publish/meta.ts";
let pass = 0, fail = 0;
const ok = (name, cond, info = "") => { if (cond) pass++; else { fail++; console.log("FAIL", name, info); } };
function net(routes, log = []) {
  return async (url, init = {}) => {
    const path = url.replace(GRAPH, "").split("?")[0];
    const m = (init.method || "GET") + " " + path; log.push({ m, url, init });
    let r = routes[m]; if (typeof r === "function") r = r(init, url);
    if (r === "down") throw new Error("down");
    if (!r) return { ok: false, status: 404, json: async () => ({ error: { message: "Unknown path " + m, code: 803 } }) };
    const st = r.status || 200; return { ok: st < 400, status: st, json: async () => r.body ?? {} };
  };
}
const USER = "EAAuser" + "x".repeat(40), PAGEK = "EAApage" + "y".repeat(40);
const page = (id, ig) => ({ id, name: "Mozlyt " + id, access_token: PAGEK + id, ...(ig ? { instagram_business_account: { id: ig, username: "mozlyt" } } : {}) });
const perms = (list) => ({ body: { data: list.map((p) => ({ permission: p, status: "granted" })) } });
const ALL = ["pages_show_list", "pages_read_engagement", "pages_manage_posts", "instagram_basic", "instagram_content_publish"];
const never = { body: { data: { is_valid: true, expires_at: 0 } } };

// ---------- connecting ----------
{ const log = [];
  const f = net({ "GET /me/accounts": { body: { data: [page("111111", "999999")] } }, "GET /me/permissions": perms(ALL), "GET /debug_token": never }, log);
  const p = await connectPlan(f, USER, "Facebook", null);
  ok("user key: facebook page chosen", p.save && p.save.account_id === "111111" && p.save.page_id === "111111" && p.save.token === PAGEK + "111111", JSON.stringify(p));
  ok("never expires", p.save && p.save.expires_at === null);
  ok("key never in a web address (except the expiry look-up, which Meta takes only that way)", log.filter((x) => !x.m.endsWith("/debug_token")).every((x) => !x.url.includes(USER) && !x.url.includes(PAGEK)));
  ok("key in the header", log.every((x) => x.init.headers.Authorization.startsWith("Bearer ")));
  const q = await connectPlan(f, USER, "Instagram", null);
  ok("user key: instagram account chosen", q.save && q.save.account_id === "999999" && q.save.page_id === "111111" && q.save.account_name.startsWith("@mozlyt"), JSON.stringify(q));
}
{ const f = net({ "GET /me/accounts": { body: { data: [page("111111")] } }, "GET /me/permissions": perms(ALL), "GET /debug_token": never });
  const q = await connectPlan(f, USER, "Instagram", null);
  ok("no instagram linked: clear message", q.error && /Instagram professional account/.test(q.error));
}
{ const f = net({ "GET /me/accounts": { body: { data: [page("111111"), page("222222")] } }, "GET /me/permissions": perms(ALL), "GET /debug_token": never });
  const p = await connectPlan(f, USER, "Facebook", null);
  ok("two pages: owner chooses", p.choose && p.choose.length === 2 && !JSON.stringify(p).includes(PAGEK), JSON.stringify(p));
  const p2 = await connectPlan(f, USER, "Facebook", "222222");
  ok("chosen page saved", p2.save && p2.save.account_id === "222222");
  const p3 = await connectPlan(f, USER, "Facebook", "333333");
  ok("unknown page refused", !!p3.error);
}
{ const f = net({ "GET /me/accounts": { body: { data: [page("111111")] } }, "GET /me/permissions": perms(["pages_show_list"]), "GET /debug_token": never });
  const p = await connectPlan(f, USER, "Facebook", null);
  ok("missing permissions named", p.error && p.error.includes("pages_manage_posts") && p.error.includes("pages_read_engagement"), p.error);
}
{ const soon = Math.floor(Date.now() / 1000) + 3600;
  const f = net({ "GET /me/accounts": { body: { data: [page("111111")] } }, "GET /me/permissions": perms(ALL), "GET /debug_token": { body: { data: { is_valid: true, expires_at: soon } } } });
  const p = await connectPlan(f, USER, "Facebook", null);
  ok("short key refused with the extend step", p.error && /Extend Access Token/.test(p.error), p.error);
  const later = Math.floor(Date.now() / 1000) + 50 * 86400;
  const g = net({ "GET /me/accounts": { body: { data: [page("111111")] } }, "GET /me/permissions": perms(ALL), "GET /debug_token": { body: { data: { is_valid: true, expires_at: later } } } });
  const q = await connectPlan(g, USER, "Facebook", null);
  ok("60-day key kept with its date", q.save && q.save.expires_at && Date.parse(q.save.expires_at) > Date.now() + 40 * 86400000);
}
{ // a key for one page pasted directly
  const f = net({ "GET /me/accounts": { status: 400, body: { error: { code: 100, message: "Tried accessing nonexisting field (accounts) on node type (Page)" } } },
    "GET /me": { body: { id: "111111", name: "Mozlyt", instagram_business_account: { id: "999999", username: "mozlyt" } } }, "GET /debug_token": never });
  const p = await connectPlan(f, PAGEK, "Instagram", null);
  ok("page key works", p.save && p.save.account_id === "999999" && p.save.token === PAGEK, JSON.stringify(p));
}
{ const f = net({ "GET /me/accounts": { status: 400, body: { error: { code: 190, message: "Invalid OAuth access token" } } } });
  const p = await connectPlan(f, USER, "Facebook", null);
  ok("bad key: plain words", p.error && /not valid/.test(p.error));
  ok("too short key refused before any call", !!(await connectPlan(net({}), "abc", "Facebook", null)).error);
  ok("key with spaces refused", !!(await connectPlan(net({}), "EAA " + "x".repeat(40), "Facebook", null)).error);
}
{ const f = net({ "GET /me/accounts": "down" });
  ok("Facebook down: try again", /reach Facebook/.test((await connectPlan(f, USER, "Facebook", null)).error));
}

// ---------- posting to a Facebook Page ----------
const fbItem = { post_id: 7, channel_id: 1, platform: "Facebook", account_id: "111111", page_id: "111111", token: PAGEK, text: "Fresh week, fresh deals.\n\nhttps://lytmoz.com" };
{ const log = [];
  const f = net({ "POST /111111/feed": { body: { id: "111111_555" } }, "GET /111111_555": { body: { permalink_url: "https://www.facebook.com/mozlyt/posts/555" } } }, log);
  const r = await postFacebook(f, fbItem, null);
  ok("text post goes to feed", r.ok && r.external_id === "111111_555" && r.external_url === "https://www.facebook.com/mozlyt/posts/555", JSON.stringify(r));
  const body = new URLSearchParams(log[0].init.body);
  ok("the words exactly as written", body.get("message") === fbItem.text);
  ok("one post call only", log.filter((x) => x.init.method === "POST").length === 1);
}
{ const log = [];
  const f = net({ "POST /111111/photos": { body: { id: "888", post_id: "111111_556" } }, "GET /111111_556": { body: { permalink_url: "https://www.facebook.com/photo/556" } } }, log);
  const r = await postFacebook(f, fbItem, "https://x.supabase.co/storage/v1/object/sign/hq-design/m/a.png?token=t");
  const body = new URLSearchParams(log[0].init.body);
  ok("picture post goes to photos with caption", r.ok && body.get("caption") === fbItem.text && body.get("url").startsWith("https://x.supabase.co/"));
}
{ const f = net({ "POST /111111/feed": "down" });
  const r = await postFacebook(f, fbItem, null);
  ok("lost touch while posting: never retried", !r.ok && r.retry === false && /Look at the page/.test(r.error));
}
{ const f = net({ "POST /111111/feed": { status: 400, body: { error: { code: 190, message: "Error validating access token" } } } });
  const r = await postFacebook(f, fbItem, null);
  ok("bad key: marked for the channel", !r.ok && r.bad_key && !r.retry && /Connect this channel again/.test(r.error));
}
{ const f = net({ "POST /111111/feed": { status: 400, body: { error: { code: 32, message: "Page request limit reached" } } } });
  const r = await postFacebook(f, fbItem, null);
  ok("rate limit: tried again later", !r.ok && r.retry === true);
}
{ const f = net({ "POST /111111/feed": { body: { id: "111111_9" } }, "GET /111111_9": "down" });
  const r = await postFacebook(f, fbItem, null);
  ok("posted but no link: still posted", r.ok && r.external_url === "https://www.facebook.com/111111_9");
}

// ---------- posting to Instagram ----------
const igItem = { post_id: 8, channel_id: 2, platform: "Instagram", account_id: "999999", page_id: "111111", token: PAGEK, text: "New arrivals #mozlyt" };
const IMG = "https://x.supabase.co/storage/v1/object/sign/hq-design/social/8-a.jpg?token=t";
{ const log = []; let polls = 0;
  const f = net({ "POST /999999/media": { body: { id: "C1" } }, "GET /C1": () => ({ body: { status_code: ++polls < 2 ? "IN_PROGRESS" : "FINISHED" } }),
    "POST /999999/media_publish": { body: { id: "M1" } }, "GET /M1": { body: { permalink: "https://www.instagram.com/p/abc/" } } }, log);
  const r = await postInstagram(f, igItem, IMG);
  ok("instagram: box, wait, publish", r.ok && r.external_id === "M1" && r.external_url === "https://www.instagram.com/p/abc/", JSON.stringify(r));
  const b = new URLSearchParams(log[0].init.body);
  ok("instagram caption and picture", b.get("caption") === igItem.text && b.get("image_url") === IMG);
  ok("published once", log.filter((x) => x.m === "POST /999999/media_publish").length === 1);
  ok("publishes the box it made", new URLSearchParams(log.find((x) => x.m === "POST /999999/media_publish").init.body).get("creation_id") === "C1");
}
{ const log = [];
  const f = net({ "POST /999999/media": { body: { id: "C2" } }, "GET /C2": { body: { status_code: "ERROR" } } }, log);
  const r = await postInstagram(f, igItem, IMG);
  ok("picture refused: not published", !r.ok && !log.some((x) => x.m.includes("media_publish")));
}
{ const log = [];
  const f = net({ "POST /999999/media": { body: { id: "C3" } }, "GET /C3": { body: { status_code: "IN_PROGRESS" } } }, log);
  const r = await postInstagram(f, igItem, IMG);
  ok("still preparing: tried again later, nothing public", !r.ok && r.retry === true && !log.some((x) => x.m.includes("media_publish")));
}
{ const f = net({ "POST /999999/media": "down" });
  const r = await postInstagram(f, igItem, IMG);
  ok("could not reach before anything public: tried again", !r.ok && r.retry === true);
}
{ const f = net({ "POST /999999/media": { body: { id: "C4" } }, "GET /C4": { body: { status_code: "FINISHED" } }, "POST /999999/media_publish": "down" });
  const r = await postInstagram(f, igItem, IMG);
  ok("lost touch at publish: never retried", !r.ok && r.retry === false && /Look at the page/.test(r.error));
}
{ const f = net({ "POST /999999/media": { status: 400, body: { error: { code: 36003, message: "aspect ratio", error_subcode: 2207009 } } } });
  const r = await postInstagram(f, igItem, IMG);
  ok("wrong shape: plain words", !r.ok && /4:5/.test(r.error) && !r.retry);
}

// ---------- other ----------
ok("ratios", igRatioOk(1080, 1350) && igRatioOk(1080, 1080) && igRatioOk(1910, 1000) && !igRatioOk(1080, 1920) && !igRatioOk(0, 0));
ok("permission error is plain", /permission/.test(metaError({ error: { code: 200 } }, 400).error));
ok("unknown error keeps Meta's words", metaError({ error: { code: 1, message: "Something odd" } }, 400).error === "Something odd");
{ const f = net({ "GET /111111": { body: { id: "111111", name: "Mozlyt" } } });
  ok("check works", (await check(f, { platform: "Facebook", account_id: "111111", token: PAGEK })).ok);
  const g = net({ "GET /999999": { status: 400, body: { error: { code: 190 } } } });
  ok("check finds a bad key", !(await check(g, { platform: "Instagram", account_id: "999999", token: PAGEK })).ok);
}

console.log(pass + " passed, " + fail + " failed");
if (fail) process.exit(1);
