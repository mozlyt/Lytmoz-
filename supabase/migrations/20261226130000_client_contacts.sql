-- Who a client can message (26 Dec 2026, owner's choice).
-- A client reaches three places only: the shared Lytmoz support desk (public.messages), their account manager,
-- and the people on the team of each of their gigs. Other clients, HR, finance and the owner are hidden from clients.
-- The owner can still open any client chat from HQ, and the client can answer it.
-- The email bridge: when the team writes to a client, HQ can email them a copy with a "Reply in your portal" link,
-- and a reply to that email comes back into the same conversation through the hq-mail worker and mail-in.

-- 1. Account manager per client, and the team on each gig ------------------------------------------------------
create table if not exists public.client_account_managers (
  client_id uuid primary key references public.profiles(id) on delete cascade,
  manager_id uuid not null references public.profiles(id) on delete cascade,
  set_by uuid references public.profiles(id) on delete set null,
  set_at timestamptz not null default now()
);
create table if not exists public.gig_team (
  subscription_id bigint not null references public.subscriptions(id) on delete cascade,
  staff_id uuid not null references public.profiles(id) on delete cascade,
  added_by uuid references public.profiles(id) on delete set null,
  added_at timestamptz not null default now(),
  primary key (subscription_id, staff_id)
);
create index if not exists gig_team_staff on public.gig_team(staff_id);
alter table public.client_account_managers enable row level security;
alter table public.gig_team enable row level security;
-- Read: the owner, the client concerned, and the staff member named. Writes go only through the functions below.
drop policy if exists "read account managers" on public.client_account_managers;
create policy "read account managers" on public.client_account_managers for select
  using (client_id = (select auth.uid()) or manager_id = (select auth.uid()) or (select public.is_admin()));
drop policy if exists "read gig team" on public.gig_team;
create policy "read gig team" on public.gig_team for select
  using (staff_id = (select auth.uid()) or (select public.is_admin())
         or exists (select 1 from public.subscriptions s where s.id = gig_team.subscription_id and s.client_id = (select auth.uid())));

-- Can this person be on a client's contact list? Active staff, or the owner.
create or replace function public.contact_eligible(pid uuid) returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.profiles p where p.id = pid and p.role = 'admin')
      or exists (select 1 from public.staff s where s.profile_id = pid and s.status = 'active');
$$;

-- The client's contacts: their account manager, and the team on each gig that is running or paused.
create or replace function public.client_contacts(c uuid)
returns table (person uuid, kind text, gig text)
language sql stable security definer set search_path to '' as $$
  select m.manager_id, 'manager'::text, null::text from public.client_account_managers m
   where m.client_id = c and public.contact_eligible(m.manager_id)
  union all
  select t.staff_id, 'gig'::text, s.plan from public.gig_team t join public.subscriptions s on s.id = t.subscription_id
   where s.client_id = c and s.status in ('active', 'paused') and public.contact_eligible(t.staff_id);
$$;

-- Only the functions here read a client's contacts; nobody calls it directly.
revoke all on function public.client_contacts(uuid) from public, anon, authenticated;

create or replace function public.is_client(pid uuid) returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.profiles p where p.id = pid and p.role = 'client') and not public.is_staff_member(pid);
$$;

-- 2. Who may chat with whom ---------------------------------------------------------------------------------------
-- Before: any client could chat with the owner and with other visible clients.
-- Now: client and owner (the owner can always step in), client and their own contacts, staff with staff as before.
create or replace function public.chat_allowed(x uuid, y uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select not public.chat_blocked(x, y) and (
    ((select role from public.profiles where id = x) = 'admin' or (select role from public.profiles where id = y) = 'admin')
    or (public.is_client(x) and y in (select person from public.client_contacts(x)))
    or (public.is_client(y) and x in (select person from public.client_contacts(y)))
    or (public.is_staff_member(x) and public.is_staff_member(y) and coalesce(public.org_setting('staff_dm')::boolean, true)
        and not exists (select 1 from public.dm_mutes m where m.profile_id in (x, y))));
$$;

-- A client cannot start a new chat with the owner: they write to the support desk. The owner can start one.
create or replace function public.chat_open(other uuid)
returns bigint language plpgsql security definer set search_path to '' as $$
declare me uuid := (select auth.uid()); lo uuid; hi uuid; tid bigint;
begin
  if me is null then raise exception 'Please sign in.'; end if;
  if other = me then raise exception 'You cannot message yourself.'; end if;
  lo := least(me, other); hi := greatest(me, other);
  select id into tid from public.chat_threads where a = lo and b = hi;
  if tid is not null then return tid; end if;
  if not exists (select 1 from public.profiles where id = other) then raise exception 'That person was not found.'; end if;
  if public.is_client(me) and (select role from public.profiles where id = other) = 'admin' then
    raise exception 'Write to Lytmoz support in Messages, and the right person will answer.';
  end if;
  if not public.chat_allowed(me, other) then
    if public.is_staff_member(me) then raise exception 'You cannot message this person right now.'; end if;
    raise exception 'You can chat with your account manager and the team on your gigs. For anything else, write to Lytmoz support.';
  end if;
  insert into public.chat_threads (a, b) values (lo, hi) returning id into tid;
  return tid;
end $$;

-- People shown under "New chat".
-- Client: their account manager and gig team only. Staff: other staff, the owner, and the clients they look after.
-- Owner: every client and every staff member, as before.
create or replace function public.chat_people()
returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := (select auth.uid()); admin boolean := public.is_admin(); staff boolean := public.is_staff_member((select auth.uid()));
begin
  if me is null then raise exception 'Please sign in.'; end if;
  if public.is_client(me) then
    return (select coalesce(json_agg(x order by x.manager desc, x.name), '[]'::json) from (
      select p.id, p.name,
        case when bool_or(c.kind = 'manager') then 'Your account manager' else 'Your gig team · ' || string_agg(distinct c.gig, ', ') end as business,
        bool_or(c.kind = 'manager') as manager, false as lytmoz, true as staff,
        (p.last_seen > now() - interval '2 minutes') as online, true as visible
      from public.client_contacts(me) c join public.profiles p on p.id = c.person
      where not public.chat_blocked(me, p.id)
      group by p.id, p.name, p.last_seen) x);
  end if;
  return (select coalesce(json_agg(x order by x.online desc, x.lytmoz desc, x.name), '[]'::json) from (
    select p.id,
      case when p.role = 'admin' and not (admin or staff) then 'Lytmoz' else p.name end as name,
      case when p.role = 'admin' then 'Owner'
           when public.is_staff_member(p.id) then coalesce((select string_agg(pp.title, ', ') from public.positions pp where pp.id in (select public.my_position_ids(p.id))), (select s.title from public.staff s where s.profile_id = p.id), 'Lytmoz staff')
           else coalesce((select o.name from public.organization_members m join public.organizations o on o.id = m.organization_id where m.profile_id = p.id limit 1), p.company, 'Client') end as business,
      (p.role = 'admin') as lytmoz,
      public.is_staff_member(p.id) as staff,
      ((p.role = 'admin' or public.is_staff_member(p.id) or public.is_client(p.id)) and p.last_seen > now() - interval '2 minutes') as online,
      p.chat_visible as visible
    from public.profiles p
    where p.id <> me and public.chat_allowed(me, p.id)
      and ((admin and (public.is_client(p.id) or public.is_staff_member(p.id)))
        or (staff and (p.role = 'admin' or public.is_staff_member(p.id) or (public.is_client(p.id) and me in (select person from public.client_contacts(p.id))))))
  ) x);
end $$;

-- The client's own contacts, for My gigs and Messages in the portal.
create or replace function public.my_contacts()
returns json language sql stable security definer set search_path to '' as $$
  select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name, 'kind', c.kind, 'gig', c.gig,
      'title', coalesce((select string_agg(pp.title, ', ') from public.positions pp where pp.id in (select public.my_position_ids(p.id))), (select s.title from public.staff s where s.profile_id = p.id)),
      'online', p.last_seen > now() - interval '2 minutes') order by c.kind desc, p.name), '[]'::json)
  from public.client_contacts((select auth.uid())) c join public.profiles p on p.id = c.person;
$$;

-- 3. HQ: set the account manager and gig teams (owner only) -------------------------------------------------------
create or replace function public.set_account_manager(client_ uuid, manager_ uuid)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner sets account managers.' using errcode = '42501'; end if;
  if not public.is_client(client_) then raise exception 'That person is not a client.'; end if;
  if manager_ is null then delete from public.client_account_managers where client_id = client_; return; end if;
  if not public.contact_eligible(manager_) then raise exception 'Choose an active staff member.'; end if;
  insert into public.client_account_managers (client_id, manager_id, set_by) values (client_, manager_, (select auth.uid()))
  on conflict (client_id) do update set manager_id = excluded.manager_id, set_by = excluded.set_by, set_at = now();
end $$;

create or replace function public.set_gig_team(sub_ bigint, staff_ uuid[])
returns void language plpgsql security definer set search_path to '' as $$
declare s uuid;
begin
  if not public.is_admin() then raise exception 'Only the owner sets gig teams.' using errcode = '42501'; end if;
  if not exists (select 1 from public.subscriptions where id = sub_) then raise exception 'That gig was not found.'; end if;
  if cardinality(coalesce(staff_, '{}')) > 12 then raise exception 'Keep a gig team to 12 people or fewer.'; end if;
  foreach s in array coalesce(staff_, '{}') loop
    if not public.contact_eligible(s) then raise exception 'Choose active staff members only.'; end if;
  end loop;
  delete from public.gig_team where subscription_id = sub_ and staff_id <> all (coalesce(staff_, '{}'));
  insert into public.gig_team (subscription_id, staff_id, added_by)
    select sub_, x, (select auth.uid()) from unnest(coalesce(staff_, '{}')) x on conflict do nothing;
end $$;

-- Everything HQ needs for the "Who clients can message" card.
create or replace function public.client_contacts_admin()
returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner manages this.' using errcode = '42501'; end if;
  return json_build_object(
    'clients', (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name, 'email', p.email,
        'manager', (select m.manager_id from public.client_account_managers m where m.client_id = p.id)) order by p.name), '[]'::json)
      from public.profiles p where public.is_client(p.id)),
    'staff', (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name,
        'title', case when p.role = 'admin' then 'Owner' else coalesce((select s.title from public.staff s where s.profile_id = p.id), 'Staff') end) order by p.name), '[]'::json)
      from public.profiles p where public.contact_eligible(p.id)),
    'teams', (select coalesce(json_agg(json_build_object('sub', t.subscription_id, 'staff', t.staff_id)), '[]'::json) from public.gig_team t));
end $$;

-- 4. Email bridge ------------------------------------------------------------------------------------------------
alter table public.messages add column if not exists via_email boolean not null default false;
alter table public.chat_messages add column if not exists via_email boolean not null default false;

-- One secret reply address per conversation: reply+<token>@lytmoz.com. kind 'desk' = support desk, 'chat' = a chat.
create table if not exists public.client_mail_tokens (
  token text primary key default encode(extensions.gen_random_bytes(12), 'hex'),
  client_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('desk', 'chat')),
  thread_id bigint references public.chat_threads(id) on delete cascade,
  created_at timestamptz not null default now(),
  check ((kind = 'desk') = (thread_id is null))
);
create unique index if not exists client_mail_tokens_one on public.client_mail_tokens (client_id, kind, coalesce(thread_id, 0));
-- What was last emailed per conversation, so a client gets at most one email every 10 minutes per conversation.
create table if not exists public.client_mail_log (
  id bigint generated always as identity primary key,
  client_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null, thread_id bigint, last_message_id bigint not null,
  hq_mail_id bigint, sent_at timestamptz not null default now()
);
create index if not exists client_mail_log_conv on public.client_mail_log (client_id, kind, coalesce(thread_id, 0), sent_at desc);
alter table public.client_mail_tokens enable row level security;  -- no policies: only the functions below read them
alter table public.client_mail_log enable row level security;

create or replace function public.client_mail_token(c uuid, k text, t bigint) returns text
language plpgsql security definer set search_path to '' as $$
declare tok text;
begin
  select token into tok from public.client_mail_tokens where client_id = c and kind = k and coalesce(thread_id, 0) = coalesce(t, 0);
  if tok is null then insert into public.client_mail_tokens (client_id, kind, thread_id) values (c, k, t) returning token into tok; end if;
  return tok;
end $$;
revoke all on function public.client_mail_token(uuid, text, bigint) from public, anon, authenticated;

-- Called by the mail function right after a team member writes to a client. Returns null when no email is due:
-- the client is in the portal now, has no email, has been emailed about this conversation in the last 10 minutes,
-- or there is nothing new. Otherwise it records the email in HQ's sent mail and returns what to send.
create or replace function public.client_notify_prepare(kind_ text, client_ uuid, thread_ bigint)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare me uuid := (select auth.uid()); c public.profiles; last_id bigint; prev bigint; body text; tok text; rid bigint;
  site text := 'https://lytmoz.com/portal.html#chat'; dom text := public.mail_domain(); f text; box text; who text;
begin
  if me is null or not public.is_staff() then raise exception 'Only the Lytmoz team sends these.' using errcode = '42501'; end if;
  if kind_ = 'chat' then
    select case when t.a = me then t.b else t.a end into client_ from public.chat_threads t where t.id = thread_ and me in (t.a, t.b);
    if client_ is null then raise exception 'That chat was not found.'; end if;
  elsif kind_ = 'desk' then
    thread_ := null;
    if not (public.is_admin() or public.has_permission('support.reply')) then raise exception 'You cannot reply in support.' using errcode = '42501'; end if;
  else raise exception 'Unknown conversation.'; end if;
  select * into c from public.profiles where id = client_;
  if not found or not public.is_client(c.id) or coalesce(c.email, '') !~* '^[^@[:space:]<>,;]+@[^@[:space:]<>,;]+\.[a-z]{2,}$' then return null; end if;
  if c.last_seen > now() - interval '2 minutes' then return null; end if;
  if exists (select 1 from public.client_mail_log l where l.client_id = c.id and l.kind = kind_ and coalesce(l.thread_id, 0) = coalesce(thread_, 0)
             and l.sent_at > now() - interval '10 minutes') then return null; end if;
  select coalesce(max(l.last_message_id), 0) into prev from public.client_mail_log l
   where l.client_id = c.id and l.kind = kind_ and coalesce(l.thread_id, 0) = coalesce(thread_, 0);
  if kind_ = 'chat' then
    select max(m.id), string_agg(m.text, E'\n\n' order by m.id) into last_id, body from (
      select id, text from public.chat_messages where thread_id = thread_ and sender <> c.id and id > prev and read_at is null order by id desc limit 5) m;
    select name into who from public.profiles where id = me;
  else
    select max(m.id), string_agg(m.text, E'\n\n' order by m.id) into last_id, body from (
      select id, text from public.messages where client_id = c.id and from_admin and id > prev order by id desc limit 5) m;
    who := 'Lytmoz support';
  end if;
  if last_id is null then return null; end if;
  if public.mail_quota_used(interval '24 hours') >= 100 or public.mail_quota_used(interval '30 days') >= 3000 then return null; end if;
  tok := public.client_mail_token(c.id, kind_, thread_);
  select al.display_name || ' <' || al.local_part || '@' || dom || '>' into f from public.hq_mail_aliases al where al.is_default;
  if f is null then f := public.mail_from(); end if;
  box := public.mail_addr(f);
  body := 'Hi ' || coalesce(nullif(split_part(btrim(c.name), ' ', 1), ''), 'there') || ',' || E'\n\n' ||
          coalesce(who, 'Lytmoz') || ' wrote to you in your Lytmoz portal:' || E'\n\n' || body || E'\n\n' ||
          'Reply in your portal: ' || site || E'\n' || 'Or simply reply to this email, and your answer goes into the same conversation.' || E'\n\n' || 'Lytmoz';
  insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, status, sent_by, client_id)
    values ('out', box, box, nullif(btrim(substring(f from '^(.*)<')), ''), array[lower(c.email)], '{}', 'New message from ' || coalesce(who, 'Lytmoz'), body, 'sending', me, c.id)
    returning id into rid;
  insert into public.client_mail_log (client_id, kind, thread_id, last_message_id, hq_mail_id) values (c.id, kind_, thread_, last_id, rid);
  return jsonb_build_object('id', rid, 'from', f, 'to', jsonb_build_array(lower(c.email)), 'cc', '[]'::jsonb,
    'subject', 'New message from ' || coalesce(who, 'Lytmoz'), 'text', body, 'reply_to', 'reply+' || tok || '@' || dom);
end $$;
revoke all on function public.client_notify_prepare(text, uuid, bigint) from public, anon;
grant execute on function public.client_notify_prepare(text, uuid, bigint) to authenticated;

-- Called by mail-in (service role) for every received email, after it is stored in HQ's inbox.
-- 1. reply+<token>@ from the client's own saved address: goes into that same conversation.
-- 2. Any other company address, from exactly one client's saved address: goes into that client's support desk.
-- Anything else is left in the inbox only. A reply from any other address is never posted as the client.
create or replace function public.client_mail_bridge(to_ text, from_ text, text_ text)
returns jsonb language plpgsql security definer set search_path to '' as $$
declare dom text := public.mail_domain(); tk public.client_mail_tokens; cid uuid; n int; t text := btrim(coalesce(text_, ''));
  fr text := lower(btrim(coalesce(from_, ''))); rcpt text := lower(btrim(coalesce(to_, '')));
begin
  if t = '' or fr = '' then return jsonb_build_object('routed', null); end if;
  t := left(t, 4000);
  if rcpt ~ ('^reply\+[0-9a-f]{24}@' || replace(dom, '.', '\.') || '$') then
    select * into tk from public.client_mail_tokens where token = substring(rcpt from '^reply\+([0-9a-f]{24})@');
    if not found then return jsonb_build_object('routed', null, 'why', 'unknown reply address'); end if;
    if not exists (select 1 from public.profiles p where p.id = tk.client_id and lower(p.email) = fr) then
      return jsonb_build_object('routed', null, 'why', 'sender is not the client');
    end if;
    if tk.kind = 'chat' then
      if not exists (select 1 from public.chat_threads x where x.id = tk.thread_id and public.chat_allowed(x.a, x.b)) then
        return jsonb_build_object('routed', null, 'why', 'chat is closed');
      end if;
      insert into public.chat_messages (thread_id, sender, text, via_email) values (tk.thread_id, tk.client_id, t, true);
      return jsonb_build_object('routed', 'chat', 'thread', tk.thread_id);
    end if;
    insert into public.messages (client_id, text, from_admin, read_by_admin, via_email) values (tk.client_id, t, false, false, true);
    return jsonb_build_object('routed', 'desk');
  end if;
  if split_part(rcpt, '@', 2) <> dom then return jsonb_build_object('routed', null); end if;
  select count(*), min(p.id::text)::uuid into n, cid from public.profiles p where lower(p.email) = fr and public.is_client(p.id);
  if n <> 1 then return jsonb_build_object('routed', null); end if;
  insert into public.messages (client_id, text, from_admin, read_by_admin, via_email) values (cid, t, false, false, true);
  return jsonb_build_object('routed', 'desk');
end $$;
revoke all on function public.client_mail_bridge(text, text, text) from public, anon, authenticated;
grant execute on function public.client_mail_bridge(text, text, text) to service_role;
