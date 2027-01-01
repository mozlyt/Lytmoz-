// Tests for supabase/functions/market-sync/sync.ts with a pretend internet.
// Run: node --experimental-strip-types --no-warnings tests/edge/market_sync_test.mjs
import { read, safeBase, text, linkFor } from "../../supabase/functions/market-sync/sync.ts";
let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const calls = [];
function net(routes) {
  return async (url, init = {}) => {
    calls.push({ url, init });
    const h = routes[url];
    if (!h) return { ok: false, status: 404, text: async () => "not found" };
    const v = typeof h === "function" ? h(init) : h;
    return { ok: v.status ? v.status < 400 : true, status: v.status || 200, text: async () => (typeof v.body === "string" ? v.body : JSON.stringify(v.body)) };
  };
}
const shopifyPage = (n, from) => ({ body: { products: Array.from({ length: n }, (_, i) => ({ id: from + i, title: "Item " + (from + i), handle: "item-" + (from + i),
  body_html: "<p>Nice &amp; <b>soft</b></p><script>x()</script>", product_type: "Dresses", variants: [{ price: "45.5", available: true }], images: [{ src: "https://cdn.shopify.com/i" + (from + i) + ".jpg" }] })) } });

// ---- Shopify ----
let r = await read(net({ "https://amafashion.com/products.json?limit=250&page=1": shopifyPage(250, 1), "https://amafashion.com/products.json?limit=250&page=2": shopifyPage(3, 251) }),
  { source: 1, kind: "shop", type: "shopify", site: "https://amafashion.com" });
ok("Shopify: every page is read until a short page", r.length === 253 && calls.length === 2);
ok("name, price, photo, category and the product's own page", r[0].name === "Item 1" && r[0].price === "45.50" && r[0].photo === "https://cdn.shopify.com/i1.jpg" && r[0].category === "Dresses" && r[0].buy_url === "https://amafashion.com/products/item-1");
ok("descriptions are plain text, scripts removed", r[0].description === "Nice & soft", JSON.stringify(r[0].description));
r = await read(net({ "https://amafashion.com/products.json?limit=250&page=1": { body: { products: [{ id: 9, title: "Sold out", handle: "s", variants: [{ price: "1", available: false }] }] } } }),
  { source: 1, kind: "shop", type: "shopify", site: "https://amafashion.com/shop" });
ok("Shopify: sold out everywhere means hidden; the shop's own address root is used", r[0].hidden === true && calls.at(-1).url === "https://amafashion.com/products.json?limit=250&page=1");

// ---- WooCommerce ----
r = await read(net({ "https://woo.example.com/wp-json/wc/store/v1/products?per_page=100&page=1": { body: [
  { id: 5, name: "Shea butter &amp; oil", short_description: "<p>Pure</p>", permalink: "https://woo.example.com/p/shea", prices: { price: "4550", currency_minor_unit: 2 }, images: [{ src: "https://woo.example.com/s.jpg" }], categories: [{ name: "Skin care" }], is_in_stock: true, is_purchasable: true },
  { id: 6, name: "Out", prices: { price: "100", currency_minor_unit: 0 }, is_in_stock: false, permalink: "http://woo.example.com/p/out" }] } }),
  { source: 2, kind: "shop", type: "woocommerce", site: "https://woo.example.com" });
ok("WooCommerce: price from minor units, names decoded", r[0].price === "45.50" && r[0].name === "Shea butter & oil" && r[0].category === "Skin care" && r[0].description === "Pure");
ok("out of stock is hidden; a non-https link is dropped", r[1].hidden === true && r[1].price === "100.00" && r[1].buy_url === null);

// ---- a connected business's public catalogue (MOZLYT-like) ----
r = await read(net({ "https://ziaoopnwhmmrtnmeotia.supabase.co/rest/v1/rpc/get_country_catalog": (init) => ({ body: [
  { id: 1, name: "Full-Body Massage Chair", photo: "img/p/chair.jpg", status: "available", category: "Massage tools", description: "None", suggested_price: 2500 },
  { id: 2, name: "Hidden thing", photo: "https://cdn.x.com/h.jpg", status: "hidden", category: "Other", suggested_price: null }] }) }),
  { source: 3, kind: "connected", door_url: "https://ziaoopnwhmmrtnmeotia.supabase.co", public_key: "sb_publishable_TEST", fn: "get_country_catalog", args: { p_country: "gh" },
    map: { id: "id", name: "name", description: "description", price: "suggested_price", photo: "photo", category: "category", status: "status", hidden: ["hidden"] }, buy_url: "https://mozlyt.com/gh/shop.html" });
const c = calls.at(-1);
ok("calls the business's own public function with its public key and arguments", c.init.method === "POST" && c.init.headers.apikey === "sb_publishable_TEST" && c.init.body === '{"p_country":"gh"}');
ok("fields follow the map; a photo path becomes a full link on the business's site", r[0].ref === "1" && r[0].price === "2500.00" && r[0].photo === "https://mozlyt.com/img/p/chair.jpg" && r[0].category === "Massage tools", JSON.stringify(r[0]));
ok("'None' descriptions are empty; buy goes to the business's shop page", r[0].description === null && r[0].buy_url === "https://mozlyt.com/gh/shop.html");
ok("a status the map lists as hidden is hidden; no price stays empty", r[1].hidden === true && r[1].price === null);

// ---- refusals ----
const fails = async (t, f = net({})) => { try { await read(f, t); return ""; } catch (e) { return e.message; } };
ok("an http shop address is refused", /not allowed/.test(await fails({ kind: "shop", type: "shopify", site: "http://amafashion.com" })));
ok("an address that is a bare IP is refused", /not allowed/.test(await fails({ kind: "shop", type: "shopify", site: "https://10.0.0.5" })));
ok("localhost is refused", /not allowed/.test(await fails({ kind: "shop", type: "shopify", site: "https://localhost" })));
ok("a connected door that is not a Supabase address is refused", /not set up/.test(await fails({ kind: "connected", door_url: "https://evil.example.com", public_key: "k", fn: "get_x" })));
ok("an odd function name is refused", /not set up/.test(await fails({ kind: "connected", door_url: "https://abc.supabase.co", public_key: "k", fn: "x;drop" })));
ok("a shop that answers with an error is reported plainly", /answered 503/.test(await fails({ kind: "shop", type: "shopify", site: "https://down.com" }, net({ "https://down.com/products.json?limit=250&page=1": { status: 503, body: "" } }))));
ok("a catalogue that is not a list is refused", /did not return a list/.test(await fails({ kind: "connected", door_url: "https://abc.supabase.co", public_key: "k", fn: "get_x" }, net({ "https://abc.supabase.co/rest/v1/rpc/get_x": { body: { error: "x" } } }))));
ok("too much data is refused", /too much data/.test(await fails({ kind: "connected", door_url: "https://abc.supabase.co", public_key: "k", fn: "get_x" }, net({ "https://abc.supabase.co/rest/v1/rpc/get_x": { body: "[" + "1,".repeat(3500000) + "1]" } }))));
ok("listings need a reference and a name", (await read(net({ "https://abc.supabase.co/rest/v1/rpc/get_x": { body: [{ id: 1, name: "" }, { name: "x" }, { id: 3, name: "Ok" }] } }), { kind: "connected", door_url: "https://abc.supabase.co", public_key: "k", fn: "get_x", map: { id: "id", name: "name" } })).length === 1);
ok("safe addresses only", safeBase("https://shop.example.com/x") && !safeBase("https://user:pw@shop.example.com") && !safeBase("https://shop.example.com:8443") && !safeBase("ftp://x.com"));
ok("html to text keeps line breaks", text("<p>A</p><p>B<br>C</p>") === "A\nB\nC");

// ---- part 2: plain name lists (services) and each product's own link ----
r = await read(net({ "https://ziaoopnwhmmrtnmeotia.supabase.co/rest/v1/rpc/provider_service_list": { body: ["Shiatsu massage", "Chair massage", "", "Shiatsu massage"] } }),
  { source: 4, kind: "connected", door_url: "https://ziaoopnwhmmrtnmeotia.supabase.co", public_key: "k", fn: "provider_service_list", args: {}, map: { id: "name", name: "name" }, buy_url: "https://mozlyt.com/gh/services.html" });
ok("a plain list of names becomes listings, each name its own reference", r.length === 3 && r[0].ref === "Shiatsu massage" && r[0].name === "Shiatsu massage" && r[1].name === "Chair massage", JSON.stringify(r));
ok("names-only listings have no price, photo or description; Book goes to the booking page", r[0].price === null && r[0].photo === null && r[0].description === null && r[0].buy_url === "https://mozlyt.com/gh/services.html");
r = await read(net({ "https://abc.supabase.co/rest/v1/rpc/get_x": { body: [{ id: 17, name: "Mat", photo: "img/p/m.jpg" }, { id: "a b", name: "Odd" }] } }),
  { source: 5, kind: "connected", door_url: "https://abc.supabase.co", public_key: "k", fn: "get_x", map: { id: "id", name: "name", photo: "photo" }, buy_url: "https://mozlyt.com/gh/shop.html?p={id}" });
ok("{id} in the buy link gives each product its own link", r[0].buy_url === "https://mozlyt.com/gh/shop.html?p=17", r[0].buy_url);
ok("ids are made safe for links", r[1].buy_url === "https://mozlyt.com/gh/shop.html?p=a%20b", r[1].buy_url);
ok("photo paths still resolve against the business's site", r[0].photo === "https://mozlyt.com/img/p/m.jpg", r[0].photo);
ok("a buy link without {id} is the same for every listing", linkFor("https://mozlyt.com/gh/shop.html", "9") === "https://mozlyt.com/gh/shop.html");
ok("an unsafe buy link gives no link", linkFor("http://mozlyt.com/x?p={id}", "9") === null && linkFor(null, "9") === null);

// ---- custom product lists (feeds), 1 Jan 2027 ----
const lytList = [{ id: "g1", name: "Massage gun", price: 200, photo: "/img/gun.jpg", link: "https://ama-shop.com/p/g1", category: "Wellness", description: "<b>Six</b> speeds", available: true },
  { id: "g2", name: "Neck massager", price: "GHS 1,250.50", image: "https://cdn.example.net/n.jpg", url: "https://evil.example.com/steal", available: false },
  { id: "", name: "No id" }];
calls.length = 0;
r = await read(net({ "https://ama-shop.com/feed.json": { body: lytList } }), { source: 9, kind: "feed", url: "https://ama-shop.com/feed.json", site: "https://ama-shop.com" });
ok("feed JSON: rows without an id are dropped", r.length === 2, JSON.stringify(r));
ok("feed JSON: name, price, photo resolved on the shop's site, category, link", r[0].name === "Massage gun" && r[0].price === "200.00" && r[0].photo === "https://ama-shop.com/img/gun.jpg" && r[0].category === "Wellness" && r[0].buy_url === "https://ama-shop.com/p/g1" && r[0].description === "Six speeds", JSON.stringify(r[0]));
ok("feed JSON: money written with commas and a currency is read", r[1].price === "1250.50", r[1].price);
ok("feed JSON: a buy link to another website is dropped", r[1].buy_url === null);
ok("feed JSON: unavailable means hidden", r[1].hidden === true && r[0].hidden === false);
ok("feed: fetched once, without following redirects", calls.length === 1 && calls[0].init.redirect === "error");
r = await read(net({ "https://ama-shop.com/feed.json": { body: { products: lytList.slice(0, 1) } } }), { source: 9, kind: "feed", url: "https://ama-shop.com/feed.json", site: "https://ama-shop.com" });
ok("feed JSON: an object with a products list works too", r.length === 1 && r[0].ref === "g1");
const csv = 'id,title,description,link,image_link,price,sale_price,availability,product_type\n' +
  'A1,"Oil, lavender","Calming ""sleep"" oil",https://www.ama-shop.com/p/a1,https://cdn.example.net/a1.jpg,45.00 GHS,,in stock,Oils\n' +
  'A2,Foot roller,"Line one\nline two",https://ama-shop.com/p/a2,https://cdn.example.net/a2.jpg,120.00 GHS,99.00 GHS,out of stock,Tools\n';
r = await read(net({ "https://shop.ama-shop.com/google.csv": { body: csv } }), { source: 9, kind: "feed", url: "https://shop.ama-shop.com/google.csv", site: "https://ama-shop.com" });
ok("feed CSV (Google/Facebook): both rows read, quotes and commas kept", r.length === 2 && r[0].name === "Oil, lavender" && r[0].description === 'Calming "sleep" oil', JSON.stringify(r));
ok("feed CSV: price, photo, category, link on a subdomain of the shop", r[0].price === "45.00" && r[0].photo === "https://cdn.example.net/a1.jpg" && r[0].category === "Oils" && r[0].buy_url === "https://www.ama-shop.com/p/a1");
ok("feed CSV: the sale price wins, out of stock is hidden, new lines inside a field stay", r[1].price === "99.00" && r[1].hidden === true && r[1].description === "Line one\nline two", JSON.stringify(r[1]));
const tsv = 'g:id\tg:title\tg:price\tg:availability\nT1\tTowel\t15 GHS\tin_stock\n';
r = await read(net({ "https://ama-shop.com/meta.tsv": { body: tsv } }), { source: 9, kind: "feed", url: "https://ama-shop.com/meta.tsv", site: "https://ama-shop.com" });
ok("feed TSV with g: headers works", r.length === 1 && r[0].name === "Towel" && r[0].price === "15.00" && !r[0].hidden, JSON.stringify(r));
ok("feed on another website is refused", /own website/.test(await fails({ kind: "feed", url: "https://evil.com/feed.json", site: "https://ama-shop.com" })));
ok("feed that only looks like the shop's domain is refused", /own website/.test(await fails({ kind: "feed", url: "https://ama-shop.com.evil.com/feed.json", site: "https://ama-shop.com" })));
ok("feed over http is refused", /own website/.test(await fails({ kind: "feed", url: "http://ama-shop.com/feed.json", site: "https://ama-shop.com" })));
ok("a feed that is HTML is refused plainly", /not JSON or CSV/.test(await fails({ kind: "feed", url: "https://ama-shop.com/feed", site: "https://ama-shop.com" }, net({ "https://ama-shop.com/feed": { body: "<html><body>Hi</body></html>" } }))));
ok("broken JSON is refused plainly", /not valid JSON/.test(await fails({ kind: "feed", url: "https://ama-shop.com/f.json", site: "https://ama-shop.com" }, net({ "https://ama-shop.com/f.json": { body: "[{\"id\":1," } }))));
console.log(`${pass} of ${pass + fail} passed`);
process.exit(fail ? 1 : 0);
