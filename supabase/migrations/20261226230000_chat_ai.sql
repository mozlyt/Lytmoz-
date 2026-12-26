-- Live chat assistant (26 Dec 2026): HQ's AI answers customers in the mozlyt.com live chat on its own, from MOZLYT's
-- catalogue and the owner's notes, and hands a chat to a person when it cannot help, the customer asks for one, or the
-- chat is about money, a complaint or anything it is not sure of. It never promises discounts, takes payments or makes
-- things up. The owner switches it on or off and picks who gets the hand-overs (Email & Inbox, Live chats).
-- How it runs: MOZLYT's database tells the chat-ai function when a customer writes (supabase/bridges/mozlyt/chat-ai.sql).
-- The function checks the key against chat_ai_settings.hook_hash, asks these functions what to do, reads the chat
-- through the MOZLYT door, asks Gemini and posts the reply through the door.

create table public.chat_ai_settings (
  id smallint primary key default 1 check (id = 1),
  enabled boolean not null default false,
  hand_to uuid references public.profiles(id) on delete set null,
  notes text not null default '' check (char_length(notes) <= 4000),
  hook_hash text check (hook_hash is null or hook_hash ~ '^[0-9a-f]{64}$'),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
insert into public.chat_ai_settings(id) values (1) on conflict do nothing;

-- One row per customer chat the assistant has seen. person: handed to a person, so the assistant stays quiet there.
create table public.chat_ai_chats (
  customer uuid primary key,
  name text check (name is null or char_length(name) <= 120),
  person boolean not null default false,
  handed_at timestamptz,
  handed_to uuid references public.profiles(id) on delete set null,
  reason text check (reason is null or char_length(reason) <= 300),
  ai_replies int not null default 0,
  last_ai_at timestamptz,
  last_msg_id bigint
);

create table public.chat_ai_log (
  id bigint generated always as identity primary key,
  customer uuid not null,
  name text check (name is null or char_length(name) <= 120),
  asked text not null default '' check (char_length(asked) <= 1000),
  answer text not null default '' check (char_length(answer) <= 1000),
  handed boolean not null default false,
  reason text check (reason is null or char_length(reason) <= 300),
  model text check (model is null or char_length(model) <= 80),
  created_at timestamptz not null default now()
);
create index chat_ai_log_at_idx on public.chat_ai_log(created_at desc);

alter table public.chat_ai_settings enable row level security;
alter table public.chat_ai_chats enable row level security;
alter table public.chat_ai_log enable row level security;
revoke all on public.chat_ai_settings, public.chat_ai_chats, public.chat_ai_log from anon, authenticated;

-- ---------- for the chat-ai function (service role) ----------

create or replace function public.chat_ai_hook_ok(key_ text)
 returns boolean language sql stable security definer set search_path to '' as $function$
 select coalesce(char_length(key_) between 40 and 200
   and (select hook_hash from public.chat_ai_settings where id = 1) = encode(extensions.digest(convert_to(key_, 'UTF8'), 'sha256'), 'hex'), false);
$function$;

-- What to do with a customer's new message: go, or why not. Each message is handled once.
create or replace function public.chat_ai_begin(customer_ uuid, msg_id_ bigint)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare s public.chat_ai_settings; c public.chat_ai_chats; today int;
begin
 select * into s from public.chat_ai_settings where id = 1;
 if not s.enabled then return jsonb_build_object('go', false, 'why', 'off'); end if;
 insert into public.chat_ai_chats(customer) values (customer_) on conflict do nothing;
 select * into c from public.chat_ai_chats where customer = customer_ for update;
 if c.last_msg_id is not null and msg_id_ <= c.last_msg_id then return jsonb_build_object('go', false, 'why', 'seen'); end if;
 update public.chat_ai_chats set last_msg_id = msg_id_ where customer = customer_;
 if c.person then return jsonb_build_object('go', false, 'why', 'person'); end if;
 select count(*) into today from public.chat_ai_log where created_at > now() - interval '24 hours';
 if today >= 300 then return jsonb_build_object('go', false, 'why', 'day_limit'); end if;
 return jsonb_build_object('go', true, 'notes', s.notes,
   'replies_today', (select count(*) from public.chat_ai_log where customer = customer_ and created_at > now() - interval '24 hours'));
end $function$;

-- After the assistant answered (or handed over): keep the record and, on a hand-over, tell the person who takes chats.
create or replace function public.chat_ai_done(customer_ uuid, name_ text, asked_ text, answer_ text, handed_ boolean, reason_ text, model_ text)
 returns void language plpgsql security definer set search_path to '' as $function$
declare s public.chat_ai_settings; n text := nullif(left(btrim(coalesce(name_,'')),120),''); r uuid; who text;
begin
 select * into s from public.chat_ai_settings where id = 1;
 insert into public.chat_ai_log(customer, name, asked, answer, handed, reason, model)
 values (customer_, n, left(coalesce(asked_,''),1000), left(coalesce(answer_,''),1000), coalesce(handed_,false), left(reason_,300), left(model_,80));
 insert into public.chat_ai_chats(customer) values (customer_) on conflict do nothing;
 update public.chat_ai_chats set name = coalesce(n, name),
   ai_replies = ai_replies + case when nullif(btrim(coalesce(answer_,'')),'') is not null then 1 else 0 end,
   last_ai_at = case when nullif(btrim(coalesce(answer_,'')),'') is not null then now() else last_ai_at end,
   person = person or coalesce(handed_,false),
   handed_at = case when coalesce(handed_,false) then now() else handed_at end,
   handed_to = case when coalesce(handed_,false) then s.hand_to else handed_to end,
   reason = case when coalesce(handed_,false) then left(reason_,300) else reason end
  where customer = customer_;
 if coalesce(handed_,false) then
  who := coalesce(n, 'A customer');
  for r in select s.hand_to where s.hand_to is not null
           union select p.id from public.profiles p where s.hand_to is null and p.role = 'admin' loop
   begin
    perform public.nc_notify(r, left('Live chat needs you: ' || who, 160), left(coalesce(nullif(btrim(reason_),''), 'The assistant passed this chat to you.') || ' Open Email & Inbox, Live chats.', 300), 'Email & Inbox', 'mail', 'high');
   exception when others then raise warning 'chat hand-over alert not sent: %', sqlerrm;
   end;
  end loop;
 end if;
end $function$;

-- ---------- for HQ (Email & Inbox, Live chats) ----------

create or replace function public.chat_ai_can()
 returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and (public.is_admin() or public.mail_can('read')
   or exists (select 1 from public.chat_ai_settings s where s.id = 1 and s.hand_to = (select auth.uid())));
$function$;

create or replace function public.chat_ai_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare s public.chat_ai_settings; own boolean := coalesce(public.is_admin(), false);
begin
 if not public.chat_ai_can() then raise exception 'You cannot see the live chat assistant.' using errcode = '42501'; end if;
 select * into s from public.chat_ai_settings where id = 1;
 return jsonb_build_object(
  'enabled', s.enabled, 'ready', s.hook_hash is not null, 'manage', own,
  'hand_to', s.hand_to, 'hand_to_name', (select coalesce(nullif(p.name,''), split_part(p.email,'@',1)) from public.profiles p where p.id = s.hand_to),
  'notes', s.notes,
  'staff', case when own then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), split_part(p.email,'@',1))) order by coalesce(nullif(p.name,''), p.email)), '[]'::jsonb)
                               from public.profiles p where p.role in ('admin','staff')) end,
  'handed', (select coalesce(jsonb_agg(jsonb_build_object('customer', c.customer, 'name', coalesce(c.name, 'A customer'), 'reason', c.reason, 'at', c.handed_at,
                 'to', (select coalesce(nullif(p.name,''), split_part(p.email,'@',1)) from public.profiles p where p.id = c.handed_to)) order by c.handed_at desc), '[]'::jsonb)
             from public.chat_ai_chats c where c.person),
  'recent', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(l.name, 'A customer'), 'asked', l.asked, 'answer', l.answer, 'handed', l.handed, 'reason', l.reason, 'at', l.created_at) order by l.created_at desc), '[]'::jsonb)
             from (select * from public.chat_ai_log order by created_at desc limit 10) l),
  'today', (select count(*) from public.chat_ai_log where created_at > now() - interval '24 hours'));
end $function$;

create or replace function public.chat_ai_save(enabled_ boolean, hand_to_ uuid, notes_ text)
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 if not coalesce(public.is_admin(), false) then raise exception 'Only the owner can change the live chat assistant.' using errcode = '42501'; end if;
 if char_length(coalesce(notes_,'')) > 4000 then raise exception 'Keep the notes under 4,000 characters.'; end if;
 if hand_to_ is not null and not exists (select 1 from public.profiles p where p.id = hand_to_ and p.role in ('admin','staff')) then raise exception 'Choose a staff member.'; end if;
 if coalesce(enabled_, false) and (select hook_hash from public.chat_ai_settings where id = 1) is null then
  raise exception 'The live chat assistant is not connected to the MOZLYT website yet.';
 end if;
 update public.chat_ai_settings set enabled = coalesce(enabled_, false), hand_to = hand_to_, notes = btrim(coalesce(notes_,'')), updated_by = auth.uid(), updated_at = now() where id = 1;
end $function$;

-- A person finished with a handed-over chat: the assistant may answer there again.
create or replace function public.chat_ai_release(customer_ uuid)
 returns void language plpgsql security definer set search_path to '' as $function$
begin
 if not public.chat_ai_can() then raise exception 'You cannot change the live chat assistant.' using errcode = '42501'; end if;
 update public.chat_ai_chats set person = false, handed_at = null, handed_to = null, reason = null where customer = customer_;
 if not found then raise exception 'That chat was not found.'; end if;
end $function$;

revoke all on function public.chat_ai_hook_ok(text), public.chat_ai_begin(uuid,bigint), public.chat_ai_done(uuid,text,text,text,boolean,text,text),
  public.chat_ai_can(), public.chat_ai_context(), public.chat_ai_save(boolean,uuid,text), public.chat_ai_release(uuid) from public, anon, authenticated;
grant execute on function public.chat_ai_hook_ok(text), public.chat_ai_begin(uuid,bigint), public.chat_ai_done(uuid,text,text,text,boolean,text,text) to service_role;
grant execute on function public.chat_ai_context(), public.chat_ai_save(boolean,uuid,text), public.chat_ai_release(uuid) to authenticated;
