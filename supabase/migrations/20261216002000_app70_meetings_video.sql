-- App 70 — Meetings & Video: meeting records, attendees, minutes, decisions and follow-up actions.
begin;

insert into public.org_permissions(key,description) values
 ('meetings.view','View meeting records and outcomes'),
 ('meetings.manage','Create and manage meetings, attendees, minutes and follow-up actions')
on conflict(key) do update set description=excluded.description;

create table public.hq_meetings (
 id bigint generated always as identity primary key,
 title text not null check(char_length(trim(title)) between 2 and 180),
 purpose text not null default '' check(char_length(purpose)<=1000),
 starts_at timestamptz not null,
 ends_at timestamptz not null,
 location text not null default '' check(char_length(location)<=240),
 meeting_url text not null default '' check(char_length(meeting_url)<=1000 and (meeting_url='' or meeting_url ~ '^https://')),
 status text not null default 'scheduled' check(status in ('scheduled','completed','cancelled')),
 agenda text not null default '' check(char_length(agenda)<=10000),
 minutes text not null default '' check(char_length(minutes)<=20000),
 decisions text not null default '' check(char_length(decisions)<=10000),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(ends_at>starts_at)
);
create index hq_meetings_schedule_idx on public.hq_meetings(starts_at desc,status);

create table public.hq_meeting_attendees (
 id bigint generated always as identity primary key,
 meeting_id bigint not null references public.hq_meetings(id) on delete cascade,
 attendee_name text not null check(char_length(trim(attendee_name)) between 2 and 160),
 attendee_email text not null default '' check(char_length(attendee_email)<=254),
 staff_user_id uuid references public.profiles(id) on delete set null,
 attendance text not null default 'invited' check(attendance in ('invited','accepted','declined','attended','absent')),
 created_at timestamptz not null default now()
);
create index hq_meeting_attendees_meeting_idx on public.hq_meeting_attendees(meeting_id,id);

create table public.hq_meeting_actions (
 id bigint generated always as identity primary key,
 meeting_id bigint not null references public.hq_meetings(id) on delete restrict,
 title text not null check(char_length(trim(title)) between 2 and 500),
 owner_id uuid references public.profiles(id) on delete set null,
 due_on date,
 status text not null default 'open' check(status in ('open','in_progress','done','cancelled')),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index hq_meeting_actions_meeting_idx on public.hq_meeting_actions(meeting_id,status,due_on);

create table public.hq_meeting_events (
 id bigint generated always as identity primary key,
 meeting_id bigint references public.hq_meetings(id) on delete set null,
 event_type text not null check(char_length(event_type) between 2 and 80),
 detail jsonb not null default '{}'::jsonb check(jsonb_typeof(detail)='object'),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_meeting_events_created_idx on public.hq_meeting_events(created_at desc);
alter table public.hq_meetings enable row level security;
alter table public.hq_meeting_attendees enable row level security;
alter table public.hq_meeting_actions enable row level security;
alter table public.hq_meeting_events enable row level security;
revoke all on public.hq_meetings,public.hq_meeting_attendees,public.hq_meeting_actions,public.hq_meeting_events from public,anon,authenticated;
revoke all on sequence public.hq_meetings_id_seq,public.hq_meeting_attendees_id_seq,public.hq_meeting_actions_id_seq,public.hq_meeting_events_id_seq from public,anon,authenticated;

create or replace function public.hq_meeting_events_immutable() returns trigger
language plpgsql set search_path='' as $$
begin raise exception 'Meeting history is append-only.'; end $$;
create trigger hq_meeting_events_immutable before update or delete on public.hq_meeting_events
for each row execute function public.hq_meeting_events_immutable();

create or replace function public.mv_context() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('meetings.manage');
        can_view boolean:=public.is_admin() or public.has_permission('meetings.view');
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) then
  raise exception 'Active staff access is required.' using errcode='42501';
 end if;
 if not(can_manage or can_view) then
  raise exception 'You cannot access Meetings & Video.' using errcode='42501';
 end if;
 return jsonb_build_object(
  'can_manage',can_manage,
  'meetings',(select coalesce(jsonb_agg(jsonb_build_object(
    'id',m.id,'title',m.title,'purpose',m.purpose,'starts_at',m.starts_at,'ends_at',m.ends_at,
    'location',m.location,'meeting_url',m.meeting_url,'status',m.status,'agenda',m.agenda,
    'minutes',m.minutes,'decisions',m.decisions,'created_at',m.created_at,
    'attendees',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'name',a.attendee_name,'email',a.attendee_email,'attendance',a.attendance) order by a.id),'[]'::jsonb) from public.hq_meeting_attendees a where a.meeting_id=m.id),
    'actions',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'due_on',x.due_on,'status',x.status,'owner_id',x.owner_id) order by x.due_on nulls last,x.id),'[]'::jsonb) from public.hq_meeting_actions x where x.meeting_id=m.id)
   ) order by m.starts_at desc),'[]'::jsonb) from public.hq_meetings m),
  'events',(select coalesce(jsonb_agg(jsonb_build_object('meeting_id',e.meeting_id,'event_type',e.event_type,'detail',e.detail,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_meeting_events order by created_at desc limit 250)e)
 );
end $$;

create or replace function public.mv_meeting_create(title_ text,purpose_ text,starts_at_ timestamptz,ends_at_ timestamptz,
 location_ text,meeting_url_ text,agenda_ text) returns bigint
language plpgsql security definer set search_path='' as $$
declare new_id bigint;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('meetings.manage')) then
  raise exception 'Meeting management permission is required.' using errcode='42501';
 end if;
 if char_length(trim(coalesce(title_,''))) not between 2 and 180 or starts_at_ is null or ends_at_ is null or ends_at_<=starts_at_ then
  raise exception 'Enter a title and a valid meeting start/end.' using errcode='22023';
 end if;
 if char_length(coalesce(purpose_,''))>1000 or char_length(coalesce(location_,''))>240 or char_length(coalesce(agenda_,''))>10000 then
  raise exception 'One or more meeting fields are too long.' using errcode='22023';
 end if;
 if coalesce(meeting_url_,'')<>'' and (char_length(meeting_url_)>1000 or meeting_url_ !~ '^https://') then
  raise exception 'Meeting link must be a valid HTTPS URL.' using errcode='22023';
 end if;
 insert into public.hq_meetings(title,purpose,starts_at,ends_at,location,meeting_url,agenda)
 values(trim(title_),coalesce(purpose_,''),starts_at_,ends_at_,coalesce(location_,''),coalesce(meeting_url_,''),coalesce(agenda_,'')) returning id into new_id;
 insert into public.hq_meeting_events(meeting_id,event_type,detail) values(new_id,'meeting_created',jsonb_build_object('title',trim(title_)));
 return new_id;
end $$;

create or replace function public.mv_meeting_update(meeting_id_ bigint,status_ text,minutes_ text,decisions_ text) returns void
language plpgsql security definer set search_path='' as $$
declare old_status text;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('meetings.manage')) then
  raise exception 'Meeting management permission is required.' using errcode='42501';
 end if;
 if status_ not in ('scheduled','completed','cancelled') or char_length(coalesce(minutes_,''))>20000 or char_length(coalesce(decisions_,''))>10000 then
  raise exception 'Invalid meeting update.' using errcode='22023';
 end if;
 select status into old_status from public.hq_meetings where id=meeting_id_ for update;
 if not found then raise exception 'Meeting not found.' using errcode='P0002'; end if;
 update public.hq_meetings set status=status_,minutes=coalesce(minutes_,''),decisions=coalesce(decisions_,''),updated_at=now() where id=meeting_id_;
 insert into public.hq_meeting_events(meeting_id,event_type,detail)
 values(meeting_id_,'meeting_updated',jsonb_build_object('from_status',old_status,'to_status',status_));
end $$;

create or replace function public.mv_attendee_add(meeting_id_ bigint,name_ text,email_ text) returns bigint
language plpgsql security definer set search_path='' as $$
declare new_id bigint;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('meetings.manage')) then
  raise exception 'Meeting management permission is required.' using errcode='42501';
 end if;
 if char_length(trim(coalesce(name_,''))) not between 2 and 160 or char_length(coalesce(email_,''))>254 then
  raise exception 'Enter a valid attendee name and email.' using errcode='22023';
 end if;
 if not exists(select 1 from public.hq_meetings where id=meeting_id_) then raise exception 'Meeting not found.' using errcode='P0002'; end if;
 insert into public.hq_meeting_attendees(meeting_id,attendee_name,attendee_email) values(meeting_id_,trim(name_),coalesce(email_,'')) returning id into new_id;
 insert into public.hq_meeting_events(meeting_id,event_type,detail) values(meeting_id_,'attendee_added',jsonb_build_object('name',trim(name_)));
 return new_id;
end $$;

create or replace function public.mv_action_create(meeting_id_ bigint,title_ text,owner_id_ uuid,due_on_ date) returns bigint
language plpgsql security definer set search_path='' as $$
declare new_id bigint;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('meetings.manage')) then
  raise exception 'Meeting management permission is required.' using errcode='42501';
 end if;
 if char_length(trim(coalesce(title_,''))) not between 2 and 500 then raise exception 'Enter a valid action title.' using errcode='22023'; end if;
 if not exists(select 1 from public.hq_meetings where id=meeting_id_) then raise exception 'Meeting not found.' using errcode='P0002'; end if;
 if owner_id_ is not null and not exists(select 1 from public.profiles p where p.id=owner_id_) then raise exception 'Action owner not found.' using errcode='22023'; end if;
 insert into public.hq_meeting_actions(meeting_id,title,owner_id,due_on) values(meeting_id_,trim(title_),owner_id_,due_on_) returning id into new_id;
 insert into public.hq_meeting_events(meeting_id,event_type,detail) values(meeting_id_,'action_created',jsonb_build_object('action_id',new_id,'title',trim(title_)));
 return new_id;
end $$;

create or replace function public.mv_action_update(action_id_ bigint,status_ text) returns void
language plpgsql security definer set search_path='' as $$
declare mid bigint;
begin
 if auth.uid() is null or not public.ap_active_staff(auth.uid()) or not(public.is_admin() or public.has_permission('meetings.manage')) then
  raise exception 'Meeting management permission is required.' using errcode='42501';
 end if;
 if status_ not in ('open','in_progress','done','cancelled') then raise exception 'Invalid action status.' using errcode='22023'; end if;
 update public.hq_meeting_actions set status=status_,updated_at=now() where id=action_id_ returning meeting_id into mid;
 if mid is null then raise exception 'Meeting action not found.' using errcode='P0002'; end if;
 insert into public.hq_meeting_events(meeting_id,event_type,detail) values(mid,'action_status_changed',jsonb_build_object('action_id',action_id_,'status',status_));
end $$;

revoke all on function public.mv_context() from public,anon;
revoke all on function public.mv_meeting_create(text,text,timestamptz,timestamptz,text,text,text) from public,anon;
revoke all on function public.mv_meeting_update(bigint,text,text,text) from public,anon;
revoke all on function public.mv_attendee_add(bigint,text,text) from public,anon;
revoke all on function public.mv_action_create(bigint,text,uuid,date) from public,anon;
revoke all on function public.mv_action_update(bigint,text) from public,anon;
grant execute on function public.mv_context() to authenticated;
grant execute on function public.mv_meeting_create(text,text,timestamptz,timestamptz,text,text,text) to authenticated;
grant execute on function public.mv_meeting_update(bigint,text,text,text) to authenticated;
grant execute on function public.mv_attendee_add(bigint,text,text) to authenticated;
grant execute on function public.mv_action_create(bigint,text,uuid,date) to authenticated;
grant execute on function public.mv_action_update(bigint,text) to authenticated;
commit;
