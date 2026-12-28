// video-call edge function, with pretend parts (no database, no Cloudflare). Run:
// node --experimental-strip-types --no-warnings tests/edge/video_call_test.mjs
import { handle } from "../../supabase/functions/video-call/logic.ts";
let pass = 0, fail = 0;
const ok = (n, c, i = "") => { if (c) pass++; else { fail++; console.log("FAIL", n, i); } };
const ME = "u-esi", OTHER = "u-kofi";
const req = (body, auth = "Bearer jwt") => new Request("https://x/functions/v1/video-call", { method: "POST", headers: { "Content-Type": "application/json", Authorization: auth, origin: "https://lytmoz.com" }, body: JSON.stringify(body) });
function make(o = {}) {
  const calls = [], sessions = { "sess-mine-0001": { meeting_id: 5, profile_id: ME }, "sess-kofi-0001": { meeting_id: 5, profile_id: OTHER }, "sess-else-0001": { meeting_id: 9, profile_id: OTHER } }, status = [];
  const d = {
    ticket: async (auth, m) => { if (o.noTicket) throw new Error("You can join this call from 15 minutes before the meeting, if you are invited."); return { me: ME }; },
    isOwner: async () => !!o.owner,
    keys: async () => o.noKeys ? { appId: null, secret: null } : { appId: "app123", secret: "sekret-token-xyz" },
    sessionOwner: async (s) => sessions[s] || null,
    sessionAdd: async (s, m, p) => { sessions[s] = { meeting_id: m, profile_id: p }; },
    keyStatus: async (k, n) => { status.push([k, n]); },
    tidy: async () => {},
    fetch: async (url, init) => { calls.push([url, init]); const r = o.cf || {}; return new Response(JSON.stringify(r.body || { sessionId: "sess-new-0001", sessionDescription: { type: "answer", sdp: "v=0..." }, tracks: [{ mid: "0", trackName: "t1" }], requiresImmediateRenegotiation: true }), { status: r.status || 200 }); },
  };
  return { d, calls, sessions, status };
}
const SDP = "v=0\r\no=- 1 2 IN IP4 127.0.0.1\r\n";
{ const m = make(); const r = await handle(req({ action: "session", meeting_id: 5 }, ""), m.d); ok("no sign-in is refused", r.status === 401 && m.calls.length === 0); }
{ const m = make({ noTicket: true }); const r = await handle(req({ action: "session", meeting_id: 5 }), m.d); const j = await r.json();
  ok("not invited: refused before Cloudflare is called", r.status === 403 && /15 minutes/.test(j.error) && m.calls.length === 0); }
{ const m = make({ noKeys: true }); const r = await handle(req({ action: "session", meeting_id: 5 }), m.d); ok("no keys: not set up", r.status === 503 && m.calls.length === 0); }
{ const m = make(); const r = await handle(req({ action: "session", meeting_id: 5 }), m.d); const j = await r.json();
  ok("a session is made with the secret on the server and saved as mine", j.sessionId === "sess-new-0001" && m.calls[0][0] === "https://rtc.live.cloudflare.com/v1/apps/app123/sessions/new"
    && m.calls[0][1].headers.Authorization === "Bearer sekret-token-xyz" && m.sessions["sess-new-0001"].profile_id === ME);
  ok("the secret never goes back to the browser", !JSON.stringify(j).includes("sekret")); }
{ const m = make(); const r = await handle(req({ action: "push", meeting_id: 5, session_id: "sess-kofi-0001", sdp: SDP, tracks: [{ mid: "0", trackName: "a1" }] }), m.d);
  ok("someone else's session cannot be used", r.status === 403 && m.calls.length === 0); }
{ const m = make(); const r = await handle(req({ action: "push", meeting_id: 9, session_id: "sess-mine-0001", sdp: SDP, tracks: [{ mid: "0", trackName: "a1" }] }), m.d);
  ok("my session from another meeting cannot be used here", r.status === 403); }
{ const m = make(); const r = await handle(req({ action: "push", meeting_id: 5, session_id: "sess-mine-0001", sdp: SDP, tracks: [{ mid: "0", trackName: "u-esi-audio" }, { mid: "1", trackName: "u-esi-video" }] }), m.d); const j = await r.json();
  const sent = JSON.parse(m.calls[0][1].body);
  ok("push sends my offer and local tracks", m.calls[0][0].endsWith("/sessions/sess-mine-0001/tracks/new") && sent.sessionDescription.type === "offer" && sent.tracks.every((t) => t.location === "local") && j.sessionDescription.type === "answer"); }
{ const m = make(); const r = await handle(req({ action: "push", meeting_id: 5, session_id: "sess-mine-0001", sdp: "not sdp", tracks: [{ mid: "0", trackName: "a" }] }), m.d); ok("a bad offer is refused", r.status === 400 && !m.calls.length); }
{ const m = make(); const r = await handle(req({ action: "pull", meeting_id: 5, session_id: "sess-mine-0001", tracks: [{ sessionId: "sess-kofi-0001", trackName: "u-kofi-video" }] }), m.d); const j = await r.json();
  const sent = JSON.parse(m.calls[0][1].body);
  ok("pull asks for the other person's tracks", sent.tracks[0].location === "remote" && sent.tracks[0].sessionId === "sess-kofi-0001" && j.requiresImmediateRenegotiation === true); }
{ const m = make(); const r = await handle(req({ action: "pull", meeting_id: 5, session_id: "sess-mine-0001", tracks: [{ sessionId: "sess-else-0001", trackName: "x" }] }), m.d);
  ok("tracks from another meeting's call cannot be pulled", r.status === 403 && !m.calls.length); }
{ const m = make(); const r = await handle(req({ action: "renegotiate", meeting_id: 5, session_id: "sess-mine-0001", sdp: SDP }), m.d);
  ok("renegotiate sends my answer", r.status === 200 && m.calls[0][1].method === "PUT" && JSON.parse(m.calls[0][1].body).sessionDescription.type === "answer"); }
{ const m = make(); await handle(req({ action: "close", meeting_id: 5, session_id: "sess-mine-0001", mids: ["2", "3"] }), m.d);
  ok("close stops receiving tracks", m.calls[0][0].endsWith("/tracks/close") && JSON.parse(m.calls[0][1].body).force === true); }
{ const m = make({ owner: false }); const r = await handle(req({ action: "test" }), m.d); ok("only the owner can test", r.status === 403); }
{ const m = make({ owner: true }); const j = await (await handle(req({ action: "test" }), m.d)).json(); ok("test works and is saved", j.ok && m.status[0][0] === true); }
{ const m = make({ owner: true, cf: { status: 401, body: {} } }); const j = await (await handle(req({ action: "test" }), m.d)).json(); ok("a wrong token is said plainly", !j.ok && /refused the App token/.test(m.status[0][1])); }
console.log(pass + "/" + (pass + fail) + " passed"); if (fail) process.exit(1);
