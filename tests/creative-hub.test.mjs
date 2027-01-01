// Creative Hub (26 Dec 2026): App 47 renamed from AI Studio, a Templates section on its home, and every ready-made
// post template usable in many sizes.
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const C = require("../assets/design-core.js");
const P = require("../assets/post-templates.js");
const r = (p) => readFileSync(new URL("../" + p, import.meta.url), "utf8");

test("App 47 is called Creative Hub in the menu, the screens and the database", () => {
  const admin = r("admin.html");
  assert.match(admin, /label: 'Creative Hub'/);
  assert.match(admin, /\[47, 'Creative Hub', 'bolt'/);
  assert.doesNotMatch(admin, /'AI Studio'/);
  for (const f of ["assets/studio.js", "assets/design-app.js", "assets/creative-ai.js", "assets/creative-words.js", "assets/websites-app.js"]) {
    const s = r(f).replace(/Google AI Studio/g, "").replace(/formerly AI Studio/g, "");
    assert.doesNotMatch(s, /AI Studio/, f);
  }
  const sql = r("supabase/migrations/20261226090000_creative_hub_name.sql");
  assert.match(sql, /update public\.gov_applications\s+set name = 'Creative Hub'\s+where app_no = 47 and name = 'AI Studio'/);
  assert.doesNotMatch(sql, /\b(drop|delete|grant|revoke|alter)\b/i);
});

test("every template fits every listed size: inside the page, same words, same blanks", () => {
  const sizes = ["ig-square", "ig-portrait", "ig-story", "fb-post", "fb-landscape", "fb-cover", "wa-status", "tt-photo", "yt-thumb", "x-post", "li-landscape", "pin", "web-banner", "flyer-a5", "poster-a4"];
  for (const t of P.TEMPLATES) {
    const src = P.doc(t.id), words = (d) => d.pages[0].layers.filter((L) => L.type === "text").map((L) => L.text).sort().join("|");
    const fields = (d) => d.pages[0].layers.map((L) => L.field).filter(Boolean).sort().join("|");
    for (const id of sizes) {
      const f = C.format(id); assert.ok(f, id);
      const d = C.adaptDoc(src, t.w, t.h, f.w, f.h);
      assert.equal(d.pages[0].layers.length, src.pages[0].layers.length, t.id + " " + id);
      assert.equal(words(d), words(src), t.id + " " + id);
      assert.equal(fields(d), fields(src), t.id + " " + id);
      assert.equal(d.ready, t.id);
      for (const L of d.pages[0].layers) {
        assert.ok(L.w > 0 && L.h > 0 && Number.isFinite(L.x) && Number.isFinite(L.y), t.id + " " + id);
        if (L.type === "text" || L.field) assert.ok(L.x >= -1 && L.y >= -1 && L.x + L.w <= f.w + 1 && L.y + L.h <= f.h + 1, t.id + " " + id + " " + (L.field || L.text) + " stays on the page");
        if (L.type === "text") assert.ok(L.size >= 8, "text stays readable");
      }
    }
  }
});

test("a much wider size puts the main photo in its own column beside the words", () => {
  const t = P.get("new-arrival"), f = C.format("yt-thumb"), d = C.adaptDoc(P.doc(t.id), t.w, t.h, f.w, f.h);
  const photo = d.pages[0].layers.find((L) => L.type === "image" && L.field);
  assert.ok(photo.w >= f.w * 0.4 && photo.h >= f.h * 0.8, "the photo fills a column");
  const head = d.pages[0].layers.find((L) => L.field === "Headline");
  assert.ok(head.x + head.w <= photo.x + 2 || head.x >= photo.x + photo.w - 2, "the headline sits beside the photo");
  // close shapes keep the old resize
  const g = C.format("ig-portrait"), sq = P.get("sale-bold");
  assert.deepEqual(C.adaptDoc(P.doc(sq.id), sq.w, sq.h, g.w, g.h).pages[0].layers.map((L) => [L.x, L.y, L.w, L.h]), C.resizeDoc(P.doc(sq.id), sq.w, sq.h, g.w, g.h).pages[0].layers.map((L) => [L.x, L.y, L.w, L.h]));
});

test("Design Studio asks which sizes, makes one linked design per size and opens the first", () => {
  const ds = r("assets/design-app.js");
  assert.match(ds, /var READY_SIZES = \[/);
  assert.match(ds, /function sizePicker\(t\)/);
  assert.match(ds, /C\.adaptDoc\(P\.doc\(t\.id\), t\.w, t\.h, f\.w, f\.h\)/);
  assert.match(ds, /family_id_: family/);
  assert.match(ds, /case 'rmake':/);
  assert.match(ds, /Tick at least one size\./);
  assert.match(ds, /\/\^tpl\\\.\(\[a-z0-9-\]\+\)\$\//);
});

test("Creative House home has design and video templates; website templates stay in Website Builder", () => {
  const ch = r("assets/creative-app.js"), wb = r("assets/websites-app.js"), admin = r("admin.html");
  assert.match(ch, /function templatesSec\(\)/);
  assert.match(ch, /data-ch-go="design:tpl\.' \+ esc\(t\.id\)/);
  assert.match(ch, /data-ch-go="design:ready"/);
  assert.doesNotMatch(ch, /wb:templates|Website templates|LZSiteTemplates/, "website templates stay in Website Builder only");
  assert.match(wb, /sub === 'templates' && window\.LZSiteEditor \? 'tpl'/);
  for (const v of ["design-core.js?v=2", "design-app.js?v=4", "creative-app.js?v=10", "websites-app.js?v=10", "studio.js?v=12"]) assert.ok(admin.includes("assets/" + v), v);
});

test("video templates are finished editor projects with empty places for the person's own photos", () => {
  const VC = require("../assets/creative-video-core.js"), VT = require("../assets/video-templates.js");
  assert.ok(VT.TEMPLATES.length >= 15, "plenty of video templates");
  const formats = new Set();
  for (const t of VT.TEMPLATES) {
    const d = VT.data(t.id); formats.add(d.format);
    assert.deepEqual(VC.normVideo(d), d, t.id + " is already in the editor's own format");
    assert.ok(d.clips.length >= 3 && d.clips.length <= VC.MAX_CLIPS, t.id);
    assert.ok(d.clips.some((c) => c.slot), t.id + " has a place for a photo or video");
    assert.ok(d.clips.every((c) => !c.path), t.id + " names no files, so nothing outside is loaded");
    assert.ok(d.clips.every((c) => c.type !== "title" || (c.text && VC.TITLE_LOOKS.some((l) => l[0] === c.look))), t.id);
    const len = VC.total(d.clips); assert.ok(len >= 8 && len <= 60, t.id + " runs " + len + " s");
    for (const x of d.texts) assert.ok(x.start >= 0 && x.end <= len + 0.01 && x.end > x.start, t.id + " words sit inside the video");
    assert.ok(JSON.stringify(d).length < 20000);
  }
  assert.ok(formats.has("9:16") && formats.has("1:1") && formats.has("16:9"), "Reels, square and YouTube shapes");
  // a slot keeps its label only while it is empty
  assert.equal(VC.normClip({ type: "photo", slot: "Dish 1" }).slot, "Dish 1");
  assert.equal(VC.normClip({ type: "photo", slot: "Dish 1", path: "x/y.jpg" }).slot, undefined);
  assert.equal(VC.normClip({ type: "title", text: "Hi", look: "nope" }).look, "plain");
});

test("the video editor fills an empty place with the chosen photo or video and draws the new title looks", () => {
  const v = r("assets/creative-video.js"), ch = r("assets/creative-app.js"), admin = r("admin.html");
  assert.match(v, /function fillSlot\(nc\)/);
  assert.match(v, /case 'slot-photo': V\.replaceAt = V\.sel/);
  assert.match(v, /case 'slot-video': V\.replaceAt = V\.sel/);
  assert.match(v, /case 'pick-photos': V\.replaceAt = null/);
  assert.match(v, /Player\.prototype\.slot = function/);
  assert.match(v, /chips\('data-cv-clipset', 'look', VC\.TITLE_LOOKS/);
  assert.match(ch, /function vtemplates\(\)/);
  assert.match(ch, /newFrom\('video', t\.name, VT\.data\(id\), 'clips'\)/);
  assert.ok(ch.includes("['vtpl', 'Video templates', '🎬', 'view:vtemplates']"));
  assert.ok(admin.indexOf("assets/creative-video-core.js?v=2") < admin.indexOf("assets/video-templates.js?v=1") && admin.indexOf("assets/video-templates.js?v=1") < admin.indexOf("assets/creative-video.js?v=2"));
});
