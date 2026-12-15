import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Projects exposes a builder handoff on open project details", async () => {
  const projects = await read("../assets/projects-app.js");
  assert.match(projects, /data-pt-website/);
  assert.match(projects, /LZWebsites\.openForProject\(P\.open\)/);
});

test("Website Builder validates access and carries the selected project into platform creation", async () => {
  const websites = await read("../assets/websites-app.js");
  assert.match(websites, /openForProject:\s*function\s*\(projectId\)/);
  assert.match(websites, /rpc\('pf_who'\)/);
  assert.match(websites, /!who\s*\|\|\s*!who\.websites/);
  assert.match(websites, /W\.prefillProjectId/);
  assert.match(websites, /selectedProject\s*&&\s*String\(selectedProject\.id\)\s*===\s*String\(x\.id\)/);
  assert.match(websites, /project_id:\s*f\.project\.value\s*\|\|\s*null/);
  assert.match(websites, /W\.prefillProjectId\s*=\s*null/);
});

test("Builder delivery contract distinguishes current prototype publishing from GitHub and Cloudflare deployment", async () => {
  const doc = await read("../docs/delivery/project-driven-website-app-delivery.md");
  assert.match(doc, /does not create repositories, write source files, create Pages projects, deploy builds or provision Supabase backends/);
  assert.match(doc, /does not orchestrate two providers/);
  assert.match(doc, /distinct App mode/);
  assert.match(doc, /production deployment is a separate, authorised action/i);
  assert.match(doc, /Separate public Website registration from eCommerce registration/);
  assert.match(doc, /App 23 must not require a public Website registration/);
  assert.match(doc, /same domain/);
  assert.match(doc, /Website Builder \(App 22 creation workflow\)/);
});

test("Connected-site scanner validates every redirect before following it", async () => {
  const scan = await read("../supabase/functions/platform-connect/scan.ts");
  assert.match(scan, /redirect:\s*"manual"/);
  assert.match(scan, /next\.origin\s*!==\s*start\.origin/);
  assert.match(scan, /Too many website redirects/);
  assert.doesNotMatch(scan, /redirect:\s*"follow"/);
});
