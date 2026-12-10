import test from "node:test";
import assert from "node:assert/strict";
import vm from "node:vm";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../assets/api.js", import.meta.url), "utf8");

function loadAuth({ session = null, getSessionError = null, getSessionReject = false, signOutResult = { error: null }, signOutReject = false } = {}) {
  const calls = [];
  const data = { "lytmoz-auth": "stored", "lytmoz-auth-user": "stored", other: "keep" };
  const store = new Proxy(data, { get: (t, k) => k === "removeItem" ? (key) => { delete t[key]; } : t[k] });
  const auth = {
    getSession() {
      calls.push("getSession");
      if (getSessionReject) return Promise.reject(new Error("network unavailable"));
      return Promise.resolve({ data: { session }, error: getSessionError });
    },
    signOut(options) {
      calls.push(["signOut", options]);
      if (signOutReject) return Promise.reject(new Error("network unavailable"));
      return Promise.resolve(signOutResult);
    },
    signInWithPassword(credentials) {
      calls.push(["signInWithPassword", credentials]);
      return Promise.resolve({ data: { user: { id: "test-user" } }, error: null });
    }
  };
  const context = {
    window: {
      LYTMOZ: {},
      supabase: { createClient: () => ({ auth }) }
    },
    document: { readyState: "complete", querySelectorAll: () => [] },
    localStorage: store,
    Object,
    Promise
  };
  vm.runInNewContext(source, context, { filename: "assets/api.js" });
  return { LZ: context.window.LZ, calls, data };
}

const credentials = { email: "test@example.com", password: "not-a-real-password" };
const hasSignInCall = (calls) => calls.some((call) => Array.isArray(call) && call[0] === "signInWithPassword");

test("account sign-in proceeds when there is no previous session", async () => {
  const { LZ, calls } = loadAuth();
  await LZ.signIn(credentials);
  assert.equal(hasSignInCall(calls), true);
  assert.equal(calls.some((call) => Array.isArray(call) && call[0] === "signOut"), false);
});

test("account sign-in stops when the current session cannot be checked", async () => {
  const { LZ, calls } = loadAuth({ session: { access_token: "placeholder" }, getSessionError: new Error("lookup failed") });
  await assert.rejects(LZ.signIn(credentials), /could not check your current sign-in/i);
  assert.equal(hasSignInCall(calls), false);
  assert.equal(calls.some((call) => Array.isArray(call) && call[0] === "signOut"), false);
});

test("account sign-in stops when checking the current session rejects", async () => {
  const { LZ, calls } = loadAuth({ session: { access_token: "placeholder" }, getSessionReject: true });
  await assert.rejects(LZ.signIn(credentials), /network unavailable/i);
  assert.equal(hasSignInCall(calls), false);
  assert.equal(calls.some((call) => Array.isArray(call) && call[0] === "signOut"), false);
});

test("account sign-in stops when Supabase returns a session-revocation error", async () => {
  const { LZ, calls } = loadAuth({
    session: { access_token: "placeholder" },
    signOutResult: { error: new Error("revocation rejected") }
  });
  await assert.rejects(LZ.signIn(credentials), /could not confirm that your previous session was ended on the server/i);
  assert.equal(hasSignInCall(calls), false);
});

test("account sign-in stops when session revocation rejects because of a network failure", async () => {
  const { LZ, calls } = loadAuth({ session: { access_token: "placeholder" }, signOutReject: true });
  await assert.rejects(LZ.signIn(credentials), /could not confirm that your previous session was ended on the server/i);
  assert.equal(hasSignInCall(calls), false);
});

test("account sign-in proceeds only after Supabase confirms previous-session revocation", async () => {
  const { LZ, calls } = loadAuth({ session: { access_token: "placeholder" } });
  await LZ.signIn(credentials);
  const signOutIndex = calls.findIndex((call) => Array.isArray(call) && call[0] === "signOut");
  const signInIndex = calls.findIndex((call) => Array.isArray(call) && call[0] === "signInWithPassword");
  assert.deepEqual(JSON.parse(JSON.stringify(calls[signOutIndex][1])), { scope: "local" }); // compared as plain data: the object comes from another JS context
  assert.ok(signOutIndex >= 0 && signInIndex > signOutIndex);
});

const missing = () => Object.assign(new Error("Auth session missing!"), { name: "AuthSessionMissingError", status: 400 });

test("account sign-in proceeds when Supabase says the previous session no longer exists", async () => {
  const { LZ, calls, data } = loadAuth({ session: { access_token: "placeholder" }, signOutResult: { error: missing() } });
  await LZ.signIn(credentials);
  assert.equal(hasSignInCall(calls), true);
  assert.equal(data["lytmoz-auth"], undefined);
  assert.equal(data.other, "keep");
});

test("a 403 session_not_found answer also counts as already ended", async () => {
  const err = Object.assign(new Error("Session not found"), { name: "AuthApiError", status: 403, code: "session_not_found" });
  const { LZ, calls } = loadAuth({ session: { access_token: "placeholder" }, signOutResult: { error: err } });
  await LZ.signIn(credentials);
  assert.equal(hasSignInCall(calls), true);
});

test("a server error that is not 'session gone' still stops the switch", async () => {
  const err = Object.assign(new Error("boom"), { name: "AuthApiError", status: 500 });
  const { LZ, calls } = loadAuth({ session: { access_token: "placeholder" }, signOutResult: { error: err } });
  await assert.rejects(LZ.signIn(credentials), /could not confirm/i);
  assert.equal(hasSignInCall(calls), false);
});

test("log out of a session that no longer exists finishes and clears this browser", async () => {
  const { LZ, data } = loadAuth({ signOutResult: { error: missing() } });
  await LZ.signOut();
  assert.equal(data["lytmoz-auth"], undefined);
  assert.equal(data["lytmoz-auth-user"], undefined);
});

test("log out with no connection still says so and keeps the session", async () => {
  const err = Object.assign(new Error("Failed to fetch"), { name: "AuthRetryableFetchError", status: 0 });
  const { LZ, data } = loadAuth({ signOutResult: { error: err } });
  await assert.rejects(LZ.signOut(), /could not reach the server/i);
  assert.equal(data["lytmoz-auth"], "stored");
});
