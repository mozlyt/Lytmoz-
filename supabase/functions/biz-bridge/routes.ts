// biz-bridge: carries work between Lytmoz HQ and any connected business. Nothing here names a business: every
// door function, argument and type comes from the business's accepted description, through bz_ticket, which is
// checked as the worker. The bridge only checks the values against those types, calls the door, keeps the Work
// Router's cards in step with what the business lists, and records every action that changes something.

export type Args = Record<string, unknown>;
type ArgSpec = { type: "int" | "text" | "uuid" | "bool" | "choice"; choices?: string[]; optional?: boolean; max?: number; from?: string };
export type Spec = { fn: string; args: Record<string, ArgSpec>; changes: boolean; keys?: string[]; label?: string };
export type Ticket = { business: string; name: string; door_url: string; door_public_key: string | null; actor: Args; person: string; spec: Spec };
export type Deps = {
  ticket: (business: string, part: string, action: string) => Promise<Ticket>;   // as the worker: refuses if they may not
  secret: (business: string) => Promise<string | null>;                             // service role
  record: (business: string, part: string, action: string, target: string | null, person: string, ok: boolean, detail: Args, sourceId: string | null) => Promise<void>;
  sync: (business: string, part: string, items: unknown[], complete: boolean) => Promise<void>;
  fetch: (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{ ok: boolean; status: number; json(): Promise<any> }>;
};
export type Reply = { status: number; body: unknown };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const NAME = /^[a-z][a-z0-9_]{1,62}$/;
export class Bad extends Error {}

// one value, checked against its described type
export function value(name: string, spec: ArgSpec, raw: unknown): unknown {
  const label = name.replace(/^p_/, "").replace(/_/g, " ");
  const empty = raw === undefined || raw === null || (typeof raw === "string" && raw.trim() === "");
  if (empty) { if (spec.optional) return null; throw new Bad("Fill in " + label + "."); }
  switch (spec.type) {
    case "int": { const n = typeof raw === "number" ? raw : typeof raw === "string" && /^\d{1,15}$/.test(raw.trim()) ? Number(raw) : NaN;
      if (!Number.isSafeInteger(n) || n <= 0) throw new Bad("Check " + label + "."); return n; }
    case "bool": if (typeof raw !== "boolean") throw new Bad("Choose yes or no for " + label + "."); return raw;
    case "uuid": if (typeof raw !== "string" || !UUID.test(raw)) throw new Bad("Check " + label + "."); return raw;
    case "choice": if (typeof raw !== "string" || !(spec.choices || []).includes(raw)) throw new Bad("Choose a valid " + label + "."); return raw;
    case "text": { if (typeof raw !== "string") throw new Bad("Check " + label + "."); const t = raw.trim().slice(0, Math.min(spec.max || 1000, 4000));
      return t || (spec.optional ? null : (() => { throw new Bad("Fill in " + label + "."); })()); }
  }
  throw new Bad("Unknown type for " + label + ".");
}

// the arguments the door gets: only the described ones; "from" arguments take the item's id
export function build(spec: Spec, args: Args, item: string | null): Args {
  const out: Args = {};
  for (const [name, a] of Object.entries(spec.args || {})) {
    if (!/^p_[a-z0-9_]{1,40}$/.test(name) || name === "p_key" || name === "p_actor") throw new Bad("The description has a bad argument.");
    out[name] = value(name, a, a.from ? (args[name] ?? item) : args[name]);
  }
  return out;
}

async function door(d: Deps, t: Ticket, fn: string, body: Args) {
  if (!NAME.test(fn)) return { ok: false, status: 500, data: { message: "The description has a bad door function." } };
  if (!t.door_public_key) return { ok: false, status: 503, data: { message: t.name + " is not set up yet." } };
  const key = await d.secret(t.business);
  if (!key) return { ok: false, status: 503, data: { message: t.name + " is not set up yet." } };
  const r = await d.fetch(t.door_url + "/rest/v1/rpc/" + fn, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: t.door_public_key, Authorization: "Bearer " + t.door_public_key },
    body: JSON.stringify({ p_key: key, ...body }),
  });
  let data: any = null; try { data = await r.json(); } catch { data = null; }
  return { ok: r.ok, status: r.status, data };
}
const fail = (r: { status: number; data: any }, name: string): Reply => ({
  status: r.status === 503 ? 503 : r.status === 401 || r.status === 403 ? 403 : r.status >= 500 ? 502 : 400,
  body: { error: (r.data && r.data.message) || name + " did not answer." },
});

export async function handle(d: Deps, req: { business?: unknown; part?: unknown; action?: unknown; args?: unknown; item?: unknown }): Promise<Reply> {
  const business = String(req.business || ""), part = String(req.part || ""), action = String(req.action || "");
  if (!/^[a-z0-9_]{2,30}$/.test(business) || !/^[a-z_]{2,40}$/.test(part) || !/^[a-z_]{2,30}$/.test(action)) return { status: 400, body: { error: "Unknown job." } };
  const args = (req.args && typeof req.args === "object" && !Array.isArray(req.args) ? req.args : {}) as Args;
  const item = req.item === undefined || req.item === null ? null : String(req.item).slice(0, 200);
  let t: Ticket;
  try { t = await d.ticket(business, part, action); } catch (e) { return { status: 403, body: { error: (e as Error).message } }; }
  let body: Args;
  try { body = build(t.spec, args, item); } catch (e) { if (e instanceof Bad) return { status: 400, body: { error: e.message } }; throw e; }
  if (t.spec.changes) body = { p_actor: t.actor, ...body };
  const r = await door(d, t, t.spec.fn, body);
  if (t.spec.changes) {
    const shown = Object.entries(body).filter(([k]) => k !== "p_actor").map(([k, v]) => k.replace(/^p_/, "") + "=" + (typeof v === "string" ? v.slice(0, 40) : v)).join(" ");
    await d.record(business, part, action, item ? part + "/" + item : null, t.person, r.ok,
      r.ok ? { args: shown.slice(0, 300) } : { args: shown.slice(0, 300), error: String((r.data && r.data.message) || r.status).slice(0, 300) }, item);
  }
  if (!r.ok) return fail(r, t.name);
  if (action === "list" && Array.isArray(r.data)) {
    const filtered = Object.values(body).some((v) => v !== null);
    await d.sync(business, part, r.data, !filtered);
  }
  if (action === "summary") {
    const keys = t.spec.keys || [];
    return { status: 200, body: { data: Object.fromEntries(Object.entries(r.data || {}).filter(([k]) => keys.includes(k))), business: t.business, name: t.name } };
  }
  return { status: 200, body: { data: r.data, business: t.business, name: t.name } };
}
