-- MOZLYT door, 26 Dec 2026: Lytmoz HQ's assistant (AI) answers the live chat on mozlyt.com.
-- Applied to the MOZLYT project (ziaoopnwhmmrtnmeotia), after door.sql.
--  1. support_messages.from_ai marks the assistant's replies, so the customer and HQ staff see they came from the AI.
--  2. lytmoz_chat_hook: when a customer writes, the database tells HQ's chat-ai function (pg_net). The key that function
--     checks lives in this project's Vault. The hook is off until the owner puts the assistant live.
--  3. lytmoz_support_peek reads a chat for the assistant without marking it read, so staff still see it as new.
--  4. lytmoz_support_ai_reply posts the assistant's reply, only if nobody has written since the message it answers.
--  5. The thread, the reply and the customer's own chat now say which replies came from the assistant.

alter table public.support_messages add column if not exists from_ai boolean not null default false;

create table if not exists public.lytmoz_chat_hook (
  id smallint primary key default 1 check (id = 1),
  url text not null check (url ~ '^https://[a-z0-9]{20}\.supabase\.co/functions/v1/chat-ai$'),
  key_secret uuid,
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.lytmoz_chat_hook enable row level security;
revoke all on public.lytmoz_chat_hook from anon, authenticated;

create or replace function public.lytmoz_chat_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_chat_hook; k text;
begin
  if new.from_admin then return null; end if;
  select * into h from public.lytmoz_chat_hook where id = 1 and enabled;
  if not found then return null; end if;
  begin
    select decrypted_secret into k from vault.decrypted_secrets where id = h.key_secret;
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('user', new.user_id, 'id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-chat-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'chat notice to HQ not sent: %', sqlerrm;
  end;
  return null;
end $function$;
drop trigger if exists support_messages_to_hq on public.support_messages;
create trigger support_messages_to_hq after insert on public.support_messages for each row execute function public.lytmoz_chat_notify();

create or replace function public.lytmoz_support_peek(p_key text, p_user uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
begin
  perform public.lytmoz_open(p_key);
  return jsonb_build_object(
    'name', coalesce(split_part(btrim((select c.name from public.shop_customers c where c.user_id = p_user order by c.updated_at desc nulls last limit 1)), ' ', 1), ''),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'from_admin', x.from_admin, 'from_ai', x.from_ai, 'body', x.body, 'ref', x.ref, 'created_at', x.created_at) order by x.created_at, x.id)
      from (select * from public.support_messages where user_id = p_user order by created_at desc, id desc limit 20) x), '[]'::jsonb));
end $function$;

create or replace function public.lytmoz_support_ai_reply(p_key text, p_actor jsonb, p_user uuid, p_after bigint, p_body text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.lytmoz_open(p_key);
  if length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write a reply first.'; end if;
  if not exists (select 1 from public.support_messages where user_id = p_user and id = p_after and not from_admin) then raise exception 'That conversation was not found.'; end if;
  -- Someone wrote after that message (the customer again, or a person from the team): that one is answered instead.
  if exists (select 1 from public.support_messages where user_id = p_user and id > p_after) then return jsonb_build_object('sent', false); end if;
  insert into public.support_messages (user_id, from_admin, from_ai, body) values (p_user, true, true, left(trim(p_body), 1000));
  perform public.lytmoz_log(p_actor, 'support.ai_reply', 'support/' || p_user, jsonb_build_object('chars', char_length(trim(p_body))));
  return jsonb_build_object('sent', true);
end $function$;

create or replace function public.lytmoz_support_thread(p_key text, p_actor jsonb, p_user uuid)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare r jsonb;
begin
  perform public.lytmoz_open(p_key);
  if exists (select 1 from public.support_messages where user_id = p_user and not from_admin and not seen) then
    update public.support_messages set seen = true where user_id = p_user and not from_admin and not seen;
    perform public.lytmoz_log(p_actor, 'support.read', 'support/' || p_user, '{}'::jsonb);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'from_ai', from_ai, 'body', body, 'ref', ref, 'created_at', created_at) order by created_at), '[]'::jsonb)
    into r from public.support_messages where user_id = p_user;
  return r;
end $function$;

create or replace function public.lytmoz_support_reply(p_key text, p_actor jsonb, p_user uuid, p_body text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.lytmoz_open(p_key);
  if length(trim(coalesce(p_body, ''))) = 0 then raise exception 'Write a reply first.'; end if;
  if not exists (select 1 from public.support_messages where user_id = p_user) then raise exception 'That conversation was not found.'; end if;
  insert into public.support_messages (user_id, from_admin, body) values (p_user, true, left(trim(p_body), 1000));
  perform public.lytmoz_log(p_actor, 'support.reply', 'support/' || p_user, jsonb_build_object('chars', char_length(trim(p_body))));
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'from_ai', from_ai, 'body', body, 'ref', ref, 'created_at', created_at) order by created_at)
    from public.support_messages where user_id = p_user), '[]'::jsonb);
end $function$;

create or replace function public.my_support_messages()
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare r jsonb;
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  update public.support_messages set seen = true where user_id = auth.uid() and from_admin and not seen;
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'from_ai', from_ai, 'body', body, 'ref', ref, 'created_at', created_at) order by created_at), '[]'::jsonb)
    into r from public.support_messages where user_id = auth.uid();
  return r;
end $function$;

revoke all on function public.lytmoz_chat_notify() from public, anon, authenticated;
revoke all on function public.lytmoz_support_peek(text, uuid), public.lytmoz_support_ai_reply(text, jsonb, uuid, bigint, text) from public;
grant execute on function public.lytmoz_support_peek(text, uuid), public.lytmoz_support_ai_reply(text, jsonb, uuid, bigint, text) to anon, authenticated;
