import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Shared home screen uses the Website Builder cream design", async () => {
  const js = await read("../assets/lz-home.js");
  for (const s of ["#F4EFE7", "#0E0D0C", "#E2A97F", "LYTMOZ", 'data-go="home"', "lzh-starts", "lzh-foot", "repeat(3,1fr)"]) assert.ok(js.includes(s), s);
  const admin = await read("../admin.html");
  assert.ok(admin.includes('<script src="assets/lz-home.js?v=4"></script>'));
  for (const v of ["crm-app.js?v=3", "projects-app.js?v=4", "stock-money-app.js?v=7", "employees-contracts-app.js?v=2"]) assert.ok(admin.includes("assets/" + v), v);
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
  assert.match(js, /\.lz-light-inner\{--bg:#F4EFE7;--panel:#FFFFFF/);
  assert.match(js, /sec\.classList\.add\('lz-light'\); sec\.classList\.toggle\('lz-light-inner', !!show\)/);
});

test("Third set: Inventory, Point of Sale, Expenses, To-do, Helpdesk and Recruitment open on the cream home", async () => {
  const admin = await read("../admin.html");
  for (const v of ["stock-money-app.js?v=7", "recruitment-app.js?v=4", "helpdesk-app.js?v=3", "todo-app.js?v=3"]) assert.ok(admin.includes("assets/" + v), v);
  const sm = await read("../assets/stock-money-app.js");
  for (const s of ["Record stock in", "Give to a seller", "Inventory home", "Record a sale", "Customers who owe", "Point of Sale home", "Record an expense", "Waiting for approval", "Expenses home"]) assert.ok(sm.includes(s), s);
  assert.match(sm, /if \(homeShown\(\)\) return S\.panel === 'inventory' \? invHome\(\) : S\.panel === 'pos' \? posHome\(\) : S\.panel === 'expenses' \? expHome\(\) : moneyHome\(\);/);
  assert.match(sm, /starts: st \? \[/, "only people who manage stock get the stock-in buttons");
  const rc = await read("../assets/recruitment-app.js");
  for (const s of ["Add a candidate", "Open a job", "Recent candidates", "data-rc-home"]) assert.ok(rc.includes(s), s);
  assert.match(rc, /action: man \? \{ label: 'Add candidate'/, "only managers can add candidates");
  const hd = await read("../assets/helpdesk-app.js");
  for (const s of ["Recent tickets", "Overdue", "Helpdesk home"]) assert.ok(hd.includes(s), s);
  const td = await read("../assets/todo-app.js");
  for (const s of ["My day", "Coming up", "Starred", "Due today", "To-do home"]) assert.ok(td.includes(s), s);
});

test("Every HQ app opens on the cream background; the top bar and menus stay dark", async () => {
  const admin = await read("../admin.html");
  assert.ok(admin.includes('<body>\n<script src="assets/hq-light.js?v=1"></script>'), "loads before anything is drawn");
  const js = await read("../assets/hq-light.js");
  assert.match(js, /body\.classList\.add\('hq-light'\)/);
  assert.match(js, /':is\(\.hq-main>:not\(\.hq-bar\):not\(\.dd\),\.lz-dlg-wrap,\.lz-toasts,\.lz-pick-wrap\)'/, "only app screens, dialogs and messages change");
  assert.match(js, /body\.hq-light\{background:#F4EFE7\}/);
  assert.match(js, /'body\.hq-light \.hq-main>\.hq-bar,body\.hq-light \.hq-main>\.dd\{' \+ DARK_VARS/, "the top bar keeps its dark colours");
  for (const id of ["lzh-style", "wbh-style", "ch-style", "cv-style", "cp-style"]) assert.ok(js.includes("'" + id + "': 1"), id + " is already drawn light");
  assert.doesNotMatch(js, /\.rpc\(|fetch\(|localStorage/, "looks only: nothing is read or saved");
});

test("Light and dark colour helpers keep text readable", async () => {
  const js = await read("../assets/hq-light.js");
  const sandbox = { document: { body: { classList: { add() {} } }, head: { appendChild() {} }, createElement: () => ({ setAttribute() {}, hasAttribute() { return false; } }), querySelectorAll: () => [], documentElement: {} }, window: {} };
  new Function("document", "window", "WeakSet", "MutationObserver", js)(sandbox.document, sandbox.window, WeakSet, undefined);
  const { surface, ink } = sandbox.window.HQLight;
  const lum = (c) => c.match(/\d+/g).slice(0, 3).map(Number).reduce((a, v) => a + v, 0) / 3;
  assert.ok(lum(surface("#0E0D0C")) > 240, "the black page becomes cream");
  assert.ok(lum(surface("#1E1B18")) > 215, "a dark card becomes light");
  assert.equal(surface("#FFFFFF"), "#FFFFFF", "white stays white");
  assert.ok(lum(ink("#F2EDE4")) < 90, "light text becomes dark");
  assert.equal(ink("#1B1714"), "#1B1714", "dark text stays");
});
