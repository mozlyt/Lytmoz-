-- Owner's desk (App 01, Owner / Founder), 27 Dec 2026: the owner's daily routine inside HQ.
-- 1. Today's list: the morning steps (Bell and Approvals, Sales, Appointments, Email & Inbox, Partners & Franchises) and
--    the evening steps (alerts since the morning, one thing for tomorrow), each with live counts from the same records the
--    apps use. Nothing here changes an order, booking, mail or approval: the desk only counts and opens the right app.
-- 2. Ticks: the owner ticks each step as it is done. Ticks belong to the day (Africa/Accra), so every morning starts fresh.
-- 3. A note for tomorrow, written in the evening, shows at the top of the next morning.
-- 4. HQ's Ask AI reads owner_desk() for the owner, so "what needs me today?" is answered from the same counts.
-- Owner only (is_admin). Additive: one new table and four new functions.

begin;

create table public.owner_desk_days (
  owner uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  ticks text[] not null default '{}',
  note text not null default '' check (char_length(note) <= 500),
  updated_at timestamptz not null default now(),
  primary key (owner, day)
);
alter table public.owner_desk_days enable row level security;
revoke all on public.owner_desk_days from anon, authenticated;

-- The owner's day, in Accra time.
create or replace function public.owner_desk_today()
 returns date language sql stable set search_path to '' as $$ select (now() at time zone 'Africa/Accra')::date $$;

-- The steps of the routine, in order. A tick may only name one of these.
create or replace function public.owner_desk_steps()
 returns text[] language sql immutable set search_path to '' as $$
 select array['bell','sales','bookings','inbox','franchise','evening_bell','tomorrow']::text[] $$;

-- Everything the desk shows, in one call.
create or replace function public.owner_desk()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); morning timestamptz; r public.owner_desk_days; prev public.owner_desk_days;
  apv json; bell jsonb; work jsonb; mail jsonb; eve jsonb;
begin
  if not public.is_admin() then raise exception 'Only the owner has the Owner''s desk.' using errcode = '42501'; end if;
  morning := d::timestamp at time zone 'Africa/Accra';
  select * into r from public.owner_desk_days where owner = me and day = d;
  select * into prev from public.owner_desk_days where owner = me and day < d and note <> '' order by day desc limit 1;
  apv := public.apv_inbox();

  select jsonb_build_object('unread', count(*) filter (where n.read_at is null),
           'urgent', count(*) filter (where n.read_at is null and n.priority in ('high','urgent')))
    into bell from public.hq_notifications n where n.recipient_id = me and n.archived_at is null;

  -- open work from connected businesses: customer work by app, franchise work together
  with c as (
    select w.id, w.due_at, w.account_ref, (public.bz_part_kind(w.business, w.part)).app_no as app_no
      from public.wr_cards w where w.open)
  select jsonb_build_object(
      'sales', jsonb_build_object('open', count(*) filter (where account_ref is null and app_no = 19),
                                  'overdue', count(*) filter (where account_ref is null and app_no = 19 and due_at < now())),
      'bookings', jsonb_build_object('open', count(*) filter (where account_ref is null and app_no = 13),
                                     'overdue', count(*) filter (where account_ref is null and app_no = 13 and due_at < now())),
      'chats', jsonb_build_object('open', count(*) filter (where account_ref is null and app_no = 15),
                                  'overdue', count(*) filter (where account_ref is null and app_no = 15 and due_at < now())),
      'franchise', jsonb_build_object('open', count(*) filter (where account_ref is not null),
                                      'overdue', count(*) filter (where account_ref is not null and due_at < now())))
    into work from c;

  select jsonb_build_object('open', count(*) filter (where v.status = 'open'),
           'open_nobody', count(*) filter (where v.status = 'open' and v.assigned_to is null),
           'unread', coalesce(sum(v.unread) filter (where v.status = 'open'), 0),
           'handed', (select count(*) from public.chat_ai_chats a where a.person))
    into mail from public.hq_mail_convs v where v.status <> 'done';

  select jsonb_build_object('since_morning', count(*), 'unread', count(*) filter (where n.read_at is null))
    into eve from public.hq_notifications n where n.recipient_id = me and n.archived_at is null and n.created_at >= morning;

  return jsonb_build_object(
    'day', d, 'as_of', now(), 'morning', morning,
    'ticks', to_jsonb(coalesce(r.ticks, '{}'::text[])),
    'note', coalesce(r.note, ''),
    'last_note', case when prev.owner is null then null else jsonb_build_object('day', prev.day, 'note', prev.note) end,
    'approvals', coalesce(json_array_length(apv -> 'items'), 0),
    'bell', bell,
    'sales', work -> 'sales', 'bookings', work -> 'bookings', 'chats', work -> 'chats', 'franchise', work -> 'franchise',
    'mail', mail,
    'evening', eve);
end $$;

-- Tick or untick one step for today.
create or replace function public.owner_desk_tick(step_ text, on_ boolean)
 returns jsonb language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); t text[];
begin
  if not public.is_admin() then raise exception 'Only the owner has the Owner''s desk.' using errcode = '42501'; end if;
  if step_ is null or not (step_ = any (public.owner_desk_steps())) then raise exception 'Unknown step.' using errcode = '22023'; end if;
  insert into public.owner_desk_days as x (owner, day, ticks) values (me, d, case when coalesce(on_, false) then array[step_] else '{}' end)
  on conflict (owner, day) do update
    set ticks = case when coalesce(on_, false) then (select array_agg(distinct s order by s) from unnest(x.ticks || step_) s)
                     else array_remove(x.ticks, step_) end,
        updated_at = now()
  returning ticks into t;
  return to_jsonb(coalesce(t, '{}'::text[]));
end $$;

-- Today's note: one thing for tomorrow. An empty note clears it.
create or replace function public.owner_desk_note(note_ text)
 returns text language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); n text := btrim(coalesce(note_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner has the Owner''s desk.' using errcode = '42501'; end if;
  if char_length(n) > 500 then raise exception 'Keep the note under 500 characters.' using errcode = '22023'; end if;
  insert into public.owner_desk_days as x (owner, day, note) values (me, d, n)
  on conflict (owner, day) do update set note = n, updated_at = now();
  return n;
end $$;

revoke all on function public.owner_desk(), public.owner_desk_tick(text, boolean), public.owner_desk_note(text) from public, anon;
grant execute on function public.owner_desk(), public.owner_desk_tick(text, boolean), public.owner_desk_note(text) to authenticated;
grant execute on function public.owner_desk_today(), public.owner_desk_steps() to authenticated;

commit;
