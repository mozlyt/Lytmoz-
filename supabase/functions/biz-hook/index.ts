// biz-hook: see logic.ts. Deploy with JWT verification OFF: the business's database has no HQ sign-in, and the hook
// key (checked against connected_businesses.hook_hash) is the check. The door key comes from the Vault (bz_secret).
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handle } from "./logic.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

Deno.serve((req) => handle(req, {
  hookOk: async (business, key) => { const { data, error } = await admin.rpc("bz_hook_ok", { business_: business, key_: key }); if (error) throw error; return data === true; },
  part: async (business, part) => { const { data, error } = await admin.rpc("bz_hook_part", { business_: business, part_: part }); if (error) throw error; return data || null; },
  secret: async (business) => { const { data } = await admin.rpc("bz_secret", { business_: business }); return (data as string) || null; },
  sync: async (business, part, items) => { const { data, error } = await admin.rpc("wr_sync", { business_: business, part_: part, items_: items, complete_: true }); if (error) throw error; return Number(data) || 0; },
  fetch: (url, init) => fetch(url, { ...init, signal: AbortSignal.timeout(15_000) }),
  orderUpdates: async (business, items) => { const { data, error } = await admin.rpc("ou_queue", { business_: business, items_: items }); if (error) throw error; return Number(data) || 0; },
  stock: {
    products: async (business, items) => { const { data, error } = await admin.rpc("inv_sync_products", { business_: business, items_: items }); if (error) throw error; return Number(data) || 0; },
    stockOut: async (business, items) => { const { data, error } = await admin.rpc("inv_stock_out", { business_: business, items_: items }); if (error) throw error; return Number(data) || 0; },
  },
}));
