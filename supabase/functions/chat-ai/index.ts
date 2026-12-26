// chat-ai: HQ's assistant answers customers in the mozlyt.com live chat (Email & Inbox, Live chats).
// MOZLYT's database posts here when a customer writes (supabase/bridges/mozlyt/chat-ai.sql), with the chat key.
// Deploy with JWT verification OFF: MOZLYT's database has no HQ sign-in, and the chat key is the check.
// wire.ts holds the MOZLYT door, the catalogue and Gemini; logic.ts holds the rules.
import { handle } from "./logic.ts";
import { ACTOR, admin, ai, catalog, door } from "./wire.ts";

Deno.serve((req) => handle(req, {
  hookOk: async (key) => { const { data, error } = await admin.rpc("chat_ai_hook_ok", { key_: key }); if (error) throw error; return data === true; },
  begin: async (customer, msgId) => { const { data, error } = await admin.rpc("chat_ai_begin", { customer_: customer, msg_id_: msgId }); if (error) throw error; return data; },
  peek: async (customer) => { const d = await door("lytmoz_support_peek", { p_user: customer }); return { name: (d && d.name) || "", messages: (d && d.messages) || [] }; },
  catalog,
  ai: (system, input) => ai(system, input),
  reply: async (customer, after, body) => { const d = await door("lytmoz_support_ai_reply", { p_actor: ACTOR, p_user: customer, p_after: after, p_body: body }); return { sent: !!(d && d.sent) }; },
  done: async (customer, name, asked, answer, handed, reason, model) => {
    const { error } = await admin.rpc("chat_ai_done", { customer_: customer, name_: name, asked_: asked, answer_: answer, handed_: handed, reason_: reason, model_: model });
    if (error) throw error;
  },
}));
