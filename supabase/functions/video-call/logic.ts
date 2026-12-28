// video-call: the only place that talks to Cloudflare Realtime (SFU) for calls inside HQ. The app secret stays in the
// Vault; the browser never sees it. Every request is made as the signed-in person: vc_ticket (as them) says whether they
// may be in this meeting's call, and a session can only be used by the person HQ made it for.
// Actions (POST JSON):
//   { action: "test" }                                         owner: checks the App ID and secret with Cloudflare
//   { action: "session", meeting_id }                          a new Cloudflare session for me in this meeting's call
//   { action: "push", meeting_id, session_id, sdp, tracks }    send my camera and microphone (tracks: [{mid, trackName}])
//   { action: "pull", meeting_id, session_id, tracks }         receive others (tracks: [{sessionId, trackName}])
//   { action: "renegotiate", meeting_id, session_id, sdp }     my answer after a pull
//   { action: "close", meeting_id, session_id, mids }          stop receiving tracks of someone who left
export type Deps = {
  ticket: (auth: string, meetingId: number) => Promise<{ me: string } | null>;      // as the person; null = not allowed
  isOwner: (auth: string) => Promise<boolean>;
  keys: () => Promise<{ appId: string | null; secret: string | null }>;
  sessionOwner: (sessionId: string) => Promise<{ meeting_id: number; profile_id: string } | null>;
  sessionAdd: (sessionId: string, meetingId: number, profileId: string) => Promise<void>;
  keyStatus: (ok: boolean, note: string) => Promise<void>;
  tidy: () => Promise<void>;
  fetch: (url: string, init: RequestInit) => Promise<Response>;
};
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
const API = "https://rtc.live.cloudflare.com/v1/apps/";
const SDP_MAX = 60_000;
const TRACK = /^[A-Za-z0-9_-]{1,64}$/;
const SESSION = /^[A-Za-z0-9_-]{8,200}$/;

export function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return { "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0], "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS", "Vary": "Origin" };
}
function out(req: Request, body: unknown, status = 200) { return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } }); }
function sdpOk(s: unknown): s is string { return typeof s === "string" && s.startsWith("v=0") && s.length <= SDP_MAX; }

export async function handle(req: Request, d: Deps): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return out(req, { error: "Use POST" }, 405);
  const auth = req.headers.get("Authorization") || "";
  if (!auth.startsWith("Bearer ")) return out(req, { error: "Sign in first" }, 401);
  let b: any; try { b = await req.json(); } catch { return out(req, { error: "Bad request" }, 400); }
  const action = String(b?.action || "");
  const { appId, secret } = await d.keys();
  const cf = (path: string, method: string, body?: unknown) => d.fetch(API + encodeURIComponent(appId || "") + path, {
    method, headers: { Authorization: "Bearer " + secret, "Content-Type": "application/json" }, body: body === undefined ? undefined : JSON.stringify(body) });
  const read = async (r: Response) => { let j: any = null; try { j = await r.json(); } catch { j = null; } return j; };

  if (action === "test") {
    if (!(await d.isOwner(auth))) return out(req, { error: "Only the owner can test this" }, 403);
    if (!appId || !secret) { await d.keyStatus(false, "Add the App ID and the App token first."); return out(req, { ok: false, note: "Add the App ID and the App token first." }); }
    const r = await cf("/sessions/new", "POST");
    const j = await read(r);
    const ok = r.ok && !!j?.sessionId;
    const note = ok ? "Works: Cloudflare made a test session." : r.status === 401 || r.status === 403 ? "Cloudflare refused the App token. Copy it again." : r.status === 404 ? "Cloudflare does not know this App ID. Copy it again." : "Cloudflare answered " + r.status + (j?.errorDescription ? ": " + String(j.errorDescription).slice(0, 120) : "");
    await d.keyStatus(ok, note);
    return out(req, { ok, note });
  }

  const meetingId = Number(b?.meeting_id);
  if (!Number.isInteger(meetingId) || meetingId <= 0) return out(req, { error: "Choose a meeting" }, 400);
  if (!["session", "push", "pull", "renegotiate", "close"].includes(action)) return out(req, { error: "Unknown action" }, 400);
  let t: { me: string } | null = null;
  try { t = await d.ticket(auth, meetingId); } catch (e: any) { return out(req, { error: String(e?.message || "You cannot join this call") }, 403); }
  if (!t) return out(req, { error: "You cannot join this call" }, 403);
  if (!appId || !secret) return out(req, { error: "Video calls in HQ are not set up yet." }, 503);

  if (action === "session") {
    const r = await cf("/sessions/new", "POST"); const j = await read(r);
    if (!r.ok || !j?.sessionId || !SESSION.test(j.sessionId)) return out(req, { error: "Cloudflare could not start the call. Try again, or use the Jitsi link." }, 502);
    await d.sessionAdd(j.sessionId, meetingId, t.me);
    try { await d.tidy(); } catch { /* tidying is not needed for the call */ }
    return out(req, { sessionId: j.sessionId });
  }

  const sid = String(b?.session_id || "");
  if (!SESSION.test(sid)) return out(req, { error: "Bad session" }, 400);
  const own = await d.sessionOwner(sid);
  if (!own || own.profile_id !== t.me || Number(own.meeting_id) !== meetingId) return out(req, { error: "This is not your call session" }, 403);

  if (action === "push") {
    const tracks = Array.isArray(b?.tracks) ? b.tracks : [];
    if (!sdpOk(b?.sdp) || !tracks.length || tracks.length > 4 || !tracks.every((x: any) => typeof x?.mid === "string" && x.mid.length <= 8 && TRACK.test(String(x?.trackName || ""))))
      return out(req, { error: "Bad request" }, 400);
    const r = await cf("/sessions/" + sid + "/tracks/new", "POST", { sessionDescription: { type: "offer", sdp: b.sdp },
      tracks: tracks.map((x: any) => ({ location: "local", mid: x.mid, trackName: x.trackName })) });
    const j = await read(r);
    if (!r.ok || j?.errorCode) return out(req, { error: "Cloudflare could not take your camera: " + String(j?.errorDescription || r.status).slice(0, 120) }, 502);
    return out(req, { sessionDescription: j.sessionDescription, tracks: j.tracks || [] });
  }
  if (action === "pull") {
    const tracks = Array.isArray(b?.tracks) ? b.tracks : [];
    if (!tracks.length || tracks.length > 24) return out(req, { error: "Bad request" }, 400);
    for (const x of tracks) {
      if (!SESSION.test(String(x?.sessionId || "")) || !TRACK.test(String(x?.trackName || ""))) return out(req, { error: "Bad request" }, 400);
      const o = await d.sessionOwner(String(x.sessionId));   // only tracks of people in this same meeting's call
      if (!o || Number(o.meeting_id) !== meetingId) return out(req, { error: "That person is not in this call" }, 403);
    }
    const r = await cf("/sessions/" + sid + "/tracks/new", "POST", { tracks: tracks.map((x: any) => ({ location: "remote", sessionId: x.sessionId, trackName: x.trackName })) });
    const j = await read(r);
    if (!r.ok || j?.errorCode) return out(req, { error: "Could not receive the others: " + String(j?.errorDescription || r.status).slice(0, 120) }, 502);
    return out(req, { sessionDescription: j.sessionDescription || null, tracks: j.tracks || [], requiresImmediateRenegotiation: !!j.requiresImmediateRenegotiation });
  }
  if (action === "renegotiate") {
    if (!sdpOk(b?.sdp)) return out(req, { error: "Bad request" }, 400);
    const r = await cf("/sessions/" + sid + "/renegotiate", "PUT", { sessionDescription: { type: "answer", sdp: b.sdp } });
    const j = await read(r);
    if (!r.ok || j?.errorCode) return out(req, { error: "Could not connect the others: " + String(j?.errorDescription || r.status).slice(0, 120) }, 502);
    return out(req, { ok: true });
  }
  // close: stop receiving the tracks of someone who left (force, no new offer needed)
  const mids = Array.isArray(b?.mids) ? b.mids.filter((m: any) => typeof m === "string" && m.length <= 8).slice(0, 24) : [];
  if (!mids.length) return out(req, { ok: true });
  const r = await cf("/sessions/" + sid + "/tracks/close", "PUT", { tracks: mids.map((m: string) => ({ mid: m })), force: true });
  return out(req, { ok: r.ok });
}
