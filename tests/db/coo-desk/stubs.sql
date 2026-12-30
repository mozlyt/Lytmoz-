-- COO desk (30 Dec 2026): stand-ins on top of the acting-owner, board-room and ceo-desk stubs and migrations. Never point this at Supabase.
insert into public.positions(id, title, level, code) values (7, 'COO – Chief Operating Officer', 2, 'coo');
insert into public.position_routine_steps(position_id,part,days,sort,title,app) values (7,'evening','{5}',7,'Weekly operations note to the owner','ws:chat');
create table public.work_kinds(kind text primary key, app_no smallint);
create table public.business_parts(business text, part text, described_kind text, kind_override text);
create function public.bz_part_kind(business_ text, part_ text) returns public.work_kinds language sql stable security definer set search_path to '' as $$
  select k.* from public.business_parts p join public.work_kinds k on k.kind = coalesce(p.kind_override, p.described_kind) where p.business = business_ and p.part = part_; $$;
create table public.wr_cards(id bigint generated always as identity, business text, part text, title text, open boolean default true, opened_at timestamptz default now(), first_seen timestamptz default now(),
  due_at timestamptz, assigned_to uuid, escalation smallint default 0, account_ref text);
create table public.chat_ai_chats(customer uuid, name text, person boolean, handed_at timestamptz, handed_to uuid);
create table public.hq_mail_convs(id bigint generated always as identity, status text, assigned_to uuid, last_dir text, last_at timestamptz);
create table public.support_tickets(id bigint generated always as identity, subject text, status text, priority text default 'normal', assignee uuid, escalation smallint default 0, opened_at timestamptz default now(), needs_reply_since timestamptz);
alter table public.service_requests add column created_at timestamptz default now();
alter table public.change_requests add column created_at timestamptz default now();
create table public.hq_delivery_jobs(id bigint generated always as identity, status text, handler uuid, scheduled_date date, created_at timestamptz default now());
create table public.hq_repairs_cases(id bigint generated always as identity, status text, handler uuid, created_at timestamptz default now());
create table public.hq_mn_jobs(id bigint generated always as identity, status text, priority text default 'normal', assigned_to uuid, created_at timestamptz default now());
create table public.field_jobs(id bigint generated always as identity, status text, starts_at timestamptz, created_at timestamptz default now());
create table public.hq_notifications(id bigint generated always as identity primary key, recipient_id uuid, title text, body text, category text, priority text, source_app text, link text, created_by uuid, created_at timestamptz default now());
create table public.hq_notification_events(notification_id bigint, recipient_id uuid, event_type text, detail jsonb);
CREATE OR REPLACE FUNCTION public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text DEFAULT NULL::text, priority_ text DEFAULT 'normal'::text)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare nid bigint;
begin
  if recipient_ is null or recipient_ is not distinct from auth.uid() then return; end if;
  if not exists (select 1 from public.profiles p where p.id = recipient_
                 and (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))) then return; end if;
  insert into public.hq_notifications (recipient_id, title, body, category, priority, source_app, link, created_by)
  values (recipient_, left(coalesce(nullif(trim(title_), ''), 'New work'), 160), left(coalesce(nullif(trim(body_), ''), 'Open HQ to see it.'), 4000),
          'operations', case when priority_ in ('normal','high','urgent') then priority_ else 'normal' end, left(coalesce(source_app_, 'HQ'), 80), link_, auth.uid())
  returning id into nid;
  insert into public.hq_notification_events (notification_id, recipient_id, event_type, detail)
  values (nid, recipient_, 'created', jsonb_build_object('source_app', source_app_, 'automatic', true));
end $function$;
revoke all on function public.nc_notify(uuid, text, text, text, text, text) from public, anon, authenticated;
