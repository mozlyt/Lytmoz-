import { assertEquals } from "jsr:@std/assert@1";
import { hasExactTxt, normalizeTxt } from "./dns.ts";

const expected = "lytmoz-shop-verification=00000000-0000-4000-8000-000000000000";

Deno.test("matches the exact TXT challenge", () => {
  assertEquals(hasExactTxt([{ type: 16, data: '"' + expected + '"' }], expected), true);
});

Deno.test("joins DNS TXT chunks before comparing", () => {
  assertEquals(normalizeTxt('"lytmoz-shop-verification=00000000-0000-4000-8000-" "000000000000"'), expected);
});

Deno.test("rejects a different token", () => {
  assertEquals(hasExactTxt([{ type: 16, data: '"lytmoz-shop-verification=wrong"' }], expected), false);
});

Deno.test("ignores non-TXT records and malformed answers", () => {
  assertEquals(hasExactTxt([{ type: 1, data: expected }, null, { type: 16, data: "" }], expected), false);
  assertEquals(hasExactTxt(null, expected), false);
});
