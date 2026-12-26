// Ready-made website templates in Website Builder (25 Dec 2026).
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const T = require("../assets/site-templates.js");
const r = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");

// the same rules as pf_html_checks in the database
function checks(h, name) {
  const forms = (h.match(/<form\b/gi) || []).length, safe = (h.match(/<form[^>]*action=["']#["']/gi) || []).length;
  return {
    complete: /^\s*<!doctype html/i.test(h) && /<\/html>\s*$/i.test(h), phones: /<meta[^>]+name=["']?viewport/i.test(h), title: /<title>[^<]{3,}<\/title>/i.test(h),
    lang: /<html[^>]+lang=/i.test(h), noScripts: !/<script[^>]+src=["']?(https?:)?\/\//i.test(h), forms: forms === safe && forms > 0, https: !/(src|href)=["']http:\/\//i.test(h),
    alts: (h.match(/<img\b/gi) || []).length === (h.match(/<img[^>]*\balt=/gi) || []).length, name: h.toLowerCase().includes(name.toLowerCase()), size: Buffer.byteLength(h) <= 800000,
    confirm: (h.match(/\[confirm:/gi) || []).length
  };
}

test("there are ready-made templates for the businesses Lytmoz sells to", () => {
  const ids = T.TEMPLATES.map((t) => t.id);
  for (const id of ["restaurant", "salon", "church", "school", "clinic", "shop", "realestate", "agency", "hotel", "fitness"]) assert.ok(ids.includes(id), id);
  assert.equal(new Set(ids).size, ids.length);
  for (const t of T.TEMPLATES) assert.ok(readFileSync(new URL("../assets/site-templates/" + t.id + ".jpg", import.meta.url)).length > 5000, t.id + " picture");
});

test("every template makes a page that passes Website Builder's checks once the facts are filled in", () => {
  for (const t of T.TEMPLATES) {
    const d = T.start(t.id, "Ama Test Business");
    const first = checks(T.render(t.id, d), "Ama Test Business");
    for (const k of ["complete", "phones", "title", "lang", "noScripts", "forms", "https", "alts", "name", "size"]) assert.ok(first[k], t.id + " " + k);
    assert.ok(first.confirm > 0, t.id + " starts with facts to confirm, so it cannot be published unfilled");
    // fill every fact in, the way a person would in the editor
    const fill = (v) => typeof v === "string" ? v.replace(/\[confirm:[^\]]*\]/gi, "GH₵ 100") : Array.isArray(v) ? v.map(fill) : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, fill(x)])) : v;
    const done = fill(d); done.phone = "024 123 4567"; done.whatsapp = "024 123 4567"; done.email = "hi@ama.com";
    const page = T.render(t.id, done);
    assert.equal(checks(page, "Ama Test Business").confirm, 0, t.id);
    assert.match(page, /https:\/\/wa\.me\/233241234567/, t.id + " WhatsApp link");
    assert.deepEqual(T.todo(done), []);
  }
});

test("the gallery shows sample facts, never [confirm: …]", () => {
  for (const t of T.TEMPLATES) assert.equal(checks(T.render(t.id, T.start(t.id), { sample: true }), t.data.name).confirm, 0, t.id);
});

test("a saved page can be opened again with its words and photos", () => {
  const d = T.start("shop", "Kofi's <Shop>");
  d.items[1].t = "Smock & cap"; d.colors = { c1: "#123456", c2: "#abcdef" }; d.show.gallery = false;
  d.imgs.hero = "data:image/jpeg;base64,AAAA"; d.imgs.i2 = "data:image/jpeg;base64,BBBB";
  const page = T.render("shop", d), back = T.parse(page);
  assert.equal(back.name, "Kofi's <Shop>"); assert.equal(back.items[1].t, "Smock & cap"); assert.equal(back.colors.c1, "#123456"); assert.equal(back.show.gallery, false);
  assert.deepEqual(back.imgs, { hero: "data:image/jpeg;base64,AAAA", i2: "data:image/jpeg;base64,BBBB" });
  assert.ok(!page.includes("<Shop>"), "words are escaped in the page");
  assert.ok(!/<\/script>[\s\S]*<Shop>/.test(page));
  assert.equal(T.parse("<!DOCTYPE html><html><body>AI page</body></html>"), null);
});

test("WhatsApp numbers become wa.me links only when they are real numbers", () => {
  assert.equal(T.digits("024 123 4567"), "233241234567");
  assert.equal(T.digits("+233 24 123 4567"), "233241234567");
  assert.equal(T.digits("[confirm: WhatsApp number]"), "");
  assert.equal(T.digits(""), "");
});

test("the database saves template pages as prototypes, with the usual rights and limits", () => {
  const sql = r("supabase/migrations/20261225190000_website_templates.sql");
  assert.match(sql, /'template', 'manual'/);
  assert.match(sql, /function public\.pf_template_build\(pid bigint, title_ text, html_ text, kind_ text default 'template', parent_ bigint default null\)/);
  assert.match(sql, /public\.pf_lock\(pid\)/);
  assert.match(sql, /octet_length\(html_\) > 800000/);
  assert.match(sql, /'ready', html_, auth\.uid\(\), pid/);
  assert.match(sql, /function public\.pf_build_html[\s\S]*pf_manager\(p\.kind\)/);
  assert.match(sql, /'provider', b\.provider/);
  assert.match(sql, /revoke all on function public\.pf_template_build[\s\S]*from public, anon/);
  assert.doesNotMatch(sql, /grant execute[^;]*to anon/);
});

test("Website Builder opens the gallery, the editor and saves through pf_template_build", () => {
  const wb = r("assets/websites-app.js"), ed = r("assets/site-template-editor.js"), admin = r("admin.html");
  assert.ok(admin.indexOf("assets/site-templates.js") < admin.indexOf("assets/site-template-editor.js") && admin.indexOf("assets/site-template-editor.js") < admin.indexOf("assets/websites-app.js"));
  assert.match(wb, /rpc\('pf_template_build', \{ pid: e\.pid, title_: .+?, html_: page, kind_: e\.parent \? 'manual' : 'template', parent_: e\.parent \}\)/);
  assert.match(wb, /rpc\('pf_build_html', \{ pid: W\.id, build_id_: bid \}\)/);
  assert.match(wb, /Change words and pictures/);
  assert.match(wb, /Leave without saving\?/);
  assert.match(ed, /sandbox="allow-same-origin"/);
  assert.doesNotMatch(ed, /allow-scripts/);
  assert.match(ed, /toDataURL\('image\/jpeg'/);
});
