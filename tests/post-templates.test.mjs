// Ready-made social post templates in Design Studio (25 Dec 2026).
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const C = require("../assets/design-core.js");
const P = require("../assets/post-templates.js");
const r = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");

test("there are ready-made posts in Instagram and Facebook sizes", () => {
  assert.ok(P.TEMPLATES.length >= 14);
  const sizes = new Set(P.TEMPLATES.map((t) => t.format_id));
  for (const f of ["ig-square", "ig-portrait", "ig-story"]) assert.ok(sizes.has(f), f);
  for (const k of ["Sale", "Shop", "Food", "Beauty", "Church", "Event", "Hiring", "Property", "School", "Greeting"]) assert.ok(P.KINDS.includes(k), k);
  assert.equal(new Set(P.TEMPLATES.map((t) => t.id)).size, P.TEMPLATES.length);
});

test("every template is a valid Design Studio document with blanks to fill", () => {
  for (const t of P.TEMPLATES) {
    const d = P.doc(t.id), f = C.format(t.format_id);
    assert.ok(f && f.w === t.w && f.h === t.h, t.id);
    assert.equal(d.pages.length, 1);
    assert.ok(JSON.stringify(d).length < 1500000);
    const layers = d.pages[0].layers;
    assert.ok(layers.length > 3 && layers.length <= 400, t.id);
    for (const L of layers) {
      assert.ok(["text", "image", "rect", "ellipse"].includes(L.type), t.id + " " + L.type);
      if (L.type === "text") { assert.ok(C.FONTS.includes(L.font), t.id + " font " + L.font); assert.ok(L.text.length <= 2000); }
      if (L.type === "image") assert.equal(L.src, "", t.id + " photo frames start empty (no outside pictures)");
      assert.ok(L.x < t.w && L.y < t.h && L.x + L.w > 0 && L.y + L.h > 0, t.id + " layer on the page");
    }
    assert.ok(layers.filter((L) => L.field).length >= 3, t.id + " has blanks");
    assert.ok(layers.some((L) => L.type === "text" && L.field), t.id + " has words to change");
    assert.equal(d.ready, t.id);
    assert.ok(!d.pages[0].bg.src);
    assert.deepEqual(C.claims(C.docText(d)), [], t.id + " makes no risky claims");
  }
});

test("each use gets its own copy", () => {
  const a = P.doc("hiring"), b = P.doc("hiring");
  a.pages[0].layers[0].fill = "#000000";
  assert.notEqual(b.pages[0].layers[0].fill, "#000000");
  assert.notEqual(a.pages[0].layers[1].id, b.pages[0].layers[1].id);
});

test("Design Studio shows them as Ready-made and saves a copy as the person's own design", () => {
  const ds = r("assets/design-app.js"), ch = r("assets/creative-app.js"), admin = r("admin.html");
  assert.match(ds, /\['ready', 'Ready-made'\]/);
  assert.match(ds, /rpc\('design_save', \{ id_: null, kind_: 'design', title_: \(fs\.length > 1 \|\| !own \? t\.name/);
  assert.match(ds, /\(d\.template_id \|\| doc\.ready\) && hasBlanks\(doc\)/);
  assert.ok(ch.includes("['post', 'Design templates', '🎨', 'go:design:ready']"));
  assert.ok(admin.indexOf("assets/design-core.js") < admin.indexOf("assets/post-templates.js") && admin.indexOf("assets/post-templates.js") < admin.indexOf("assets/design-app.js"));
});
