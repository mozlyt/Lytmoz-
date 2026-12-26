// Live chat assistant (26 Dec 2026): HQ's AI answers the mozlyt.com live chat and hands hard chats to a person.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261226230000_chat_ai.sql'), door = read('supabase/bridges/mozlyt/chat-ai.sql'), fn = read('supabase/functions/chat-ai/index.ts') + read('supabase/functions/chat-ai/wire.ts'), app = read('assets/mail-app.js');
const hasTs = !!process.features.typescript;
const L = hasTs ? await import('../supabase/functions/chat-ai/logic.ts') : null;
const ts = { skip: !hasTs && 'needs Node with TypeScript support' };

const U = '11111111-2222-3333-4444-555555555555';
const msg = (id, body, admin = false, ai = false, at = '2026-12-26T10:00:00Z') => ({ id, from_admin: admin, from_ai: ai, body, created_at: at });
const PRODUCTS = [{ name: 'MOZLYT Massage Gun Pro', category: 'Massage tools', suggested_price: 450, status: 'available' }, { name: 'Yoga mat', category: 'Fitness', suggested_price: null }, { name: 'Neck pillow', category: 'Sleep', suggested_price: 120 }];
function deps(over = {}) {
  const log = { replies: [], done: [], ai: [] };
  const d = {
    hookOk: async (k) => k === 'good-key-'.padEnd(48, 'x'),
    begin: async () => ({ go: true, notes: 'Open 8am to 6pm.', replies_today: 0 }),
    peek: async () => ({ name: 'Ama', messages: [msg(5, 'Do you sell massage guns? How much?')] }),
    catalog: async () => ({ products: PRODUCTS, rates: [{ vehicle: 'bike', up_to_kg: 20, fee: 200 }] }),
    ai: async (system, input) => { log.ai.push({ system, input }); return { text: '{"reply":"Yes, the MOZLYT Massage Gun Pro is GH\u20b5 450.","handover":false,"reason":""}', model: 'gemini-test' }; },
    reply: async (c, after, body) => { log.replies.push({ c, after, body }); return { sent: true }; },
    done: async (...a) => { log.done.push(a); },
    now: () => new Date('2026-12-26T10:01:00Z'),
    ...over,
  };
  return { d, log };
}
const call = (d, body = { user: U, id: 5 }, key = 'good-key-'.padEnd(48, 'x')) => L.handle(new Request('https://x/chat-ai', { method: 'POST', headers: { 'x-chat-key': key, 'content-type': 'application/json' }, body: JSON.stringify(body) }), d);

test('answers a product question from the catalogue, introducing itself the first time', ts, async () => {
  const { d, log } = deps();
  const r = await call(d); assert.equal(r.status, 200);
  assert.equal(log.replies.length, 1);
  assert.match(log.replies[0].body, /^Hi, I'm MOZLYT's virtual assistant\. Yes, the MOZLYT Massage Gun Pro is GH₵ 450\./);
  assert.equal(log.replies[0].after, 5);
  assert.match(log.ai[0].system, /MOZLYT Massage Gun Pro \(Massage tools\): GH₵ 450/);
  assert.doesNotMatch(log.ai[0].system, /Neck pillow/);
  assert.match(log.ai[0].system, /Never promise discounts/); assert.match(log.ai[0].system, /Open 8am to 6pm\./);
  assert.equal(log.done[0][4], false);
});

test('a wrong key, a bad body or the assistant switched off does nothing', ts, async () => {
  const { d, log } = deps();
  assert.equal((await call(d, { user: U, id: 5 }, 'wrong')).status, 401);
  assert.equal((await call(d, { user: 'x', id: 5 })).status, 400);
  const off = deps({ begin: async () => ({ go: false, why: 'off' }) });
  assert.deepEqual(await (await call(off.d)).json(), { skipped: 'off' });
  assert.equal(log.replies.length + off.log.replies.length, 0);
});

test('stays out when the message was already answered or a person from the team is in the chat', ts, async () => {
  const a = deps({ peek: async () => ({ name: '', messages: [msg(5, 'hi'), msg(6, 'Hello!', true)] }) });
  assert.deepEqual(await (await call(a.d)).json(), { skipped: 'answered' });
  const b = deps({ peek: async () => ({ name: '', messages: [msg(4, 'Kofi here', true, false, '2026-12-26T09:00:00Z'), msg(5, 'ok and the price?')] }) });
  assert.deepEqual(await (await call(b.d)).json(), { skipped: 'staff' });
  const c = deps({ peek: async () => ({ name: '', messages: [msg(4, 'Kofi here', true, false, '2026-12-25T09:00:00Z'), msg(5, 'price?')] }) });
  assert.equal((await (await call(c.d)).json()).ok, true);
  assert.equal(a.log.replies.length + b.log.replies.length, 0);
});

test('hands over without asking the AI when the customer wants a person, money went wrong, or the chat is long', ts, async () => {
  for (const [text, today] of [['Can I talk to a real person please', 0], ['I paid but my order never arrived, I want a refund', 0], ['and the colour?', 8]]) {
    const { d, log } = deps({ peek: async () => ({ name: 'Yaw', messages: [msg(5, text)] }), begin: async () => ({ go: true, notes: '', replies_today: today }) });
    await call(d);
    assert.equal(log.ai.length, 0, text);
    assert.match(log.replies[0].body, /passing your message to a member of the MOZLYT team/);
    assert.equal(log.done[0][4], true); assert.ok(log.done[0][5]);
  }
});

test('hands over when the AI says so, fails or answers in a form it cannot read', ts, async () => {
  const a = deps({ ai: async () => ({ text: '{"reply":"Let me check with the team.","handover":true,"reason":"Asks about bulk wholesale terms"}', model: 'm' }) });
  await call(a.d); assert.equal(a.log.done[0][4], true); assert.equal(a.log.done[0][5], 'Asks about bulk wholesale terms');
  const b = deps({ ai: async () => { throw new Error('Gemini: busy'); } });
  await call(b.d); assert.equal(b.log.done[0][4], true); assert.match(b.log.replies[0].body, /MOZLYT team/);
  const c = deps({ ai: async () => ({ text: 'Sure! The price is GH₵ 1.', model: 'm' }) });
  await call(c.d); assert.equal(c.log.done[0][4], true);
});

test('cleans the reply: no outside links, no card numbers, no markdown; a newer message wins', ts, async () => {
  assert.equal(L.clean('**Buy** here https://evil.example/pay or https://mozlyt.com/shop.html'), 'Buy here or https://mozlyt.com/shop.html');
  assert.equal(L.clean('Card 4111 1111 1111 1111 ok'), 'Card ok');
  const { d, log } = deps({ reply: async () => ({ sent: false }) });
  assert.deepEqual(await (await call(d)).json(), { skipped: 'newer' });
  assert.equal(log.done.length, 0);
  const second = deps({ peek: async () => ({ name: '', messages: [msg(3, 'hi'), msg(4, "Hi, I'm MOZLYT's virtual assistant.", true, true), msg(5, 'neck pillow price?')] }) });
  await call(second.d); assert.doesNotMatch(second.log.replies[0].body, /^Hi, I'm/);
});

test('database: settings, chats and log are closed to browsers; only the owner changes the assistant', () => {
  assert.match(sql, /revoke all on public\.chat_ai_settings, public\.chat_ai_chats, public\.chat_ai_log from anon, authenticated;/);
  assert.match(sql, /grant execute on function public\.chat_ai_hook_ok\(text\), public\.chat_ai_begin\(uuid,bigint\), public\.chat_ai_done\(uuid,text,text,text,boolean,text,text\) to service_role;/);
  assert.match(sql, /if not coalesce\(public\.is_admin\(\), false\) then raise exception 'Only the owner can change the live chat assistant\.'/);
  assert.match(sql, /encode\(extensions\.digest\(convert_to\(key_, 'UTF8'\), 'sha256'\), 'hex'\)/);
  assert.match(sql, /if c\.person then return jsonb_build_object\('go', false, 'why', 'person'\)/);
  assert.match(sql, /perform public\.nc_notify\(r, left\('Live chat needs you: '/);
  assert.match(sql, /if today >= 300 then/);
});

test('MOZLYT door: the hook is off until set, the assistant reads without marking read and only posts if nobody wrote since', () => {
  assert.match(door, /enabled boolean not null default false/);
  assert.match(door, /revoke all on public\.lytmoz_chat_hook from anon, authenticated;/);
  assert.match(door, /if new\.from_admin then return null; end if;/);
  assert.match(door, /function public\.lytmoz_support_peek[\s\S]*?perform public\.lytmoz_open\(p_key\);/);
  assert.doesNotMatch(door.split('create or replace function public.lytmoz_support_peek')[1].split('$function$;')[0], /update public\.support_messages/);
  assert.match(door, /if exists \(select 1 from public\.support_messages where user_id = p_user and id > p_after\) then return jsonb_build_object\('sent', false\)/);
  assert.match(door, /insert into public\.support_messages \(user_id, from_admin, from_ai, body\) values \(p_user, true, true,/);
});

test('HQ screen: the owner switches it on with a confirmation, picks who gets hand-overs, and staff can let it answer again', () => {
  assert.ok(app.includes("rpc('chat_ai_save', { enabled_: on, hand_to_: hand, notes_: notes })"));
  assert.ok(app.includes("title: 'Let the AI answer your customers?'"));
  assert.ok(app.includes("rpc('chat_ai_release', { customer_: b.dataset.chatAiRelease })"));
  assert.ok(fn.includes('Deploy with JWT verification OFF') && fn.includes('integration_secret') && !app.includes('integration_secret'));
});

// 26 Dec, after the first live test: a delivery question was handed over and the reply took about 23 seconds.
test('understands short or misspelled words: "chir" finds the chair', ts, () => {
  assert.equal(L.near('chir', 'chair'), true); assert.equal(L.near('chair', 'chairs'), true); assert.equal(L.near('mat', 'map'), false); assert.equal(L.near('chir', 'shirt'), false);
  const list = [{ name: 'Zero gravity massage chair', category: 'Massage chairs', suggested_price: 9500 }, { name: 'Neck pillow', category: 'Sleep' }];
  assert.equal(L.pickProducts(list, 'Hey man how will give me the chir')[0].name, 'Zero gravity massage chair');
});

test('answers how to buy and how delivery works from the shop facts, and asks back instead of handing over an unclear question', ts, async () => {
  const { d, log } = deps({ peek: async () => ({ name: 'Monad', messages: [msg(6, 'Hey man how will give me the chir')] }),
    catalog: async () => ({ products: [{ name: 'Zero gravity massage chair', category: 'Massage chairs', suggested_price: 9500 }], rates: [{ vehicle: 'bike', up_to_kg: 20, fee: 200 }] }) });
  await call(d, { user: U, id: 6 });
  const sys = log.ai[0].system;
  assert.match(sys, /How buying works:/); assert.match(sys, /add the items to the cart, sign in and tap Checkout/); assert.match(sys, /1 to 3 days/);
  assert.match(sys, /Do not hand these over/); assert.match(sys, /how they will get or receive an item, say how to order it/); assert.match(sys, /ask one short question back instead of handing over/);
  assert.match(sys, /Zero gravity massage chair \(Massage chairs\): GH₵ 9,500/); assert.match(sys, /Motorbike rider, up to 20 kg: GH₵ 200/);
  assert.match(sys, /never .*an exact delivery date/i);
});

test('speed: the catalogue loads while the chat is read, the fast models skip long thinking and give up after 9 seconds', ts, async () => {
  const order = [];
  const { d } = deps({ peek: async () => { order.push('peek'); await new Promise((r) => setTimeout(r, 20)); return { name: '', messages: [msg(5, 'massage gun price?')] }; },
    catalog: async () => { order.push('catalog'); return { products: PRODUCTS, rates: [] }; } });
  const r = await call(d); const j = await r.json();
  assert.deepEqual(order.slice(0, 2).sort(), ['catalog', 'peek']); assert.equal(order[0], 'catalog'); assert.equal(typeof j.ms, 'number');
  assert.match(fn, /thinking_level: "minimal"/); assert.match(fn, /TRY_MS = 9_000/); assert.match(fn, /AbortSignal\.timeout\(TRY_MS\)/);
  assert.match(fn, /CHAT_FIRST = "gemini-3\.5-flash-lite"/); assert.match(fn, /\[CHAT_FIRST, first, \.\.\.GEMINI_FALLBACKS\]/); assert.match(fn, /max_output_tokens: 800/);
  assert.match(fn, /kept\("gkey"/); assert.match(fn, /kept\("doorkey"/);
});
