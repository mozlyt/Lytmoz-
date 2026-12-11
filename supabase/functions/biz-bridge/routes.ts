// biz-bridge routing (pure; its helpers are passed in so it can be tested without the internet).
// Each connected business lists the parts HQ may work and, for each action, the door function on the business's
// side, the arguments it takes, and whether it changes something (then it is recorded with who did it).

export type Args = Record<string, unknown>;
type Route = { fn: string; acts: boolean; build: (a: Args) => Args; target?: (a: Args) => string };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export class Bad extends Error {}
const int = (v: unknown, what: string) => { const n = Number(v); if (!Number.isInteger(n) || n <= 0) throw new Bad("Choose " + what + "."); return n; };
const oneOf = (v: unknown, list: string[], what: string, allowNull = false) => {
  if ((v === null || v === undefined || v === "") && allowNull) return null;
  if (typeof v !== "string" || !list.includes(v)) throw new Bad("Unknown " + what + "."); return v;
};
const text = (v: unknown, max: number) => (typeof v === "string" ? v.trim().slice(0, max) : "") || null;
const uuid = (v: unknown) => { if (typeof v !== "string" || !UUID.test(v)) throw new Bad("Choose a conversation."); return v; };

export const ROUTES: Record<string, Record<string, Record<string, Route>>> = {
  mozlyt: {
    orders: {
      list: { fn: "lytmoz_orders", acts: false, build: (a) => ({ p_status: oneOf(a.status, ["new", "confirmed", "paid", "delivered", "cancelled"], "status", true) }) },
      set: { fn: "lytmoz_order_set", acts: true, build: (a) => ({ p_id: int(a.id, "an order"), p_status: oneOf(a.status, ["confirmed", "paid", "delivered", "cancelled"], "step"), p_note: text(a.note, 500) }),
        target: (a) => "orders/" + a.id },
    },
    stock_orders: {
      list: { fn: "lytmoz_stock_orders", acts: false, build: (a) => ({ p_status: oneOf(a.status, ["pending", "confirmed", "rejected"], "status", true) }) },
      decide: { fn: "lytmoz_stock_order_decide", acts: true, build: (a) => {
          if (typeof a.confirm !== "boolean") throw new Bad("Choose confirm or reject.");
          return { p_id: int(a.id, "an order"), p_confirm: a.confirm, p_note: text(a.note, 500) }; },
        target: (a) => "franchise_product_orders/" + a.id },
    },
    support: {
      threads: { fn: "lytmoz_support_threads", acts: false, build: () => ({}) },
      thread: { fn: "lytmoz_support_thread", acts: true, build: (a) => ({ p_user: uuid(a.user) }), target: (a) => "support/" + a.user },
      reply: { fn: "lytmoz_support_reply", acts: true, build: (a) => {
          const b = text(a.body, 1000); if (!b) throw new Bad("Write a reply first.");
          return { p_user: uuid(a.user), p_body: b }; }, target: (a) => "support/" + a.user },
    },
  },
};
// which counts each part may see in the business's summary
export const SUMMARY_KEYS: Record<string, Record<string, string[]>> = {
  mozlyt: { orders: ["orders_new", "orders_open"], stock_orders: ["stock_orders_pending"], support: ["chats_unread"] },
};

export type Ticket = { business: string; name: string; door_url: string; door_public_key: string; actor: Args; person: string };
export type Deps = {
  ticket: (business: string, part: string, action: string) => Promise<Ticket>;   // as the worker: refuses if they may not
  parts: () => Promise<{ business: string; part: string }[]>;                       // what the worker may work
  secret: (business: string) => Promise<string | null>;                             // service role
  record: (business: string, part: string, action: string, target: string | null, person: string, ok: boolean, detail: Args) => Promise<void>;
  fetch: (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{ ok: boolean; status: number; json(): Promise<any> }>;
};
export type Reply = { status: number; body: unknown };

async function door(d: Deps, t: Ticket, fn: string, body: Args) {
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

export async function handle(d: Deps, req: { business?: unknown; part?: unknown; action?: unknown; args?: unknown }): Promise<Reply> {
  const business = String(req.business || ""), part = String(req.part || ""), action = String(req.action || "");
  const args = (req.args && typeof req.args === "object" ? req.args : {}) as Args;
  const biz = ROUTES[business];
  if (!biz) return { status: 400, body: { error: "That business is not connected." } };

  if (action === "summary") {   // counts for the badges, limited to the parts this person works
    const mine = (await d.parts()).filter((p) => p.business === business).map((p) => p.part);
    if (!mine.length) return { status: 403, body: { error: "You have no jobs in this business." } };
    let t: Ticket; try { t = await d.ticket(business, mine[0], "summary"); } catch (e) { return { status: 403, body: { error: (e as Error).message } }; }
    const r = await door(d, t, "lytmoz_summary", {});
    if (!r.ok) return { status: r.status === 503 ? 503 : 502, body: { error: (r.data && r.data.message) || t.name + " did not answer." } };
    const allowed = mine.flatMap((p) => SUMMARY_KEYS[business][p] || []);
    return { status: 200, body: Object.fromEntries(Object.entries(r.data || {}).filter(([k]) => allowed.includes(k))) };
  }

  const route = biz[part]?.[action];
  if (!route) return { status: 400, body: { error: "Unknown job." } };
  let built: Args;
  try { built = route.build(args); } catch (e) { if (e instanceof Bad) return { status: 400, body: { error: e.message } }; throw e; }
  let t: Ticket;
  try { t = await d.ticket(business, part, action); } catch (e) { return { status: 403, body: { error: (e as Error).message } }; }
  const r = await door(d, t, route.fn, route.acts ? { p_actor: t.actor, ...built } : built);
  if (route.acts) {
    await d.record(business, part, action + (built.p_status ? ":" + built.p_status : built.p_confirm === true ? ":confirm" : built.p_confirm === false ? ":reject" : ""),
      route.target ? route.target(args) : null, t.person, r.ok, r.ok ? {} : { error: String((r.data && r.data.message) || r.status).slice(0, 300) });
  }
  if (!r.ok) return { status: r.status === 503 ? 503 : r.status === 401 || r.status === 403 ? 403 : r.status >= 500 ? 502 : 400, body: { error: (r.data && r.data.message) || t.name + " did not answer." } };
  return { status: 200, body: { data: r.data, business: t.business, name: t.name } };
}
