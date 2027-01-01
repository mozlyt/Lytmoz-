import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// The "Turn on phone alerts" card at the top of Email & Inbox (24 Dec 2026). It reuses the Notifications Center's
// switch, so the same checked functions (push_subscribe) register the phone.
const read = (p) => readFile(new URL(p, import.meta.url), "utf8");

test("push-alerts shares its switch and a look-only state check", async () => {
  const js = await read("../assets/push-alerts.js");
  assert.match(js, /LZ\.pushAlerts = \{ state: state, turnOn: turnOn \};/);
  // state() never asks the phone for permission and never registers a service worker
  const st = js.slice(js.indexOf("function state()"), js.indexOf("LZ.pushAlerts ="));
  assert.doesNotMatch(st, /requestPermission|register\(|push_subscribe/);
  assert.match(js, /\.then\(function \(\) \{ return \{ state: P\.state, msg: P\.msg, kind: P\.kind \}; \}\);/);
});

test("Email & Inbox shows the card until alerts are on, and Not now hides it for 7 days", async () => {
  const js = await read("../assets/mail-app.js");
  assert.match(js, /top: pushCard\(\),/);
  assert.match(js, /data-mail-push-on/);
  assert.match(js, /if \(st === 'on'\) return msg \?/);
  assert.match(js, /localStorage\.setItem\(LATER, String\(Date\.now\(\) \+ 7 \* 864e5\)\)/);
  // the permission prompt runs straight from the tap, with nothing awaited first
  assert.match(js, /S\.pushBusy = true; S\.pushMsg = ''; paint\(\);\n\s+LZ\.pushAlerts\.turnOn\(\)/);
  // error text is escaped
  assert.match(js, /esc\(S\.pushMsg\)/);
});

test("The home page takes the card above the starts, and HQ loads the new files", async () => {
  const home = await read("../assets/lz-home.js");
  assert.match(home, /esc\(o\.lead\) \+ '<\/p>' \+ \(o\.top \|\| ''\);/);
  const admin = await read("../admin.html");
  for (const f of ["assets/lz-home.js?v=4", "assets/push-alerts.js?v=3", "assets/mail-app.js?v=11"]) assert.ok(admin.includes(f), f);
});
