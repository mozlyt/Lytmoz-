-- App 61 — Events. Internal event and attendee register only; no ticketing or outbound dispatch.
-- Wave 3 rebuild from main (17 Dec 2026): owner admitted via is_staff(), keys registered to App 61, anon revoked.
begin;
insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('events.view','View event records',61,'normal'),
 ('events.manage','Manage events and attendee registrations',61,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

create table public.hq_events (
 id bigint generated always as identity primary key,
 name text not null check(char_length(trim(name)) between 2 and 160),
 description text not null default '' check(char_length(description)<=2000),
 starts_at timestamptz not null,
 ends_at timestamptz not null,
 location text check(location is null or char_length(location)<=300),
 status text not null default 'draft' check(status in ('draft','published','cancelled','completed')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint hq_events_valid_range check(ends_at>starts_at)
);
create index hq_events_start_idx on public.hq_events(starts_at,status);
create table public.hq_event_attendees (
 id bigint generated always as identity primary key,
 event_id bigint not null references public.hq_events(id) on delete restrict,
 full_name text not null check(char_length(trim(full_name)) between 2 and 140),
 email text check(email is null or (char_length(email)<=254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
 phone text check(phone is null or char_length(phone)<=40),
 status text not null default 'registered' check(status in ('registered','attended','cancelled')),
 registered_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index hq_event_attendees_event_idx on public.hq_event_attendees(event_id,status);
create table public.hq_event_events (
 id bigint generated always as identity primary key,
 event_id bigint references public.hq_events(id) on delete set null,
 attendee_id bigint references public.hq_event_attendees(id) on delete set null,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('event_created','event_updated','event_status_changed','attendee_registered','attendee_status_changed')),
 detail jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index hq_event_events_event_idx on public.hq_event_events(event_id,at desc);
create or replace function public.hq_event_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Events history is append-only.'; end $$;
create trigger hq_event_events_no_edit before update or delete on public.hq_event_events for each row execute function public.hq_event_events_no_edit();

alter table public.hq_events enable row level security;
alter table public.hq_event_attendees enable row level security;
alter table public.hq_event_events enable row level security;
revoke all on public.hq_events,public.hq_event_attendees,public.hq_event_events from public,anon,authenticated;
revoke all on sequence public.hq_events_id_seq,public.hq_event_attendees_id_seq,public.hq_event_events_id_seq from public,anon,authenticated;

create or replace function public.events_context()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('events.manage');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if not (can_manage or public.has_permission('events.view')) then raise exception 'You cannot view Events.' using errcode='42501'; end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'name',e.name,'description',e.description,'starts_at',e.starts_at,'ends_at',e.ends_at,'location',e.location,'status',e.status,'attendee_count',(select count(*) from public.hq_event_attendees a where a.event_id=e.id and a.status<>'cancelled')) order by e.starts_at desc),'[]'::jsonb) from public.hq_events e),
  'attendees',case when can_manage then (select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'event_id',a.event_id,'event_name',e.name,'full_name',a.full_name,'email',a.email,'phone',a.phone,'status',a.status) order by a.created_at desc),'[]'::jsonb) from public.hq_event_attendees a join public.hq_events e on e.id=a.event_id) else '[]'::jsonb end,
  'stats',jsonb_build_object('events',(select count(*) from public.hq_events),'published',(select count(*) from public.hq_events where status='published'),'attendees',(select count(*) from public.hq_event_attendees where status<>'cancelled'))
 );
end $$;

create or replace function public.events_event_save(event_id_ bigint,name_ text,description_ text,starts_at_ timestamptz,ends_at_ timestamptz,location_ text,status_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; old_status text;
begin
 if not (public.is_admin() or public.has_permission('events.manage')) or not public.is_staff() then raise exception 'You cannot manage events.' using errcode='42501'; end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 160 or char_length(coalesce(description_,''))>2000 or char_length(coalesce(location_,''))>300 or starts_at_ is null or ends_at_ is null or ends_at_<=starts_at_ or status_ not in ('draft','published','cancelled','completed') then raise exception 'Check the event details and date range.'; end if;
 if event_id_ is null then
  insert into public.hq_events(name,description,starts_at,ends_at,location,status) values(trim(name_),coalesce(description_,''),starts_at_,ends_at_,nullif(trim(location_),''),status_) returning id into out_id;
  insert into public.hq_event_events(event_id,kind,detail) values(out_id,'event_created',jsonb_build_object('status',status_));
 else
  select status into old_status from public.hq_events where id=event_id_ for update;
  if not found then raise exception 'Event not found.'; end if;
  update public.hq_events set name=trim(name_),description=coalesce(description_,''),starts_at=starts_at_,ends_at=ends_at_,location=nullif(trim(location_),''),status=status_,updated_by=auth.uid(),updated_at=now() where id=event_id_ returning id into out_id;
  insert into public.hq_event_events(event_id,kind,detail) values(out_id,case when old_status is distinct from status_ then 'event_status_changed' else 'event_updated' end,jsonb_build_object('from_status',old_status,'to_status',status_));
 end if;
 return out_id;
end $$;

create or replace function public.events_attendee_save(event_id_ bigint,full_name_ text,email_ text,phone_ text)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('events.manage')) or not public.is_staff() then raise exception 'You cannot manage event attendees.' using errcode='42501'; end if;
 if char_length(trim(coalesce(full_name_,''))) not between 2 and 140 or char_length(coalesce(email_,''))>254 or char_length(coalesce(phone_,''))>40 then raise exception 'Check the attendee details.'; end if;
 if nullif(trim(coalesce(email_,'')),'') is not null and email_ !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then raise exception 'Enter a valid email address.'; end if;
 if not exists(select 1 from public.hq_events where id=event_id_ and status<>'cancelled') then raise exception 'Choose an existing event that is not cancelled.'; end if;
 insert into public.hq_event_attendees(event_id,full_name,email,phone) values(event_id_,trim(full_name_),nullif(trim(email_),''),nullif(trim(phone_),'')) returning id into out_id;
 insert into public.hq_event_events(event_id,attendee_id,kind,detail) values(event_id_,out_id,'attendee_registered',jsonb_build_object('full_name',trim(full_name_)));
 return out_id;
end $$;

create or replace function public.events_attendee_status_set(attendee_id_ bigint,status_ text)
returns boolean language plpgsql security definer set search_path='' as $$
declare ev_id bigint; old_status text;
begin
 if not (public.is_admin() or public.has_permission('events.manage')) or not public.is_staff() then raise exception 'You cannot update attendee status.' using errcode='42501'; end if;
 if status_ not in ('registered','attended','cancelled') then raise exception 'Choose a valid attendee status.'; end if;
 select event_id,status into ev_id,old_status from public.hq_event_attendees where id=attendee_id_ for update;
 if not found then raise exception 'Attendee not found.'; end if;
 update public.hq_event_attendees set status=status_,updated_at=now() where id=attendee_id_;
 insert into public.hq_event_events(event_id,attendee_id,kind,detail) values(ev_id,attendee_id_,'attendee_status_changed',jsonb_build_object('from_status',old_status,'to_status',status_));
 return true;
end $$;

revoke all on function public.hq_event_events_no_edit(),public.events_context(),public.events_event_save(bigint,text,text,timestamptz,timestamptz,text,text),public.events_attendee_save(bigint,text,text,text),public.events_attendee_status_set(bigint,text) from public,anon;
grant execute on function public.events_context(),public.events_event_save(bigint,text,text,timestamptz,timestamptz,text,text),public.events_attendee_save(bigint,text,text,text),public.events_attendee_status_set(bigint,text) to authenticated;
revoke all on function public.hq_event_events_no_edit() from public, anon, authenticated;
commit;
