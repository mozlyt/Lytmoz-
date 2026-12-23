// Work for the site-publish function, kept apart so it can be tested with a pretend Cloudflare (tests/edge/site_publish_test.mjs).
// Cloudflare Pages Direct Upload, as Cloudflare documents it for the REST API (developers.cloudflare.com/pages/configuration/api/):
// make the project if it is new, get an upload token, upload the files that Cloudflare does not have yet, then create a deployment
// whose manifest maps each path to its file's hash. Hash: first 32 hex characters of a digest of base64(bytes) + extension.

type Fetch = (url: string, init?: Record<string, unknown>) => Promise<any>;
export type File = { path: string; body: string; type: string };
export type Out = { ok: boolean; host?: string; deployment?: string; url?: string; error?: string };

const CF = "https://api.cloudflare.com/client/v4";
const PROJECT_RE = /^[a-z0-9]([a-z0-9-]{0,56}[a-z0-9])?$/;
const ACCOUNT_RE = /^[a-f0-9]{32}$/;
const HOST_RE = /^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.pages\.dev$/;
const MAX_FILE = 5_000_000;

export function cfError(d: any, status: number): string {
  const e = d?.errors?.[0];
  if (status === 401 || status === 403 || e?.code === 10000) return "Cloudflare refused the token. In AI & Integrations, check that the Cloudflare token has Pages Edit and the Account ID is right.";
  return e?.message ? "Cloudflare: " + String(e.message).slice(0, 200) : "Cloudflare answered " + status + ".";
}

function b64(s: string): string {
  const bytes = new TextEncoder().encode(s);
  let bin = ""; for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
}
export async function hashOf(base64: string, path: string): Promise<string> {
  const m = /\.([a-z0-9]+)$/i.exec(path); const ext = m ? m[1].toLowerCase() : "";
  const dig = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(base64 + ext));
  return Array.from(new Uint8Array(dig)).map((x) => x.toString(16).padStart(2, "0")).join("").slice(0, 32);
}

async function call(net: Fetch, auth: string, path: string, method = "GET", body?: unknown, form?: FormData) {
  const headers: Record<string, string> = { Authorization: "Bearer " + auth };
  if (!form) headers["Content-Type"] = "application/json";
  const r = await net(CF + path, { method, headers, body: form || (body ? JSON.stringify(body) : undefined), signal: AbortSignal.timeout(20_000) });
  const d = await r.json().catch(() => ({}));
  return { ok: r.ok && d?.success !== false, status: r.status, d };
}

// The website's files. index.html is the site; 404.html is the same page, so any path shows it; _headers adds safe headers.
export function siteFiles(html: string, slug?: string): File[] {
  const page = slug ? withForms(html, slug) : html;
  return [{ path: "/index.html", body: page, type: "text/html" }, { path: "/404.html", body: page, type: "text/html" }];
}
// Contact forms: published pages load lytmoz.com/assets/site-forms.js, which sends forms to HQ (Website Builder).
export const FORMS_SRC = "https://lytmoz.com/assets/site-forms.js?v=1";
export function withForms(html: string, slug: string): string {
  if (!/^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$/.test(slug) || html.includes(FORMS_SRC)) return html;
  const tag = '<script src="' + FORMS_SRC + '" data-site="' + slug + '" defer></script>';
  return /<\/body>/i.test(html) ? html.replace(/<\/body>(?![\s\S]*<\/body>)/i, tag + "</body>") : html + tag;
}
export function offlineFiles(name: string): File[] {
  const n = String(name || "This website").replace(/[&<>"']/g, "");
  const html = '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex"><title>' + n +
    '</title><style>body{font-family:system-ui,sans-serif;max-width:460px;margin:15vh auto;padding:0 20px;color:#222;line-height:1.6}</style></head><body><h1 style="font-size:24px">' + n +
    ' is not available right now</h1><p>Please check back soon.</p></body></html>';
  return [{ path: "/index.html", body: html, type: "text/html" }, { path: "/404.html", body: html, type: "text/html" }];
}
export const HEADERS = "/*\n  X-Content-Type-Options: nosniff\n  Referrer-Policy: strict-origin-when-cross-origin\n  X-Frame-Options: SAMEORIGIN\n";

export async function deploy(net: Fetch, token: string, account: string, project: string, files: File[]): Promise<Out> {
  if (!ACCOUNT_RE.test(account)) return { ok: false, error: "The Cloudflare Account ID in AI & Integrations does not look right. It is 32 letters and numbers." };
  if (!PROJECT_RE.test(project)) return { ok: false, error: "The Cloudflare project name is not valid." };
  for (const f of files) if (new TextEncoder().encode(f.body).length > MAX_FILE) return { ok: false, error: "The website is too big to publish (5 MB a page at most)." };
  const base = "/accounts/" + account + "/pages/projects/";
  try {
    // 1. the project (made the first time)
    let p = await call(net, token, base + project);
    if (p.status === 404 || p.d?.errors?.[0]?.code === 8000007) {
      p = await call(net, token, "/accounts/" + account + "/pages/projects", "POST", { name: project, production_branch: "main" });
    }
    if (!p.ok) return { ok: false, error: cfError(p.d, p.status) };
    const host = String(p.d?.result?.subdomain || "").toLowerCase();
    // 2. upload token
    const t = await call(net, token, base + project + "/upload-token");
    const jwt = t.d?.result?.jwt;
    if (!t.ok || !jwt) return { ok: false, error: cfError(t.d, t.status) };
    // 3. files Cloudflare does not have yet
    const items = await Promise.all(files.map(async (f) => { const v = b64(f.body); return { f, v, h: await hashOf(v, f.path) }; }));
    const hashes = [...new Set(items.map((x) => x.h))];
    const miss = await call(net, jwt, "/pages/assets/check-missing", "POST", { hashes });
    if (!miss.ok) return { ok: false, error: cfError(miss.d, miss.status) };
    const need = new Set<string>(Array.isArray(miss.d?.result) ? miss.d.result : hashes);
    const up = items.filter((x, i) => need.has(x.h) && items.findIndex((y) => y.h === x.h) === i)
      .map((x) => ({ key: x.h, value: x.v, metadata: { contentType: x.f.type }, base64: true }));
    if (up.length) {
      const u = await call(net, jwt, "/pages/assets/upload", "POST", up);
      if (!u.ok || (u.d?.result?.unsuccessful_keys || []).length) return { ok: false, error: cfError(u.d, u.status) };
    }
    const ups = await call(net, jwt, "/pages/assets/upsert-hashes", "POST", { hashes });
    if (!ups.ok) return { ok: false, error: cfError(ups.d, ups.status) };
    // 4. the deployment: manifest as a plain text field, _headers as a file part
    const manifest: Record<string, string> = {}; for (const x of items) manifest[x.f.path] = x.h;
    const form = new FormData();
    form.append("manifest", JSON.stringify(manifest));
    form.append("branch", "main");
    form.append("_headers", new Blob([HEADERS], { type: "text/plain" }), "_headers");
    const dpl = await call(net, token, base + project + "/deployments", "POST", undefined, form);
    if (!dpl.ok) return { ok: false, error: cfError(dpl.d, dpl.status) };
    const h = HOST_RE.test(host) ? host : project + ".pages.dev";
    return { ok: true, host: h, deployment: String(dpl.d?.result?.id || "").slice(0, 100), url: "https://" + h };
  } catch (_) {
    return { ok: false, error: "Could not reach Cloudflare. Try again." };
  }
}
