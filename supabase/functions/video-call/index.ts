// video-call: see logic.ts. Deployed with JWT verification ON (only signed-in HQ people). The Cloudflare App ID is the
// integration's account_ref and the App token is read from the Vault through integration_secret (service role only).
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handle } from "./logic.ts";

const URL_ = Deno.env.get("SUPABASE_URL")!, ANON = Deno.env.get("SUPABASE_ANON_KEY")!, SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
const asUser = (auth: string) => createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });

Deno.serve((req) => handle(req, {
  ticket: async (auth, meetingId) => { const { data, error } = await asUser(auth).rpc("vc_ticket", { meeting_id_: meetingId }); if (error) throw new Error(error.message); return data as any; },
  isOwner: async (auth) => { const { data } = await asUser(auth).rpc("my_org_role"); return data === "owner" || data === "admin"; },
  keys: async () => {
    const { data: row } = await admin.from("integrations").select("account_ref").eq("provider", "cloudflare_calls").maybeSingle();
    const { data: key } = await admin.rpc("integration_secret", { provider_: "cloudflare_calls" });
    return { appId: row?.account_ref || null, secret: (key as string) || null };
  },
  sessionOwner: async (sid) => { const { data } = await admin.rpc("vc_session_owner", { session_id_: sid }); return (data as any) || null; },
  sessionAdd: async (sid, meetingId, me) => { const { error } = await admin.rpc("vc_session_add", { session_id_: sid, meeting_id_: meetingId, profile_id_: me }); if (error) throw error; },
  keyStatus: async (ok, note) => { await admin.rpc("vc_key_status", { ok_: ok, note_: note }); },
  tidy: async () => { await admin.rpc("vc_tidy"); },
  fetch: (url, init) => fetch(url, { ...init, signal: AbortSignal.timeout(15_000) }),
}));
