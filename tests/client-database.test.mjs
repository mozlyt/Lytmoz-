import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Client database: one row per website, closed table, only staff who manage websites change it", async () => {
  const sql = await read("../supabase/migrations/20261231210000_client_database.sql");
  assert.match(sql, /create table public\.platform_client_db \(\s*platform_id bigint primary key references public\.platforms\(id\) on delete cascade/);
  assert.match(sql, /alter table public\.platform_client_db enable row level security/);
  assert.match(sql, /revoke all on public\.platform_client_db from public, anon, authenticated/);
  for (const fn of ["pf_clientdb_save", "pf_clientdb_mark", "pf_clientdb_remove"])
    assert.match(sql, new RegExp("function public\\." + fn + "[\\s\\S]{0,400}p public\\.platforms := public\\.pf_lock\\(pid\\)"), fn);
  assert.match(sql, /revoke all on function public\.pf_key_kind\(text, text\) from public, anon, authenticated/);
  assert.doesNotMatch(sql, /platform_events_kind_check|drop table|drop function|delete from public\.platforms/); // additive only
});

test("Client database: secret keys and passwords are refused, never stored or logged", async () => {
  const sql = await read("../supabase/migrations/20261231210000_client_database.sql");
  assert.match(sql, /sb_secret_/);
  assert.match(sql, /service_role/);
  assert.match(sql, /if kk = 'secret' then\s*raise exception/);
  assert.match(sql, /history keeps which fields changed, never the key itself/);
  assert.doesNotMatch(sql, /'public_key', k\)|detail.*public_key_/);
});

test("Client database: Website Builder shows it as step 6 after the domain", async () => {
  const js = await read("../assets/websites-app.js");
  const i = js.indexOf("window.LZDomain.slot(p)"), j = js.indexOf("window.LZClientDb.slot(p)");
  assert.ok(i > 0 && j > i, "step 6 comes after step 5");
  const ui = await read("../assets/site-clientdb.js");
  for (const s of ["6. Client\\'s own database", "Lytmoz is invited as <b>Developer</b>", "Never paste the secret key or the database password", "pf_clientdb_get", "pf_clientdb_save", "pf_clientdb_mark", "/auth/v1/health"])
    assert.ok(ui.includes(s), s);
  assert.doesNotMatch(ui, /window\.(alert|confirm|prompt)\(/);
  assert.doesNotMatch(ui, /localStorage|console\.log/);
  const admin = await read("../admin.html");
  assert.ok(admin.indexOf("assets/site-domain.js") < admin.search(/assets\/site-clientdb\.js\?v=\d+/));
});
