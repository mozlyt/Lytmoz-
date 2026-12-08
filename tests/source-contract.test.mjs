import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

// A repeated function name silently replaces the earlier one (this hid HQ's
// client operations until PR #1), so every page and script is checked.
for (const file of ["admin.html", "portal.html", "assets/api.js", "assets/chat.js", "assets/content.js", "assets/site.js"]) {
  test(`${file} has no duplicate named function declarations`, async () => {
    const source = await read("../" + file);
    const names = [...source.matchAll(/function\s+([A-Za-z_$][\w$]*)\s*\(/g)].map((m) => m[1]);
    const counts = new Map();
    for (const name of names) counts.set(name, (counts.get(name) || 0) + 1);
    const duplicates = [...counts].filter(([, count]) => count > 1).map(([name]) => name);
    assert.deepEqual(duplicates, []);
  });
}

test("HQ client operations and staff tasks use separate loaders", async () => {
  const html = await read("../admin.html");
  assert.match(html, /function\s+loadClientOperations\s*\(/);
  assert.match(html, /function\s+loadStaffWork\s*\(/);
  assert.doesNotMatch(html, /\bloadWork\s*\(/);
  assert.match(html, /loadClientOperations\(\);\s*loadStaffWork\(\)/);
});

test("notification and dashboard read markers use separate helpers", async () => {
  const html = await read("../admin.html");
  assert.match(html, /function\s+seenAt\s*\(\)/);
  assert.match(html, /function\s+ownerSeenAt\s*\(k\)/);
  assert.doesNotMatch(html, /\bseenAt\('(requests|files|quality)'\)/);
  assert.match(html, /ownerSeenAt\('(requests|files|quality)'\)/);
});

test("client group candidate RPC returns no candidates to non-clients", async () => {
  const sql = await read("../supabase/client_groups.sql");
  const start = sql.indexOf("create or replace function public.group_candidates");
  assert.notEqual(start, -1, "group_candidates definition exists");
  const end = sql.indexOf("create or replace function", start + 1);
  const fn = sql.slice(start, end === -1 ? undefined : end);
  assert.match(fn, /caller\.role\s*=\s*'client'/);
  assert.match(fn, /else\s+'\[\]'::json/i);
});

test("Paystack verifier checks role, ownership, invoice metadata, currency and remaining amount", async () => {
  const source = await read("../supabase/functions/paystack-verify/index.ts");
  assert.match(source, /profile\?\.role\s*!==\s*"client"/);
  assert.match(source, /seen\.client_id\s*===\s*user\.id/);
  assert.match(source, /meta\.lytmoz_invoice/);
  assert.match(source, /t\.currency\s*!==\s*inv\.currency/);
  assert.match(source, /amountCents\s*>\s*remainingCents/);
});

test("overpayment guard serializes checks and excludes the updated payment row", async () => {
  const sql = await read("../supabase/payments_prevent_overpayment.sql");
  assert.match(sql, /for update/i);
  assert.match(sql, /p\.id\s*<>\s*new\.id/i);
  assert.match(sql, /before insert or update of invoice_id, amount_cents, currency, status/i);
  assert.match(sql, /confirmed_total\s*\+\s*new\.amount_cents\s*-\s*refund_total\s*>\s*invoice_amount/i);
});
