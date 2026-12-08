// Confirms a Paystack payment against a Lytmoz invoice.
// The client pays in the portal, then sends us the reference. We ask Paystack
// whether the money really arrived, and only then record a confirmed payment.
// Needs the secret PAYSTACK_SECRET_KEY (set in Supabase, never in the website).
import { createClient } from "jsr:@supabase/supabase-js@2";

const ORIGINS = ["https://lytmoz.com", "https://www.lytmoz.com"];
function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return {
    "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0],
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

Deno.serve(async (req: Request) => {
  const headers = { ...cors(req), "Content-Type": "application/json" };
  const out = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers });
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return out({ ok: false, error: "Method not allowed" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    // Who is asking?
    const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
    const { data: auth } = await admin.auth.getUser(token);
    const user = auth?.user;
    if (!user) return out({ ok: false, error: "Please sign in again." }, 401);

    // This endpoint is for client-portal payments, not staff or HQ accounts.
    const { data: profile } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
    if (profile?.role !== "client") return out({ ok: false, error: "Only client accounts can pay invoices here." }, 403);

    const body = await req.json().catch(() => ({}));
    const reference = String(body.reference || "").trim();
    const invoiceId = Number(body.invoice_id);
    if (!/^LZ[A-Z0-9-]{6,60}$/.test(reference) || !Number.isInteger(invoiceId)) return out({ ok: false, error: "Bad request" }, 400);

    // Can this person see the invoice? (uses their own login, so database rules apply)
    const asUser = createClient(url, Deno.env.get("SUPABASE_ANON_KEY") || "sb_publishable_oUnHKZ1NqD1Q7_aKe40Riw_xaMh6e3e", { global: { headers: { Authorization: "Bearer " + token } } });
    const { data: inv } = await asUser.from("invoices").select("id, amount_cents, paid_cents, currency, status").eq("id", invoiceId).maybeSingle();
    if (!inv) return out({ ok: false, error: "Invoice not found" }, 404);
    // Idempotency comes before the payable-state check: a retry after the
    // invoice becomes paid must still receive the original successful result.
    const { data: seen } = await admin.from("payments").select("id, invoice_id, client_id").eq("reference", reference).eq("verified_by", "paystack").maybeSingle();
    if (seen) {
      const samePayment = seen.invoice_id === invoiceId && seen.client_id === user.id;
      return samePayment
        ? out({ ok: true, confirmed: true })
        : out({ ok: false, code: "reference_already_used" }, 409);
    }

    if (inv.status !== "due" || inv.paid_cents >= inv.amount_cents) {
      return out({ ok: false, code: "invoice_not_payable" }, 409);
    }

    const secret = Deno.env.get("PAYSTACK_SECRET_KEY");
    if (!secret) return out({ ok: false, code: "no_key" });

    const res = await fetch("https://api.paystack.co/transaction/verify/" + encodeURIComponent(reference), { headers: { Authorization: "Bearer " + secret } });
    const ps = await res.json().catch(() => null);
    const t = ps?.data;
    if (!res.ok || !t) return out({ ok: false, code: "not_found" });
    if (t.status !== "success") return out({ ok: false, code: "not_paid", status: t.status });

    // The payment must have been made for this invoice, in its currency.
    let meta: Record<string, unknown>;
    try {
      meta = typeof t.metadata === "string" ? JSON.parse(t.metadata || "{}") : (t.metadata || {});
    } catch {
      return out({ ok: false, code: "mismatch" });
    }
    // When the customer pays Paystack's fees, `amount` includes them; `requested_amount`
    // is what was asked for the invoice. Credit the invoice with the requested amount.
    const amountCents = Number(t.requested_amount ?? t.amount);
    const remainingCents = Number(inv.amount_cents) - Number(inv.paid_cents);
    if (String(meta.lytmoz_invoice) !== String(invoiceId) || t.currency !== inv.currency) {
      return out({ ok: false, code: "mismatch" });
    }
    if (!Number.isSafeInteger(amountCents) || amountCents <= 0 || amountCents > remainingCents) {
      return out({ ok: false, code: "amount_mismatch", remaining_cents: Math.max(remainingCents, 0) }, 409);
    }

    const { error } = await admin.from("payments").insert({
      invoice_id: invoiceId, client_id: user.id, method: "online", amount_cents: amountCents, currency: t.currency,
      reference, note: "Paystack · " + (t.channel || "online"), status: "confirmed", verified_by: "paystack", reviewed_at: new Date().toISOString(),
    });
    if (error?.code === "23505") {
      const { data: duplicate } = await admin.from("payments").select("invoice_id, client_id").eq("reference", reference).eq("verified_by", "paystack").maybeSingle();
      const samePayment = duplicate?.invoice_id === invoiceId && duplicate?.client_id === user.id;
      return samePayment
        ? out({ ok: true, confirmed: true })
        : out({ ok: false, code: "reference_already_used" }, 409);
    }
    if (error) {
      if (error.message?.toLowerCase().includes("invoice payment exceeds balance")) {
        return out({ ok: false, code: "amount_mismatch" }, 409);
      }
      throw error;
    }
    return out({ ok: true, confirmed: true, amount_cents: amountCents, currency: t.currency });
  } catch (e) {
    console.error(e);
    return out({ ok: false, error: "Something went wrong on our side." }, 500);
  }
});
