// social-publish: Social Media (app 59). Posts to a Facebook Page and to Instagram for the owner.
// Callers, each checked here (deployed without the platform's JWT check so the database job can call it):
//   the database job, when the owner presses Post and every 5 minutes for scheduled posts: {action:"run"} with the shared secret from the Vault;
//   the owner, from HQ, with their own sign-in: {action:"connect", channel_id, token, page_id?} and {action:"check", channel_id}.
// Which posts go out is decided by database functions: only posts the owner put in the queue, with the words and picture they saw.
// The page key is read here with the service role and is never sent back to the browser.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { decode, Image } from "https://deno.land/x/imagescript@1.3.0/mod.ts";
import { connectPlan, check, postFacebook, postInstagram, igRatioOk, type Item, type Result } from "./meta.ts";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
const BUCKET = "hq-design";
const admin = createClient(URL_, SERVICE, { auth: { persistSession: false } });
const pause = (ms: number) => new Promise((r) => setTimeout(r, ms));

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return { "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0], "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS", "Vary": "Origin" };
}
function json(req: Request, body: unknown, status = 200) { return new Response(JSON.stringify(body), { status, headers: { ...cors(req), "Content-Type": "application/json" } }); }
function same(a: string, b: string) {
  if (!a || !b || a.length !== b.length) return false;
  let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0;
}

// A web address Meta can fetch the picture from for the next hour. Instagram takes JPEG only, so other pictures are turned into JPEG first.
async function pictureUrl(path: string, postId: number, platform: string): Promise<{ url?: string; temp?: string; error?: string; retry?: boolean }> {
  const isJpeg = /\.jpe?g$/i.test(path);
  if (platform === "Facebook" || isJpeg) {
    const { data, error } = await admin.storage.from(BUCKET).createSignedUrl(path, 3600);
    return data?.signedUrl ? { url: data.signedUrl } : { error: "HQ could not open the picture. " + (error?.message || ""), retry: true };
  }
  const { data: blob, error } = await admin.storage.from(BUCKET).download(path);
  if (!blob) return { error: "HQ could not open the picture. " + (error?.message || ""), retry: true };
  let img: Image;
  try { const d = await decode(new Uint8Array(await blob.arrayBuffer())); if (!(d instanceof Image)) return { error: "Instagram needs a still picture." }; img = d; }
  catch (_) { return { error: "HQ could not read the picture. Export it again in Design Studio." }; }
  if (!igRatioOk(img.width, img.height)) return { error: "Instagram takes pictures from 4:5 (tall) to 1.91:1 (wide). This one is " + img.width + " by " + img.height + "." };
  if (img.width > 1440) img.resize(1440, Image.RESIZE_AUTO);
  const flat = new Image(img.width, img.height).fill(0xffffffff).composite(img); // see-through parts become white, as on Instagram
  const jpeg = await flat.encodeJPEG(90);
  const temp = "social/" + postId + "-" + crypto.randomUUID() + ".jpg";
  const up = await admin.storage.from(BUCKET).upload(temp, jpeg, { contentType: "image/jpeg", upsert: false });
  if (up.error) return { error: "HQ could not prepare the picture. " + up.error.message, retry: true };
  const { data } = await admin.storage.from(BUCKET).createSignedUrl(temp, 3600);
  return data?.signedUrl ? { url: data.signedUrl, temp } : { error: "HQ could not prepare the picture.", retry: true, temp };
}

async function postOne(x: any): Promise<Result> {
  const it: Item = { post_id: Number(x.post_id), channel_id: Number(x.channel_id), platform: String(x.platform), account_id: String(x.account_id), page_id: x.page_id, token: String(x.token || ""), text: String(x.text || "") };
  if (!it.token) return { post_id: it.post_id, ok: false, retry: false, bad_key: true, error: "The connection key is missing. Connect this channel again." };
  let pic: Awaited<ReturnType<typeof pictureUrl>> | null = null;
  if (x.picture) {
    pic = await pictureUrl(String(x.picture), it.post_id, it.platform);
    if (!pic.url) { if (pic.temp) await admin.storage.from(BUCKET).remove([pic.temp]); return { post_id: it.post_id, ok: false, retry: !!pic.retry, error: pic.error }; }
  } else if (it.platform === "Instagram") return { post_id: it.post_id, ok: false, retry: false, error: "Instagram needs a picture." };
  try {
    return it.platform === "Instagram" ? await postInstagram(fetch as any, it, pic!.url!, pause) : await postFacebook(fetch as any, it, pic?.url || null);
  } finally {
    if (pic?.temp) await admin.storage.from(BUCKET).remove([pic.temp]);
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return json(req, { error: "Use POST" }, 405);
  let body: any; try { body = await req.json(); } catch { return json(req, { error: "Bad request" }, 400); }
  const action = String(body?.action || "");

  if (action === "run") {
    const { data: hook } = await admin.rpc("social_hook");
    if (!same(req.headers.get("x-social-hook") || "", String(hook || ""))) return json(req, { error: "Not allowed" }, 401);
    const { data: items, error } = await admin.rpc("social_claim", { max_: 5 });
    if (error) return json(req, { error: error.message }, 500);
    const list = Array.isArray(items) ? items : [];
    const results: Result[] = [];
    for (const x of list) {
      let r: Result;
      try { r = await postOne(x); } catch (_) { r = { post_id: Number(x.post_id), ok: false, retry: false, error: "Something went wrong while posting. Look at the page before you try again." }; }
      results.push(r);
      await admin.rpc("social_done", { results: [r] }); // one at a time, so a stop halfway never loses what already went out
    }
    const posted = results.filter((r) => r.ok).length;
    await admin.rpc("social_run_note", { note_: "Posted " + posted + " of " + list.length + "." });
    return json(req, { ok: true, posted, tried: list.length });
  }

  if (action === "connect" || action === "check") {
    const auth = req.headers.get("Authorization") || "";
    if (!auth.startsWith("Bearer ")) return json(req, { error: "Sign in first" }, 401);
    const id = Number(body.channel_id);
    if (!Number.isInteger(id)) return json(req, { error: "Choose a channel" }, 400);
    const asUser = createClient(URL_, ANON, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
    const { data: t, error } = await asUser.rpc("social_connect_ticket", { channel_id_: id });
    if (error || !t) return json(req, { error: error?.message || "Only the owner can do that." }, 403);

    if (action === "check") {
      const { data: c } = await admin.rpc("social_connection", { channel_id_: id });
      if (!c?.token) return json(req, { error: "This channel is not connected." }, 400);
      const r = await check(fetch as any, c);
      await admin.rpc("social_connection_note", { channel_id_: id, error_: r.ok ? null : r.error });
      return json(req, r);
    }

    const pageId = body.page_id ? String(body.page_id) : null;
    if (pageId && !/^[0-9]{5,30}$/.test(pageId)) return json(req, { error: "Choose a page" }, 400);
    const plan = await connectPlan(fetch as any, String(body.token || ""), String(t.platform), pageId);
    if ("error" in plan) return json(req, { error: plan.error }, 400);
    if ("choose" in plan) return json(req, { choose: plan.choose });
    const s = plan.save;
    const { error: e2 } = await admin.rpc("social_connect_save", { channel_id_: id, account_id_: s.account_id, account_name_: s.account_name, page_id_: s.page_id,
      token_: s.token, expires_at_: s.expires_at, by_: t.by });
    if (e2) return json(req, { error: e2.message }, 400);
    return json(req, { ok: true, account_name: s.account_name, expires_at: s.expires_at });
  }
  return json(req, { error: "Unknown action" }, 400);
});
