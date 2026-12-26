// mail-in: HQ's own inbox (app 69). Cloudflare Email Routing hands each email for @lytmoz.com to the
// hq-mail Cloudflare Email Worker (cloudflare/hq-mail-worker.js), which posts it here raw with the HQ inbox key.
// Deploy with JWT verification OFF: the worker has no Supabase sign-in, and the HQ inbox key is the check.
// The service role is used only to check the key, keep files in the private hq-mail bucket and store the email.
import PostalMime from "npm:postal-mime@2";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handle } from "./inbound.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

Deno.serve((req) => handle(req, {
  checkKey: async (key) => {
    const { data, error } = await admin.rpc("mail_inbound_check", { key_: key });
    if (error) throw error;
    return data === true;
  },
  parse: (raw) => PostalMime.parse(raw) as any,
  upload: async (path, bytes, type) => {
    const { error } = await admin.storage.from("hq-mail").upload(path, bytes, { contentType: type, upsert: true });
    if (error) throw error;
  },
  store: async (item) => {
    const { data, error } = await admin.rpc("mail_store_cloudflare", { item });
    if (error) throw error;
    return Number(data) || 0;
  },
  bridge: async (to, from, text) => {
    const { error } = await admin.rpc("client_mail_bridge", { to_: to, from_: from, text_: text });
    if (error) throw error;
  },
}));
