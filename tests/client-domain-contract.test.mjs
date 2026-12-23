import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Domain step: the database keeps one domain per website and the Cloudflare token stays on the server", async () => {
  const sql = await read("../supabase/migrations/20261223100000_hq_client_domains.sql");
  assert.match(sql, /create table public\.platform_domains/);
  assert.match(sql, /platform_domains_one_per_site on public\.platform_domains \(platform_id\) where status <> 'removed'/);
  assert.match(sql, /platform_domains_one_host on public\.platform_domains \(host\) where status <> 'removed'/);
  assert.match(sql, /revoke all on public\.platform_domains from public, anon, authenticated/);
  assert.match(sql, /revoke all on function public\.pf_domain_record\(bigint, jsonb\) from public, anon, authenticated/);
  assert.match(sql, /grant execute on function public\.pf_domain_record\(bigint, jsonb\) to service_role/);
  assert.match(sql, /p public\.platforms := public\.pf_lock\(pid\)/); // only people who may manage the website
  for (const k of ["'domain_added'", "'domain_live'", "'domain_problem'", "'domain_removed'", "'enquiry'", "'listings_ordered'"]) assert.ok(sql.includes(k), k);
  assert.doesNotMatch(sql, /pf_publish|pf_public_url|drop table|delete from public\.platforms/); // Publish is left to its own change
});

test("Domain step: the function reads the token through integration_secret and checks the person first", async () => {
  const ts = await read("../supabase/functions/site-domain/index.ts");
  assert.ok(ts.indexOf('asUser.rpc("pf_domain_ticket"') < ts.indexOf('rpc("integration_secret"'), "permission check comes before the token is read");
  assert.match(ts, /admin\.rpc\("pf_domain_record"/);
  assert.match(ts, /ORIGINS = \["https:\/\/lytmoz\.com", "https:\/\/www\.lytmoz\.com"\]/);
  const logic = await read("../supabase/functions/site-domain/domain.ts");
  assert.match(logic, /https:\/\/api\.cloudflare\.com\/client\/v4/);
  assert.match(logic, /cloudflare-dns\.com\/dns-query/);
  assert.doesNotMatch(logic, /console\.log|key\s*\+\s*["']/);
});

test("Domain step: Website Builder shows it as step 5 without touching Publish", async () => {
  const js = await read("../assets/websites-app.js");
  assert.match(js, /if \(window\.LZDomain\) out \+= window\.LZDomain\.slot\(p\);/);
  const ui = await read("../assets/site-domain.js");
  for (const s of ["5. Client\\'s own domain", "Connect domain", "Check now", "Remove domain", "Live with padlock", "Waiting for the record", "Send on WhatsApp", "CNAME", "Pages Edit", "so their email keeps working"])
    assert.ok(ui.includes(s), s);
  assert.match(ui, /pf_domain_get/);
  assert.match(ui, /functions\/v1\/site-domain/);
  assert.doesNotMatch(ui, /window\.(alert|confirm|prompt)\(/);
  const admin = await read("../admin.html");
  assert.ok(admin.indexOf("assets/websites-app.js") < admin.indexOf("assets/site-domain.js?v=1"));
});

test("Domain step: the Cloudflare and internet checks pass with a pretend internet", () => {
  const out = execFileSync(process.execPath, ["--experimental-strip-types", "--no-warnings", fileURLToPath(new URL("./edge/site_domain_test.mjs", import.meta.url))], { encoding: "utf8" });
  assert.match(out, /site-domain: \d+ passed, 0 failed/);
});
