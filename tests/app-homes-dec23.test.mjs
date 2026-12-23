import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Shared home screen uses the Website Builder cream design", async () => {
  const js = await read("../assets/lz-home.js");
  for (const s of ["#F4EFE7", "#0E0D0C", "#E2A97F", "LYTMOZ", 'data-go="home"', "lzh-starts", "lzh-foot", "repeat(3,1fr)"]) assert.ok(js.includes(s), s);
  const admin = await read("../admin.html");
  assert.ok(admin.includes('<script src="assets/lz-home.js?v=2"></script>'));
  for (const v of ["crm-app.js?v=3", "projects-app.js?v=4", "stock-money-app.js?v=6", "employees-contracts-app.js?v=2"]) assert.ok(admin.includes("assets/" + v), v);
});

test("CRM opens on its home only in the CRM app, not in a staff workspace", async () => {
  const js = await read("../assets/crm-app.js");
  assert.match(js, /M\.view === 'home' && M\.target === 'leads'/);
  for (const s of ["Follow up today", "New enquiries", "Proposals to send", "Recent leads", "At a glance", "data-crm-home"]) assert.ok(js.includes(s), s);
  assert.match(js, /data-crm-view="due:today"/);
  assert.match(js, /rpc\('crm_lead_update'/);
});

test("Projects home uses the existing create and open flows", async () => {
  const js = await read("../assets/projects-app.js");
  for (const s of ["Start a new project", "Running late", "Open projects", "Recent projects", "data-pt-home"]) assert.ok(js.includes(s), s);
  assert.match(js, /can \? \{ label: 'New project', attrs: 'data-pt-start="new"' \} : null/);
  assert.match(js, /attrs: 'data-pt-open="' \+ p\.id/);
  assert.match(js, /P\.view = 'board'; return open\(null, true\)/);
});

test("Accounting home keeps the owner-only money actions and stays read only", async () => {
  const js = await read("../assets/stock-money-app.js");
  for (const s of ["Where the money is", "Profit this month", "Money record", "Recent money records", "Accounting home"]) assert.ok(js.includes(s), s);
  assert.match(js, /action: owner \? \(m\.started/);
  assert.match(js, /if \(c\.money && moneyHomeShown\(\)\) return moneyHome\(\);/);
});

test("Employees home sends new staff to Organization and keeps pay hidden", async () => {
  const js = await read("../assets/employees-contracts-app.js");
  for (const s of ["Staff directory", "Contracts ending soon", "Time off", "Staff records", "data-emp-home"]) assert.ok(js.includes(s), s);
  assert.match(js, /data-go="co:people"/);
  assert.doesNotMatch(js.slice(js.indexOf("function home()"), js.indexOf("function paint()")), /pay_amount/);
});

test("Second set: Invoicing, Approvals, Social Media and Time Off open on the cream home", async () => {
  const admin = await read("../admin.html");
  assert.ok(admin.includes('<div id="pay-home"></div>'));
  assert.match(admin, /if \(tab === 'payments'\) \{ payView = 'home'; payPaint\(\); \}/);
  for (const v of ["approvals-app.js?v=4", "social-media-app.js?v=3", "timeoff.js?v=4"]) assert.ok(admin.includes("assets/" + v), v);
  const av = await read("../assets/approvals-app.js");
  for (const s of ["Waiting for me", "Ask for approval", "My requests", "data-av-home"]) assert.ok(av.includes(s), s);
  const sm = await read("../assets/social-media-app.js");
  for (const s of ["Write a post", "Content calendar", "Channels", "data-smh-home"]) assert.ok(sm.includes(s), s);
  assert.match(sm, /dataset\.panel!=='socialmedia'\)return;/, "Accounting's tab buttons no longer move Social Media");
  const to = await read("../assets/timeoff.js");
  for (const s of ["Request time off", "To approve", "Who's off", "data-to-home"]) assert.ok(to.includes(s), s);
  assert.match(to, /T\.view = el\.id === 'to-view' \? 'home' : 'list';/, "the staff workspace keeps its Time Off screen");
});

test("Inner app screens use the light cream look inside the app's panel only", async () => {
  const js = await read("../assets/lz-home.js");
  assert.match(js, /\.lz-light\{--bg:#F4EFE7;--panel:#FFFFFF/);
  assert.match(js, /sec\.classList\.add\('lz-light'\); sec\.classList\.toggle\('lz-light-inner', !!show\)/);
});
