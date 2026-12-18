// Tests for supabase/functions/platform-connect/scan.ts with simulated websites (no internet).
// Run: node --experimental-strip-types tests/edge/platform_scan_test.mjs
import { scanSite, safeUrl, hasToken, detectTech, sitemapLocs } from "../../supabase/functions/platform-connect/scan.ts";

let pass = 0, fail = 0;
const ok = (name, cond, info = "") => { if (cond) pass++; else { fail++; console.log("FAIL", name, info); } };
const TOKEN = "lytmoz-0123456789abcdef0123456789abcdef";
function site(routes, log = []) {
  return async (url, init = {}) => {
    log.push(url);
    const r = routes[url];
    if (r === "timeout") { const e = new Error("aborted"); e.name = "AbortError"; throw e; }
    if (r === "down") throw new Error("connection refused");
    if (!r) return { status: 404, ok: false, url, headers: { get: () => "text/html" }, text: async () => "not found" };
    return { status: r.status || 200, ok: (r.status || 200) < 400, url: r.final || url,
      headers: { get: (n) => n.toLowerCase() === "location" ? (r.location || null) : (r.type || "text/html") },
      text: async () => r.body || "" };
  };
}
const verifiedHome = `<!doctype html><html><head><title> Ama  Bakes </title><meta name="lytmoz-site-verification" content="${TOKEN}"><link href="/wp-content/themes/x.css"></head><body class="woocommerce">Hi</body></html>`;

// address safety
ok("https public address accepted", !!safeUrl("https://amabakes.com/shop"));
ok("http refused", !safeUrl("http://amabakes.com"));
ok("IP address refused", !safeUrl("https://10.0.0.5"));
ok("localhost refused", !safeUrl("https://localhost"));
ok("lytmoz.com refused", !safeUrl("https://www.lytmoz.com"));
ok("other ports refused", !safeUrl("https://amabakes.com:8443"));
ok("passwords in address refused", !safeUrl("https://a:b@amabakes.com"));
// verification tag
ok("tag found (name first)", hasToken(`<meta name="lytmoz-site-verification" content="${TOKEN}">`, TOKEN));
ok("tag found (content first)", hasToken(`<meta content='${TOKEN}' name='lytmoz-site-verification' />`, TOKEN));
ok("a different token is not accepted", !hasToken(`<meta name="lytmoz-site-verification" content="${TOKEN}x">`, TOKEN));
ok("the token only in page text is not accepted", !hasToken(`<p>${TOKEN}</p><meta name="description" content="x">`, TOKEN));
ok("the token in another meta tag is not accepted", !hasToken(`<meta name="description" content="${TOKEN}">`, TOKEN));
// technology
ok("WordPress detected", detectTech('<link href="/wp-content/a.css">').platform === "wordpress");
ok("Shopify detected", detectTech('<script src="https://cdn.shopify.com/x.js">').platform === "shopify");
ok("Wix detected", detectTech('<img src="https://static.wixstatic.com/a.png">').platform === "wix");
ok("hand-made site", detectTech("<html><body>hi</body></html>").platform === "custom");
ok("sitemap entries read", sitemapLocs("<urlset><url><loc> https://a.com/x?a=1&amp;b=2 </loc></url></urlset>")[0] === "https://a.com/x?a=1&b=2");

// 1. not yet verified: only the home page is read
let log = [];
let r = await scanSite(site({ "https://amabakes.com/": { body: "<html><title>Ama</title></html>" } }, log), "https://amabakes.com", TOKEN, false);
ok("unverified: reachable", r.reachable && r.status_code === 200);
ok("unverified: not verified", r.verified === false);
ok("unverified: nothing else read", log.length === 1 && r.pages.length === 0 && Object.keys(r.tech).length === 0, JSON.stringify(log));
ok("unverified: title", r.title === "Ama");

// 2. verified WordPress with a blog, WooCommerce, sitemap index from robots.txt
log = [];
r = await scanSite(site({
  "https://amabakes.com/": { body: verifiedHome },
  "https://amabakes.com/wp-json/wp/v2/posts?per_page=1&_fields=id": { body: "[{\"id\":1}]", type: "application/json" },
  "https://amabakes.com/wp-json/wc/store/v1/products?per_page=1": { body: "[]", type: "application/json; charset=utf-8" },
  "https://amabakes.com/robots.txt": { body: "User-agent: *\nSitemap: https://amabakes.com/sitemap_index.xml\n" },
  "https://amabakes.com/sitemap_index.xml": { body: "<sitemapindex><sitemap><loc>https://amabakes.com/page-sitemap.xml</loc></sitemap><sitemap><loc>https://evil.example.com/s.xml</loc></sitemap></sitemapindex>" },
  "https://amabakes.com/page-sitemap.xml": { body: "<urlset><url><loc>https://amabakes.com/</loc></url><url><loc>https://amabakes.com/about/</loc></url><url><loc>https://other.com/x</loc></url><url><loc>https://amabakes.com/about/</loc></url></urlset>" },
}, log), "https://amabakes.com", TOKEN, false);
ok("verified", r.verified);
ok("title tidied", r.title === "Ama Bakes", r.title);
ok("WordPress", r.tech.platform === "wordpress");
ok("blog found for the Blog app", r.tech.blog?.type === "wordpress");
ok("WooCommerce catalogue found for eCommerce", r.tech.shop?.type === "woocommerce");
ok("pages from the sitemap index, own site only, no repeats", JSON.stringify(r.pages.map((p) => p.url)) === JSON.stringify(["https://amabakes.com/", "https://amabakes.com/about/"]), JSON.stringify(r.pages));
ok("another site's sitemap is never fetched", !log.some((u) => u.includes("evil.example.com")));
ok("sitemap flag", r.tech.sitemap === true);

// 3. verified before, tag since removed: still read (the database warns)
r = await scanSite(site({ "https://amabakes.com/": { body: "<html><title>Ama</title><link href='/wp-content/x'></html>" }, "https://amabakes.com/sitemap.xml": { body: "<urlset><url><loc>https://amabakes.com/menu</loc></url></urlset>" } }), "https://amabakes.com", TOKEN, true);
ok("tag removed later: not verified now", r.verified === false);
ok("but pages are still read", r.pages.length === 1 && r.pages[0].url === "https://amabakes.com/menu");

// 4. Shopify catalogue
r = await scanSite(site({ "https://shop.example.com/": { body: `<script src="https://cdn.shopify.com/s.js"></script><meta name="lytmoz-site-verification" content="${TOKEN}">` },
  "https://shop.example.com/products.json?limit=1": { body: "{\"products\":[]}", type: "application/json" } }), "https://shop.example.com", TOKEN, false);
ok("Shopify catalogue found", r.tech.shop?.type === "shopify" && r.tech.platform === "shopify");
ok("no sitemap is a warning, not a failure", r.pages.length === 0 && r.tech.sitemap === false);

// 5. failures
r = await scanSite(site({ "https://down.example.com/": "down" }), "https://down.example.com", TOKEN, false);
ok("down site: not reachable", !r.reachable && r.error === "The site could not be reached.");
r = await scanSite(site({ "https://slow.example.com/": "timeout" }), "https://slow.example.com", TOKEN, false);
ok("slow site: clear message", r.error === "The site did not answer within 10 seconds.");
log = [];
r = await scanSite(site({
  "https://amabakes.com/": { status: 302, location: "http://10.0.0.1/internal", body: "" }
}, log), "https://amabakes.com", TOKEN, false);
ok("redirect to a private address is stopped before following it", r.error?.startsWith("The site redirected") && log.length === 1 && Object.keys(r.tech).length === 0, JSON.stringify(log));
log = [];
r = await scanSite(site({
  "https://amabakes.com/": { status: 302, location: "https://attacker.example/collect", body: "" }
}, log), "https://amabakes.com", TOKEN, false);
ok("cross-origin redirect is refused before the second request", r.error?.startsWith("The site redirected") && log.length === 1, JSON.stringify(log));
log = [];
r = await scanSite(site({
  "https://amabakes.com/": { status: 301, location: "/home", body: "" },
  "https://amabakes.com/home": { body: verifiedHome }
}, log), "https://amabakes.com", TOKEN, false);
ok("same-origin public redirect is followed manually", r.verified && log.slice(0, 2).join(",") === "https://amabakes.com/,https://amabakes.com/home", JSON.stringify(log));
log = [];
r = await scanSite(site({
  "https://amabakes.com/": { status: 301, location: "https://www.amabakes.com/", body: "" },
  "https://www.amabakes.com/": { body: verifiedHome },
  "https://www.amabakes.com/sitemap.xml": { body: "<urlset><url><loc>https://www.amabakes.com/menu</loc></url></urlset>" }
}, log), "https://amabakes.com", TOKEN, false);
ok("site.com -> www.site.com redirect is followed and its pages are read", r.verified && r.pages.some(p => p.url === "https://www.amabakes.com/menu"), JSON.stringify(log));
log = [];
r = await scanSite(site({
  "https://amabakes.com/": { status: 302, location: "https://www.evil-amabakes.com/", body: "" }
}, log), "https://amabakes.com", TOKEN, false);
ok("a look-alike host is not treated as the same site", r.error?.startsWith("The site redirected") && log.length === 1, JSON.stringify(log));
r = await scanSite(site({}), "http://amabakes.com", TOKEN, false);
ok("http address refused before any request", r.error === "The address is not a public https site." && !r.reachable);
r = await scanSite(site({ "https://gone.example.com/": { status: 500, body: "err" } }), "https://gone.example.com", TOKEN, false);
ok("server error recorded with its code", r.reachable && r.status_code === 500);
let t = 1000; r = await scanSite(site({ "https://amabakes.com/": { body: "x" } }), "https://amabakes.com", TOKEN, false, () => (t += 1234));
ok("response time measured", r.ms === 1234, String(r.ms));

console.log(`${pass} of ${pass + fail} passed`);
process.exit(fail ? 1 : 0);
