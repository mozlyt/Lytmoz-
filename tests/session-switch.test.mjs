import test from "node:test";
import assert from "node:assert/strict";
import vm from "node:vm";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../assets/api.js", import.meta.url), "utf8");

function loadAuth({ session = null, getSessionError = null, getSessionReject = false, signOutResult = { error: null }, signOutReject = false } = {}) {
  const calls = [];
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
    Promise
  };
  vm.runInNewContext(source, context, { filename: "assets/api.js" });
  return { LZ: context.window.LZ, calls };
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
  assert.deepEqual(calls[signOutIndex][1], { scope: "local" });
  assert.ok(signOutIndex >= 0 && signInIndex > signOutIndex);
});
