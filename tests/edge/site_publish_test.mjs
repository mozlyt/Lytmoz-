// Tests for supabase/functions/site-publish/publish.ts with a pretend Cloudflare (no network).
// Run: node --experimental-strip-types --no-warnings tests/edge/site_publish_test.mjs
import { deploy, siteFiles, offlineFiles, hashOf, HEADERS, withForms, FORMS_SRC } from "../../supabase/functions/site-publish/publish.ts";

let pass = 0, fail = 0;
const ok = (name, cond, info = "") => { if (cond) pass++; else { fail++; console.log("FAIL", name, info); } };
const ACC = "0123456789abcdef0123456789abcdef", KEY = "tok";
const CF = "https://api.cloudflare.com/client/v4";
const P = CF + "/accounts/" + ACC + "/pages/projects/ama-bakes";
function net(routes, log = []) {
  return async (url, init = {}) => {
    const m = (init.method || "GET") + " " + url; log.push({ m, init });
    let r = routes[m];
    if (typeof r === "function") r = r(init);
    if (r === "down") throw new Error("connection refused");
    if (!r) return { ok: false, status: 404, json: async () => ({ success: false, errors: [{ code: 8000007, message: "Project not found" }] }) };
    const st = r.status || 200;
    return { ok: st < 400, status: st, json: async () => r.body ?? {} };
  };
}
const proj = { body: { success: true, result: { name: "ama-bakes", subdomain: "ama-bakes-7x2.pages.dev" } } };
const base = (extra = {}) => ({
  ["GET " + P]: proj,
  ["GET " + P + "/upload-token"]: { body: { success: true, result: { jwt: "JWT" } } },
  ["POST " + CF + "/pages/assets/check-missing"]: (i) => ({ body: { success: true, result: JSON.parse(i.body).hashes } }),
  ["POST " + CF + "/pages/assets/upload"]: { body: { success: true, result: { successful_key_count: 1, unsuccessful_keys: [] } } },
  ["POST " + CF + "/pages/assets/upsert-hashes"]: { body: { success: true } },
  ["POST " + P + "/deployments"]: { body: { success: true, result: { id: "dep-1", url: "https://abc.ama-bakes-7x2.pages.dev" } } },
  ...extra,
});
const HTML = "<!DOCTYPE html><html><body><h1>Ama Bakes</h1></body></html>";

// hash rule: 32 lower-case hex, different for a different extension
const h1 = await hashOf("QUJD", "/index.html"), h2 = await hashOf("QUJD", "/x.css");
ok("hash is 32 lower-case hex", /^[0-9a-f]{32}$/.test(h1));
ok("extension changes the hash", h1 !== h2);

// full publish to an existing project
{
  const log = [];
  const r = await deploy(net(base(), log), KEY, ACC, "ama-bakes", siteFiles(HTML));
  ok("publishes", r.ok && r.host === "ama-bakes-7x2.pages.dev" && r.url === "https://ama-bakes-7x2.pages.dev" && r.deployment === "dep-1", JSON.stringify(r));
  const up = log.find((x) => x.m.endsWith("/pages/assets/upload"));
  ok("assets use the upload token", up.init.headers.Authorization === "Bearer JWT");
  const items = JSON.parse(up.init.body);
  ok("same page uploaded once (index and 404 share a hash)", items.length === 1 && items[0].base64 === true && items[0].metadata.contentType === "text/html");
  ok("uploaded bytes are the page", Buffer.from(items[0].value, "base64").toString() === HTML);
  const dep = log.find((x) => x.m === "POST " + P + "/deployments");
  ok("deployment uses the API token", dep.init.headers.Authorization === "Bearer " + KEY && !dep.init.headers["Content-Type"]);
  const f = dep.init.body;
  ok("manifest is a plain text field with leading slashes", typeof f.get("manifest") === "string" && Object.keys(JSON.parse(f.get("manifest"))).join() === "/index.html,/404.html");
  ok("manifest hashes match the upload", JSON.parse(f.get("manifest"))["/index.html"] === items[0].key);
  const hdr = f.get("_headers");
  ok("_headers is a file part", hdr && typeof hdr === "object" && hdr.name === "_headers" && (await hdr.text()) === HEADERS);
  ok("production branch", f.get("branch") === "main");
}

// new project is made first
{
  const log = [];
  const r = await deploy(net(base({ ["GET " + P]: undefined, ["POST " + CF + "/accounts/" + ACC + "/pages/projects"]: proj }), log), KEY, ACC, "ama-bakes", siteFiles(HTML));
  const mk = log.find((x) => x.m === "POST " + CF + "/accounts/" + ACC + "/pages/projects");
  ok("makes the project when missing", r.ok && mk && JSON.parse(mk.init.body).production_branch === "main" && JSON.parse(mk.init.body).name === "ama-bakes");
}

// nothing to upload when Cloudflare already has it
{
  const log = [];
  const r = await deploy(net(base({ ["POST " + CF + "/pages/assets/check-missing"]: { body: { success: true, result: [] } } }), log), KEY, ACC, "ama-bakes", siteFiles(HTML));
  ok("skips the upload when nothing is missing", r.ok && !log.some((x) => x.m.endsWith("/pages/assets/upload")));
}

// refusals
{
  const r = await deploy(net(base({ ["GET " + P]: { status: 403, body: { success: false, errors: [{ code: 10000, message: "Authentication error" }] } } })), KEY, ACC, "ama-bakes", siteFiles(HTML));
  ok("bad token explained", !r.ok && /Pages Edit/.test(r.error));
  const r2 = await deploy(net(base()), KEY, "acc123", "ama-bakes", siteFiles(HTML));
  ok("bad account id refused before calling", !r2.ok && /32 letters/.test(r2.error));
  const r3 = await deploy(net(base()), KEY, ACC, "Bad Name", siteFiles(HTML));
  ok("bad project refused", !r3.ok);
  const r4 = await deploy(net(base({ ["POST " + P + "/deployments"]: { status: 400, body: { success: false, errors: [{ code: 8000096, message: "Invalid manifest" }] } } })), KEY, ACC, "ama-bakes", siteFiles(HTML));
  ok("deployment error passed on", !r4.ok && /Invalid manifest/.test(r4.error));
  const r5 = await deploy(net(base({ ["GET " + P]: "down" })), KEY, ACC, "ama-bakes", siteFiles(HTML));
  ok("network down", !r5.ok && /reach Cloudflare/.test(r5.error));
  const r6 = await deploy(net(base({ ["POST " + CF + "/pages/assets/upload"]: { body: { success: true, result: { successful_key_count: 0, unsuccessful_keys: ["x"] } } } })), KEY, ACC, "ama-bakes", siteFiles(HTML));
  ok("failed upload stops before deploying", !r6.ok);
  const r7 = await deploy(net(base()), KEY, ACC, "ama-bakes", siteFiles("x".repeat(5_000_001)));
  ok("too big refused", !r7.ok && /too big/.test(r7.error));
}

// offline page
{
  const f = offlineFiles('Ama <script>');
  ok("offline page escapes the name and is not indexed", !/<script>/.test(f[0].body) && /noindex/.test(f[0].body) && /not available/.test(f[0].body));
}

// contact forms script
{
  const w = withForms("<html><body><p>x</p></body></html>", "ama-bakes");
  ok("forms script goes before </body>", w.includes('<script src="' + FORMS_SRC + '" data-site="ama-bakes" defer></script></body>'));
  ok("added once", withForms(w, "ama-bakes") === w);
  ok("bad link name adds nothing", withForms("<body></body>", "Bad\"name") === "<body></body>");
  ok("page without body still gets it", withForms("<h1>Hi</h1>", "ama-bakes").endsWith("defer></script>"));
  const f = siteFiles("<body></body>", "ama-bakes");
  ok("published files carry the forms script", f[0].body.includes(FORMS_SRC) && f[1].body.includes(FORMS_SRC));
}

console.log("site-publish edge tests:", pass, "passed,", fail, "failed");
if (fail) process.exit(1);
