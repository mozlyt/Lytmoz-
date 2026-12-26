import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Website Builder home follows the cream design", async () => {
  const js = await read("../assets/websites-app.js");
  for (const s of ["#F4EFE7", "#0E0D0C", "#E2A97F", "LYTMOZ", "Build, preview and hand over client websites.", "Start from a client brief", "Start from a template",
    "Rebuild an existing site", "Recent projects", "No projects yet, start your first website.", "Prototypes", "No prototypes ready yet. Drafts will appear here once generated.",
    "AI builds the first draft. You review before anything goes live."]) assert.ok(js.includes(s), s);
  assert.match(js, /in_review: \['In review'/);
  assert.match(js, /approved: \['Ready to hand over'/);
  assert.match(js, /live: \['Published'/);
});

test("Start cards use real flows and say plainly what is not built", async () => {
  const js = await read("../assets/websites-app.js");
  assert.match(js, /data-wb-new="' \+ c\[0\]/);
  assert.match(js, /cannot copy pages from the old site into a new build yet/);
  assert.match(js, /rpc\('pf_answers_save', \{ pid: id, a: pre \}\)/);
  assert.match(js, /value="connect">Connect it as it is/);
  assert.doesNotMatch(js, /pf_publish', \{ pid: id/);
});

test("The old panel heading hides on the home, template and editor screens", async () => {
  const js = await read("../assets/websites-app.js");
  const admin = await read("../admin.html");
  assert.match(admin, /data-panel="wb" class="stack" hidden><div class="head" id="wb-head">/);
  assert.match(admin, /assets\/websites-app\.js\?v=\d+/);
  assert.match(js, /hd\.hidden = \(W\.view === 'list' \|\| W\.view === 'tpl' \|\| W\.view === 'edit'\) && !W\.err/);
});
