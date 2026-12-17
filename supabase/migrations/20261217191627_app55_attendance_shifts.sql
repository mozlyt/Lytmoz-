-- App 55 — Attendance & Shifts. Additive, non-production release candidate.
-- Staff identities remain owned by Organization. All attendance reads/writes use checked RPCs.
begin;

insert into public.org_permissions(key,description,app_no) values
 ('attendance.view','View team attendance and shift schedules', 55),
 ('attendance.manage','Create shifts, assign schedules and review attendance', 55)
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no;

create table public.attendance_shifts (
 id bigint generated always as identity primary key,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check (char_length(trim(title)) between 2 and 100),
 weekday smallint not null check (weekday between 0 and 6),
 starts_at time not null,
 ends_at time not null,
 timezone text not null default 'Africa/Accra' check (char_length(timezone) between 1 and 80),
 effective_from date not null default current_date,
 effective_until date,
 grace_minutes smallint not null default 10 check (grace_minutes between 0 and 180),
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint attendance_shift_dates check(effective_until is null or effective_until >= effective_from),
 constraint attendance_shift_times check(ends_at <> starts_at)
);
create index attendance_shifts_person_day_idx on public.attendance_shifts(profile_id,weekday,effective_from) where active;

create table public.attendance_records (
 id bigint generated always as identity primary key,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 work_date date not null,
 shift_id bigint references public.attendance_shifts(id) on delete set null,
 check_in_at timestamptz,
 check_out_at timestamptz,
 status text not null default 'present' check(status in ('present','late','absent','leave','off_day','incomplete')),
 break_minutes smallint not null default 0 check(break_minutes between 0 and 720),
 note text check(note is null or char_length(note)<=1000),
 adjusted_by uuid references public.profiles(id) on delete set null,
 adjusted_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(profile_id,work_date),
 constraint attendance_punch_order check(check_out_at is null or (check_in_at is not null and check_out_at >= check_in_at))
);
create index attendance_records_date_idx on public.attendance_records(work_date desc);
create index attendance_records_person_date_idx on public.attendance_records(profile_id,work_date desc);

create table public.attendance_events (
 id bigint generated always as identity primary key,
 record_id bigint references public.attendance_records(id) on delete set null,
 profile_id uuid not null references public.profiles(id) on delete cascade,
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 kind text not null check(kind in ('check_in','check_out','manager_adjustment','shift_created','shift_updated','shift_deactivated')),
 details jsonb not null default '{}'::jsonb,
 at timestamptz not null default clock_timestamp()
);
create index attendance_events_person_idx on public.attendance_events(profile_id,at desc);
create or replace function public.attendance_events_no_edit()
returns trigger language plpgsql set search_path='' as $$ begin raise exception 'Attendance event history is append-only.'; end $$;
create trigger attendance_events_no_edit before update or delete on public.attendance_events for each row execute function public.attendance_events_no_edit();

alter table public.attendance_shifts enable row level security;
alter table public.attendance_records enable row level security;
alter table public.attendance_events enable row level security;
revoke all on public.attendance_shifts,public.attendance_records,public.attendance_events from public,anon,authenticated;
revoke all on sequence public.attendance_shifts_id_seq,public.attendance_records_id_seq,public.attendance_events_id_seq from public,anon,authenticated;

create or replace function public.attendance_context(from_ date default current_date,to_ date default current_date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); all_team boolean:=public.is_admin() or public.has_permission('attendance.view') or public.has_permission('attendance.manage');
begin
 if me is null or not public.is_staff() then -- owner and active staff (release audit B1)
  raise exception 'Active staff access is required.' using errcode='42501';
 end if;
 if to_ < from_ or to_ > from_ + 62 then raise exception 'Choose a date range of no more than 63 days.'; end if;
 return jsonb_build_object(
  'can_manage',public.is_admin() or public.has_permission('attendance.manage'),
  'can_view_team',all_team,'me',me,
  'today',current_date,
  'people',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),'title',s.title) order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
    from public.staff s join public.profiles p on p.id=s.profile_id where s.status='active' and (all_team or s.profile_id=me)),
  'shifts',(select coalesce(jsonb_agg(jsonb_build_object('id',sh.id,'profile_id',sh.profile_id,'person_name',coalesce(nullif(p.name,''),p.email),'title',sh.title,'weekday',sh.weekday,'starts_at',sh.starts_at,'ends_at',sh.ends_at,'timezone',sh.timezone,'effective_from',sh.effective_from,'effective_until',sh.effective_until,'grace_minutes',sh.grace_minutes,'active',sh.active) order by sh.weekday,sh.starts_at),'[]'::jsonb)
    from public.attendance_shifts sh join public.profiles p on p.id=sh.profile_id where sh.active and (all_team or sh.profile_id=me)),
  'records',(select coalesce(jsonb_agg(jsonb_build_object('id',ar.id,'profile_id',ar.profile_id,'person_name',coalesce(nullif(p.name,''),p.email),'work_date',ar.work_date,'shift_id',ar.shift_id,'shift_title',sh.title,'scheduled_start',sh.starts_at,'scheduled_end',sh.ends_at,'check_in_at',ar.check_in_at,'check_out_at',ar.check_out_at,'status',ar.status,'break_minutes',ar.break_minutes,'note',case when all_team then ar.note else null end,'adjusted_at',ar.adjusted_at) order by ar.work_date desc,coalesce(nullif(p.name,''),p.email)),'[]'::jsonb)
    from public.attendance_records ar join public.profiles p on p.id=ar.profile_id left join public.attendance_shifts sh on sh.id=ar.shift_id
    where ar.work_date between from_ and to_ and (all_team or ar.profile_id=me))
 );
end $$;

create or replace function public.attendance_shift_save(shift_id bigint,person uuid,title_ text,weekday_ smallint,starts_ time,ends_ time,timezone_ text,from_ date,until_ date,grace_ smallint,active_ boolean)
returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not (public.is_admin() or public.has_permission('attendance.manage')) then raise exception 'You cannot manage shifts.' using errcode='42501'; end if;
 if not exists(select 1 from public.staff where profile_id=person and status='active') then raise exception 'Choose an active staff member.'; end if;
 if weekday_ not between 0 and 6 or ends_=starts_ or (until_ is not null and until_<from_) or grace_ not between 0 and 180 then raise exception 'Check the shift day, times, dates and grace period.'; end if;
 if not exists(select 1 from pg_timezone_names where name=timezone_) then raise exception 'Choose a valid time zone.'; end if;
 if shift_id is null then
  insert into public.attendance_shifts(profile_id,title,weekday,starts_at,ends_at,timezone,effective_from,effective_until,grace_minutes,active)
  values(person,trim(title_),weekday_,starts_,ends_,timezone_,from_,until_,grace_,active_) returning id into out_id;
  insert into public.attendance_events(profile_id,kind,details) values(person,'shift_created',jsonb_build_object('shift_id',out_id,'title',trim(title_)));
 else
  update public.attendance_shifts set profile_id=person,title=trim(title_),weekday=weekday_,starts_at=starts_,ends_at=ends_,timezone=timezone_,effective_from=from_,effective_until=until_,grace_minutes=grace_,active=active_,updated_by=auth.uid(),updated_at=now()
  where id=shift_id returning id into out_id;
  if out_id is null then raise exception 'Shift not found.'; end if;
  insert into public.attendance_events(profile_id,kind,details) values(person,case when active_ then 'shift_updated' else 'shift_deactivated' end,jsonb_build_object('shift_id',out_id,'title',trim(title_)));
 end if;
 return out_id;
end $$;

create or replace function public.attendance_punch(kind_ text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); now_at timestamptz:=clock_timestamp(); local_day date; sh public.attendance_shifts; rec public.attendance_records; late_ boolean:=false;
begin
 if kind_ not in ('in','out') then raise exception 'Choose check-in or check-out.'; end if;
 if not exists(select 1 from public.staff where profile_id=me and status='active') then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 local_day:=(now_at at time zone 'Africa/Accra')::date;
 if kind_='in' then
  select * into sh from public.attendance_shifts where profile_id=me and active and weekday=extract(dow from local_day)::int and local_day>=effective_from and (effective_until is null or local_day<=effective_until) order by starts_at limit 1;
  if found then late_:=(now_at at time zone sh.timezone)::time > sh.starts_at + make_interval(mins=>sh.grace_minutes); end if;
  insert into public.attendance_records(profile_id,work_date,shift_id,check_in_at,status)
  values(me,local_day,case when found then sh.id else null end,now_at,case when late_ then 'late' else 'present' end)
  on conflict(profile_id,work_date) do update set check_in_at=case when attendance_records.check_in_at is null then excluded.check_in_at else attendance_records.check_in_at end,
    shift_id=coalesce(attendance_records.shift_id,excluded.shift_id),status=case when attendance_records.check_in_at is null then excluded.status else attendance_records.status end,updated_at=now()
  returning * into rec;
  if rec.check_in_at<>now_at then raise exception 'You have already checked in today.'; end if;
  insert into public.attendance_events(record_id,profile_id,kind,details) values(rec.id,me,'check_in',jsonb_build_object('at',now_at,'late',late_));
 else
  select * into rec from public.attendance_records where profile_id=me and work_date=local_day for update;
  if not found or rec.check_in_at is null then raise exception 'Check in before checking out.'; end if;
  if rec.check_out_at is not null then raise exception 'You have already checked out today.'; end if;
  update public.attendance_records set check_out_at=now_at,updated_at=now() where id=rec.id returning * into rec;
  insert into public.attendance_events(record_id,profile_id,kind,details) values(rec.id,me,'check_out',jsonb_build_object('at',now_at));
 end if;
 return jsonb_build_object('id',rec.id,'work_date',rec.work_date,'check_in_at',rec.check_in_at,'check_out_at',rec.check_out_at,'status',rec.status);
end $$;

create or replace function public.attendance_record_adjust(record_id bigint,status_ text,check_in_ timestamptz,check_out_ timestamptz,break_ smallint,note_ text)
returns void language plpgsql security definer set search_path='' as $$
declare rec public.attendance_records;
begin
 if not (public.is_admin() or public.has_permission('attendance.manage')) then raise exception 'You cannot adjust attendance.' using errcode='42501'; end if;
 if status_ not in ('present','late','absent','leave','off_day','incomplete') or break_ not between 0 and 720 or char_length(coalesce(note_,''))>1000 then raise exception 'Check the attendance status, break and note.'; end if;
 if check_out_ is not null and (check_in_ is null or check_out_<check_in_) then raise exception 'Check-out must be after check-in.'; end if;
 select * into rec from public.attendance_records where id=record_id for update;
 if not found then raise exception 'Attendance record not found.'; end if;
 update public.attendance_records set status=status_,check_in_at=check_in_,check_out_at=check_out_,break_minutes=break_,note=nullif(trim(note_),''),adjusted_by=auth.uid(),adjusted_at=now(),updated_at=now() where id=record_id;
 insert into public.attendance_events(record_id,profile_id,kind,details) values(record_id,rec.profile_id,'manager_adjustment',jsonb_build_object('from_status',rec.status,'to_status',status_,'note',left(coalesce(note_,''),1000)));
end $$;

revoke all on function public.attendance_context(date,date),public.attendance_shift_save(bigint,uuid,text,smallint,time,time,text,date,date,smallint,boolean),public.attendance_punch(text),public.attendance_record_adjust(bigint,text,timestamptz,timestamptz,smallint,text) from public,anon;
grant execute on function public.attendance_context(date,date),public.attendance_shift_save(bigint,uuid,text,smallint,time,time,text,date,date,smallint,boolean),public.attendance_punch(text),public.attendance_record_adjust(bigint,text,timestamptz,timestamptz,smallint,text) to authenticated;
revoke all on function public.attendance_events_no_edit() from public,anon,authenticated;
commit;
