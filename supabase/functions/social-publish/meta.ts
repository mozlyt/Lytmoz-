// Social Media (app 59): posting to a Facebook Page and to Instagram through Meta's Graph API.
// No Supabase here, so it can be tested with a pretend Graph API.
// Keys travel in the Authorization header and POST bodies, never in a web address.
export type Fetch = (url: string, init?: any) => Promise<{ ok: boolean; status: number; json: () => Promise<any> }>;
export const VERSION = "v27.0";
export const GRAPH = "https://graph.facebook.com/" + VERSION;

export type Page = { id: string; name: string; token: string; ig: { id: string; username: string } | null };
export type Item = { post_id: number; channel_id: number; platform: string; account_id: string; page_id?: string | null; token: string; text: string };
export type Result = { post_id: number; ok: boolean; external_id?: string; external_url?: string; error?: string; retry?: boolean; bad_key?: boolean };

const RATE = [4, 17, 32, 341, 613, 80001, 80002, 80004];
const enc = (o: Record<string, string>) => Object.entries(o).map(([k, v]) => encodeURIComponent(k) + "=" + encodeURIComponent(v)).join("&");

export async function call(f: Fetch, token: string, method: "GET" | "POST", path: string, params: Record<string, string> = {}) {
  const q = enc(params);
  const url = GRAPH + path + (method === "GET" && q ? "?" + q : "");
  const init: any = { method, headers: { Authorization: "Bearer " + token, "User-Agent": "lytmoz-hq/1.0" } };
  if (method === "POST") { init.headers["Content-Type"] = "application/x-www-form-urlencoded"; init.body = q; }
  const r = await f(url, init); // a failure to reach Meta throws, and the caller decides what that means
  const data = await r.json().catch(() => ({}));
  return { ok: r.ok && !data?.error, status: r.status, data };
}

// What Meta's answer means for the owner, in plain words.
export function metaError(data: any, status: number): { error: string; retry: boolean; bad_key: boolean } {
  const e = data?.error || {};
  const code = Number(e.code), sub = Number(e.error_subcode);
  if (code === 190) return { error: "Facebook says the connection key is no longer valid. Connect this channel again in Social Media.", retry: false, bad_key: true };
  if (code === 10 || (code >= 200 && code < 300)) return { error: "Facebook did not give HQ permission to post here. Connect the channel again and allow posting.", retry: false, bad_key: true };
  if (code === 368) return { error: "Facebook is holding back posts from this page for now. Open the page on Facebook to see why.", retry: false, bad_key: false };
  if (sub === 2207009 || code === 36003) return { error: "Instagram takes pictures from 4:5 (tall) to 1.91:1 (wide). Change the design's size and try again.", retry: false, bad_key: false };
  if (sub === 2207052 || code === 9004) return { error: "Instagram could not fetch the picture. Try again.", retry: true, bad_key: false };
  if (RATE.includes(code) || e.is_transient === true || status === 429 || status >= 500) return { error: "Facebook is busy right now. HQ tries again in 10 minutes.", retry: true, bad_key: false };
  const m = e.error_user_msg || e.message || ("Facebook answered " + status);
  return { error: String(m).slice(0, 300), retry: false, bad_key: false };
}

// ---------- connecting ----------
const PAGE_FIELDS = "id,name,access_token,instagram_business_account{id,username}";
function asPage(p: any, token?: string): Page {
  const ig = p?.instagram_business_account;
  return { id: String(p.id), name: String(p.name || ""), token: String(token || p.access_token || ""), ig: ig?.id ? { id: String(ig.id), username: String(ig.username || "") } : null };
}

// The pasted key can be a user key (from Graph API Explorer), which lists the pages it manages, or a key for one page.
export async function findPages(f: Fetch, token: string): Promise<{ kind: "user" | "page"; pages: Page[] } | { error: string }> {
  let r;
  try { r = await call(f, token, "GET", "/me/accounts", { fields: PAGE_FIELDS, limit: "100" }); } catch (_) { return { error: "Could not reach Facebook. Try again." }; }
  if (r.ok && Array.isArray(r.data?.data)) return { kind: "user", pages: r.data.data.filter((p: any) => p?.id && p?.access_token).map((p: any) => asPage(p)) };
  if (Number(r.data?.error?.code) === 190) return { error: "Facebook says this key is not valid. Copy it again from Graph API Explorer." };
  try { r = await call(f, token, "GET", "/me", { fields: "id,name,instagram_business_account{id,username}" }); } catch (_) { return { error: "Could not reach Facebook. Try again." }; }
  if (r.ok && r.data?.id) return { kind: "page", pages: [asPage(r.data, token)] };
  return { error: metaError(r.data, r.status).error };
}

export const NEEDS: Record<string, string[]> = {
  Facebook: ["pages_show_list", "pages_read_engagement", "pages_manage_posts"],
  Instagram: ["pages_show_list", "pages_read_engagement", "instagram_basic", "instagram_content_publish"],
};
export async function missingPermissions(f: Fetch, token: string, platform: string): Promise<string[]> {
  try {
    const r = await call(f, token, "GET", "/me/permissions");
    if (!r.ok || !Array.isArray(r.data?.data)) return [];
    const have = new Set(r.data.data.filter((x: any) => x.status === "granted").map((x: any) => x.permission));
    return (NEEDS[platform] || []).filter((p) => !have.has(p));
  } catch (_) { return []; }
}

// When the page key runs out: null means it never does (or Meta would not say).
export async function expiry(f: Fetch, pageToken: string, askWith: string): Promise<{ expires_at: string | null; valid: boolean }> {
  try {
    const r = await call(f, askWith, "GET", "/debug_token", { input_token: pageToken });
    const d = r.data?.data;
    if (!r.ok || !d) return { expires_at: null, valid: true };
    const at = Number(d.expires_at || 0);
    return { expires_at: at > 0 ? new Date(at * 1000).toISOString() : null, valid: d.is_valid !== false };
  } catch (_) { return { expires_at: null, valid: true }; }
}

export type Plan = { error: string } | { choose: { id: string; name: string; instagram: string | null }[] } |
  { save: { account_id: string; account_name: string; page_id: string | null; token: string; expires_at: string | null } };

export async function connectPlan(f: Fetch, token: string, platform: string, pageId: string | null, now = Date.now()): Promise<Plan> {
  token = String(token || "").trim();
  if (token.length < 30 || /\s/.test(token)) return { error: "That key does not look right. Copy it again without spaces." };
  const found = await findPages(f, token);
  if ("error" in found) return found;
  if (found.kind === "user") {
    const miss = await missingPermissions(f, token, platform);
    if (miss.length) return { error: "The key is missing these permissions: " + miss.join(", ") + ". Tick them in Graph API Explorer, make a new key and paste it again." };
  }
  let pages = found.pages;
  if (!pages.length) return { error: "This key does not manage any Facebook Page. Sign in as a Page admin in Graph API Explorer and tick pages_show_list." };
  if (platform === "Instagram") {
    pages = pages.filter((p) => p.ig);
    if (!pages.length) return { error: "No Instagram professional account is linked to your Facebook Page. Link it in the Instagram app (Settings, Account type and tools) first." };
  }
  if (pageId) { pages = pages.filter((p) => p.id === pageId); if (!pages.length) return { error: "That page is not on this key any more. Start again." }; }
  if (pages.length > 1) return { choose: pages.map((p) => ({ id: p.id, name: p.name, instagram: p.ig ? "@" + p.ig.username : null })) };
  const page = pages[0];
  const ex = await expiry(f, page.token, found.kind === "user" ? token : page.token);
  if (!ex.valid) return { error: "Facebook says this key is not valid any more. Make a new one and paste it again." };
  if (ex.expires_at && Date.parse(ex.expires_at) < now + 86400000) {
    return { error: "This key runs out within a day. In Access Token Debugger, press Extend Access Token, then paste the new key here." };
  }
  if (platform === "Instagram") return { save: { account_id: page.ig!.id, account_name: "@" + page.ig!.username + " (" + page.name + ")", page_id: page.id, token: page.token, expires_at: ex.expires_at } };
  return { save: { account_id: page.id, account_name: page.name, page_id: page.id, token: page.token, expires_at: ex.expires_at } };
}

// A quick look that the connection still works.
export async function check(f: Fetch, c: { platform: string; account_id: string; token: string }): Promise<{ ok: boolean; error?: string }> {
  try {
    const r = await call(f, c.token, "GET", "/" + c.account_id, { fields: c.platform === "Instagram" ? "id,username" : "id,name" });
    return r.ok ? { ok: true } : { ok: false, error: metaError(r.data, r.status).error };
  } catch (_) { return { ok: false, error: "Could not reach Facebook. Try again." }; }
}

// ---------- posting ----------
// After the call that makes a post public, an answer that never came means nobody knows if it went out,
// so that post is never tried again by itself.
const UNSURE = "HQ lost touch with Facebook while posting. Look at the page before you try again.";

async function link(f: Fetch, token: string, id: string, field: "permalink_url" | "permalink", fallback: string) {
  try { const r = await call(f, token, "GET", "/" + id, { fields: field }); const u = r.data?.[field]; if (r.ok && typeof u === "string" && /^https:\/\//.test(u)) return u; } catch (_) { /* keep the fallback */ }
  return fallback;
}

export async function postFacebook(f: Fetch, it: Item, imageUrl: string | null): Promise<Result> {
  const page = String(it.page_id || it.account_id);
  let r;
  try {
    r = imageUrl ? await call(f, it.token, "POST", "/" + page + "/photos", { url: imageUrl, caption: it.text, published: "true" })
                 : await call(f, it.token, "POST", "/" + page + "/feed", { message: it.text });
  } catch (_) { return { post_id: it.post_id, ok: false, retry: false, error: UNSURE }; }
  if (!r.ok) return { post_id: it.post_id, ok: false, ...metaError(r.data, r.status) };
  const id = String(r.data?.post_id || r.data?.id || "");
  if (!id) return { post_id: it.post_id, ok: false, retry: false, error: UNSURE };
  const url = await link(f, it.token, id, "permalink_url", "https://www.facebook.com/" + encodeURIComponent(id));
  return { post_id: it.post_id, ok: true, external_id: id, external_url: url };
}

export async function postInstagram(f: Fetch, it: Item, imageUrl: string, pause = (_ms: number) => Promise.resolve()): Promise<Result> {
  const ig = it.account_id;
  let r;
  try { r = await call(f, it.token, "POST", "/" + ig + "/media", { image_url: imageUrl, caption: it.text }); }
  catch (_) { return { post_id: it.post_id, ok: false, retry: true, error: "Could not reach Instagram. HQ tries again in 10 minutes." }; }
  if (!r.ok || !r.data?.id) return { post_id: it.post_id, ok: false, ...metaError(r.data, r.status) };
  const box = String(r.data.id);
  // Instagram prepares the picture first. Nothing is public until media_publish.
  let state = "";
  for (let i = 0; i < 6; i++) {
    try { const s = await call(f, it.token, "GET", "/" + box, { fields: "status_code" }); state = String(s.data?.status_code || ""); } catch (_) { state = ""; }
    if (state === "FINISHED" || state === "ERROR" || state === "EXPIRED") break;
    await pause(3000);
  }
  if (state === "ERROR" || state === "EXPIRED") return { post_id: it.post_id, ok: false, retry: false, error: "Instagram could not use the picture. Check it in Design Studio and try again." };
  if (state && state !== "FINISHED") return { post_id: it.post_id, ok: false, retry: true, error: "Instagram is still preparing the picture. HQ tries again in 10 minutes." };
  try { r = await call(f, it.token, "POST", "/" + ig + "/media_publish", { creation_id: box }); }
  catch (_) { return { post_id: it.post_id, ok: false, retry: false, error: UNSURE }; }
  if (!r.ok) return { post_id: it.post_id, ok: false, ...metaError(r.data, r.status) };
  const id = String(r.data?.id || "");
  if (!id) return { post_id: it.post_id, ok: false, retry: false, error: UNSURE };
  const url = await link(f, it.token, id, "permalink", "https://www.instagram.com/");
  return { post_id: it.post_id, ok: true, external_id: id, external_url: url };
}

// Instagram's picture sizes: 4:5 (tall) to 1.91:1 (wide).
export function igRatioOk(w: number, h: number) { if (!w || !h) return false; const r = w / h; return r >= 0.8 - 0.005 && r <= 1.91 + 0.005; }
