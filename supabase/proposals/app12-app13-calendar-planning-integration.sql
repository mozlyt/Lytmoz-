-- Proposed App 12 / 13 / 46 integration. Not applied to production.
begin;
alter table public.hq_calendar_events add column if not exists source_appointment_id bigint references public.appointments(id) on delete cascade;
create unique index if not exists hq_calendar_events_appointment_uq on public.hq_calendar_events(source_appointment_id) where source_appointment_id is not null;

drop policy if exists hq_calendar_events_insert on public.hq_calendar_events;
create policy hq_calendar_events_insert on public.hq_calendar_events for insert to authenticated
with check ((select public.is_staff()) and created_by=(select auth.uid()) and source_appointment_id is null);

drop policy if exists hq_calendar_events_update on public.hq_calendar_events;
create policy hq_calendar_events_update on public.hq_calendar_events for update to authenticated
using ((select public.is_staff()) and created_by=(select auth.uid()) and source_appointment_id is null)
with check ((select public.is_staff()) and created_by=(select auth.uid()) and source_appointment_id is null);
drop policy if exists hq_calendar_events_delete on public.hq_calendar_events;
create policy hq_calendar_events_delete on public.hq_calendar_events for delete to authenticated
using ((select public.is_staff()) and created_by=(select auth.uid()) and source_appointment_id is null);

create table if not exists public.plan_commitments(
 id bigint generated always as identity primary key,
 appointment_id bigint not null references public.appointments(id) on delete cascade,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 day date not null, minutes integer not null check(minutes between 1 and 480),
 title text not null check(char_length(title) between 2 and 160),
 starts_at timestamptz not null, ends_at timestamptz not null check(ends_at>starts_at),
 created_at timestamptz not null default now(),
 unique(appointment_id,profile_id)
);
create index if not exists plan_commitments_person_day_idx on public.plan_commitments(profile_id,day);
alter table public.plan_commitments enable row level security;
revoke all on public.plan_commitments from public,anon,authenticated;
grant select on public.plan_commitments to authenticated;
drop policy if exists plan_commitments_read on public.plan_commitments;
create policy plan_commitments_read on public.plan_commitments for select to authenticated using(public.pl_can_see(profile_id));

create or replace function public.sync_appointment_projections(aid bigint)
returns void language plpgsql security definer set search_path to '' as $$
declare a public.appointments; mins integer; d date;
begin
 select * into a from public.appointments where id=aid;
 if not found or a.status not in ('scheduled','confirmed') then
  delete from public.hq_calendar_events where source_appointment_id=aid;
  delete from public.plan_commitments where appointment_id=aid;
  return;
 end if;
 insert into public.hq_calendar_events(created_by,title,description,starts_at,ends_at,event_type,visibility,location,source_appointment_id,updated_at)
 values(a.organizer,a.title,nullif(a.agenda,''),a.starts_at,a.ends_at,'meeting','organisation',a.location,aid,now())
 on conflict(source_appointment_id) where source_appointment_id is not null
 do update set created_by=excluded.created_by,title=excluded.title,description=excluded.description,
 starts_at=excluded.starts_at,ends_at=excluded.ends_at,event_type='meeting',visibility='organisation',
 location=excluded.location,updated_at=now();
 delete from public.plan_commitments where appointment_id=aid;
 mins:=greatest(1,ceil(extract(epoch from(a.ends_at-a.starts_at))/60)::integer);
 d:=(a.starts_at at time zone 'Africa/Accra')::date;
 insert into public.plan_commitments(appointment_id,profile_id,day,minutes,title,starts_at,ends_at)
 select aid,x.profile_id,d,mins,a.title,a.starts_at,a.ends_at from
 (select a.organizer profile_id union select aa.profile_id from public.appointment_attendees aa where aa.appointment_id=aid)x
 on conflict(appointment_id,profile_id) do update set day=excluded.day,minutes=excluded.minutes,
 title=excluded.title,starts_at=excluded.starts_at,ends_at=excluded.ends_at;
end $$;

create or replace function public.appointment_projection_trigger()
returns trigger language plpgsql security definer set search_path to '' as $$
begin if tg_op='DELETE' then perform public.sync_appointment_projections(old.id); return old; else perform public.sync_appointment_projections(new.id); return new; end if; end; $$;
drop trigger if exists appointments_sync_projections on public.appointments;
create trigger appointments_sync_projections after insert or update of title,agenda,starts_at,ends_at,location,status,organizer
on public.appointments for each row execute function public.appointment_projection_trigger();

create or replace function public.appointment_attendees_sync_projections()
returns trigger language plpgsql security definer set search_path to '' as $$
begin if tg_op='DELETE' then perform public.sync_appointment_projections(old.appointment_id); return old; else perform public.sync_appointment_projections(new.appointment_id); return new; end if; end; $$;
drop trigger if exists appointment_attendees_sync_projections on public.appointment_attendees;
create trigger appointment_attendees_sync_projections after insert or update or delete on public.appointment_attendees
for each row execute function public.appointment_attendees_sync_projections();

-- Wrap the existing board: add fixed reservations to daily totals and expose their details.
alter function public.pl_board(date) rename to pl_board_without_commitments;
create or replace function public.pl_board(week date)
returns json language plpgsql stable security definer set search_path to '' as $$
declare base json; person_row json; people_json json:='[]'; days_json json;
begin
 base:=public.pl_board_without_commitments(week);
 for person_row in select value from json_array_elements(base->'people') loop
  select coalesce(json_agg(json_build_object('day',d.day,'capacity',d.capacity,
   'planned',d.planned+coalesce(r.minutes,0),'task_planned',d.planned,'reserved',coalesce(r.minutes,0)) order by d.day),'[]')
  into days_json
  from json_array_elements(person_row->'days') x(value)
  cross join lateral json_to_record(x.value) as d(day date,capacity integer,planned integer)
  left join lateral(select sum(pc.minutes)::integer minutes from public.plan_commitments pc
   where pc.profile_id=(person_row->>'id')::uuid and pc.day=d.day)r on true;
  person_row:=jsonb_set(person_row::jsonb,'{days}',days_json::jsonb)::json;
  person_row:=jsonb_set(person_row::jsonb,'{commitments}',coalesce((select jsonb_agg(jsonb_build_object(
   'id',pc.id,'appointment_id',pc.appointment_id,'day',pc.day,'minutes',pc.minutes,'title',pc.title,
   'starts_at',pc.starts_at,'ends_at',pc.ends_at) order by pc.starts_at) from public.plan_commitments pc
   where pc.profile_id=(person_row->>'id')::uuid),'[]'::jsonb))::json;
  people_json:=(people_json::jsonb||jsonb_build_array(person_row))::json;
 end loop;
 return json_build_object('week_start',base->'week_start','people',people_json);
end $$;

-- Include appointment reservations when checking Planning's 16-hour hard limit.
create or replace function public.pl_save(pid bigint,person uuid,day_ date,minutes_ integer,kind_ text,task bigint default null,title_ text default null,note_ text default null)
returns json language plpgsql volatile security definer set search_path to '' as $$
declare it public.plan_items; w public.work_items; t text:=nullif(btrim(coalesce(title_,'')),'');
 n text:=nullif(btrim(coalesce(note_,'')),''); total integer; reserved integer; cap integer; nid bigint;
begin
 if pid is not null then
  select * into it from public.plan_items where id=pid for update;
  if not found or not public.pl_can_plan(it.profile_id) then raise exception 'Plan entry not found.' using errcode='42501'; end if;
  if person is distinct from it.profile_id then raise exception 'Remove it and plan it again to move it to someone else.'; end if;
 end if;
 if person is null or not public.pl_can_plan(person) then raise exception 'You cannot plan work for this person.' using errcode='42501'; end if;
 if day_ is null or day_<current_date-30 or day_>current_date+365 then raise exception 'Choose a day within the planning range.'; end if;
 if minutes_ is null or minutes_<15 or minutes_>960 then raise exception 'Plan between 15 minutes and 16 hours.'; end if;
 if kind_ is null or kind_ not in('task','meeting','leave','other') then raise exception 'Choose what kind of time this is.'; end if;
 if n is not null and char_length(n)>500 then raise exception 'Keep the note under 500 characters.'; end if;
 if kind_='task' then
  select * into w from public.work_items where id=task;
  if not found or w.assignee<>person then raise exception 'Choose one of this person''s tasks.'; end if;
  if w.status not in('assigned','in_progress','returned') then raise exception 'This task is not open (it is %).',w.status; end if;
  t:=null;
 else
  if t is null or char_length(t)<2 or char_length(t)>160 then raise exception 'Give it a title (2 to 160 characters).'; end if;
  task:=null;
 end if;
 select coalesce(sum(minutes),0) into total from public.plan_items where profile_id=person and day=day_ and id is distinct from pid;
 select coalesce(sum(minutes),0) into reserved from public.plan_commitments where profile_id=person and day=day_;
 if total+reserved+minutes_>960 then raise exception 'That would plan more than 16 hours on one day.'; end if;
 cap:=public.pl_capacity_on(person,day_);
 if pid is null then
  insert into public.plan_items(profile_id,day,minutes,kind,work_item_id,title,note) values(person,day_,minutes_,kind_,task,t,n) returning id into nid;
 else
  update public.plan_items set day=day_,minutes=minutes_,kind=kind_,work_item_id=task,title=t,note=n,updated_at=now() where id=pid;
  nid:=pid;
 end if;
 return json_build_object('id',nid,'planned',total+reserved+minutes_,'capacity',cap,'over_capacity',total+reserved+minutes_>cap,'reserved',reserved);
end $$;

revoke all on function public.sync_appointment_projections(bigint),public.appointment_projection_trigger(),
 public.appointment_attendees_sync_projections() from public,anon,authenticated;
revoke all on function public.pl_board_without_commitments(date) from public,anon,authenticated;
grant execute on function public.pl_board(date),public.pl_save(bigint,uuid,date,integer,text,bigint,text,text) to authenticated;
commit;
