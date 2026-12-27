-- Weekly planning meeting for leaders (owner asked 27 Dec 2026, "Build it" the same night).
-- Builds on App 70 Meetings & Video; no new app.
--  * A planning series: day, time, length, how often (every 1, 2 or 4 weeks) and which leaders are invited (board only,
--    up to executives, up to heads, or up to team leaders and project managers). The owner is always invited. The next
--    meeting is made by itself with a free video link and shows in Calendar; people who take a leadership position later
--    are added to the coming meeting and told.
--  * Each person's part: the result they will deliver and by when. Anyone invited writes their own part; the organiser
--    can add one for anyone invited. "Finalise plan" saves the minutes and locks the plan; each part then becomes a task
--    in that person's My Tasks (so it shows in My Day), reviewed by whoever finalised.
--  * After that the person can give tasks to their own team (the existing work_assign rules decide who) and share their
--    part in their Department Room, in their own name, when they choose to.
--  * Review: the person reports Done, Partly done or Not done with a note, up to when the next plan is finalised. Done
--    sends their task for review. Unfinished parts can be carried over into the next plan. Past plans keep their score.
--  * Leaders Room: one group chat per series for everyone invited (and anyone with meetings.view).
-- Nothing here touches money, pay, hiring, settings or rights.
begin;

alter table public.hq_meetings
  add column series_id bigint,
  add column kind text not null default 'meeting' check (kind in ('meeting','planning')),
  add column finalised_at timestamptz,
  add column finalised_by uuid references public.profiles(id);

create table public.hq_meeting_series(
 id bigint generated always as identity primary key,
 title text not null check (char_length(btrim(title)) between 2 and 160),
 weekday smallint not null check (weekday between 0 and 6),          -- 0 Sunday … 6 Saturday, Accra time
 start_time time not null,
 minutes int not null default 60 check (minutes between 15 and 240),
 every_weeks smallint not null default 1 check (every_weeks in (1,2,4)),
 leader_level smallint not null default 4 check (leader_level between 1 and 4),
 video text not null default 'jitsi' check (video in ('jitsi','link','none')),
 meeting_url text not null default '' check (meeting_url = '' or (meeting_url ~ '^https://[^[:space:]]+$' and char_length(meeting_url) <= 1000)),
 agenda text not null default '' check (char_length(agenda) <= 4000),
 active boolean not null default true,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
alter table public.hq_meetings add constraint hq_meetings_series_fk foreign key (series_id) references public.hq_meeting_series(id) on delete set null;
create index hq_meetings_series_idx on public.hq_meetings(series_id, starts_at desc);

create table public.hq_meeting_parts(
 id bigint generated always as identity primary key,
 meeting_id bigint not null references public.hq_meetings(id) on delete restrict,
 owner_id uuid not null references public.profiles(id),
 result text not null check (char_length(btrim(result)) between 3 and 500),
 due_on date,
 status text not null default 'planned' check (status in ('planned','done','partly','not_done')),
 report text not null default '' check (char_length(report) <= 2000),
 reported_at timestamptz,
 carried_from bigint references public.hq_meeting_parts(id) on delete set null,
 work_item_id bigint references public.work_items(id) on delete set null,
 shared_at timestamptz,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique (meeting_id, carried_from));
create index hq_meeting_parts_meeting_idx on public.hq_meeting_parts(meeting_id);
create index hq_meeting_parts_owner_idx on public.hq_meeting_parts(owner_id);

create table public.hq_meeting_chat(
 id bigint generated always as identity primary key,
 series_id bigint not null references public.hq_meeting_series(id) on delete cascade,
 author uuid not null references public.profiles(id),
 text text not null check (char_length(btrim(text)) between 1 and 2000),
 created_at timestamptz not null default now());
create index hq_meeting_chat_series_idx on public.hq_meeting_chat(series_id, id desc);

alter table public.hq_meeting_series enable row level security;
alter table public.hq_meeting_parts enable row level security;
alter table public.hq_meeting_chat enable row level security;
revoke all on public.hq_meeting_series, public.hq_meeting_parts, public.hq_meeting_chat from public, anon, authenticated;
revoke all on sequence public.hq_meeting_series_id_seq, public.hq_meeting_parts_id_seq, public.hq_meeting_chat_id_seq from public, anon, authenticated;

-- ---------------------------------------------------------------- who is invited, who may take part
-- The owner, and active team members holding a position at the series' leadership level or above (1 board … 4 team leaders).
create or replace function public.pl_invitees(series_ bigint) returns setof uuid language sql stable security definer set search_path='' as $$
 select p.id from public.profiles p where p.role = 'admin'
 union
 select a.profile_id from public.hq_meeting_series s
  join public.positions x on coalesce(x.is_active, true) and x.level <= s.leader_level
  join public.position_assignments a on a.position_id = x.id
   and (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date)
 where s.id = series_ and public.is_active_staff_profile(a.profile_id)
$$;

create or replace function public.pl_member(series_ bigint) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.mt_can('view')
   or exists (select 1 from public.pl_invitees(series_) i where i = (select auth.uid()))
   or exists (select 1 from public.hq_meetings m join public.hq_meeting_attendees a on a.meeting_id = m.id
              where m.series_id = series_ and a.profile_id = (select auth.uid())))
$$;

-- The first start at the series' weekday and time (Accra) after `after_`.
create or replace function public.pl_slot(series_ bigint, after_ timestamptz) returns timestamptz language plpgsql stable security definer set search_path='' as $$
declare s public.hq_meeting_series; d date; c timestamptz;
begin
 select * into s from public.hq_meeting_series where id = series_;
 d := (after_ at time zone 'Africa/Accra')::date;
 for i in 0..8 loop
  if extract(dow from d + i)::int = s.weekday then
   c := ((d + i) + s.start_time) at time zone 'Africa/Accra';
   if c > after_ then return c; end if;
  end if;
 end loop;
 return null;
end $$;

-- The next start for a series: one period after its last meeting, never in the past.
create or replace function public.pl_next_start(series_ bigint) returns timestamptz language plpgsql stable security definer set search_path='' as $$
declare s public.hq_meeting_series; last_ timestamptz;
begin
 select * into s from public.hq_meeting_series where id = series_;
 select max(starts_at) into last_ from public.hq_meetings where series_id = series_ and status <> 'cancelled';
 if last_ is null then return public.pl_slot(series_, now()); end if;
 return public.pl_slot(series_, greatest(now(), last_ + make_interval(days => s.every_weeks * 7 - 3)));
end $$;

-- Keeps one coming meeting per active series, with everyone who should be invited (internal).
create or replace function public.pl_ensure(series_ bigint) returns void language plpgsql security definer set search_path='' as $$
declare s public.hq_meeting_series; st timestamptz; mid bigint; ev uuid; url text; m public.hq_meetings; p uuid; ag text;
begin
 select * into s from public.hq_meeting_series where id = series_;
 if not found or not s.active then return; end if;
 if not exists (select 1 from public.hq_meetings where series_id = s.id and status = 'scheduled' and starts_at > now()) then
  st := public.pl_next_start(s.id);
  if st is null then return; end if;
  url := case when s.video = 'link' then s.meeting_url when s.video = 'jitsi' then 'https://meet.jit.si/Lytmoz-' || substr(replace(gen_random_uuid()::text,'-',''),1,18) else '' end;
  ag := '1. Results: each person reports on their part from the last plan (done, partly done or not done).' || chr(10) ||
        '2. The new plan: each person states the result they will deliver and by when.' || chr(10) ||
        '3. Questions, blockers and help needed.' || chr(10) || '4. Finalise the plan.' ||
        case when btrim(s.agenda) <> '' then chr(10) || chr(10) || btrim(s.agenda) else '' end;
  insert into public.hq_meetings(title, purpose, starts_at, ends_at, video, meeting_url, agenda, created_by, series_id, kind)
   values (left(s.title || ' · ' || to_char(st at time zone 'Africa/Accra', 'DD Mon'), 160), 'Plan the period together, then each person takes their part to their team.',
           st, st + make_interval(mins => s.minutes), s.video, url, ag, s.created_by, s.id, 'planning') returning id into mid;
  insert into public.hq_calendar_events(created_by, title, description, starts_at, ends_at, event_type, visibility)
   values (s.created_by, left(s.title, 160), left('Planning meeting' || case when url <> '' then ' · Join: ' || url else '' end, 2000), st, st + make_interval(mins => s.minutes), 'meeting', 'organisation')
   returning id into ev;
  update public.hq_meetings set calendar_event_id = ev where id = mid;
  insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (mid, 'scheduled', jsonb_build_object('series', s.id, 'automatic', true), auth.uid());
 end if;
 -- invitations follow the leadership positions, for meetings that have not started yet
 for m in select * from public.hq_meetings where series_id = s.id and status = 'scheduled' and starts_at > now() loop
  for p in select i from public.pl_invitees(s.id) i loop
   if not exists (select 1 from public.hq_meeting_attendees where meeting_id = m.id and profile_id = p) then
    insert into public.hq_meeting_attendees(meeting_id, profile_id, name, email)
     select m.id, p, coalesce(nullif(x.name,''), x.email, 'Team member'), coalesce(x.email,'') from public.profiles x where x.id = p;
    perform public.nc_notify(p, 'Planning meeting: ' || s.title, to_char(m.starts_at at time zone 'Africa/Accra', 'Dy DD Mon, HH24:MI') ||
      case when m.meeting_url <> '' then ' · join link in Meetings & Video' else '' end, 'Meetings & Video', 'meetings', 'normal');
   end if;
  end loop;
  delete from public.hq_meeting_attendees a where a.meeting_id = m.id and a.profile_id is not null
   and a.profile_id not in (select i from public.pl_invitees(s.id) i)
   and not exists (select 1 from public.hq_meeting_parts x where x.meeting_id = m.id and x.owner_id = a.profile_id);
 end loop;
end $$;

-- ---------------------------------------------------------------- set up or change the series (owner or meetings managers)
create or replace function public.pl_series_save(series_id_ bigint, title_ text, weekday_ int, start_time_ text, minutes_ int, every_weeks_ int,
  leader_level_ int, video_ text, meeting_url_ text, agenda_ text, active_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); s public.hq_meeting_series; sid bigint; t time; st timestamptz; m public.hq_meetings; url text;
begin
 if me is null or not public.is_staff() or not public.mt_can('manage') then raise exception 'Only the owner or a meetings manager can set up planning meetings.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 2 and 160 then raise exception 'Give the meeting a name.'; end if;
 if weekday_ is null or weekday_ not between 0 and 6 then raise exception 'Choose the day.'; end if;
 begin t := start_time_::time; exception when others then raise exception 'Choose the time.'; end;
 if minutes_ is null or minutes_ not between 15 and 240 then raise exception 'The meeting can last 15 minutes to 4 hours.'; end if;
 if every_weeks_ not in (1,2,4) then raise exception 'Choose how often: every week, every 2 weeks or every 4 weeks.'; end if;
 if leader_level_ is null or leader_level_ not between 1 and 4 then raise exception 'Choose who is invited.'; end if;
 if video_ not in ('jitsi','link','none') then raise exception 'Choose how people join.'; end if;
 if video_ = 'link' and coalesce(meeting_url_,'') !~ '^https://[^[:space:]]+$' then raise exception 'Paste a meeting link that starts with https://'; end if;
 if char_length(coalesce(agenda_,'')) > 4000 then raise exception 'The standing agenda is too long.'; end if;
 if series_id_ is null then
  insert into public.hq_meeting_series(title, weekday, start_time, minutes, every_weeks, leader_level, video, meeting_url, agenda, active, created_by)
   values (btrim(title_), weekday_, t, minutes_, every_weeks_, leader_level_, video_, case when video_ = 'link' then btrim(meeting_url_) else '' end, coalesce(btrim(agenda_),''), coalesce(active_, true), me)
   returning id into sid;
  insert into public.hq_meeting_events(event_type, detail, actor) values ('series_created', jsonb_build_object('series', sid, 'title', btrim(title_)), me);
 else
  select * into s from public.hq_meeting_series where id = series_id_ for update; if not found then raise exception 'Planning meeting not found.'; end if;
  sid := s.id;
  update public.hq_meeting_series set title = btrim(title_), weekday = weekday_, start_time = t, minutes = minutes_, every_weeks = every_weeks_, leader_level = leader_level_,
   video = video_, meeting_url = case when video_ = 'link' then btrim(meeting_url_) else '' end, agenda = coalesce(btrim(agenda_),''), active = coalesce(active_, true), updated_at = now() where id = sid;
  -- the coming meeting follows the new settings; a paused series cancels it
  for m in select * from public.hq_meetings where series_id = sid and status = 'scheduled' and starts_at > now() for update loop
   if not coalesce(active_, true) then
    update public.hq_meetings set status = 'cancelled', minutes = 'The planning meetings were paused.', updated_at = now() where id = m.id;
    delete from public.hq_calendar_events where id = m.calendar_event_id;
    perform public.nc_notify(a.profile_id, 'Meeting cancelled: ' || m.title, 'The planning meetings were paused.', 'Meetings & Video', 'meetings', 'normal')
     from public.hq_meeting_attendees a where a.meeting_id = m.id and a.profile_id is not null;
   else
    st := public.pl_slot(sid, greatest(now(), coalesce((select max(x.starts_at) from public.hq_meetings x where x.series_id = sid and x.status = 'completed'), now() - interval '1 day')
          + case when exists (select 1 from public.hq_meetings x where x.series_id = sid and x.status = 'completed') then make_interval(days => every_weeks_ * 7 - 3) else interval '0' end));
    url := case when video_ = 'link' then btrim(meeting_url_) when video_ = 'jitsi' then case when m.video = 'jitsi' and m.meeting_url <> '' then m.meeting_url
                else 'https://meet.jit.si/Lytmoz-' || substr(replace(gen_random_uuid()::text,'-',''),1,18) end else '' end;
    update public.hq_meetings set title = left(btrim(title_) || ' · ' || to_char(st at time zone 'Africa/Accra', 'DD Mon'), 160), starts_at = st, ends_at = st + make_interval(mins => minutes_),
     video = video_, meeting_url = url, updated_at = now() where id = m.id;
    update public.hq_calendar_events set title = left(btrim(title_), 160), starts_at = st, ends_at = st + make_interval(mins => minutes_),
     description = left('Planning meeting' || case when url <> '' then ' · Join: ' || url else '' end, 2000), updated_at = now() where id = m.calendar_event_id;
   end if;
  end loop;
  insert into public.hq_meeting_events(event_type, detail, actor) values ('series_changed', jsonb_build_object('series', sid, 'active', coalesce(active_, true)), me);
 end if;
 perform public.pl_ensure(sid);
 return sid;
end $$;

-- ---------------------------------------------------------------- everything the Weekly planning tab shows
create or replace function public.pl_part_json(x public.hq_meeting_parts) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id', x.id, 'meeting_id', x.meeting_id, 'owner_id', x.owner_id,
  'owner', (select coalesce(nullif(p.name,''), p.email) from public.profiles p where p.id = x.owner_id),
  'positions', (select coalesce(jsonb_agg(distinct po.title), '[]'::jsonb) from public.position_assignments a join public.positions po on po.id = a.position_id
                where a.profile_id = x.owner_id and (a.ends_on is null or a.ends_on >= current_date) and po.level <= 4),
  'result', x.result, 'due_on', x.due_on, 'status', x.status, 'report', x.report, 'reported_at', x.reported_at, 'carried', x.carried_from is not null,
  'carried_over', exists (select 1 from public.hq_meeting_parts y where y.carried_from = x.id),
  'task_status', (select w.status from public.work_items w where w.id = x.work_item_id), 'shared_at', x.shared_at, 'mine', x.owner_id = (select auth.uid()))
$$;

create or replace function public.pl_meeting_json(m public.hq_meetings) returns jsonb language sql stable security definer set search_path='' as $$
 select case when m.id is null then null else jsonb_build_object('id', m.id, 'title', m.title, 'starts_at', m.starts_at, 'ends_at', m.ends_at, 'status', m.status,
  'video', m.video, 'meeting_url', m.meeting_url, 'agenda', m.agenda, 'minutes', m.minutes, 'decisions', m.decisions, 'finalised_at', m.finalised_at,
  'finalised_by', (select coalesce(nullif(p.name,''), p.email) from public.profiles p where p.id = m.finalised_by), 'can_edit', public.mt_can_edit(m),
  'invited', exists (select 1 from public.hq_meeting_attendees a where a.meeting_id = m.id and a.profile_id = (select auth.uid())),
  'attendees', (select coalesce(jsonb_agg(jsonb_build_object('id', a.profile_id, 'name', a.name, 'attendance', a.attendance) order by a.name), '[]'::jsonb)
                from public.hq_meeting_attendees a where a.meeting_id = m.id and a.profile_id is not null),
  'parts', (select coalesce(jsonb_agg(public.pl_part_json(x) order by x.owner_id = (select auth.uid()) desc, x.created_at), '[]'::jsonb) from public.hq_meeting_parts x where x.meeting_id = m.id)) end
$$;

create or replace function public.pl_context() returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); s record; out_ jsonb := '[]'::jsonb; cur public.hq_meetings; rev public.hq_meetings; nxt public.hq_meetings;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 for s in select * from public.hq_meeting_series order by active desc, id loop
  if not public.pl_member(s.id) then continue; end if;
  perform public.pl_ensure(s.id);
  cur := null; rev := null; nxt := null;
  -- the plan being made: the earliest planning meeting of the series not yet finalised or cancelled
  select * into cur from public.hq_meetings where series_id = s.id and status = 'scheduled' order by starts_at limit 1;
  -- the plan being carried out: the last finalised one
  select * into rev from public.hq_meetings where series_id = s.id and status = 'completed' order by starts_at desc limit 1;
  out_ := out_ || jsonb_build_array(jsonb_build_object('id', s.id, 'title', s.title, 'weekday', s.weekday, 'start_time', to_char(s.start_time, 'HH24:MI'), 'minutes', s.minutes,
   'every_weeks', s.every_weeks, 'leader_level', s.leader_level, 'video', s.video, 'meeting_url', s.meeting_url, 'agenda', s.agenda, 'active', s.active,
   'invitees', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email)) order by p.role = 'admin' desc, p.name), '[]'::jsonb)
                from public.profiles p where p.id in (select i from public.pl_invitees(s.id) i)),
   'current', public.pl_meeting_json(cur), 'plan', public.pl_meeting_json(rev),
   'history', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'starts_at', m.starts_at, 'decisions', m.decisions, 'minutes', m.minutes,
       'parts', (select count(*) from public.hq_meeting_parts x where x.meeting_id = m.id),
       'done', (select count(*) from public.hq_meeting_parts x where x.meeting_id = m.id and x.status = 'done'),
       'partly', (select count(*) from public.hq_meeting_parts x where x.meeting_id = m.id and x.status = 'partly'),
       'not_done', (select count(*) from public.hq_meeting_parts x where x.meeting_id = m.id and x.status = 'not_done'),
       'items', (select coalesce(jsonb_agg(public.pl_part_json(x) order by x.created_at), '[]'::jsonb) from public.hq_meeting_parts x where x.meeting_id = m.id))
       order by m.starts_at desc), '[]'::jsonb)
     from (select * from public.hq_meetings where series_id = s.id and status = 'completed' and id <> coalesce(rev.id, 0) order by starts_at desc limit 12) m),
   'chat', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(p.name,''), p.email), 'author', c.author, 'text', c.text, 'at', c.created_at,
       'mine', c.author = me) order by c.id), '[]'::jsonb)
     from (select * from public.hq_meeting_chat where series_id = s.id order by id desc limit 100) c left join public.profiles p on p.id = c.author)));
 end loop;
 return jsonb_build_object('me', me, 'owner', public.is_admin(), 'can_manage', public.mt_can('manage'), 'series', out_,
  'levels', (select jsonb_agg(jsonb_build_object('level', l, 'titles', (select coalesce(jsonb_agg(x.title order by x.level, x.title), '[]'::jsonb) from public.positions x
       where coalesce(x.is_active, true) and x.level = l))) from generate_series(1,4) l),
  'team', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', coalesce(nullif(p.name,''), p.email)) order by p.name), '[]'::jsonb)
     from public.profiles p where p.id in (select public.routine_team(me))),
  'departments', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name) order by d.name), '[]'::jsonb) from public.departments d
     where coalesce(d.is_active, true) and public.dept_member(d.id)));
end $$;

-- ---------------------------------------------------------------- parts of the plan
create or replace function public.pl_part_save(part_id_ bigint, meeting_id_ bigint, owner_id_ uuid, result_ text, due_on_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); m public.hq_meetings; x public.hq_meeting_parts; who uuid; pid bigint;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if part_id_ is not null then
  select * into x from public.hq_meeting_parts where id = part_id_ for update; if not found then raise exception 'Part not found.'; end if;
  select * into m from public.hq_meetings where id = x.meeting_id; who := x.owner_id;
 else
  select * into m from public.hq_meetings where id = meeting_id_; if not found then raise exception 'Meeting not found.'; end if;
  who := coalesce(owner_id_, me);
 end if;
 if m.kind <> 'planning' then raise exception 'Parts belong to planning meetings.'; end if;
 if m.status <> 'scheduled' then raise exception 'This plan is already finalised and locked.'; end if;
 if not exists (select 1 from public.hq_meeting_attendees a where a.meeting_id = m.id and a.profile_id = who) then raise exception 'Only people invited to this meeting can have a part.'; end if;
 if not ((who = me) or public.mt_can_edit(m)) then raise exception 'You can only write your own part.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(result_,''))) not between 3 and 500 then raise exception 'Describe the result you will deliver (3 to 500 characters).'; end if;
 if due_on_ is not null and due_on_ < (now() at time zone 'Africa/Accra')::date then raise exception 'The due date is in the past.'; end if;
 if x.id is null then
  if (select count(*) from public.hq_meeting_parts where meeting_id = m.id and owner_id = who) >= 10 then raise exception 'Keep it to 10 parts per person.'; end if;
  insert into public.hq_meeting_parts(meeting_id, owner_id, result, due_on, created_by) values (m.id, who, btrim(result_), due_on_, me) returning id into pid;
 else
  update public.hq_meeting_parts set result = btrim(result_), due_on = due_on_, updated_at = now() where id = x.id; pid := x.id;
 end if;
 insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (m.id, case when x.id is null then 'part_added' else 'part_changed' end, jsonb_build_object('part', pid, 'owner', who), me);
 return pid;
end $$;

create or replace function public.pl_part_remove(part_id_ bigint) returns void language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); m public.hq_meetings; x public.hq_meeting_parts;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into x from public.hq_meeting_parts where id = part_id_ for update; if not found then raise exception 'Part not found.'; end if;
 select * into m from public.hq_meetings where id = x.meeting_id;
 if m.status <> 'scheduled' then raise exception 'This plan is already finalised and locked.'; end if;
 if not (x.owner_id = me or public.mt_can_edit(m)) then raise exception 'You can only remove your own part.' using errcode='42501'; end if;
 delete from public.hq_meeting_parts where id = x.id;
 insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (m.id, 'part_removed', jsonb_build_object('result', left(x.result, 200), 'owner', x.owner_id), me);
end $$;

-- Carry an unfinished part into the plan being made.
create or replace function public.pl_carry(part_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); x public.hq_meeting_parts; src public.hq_meetings; cur public.hq_meetings; pid bigint;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into x from public.hq_meeting_parts where id = part_id_; if not found then raise exception 'Part not found.'; end if;
 select * into src from public.hq_meetings where id = x.meeting_id;
 if src.status <> 'completed' then raise exception 'Only a part of a finalised plan can be carried over.'; end if;
 if x.status = 'done' then raise exception 'This part is done.'; end if;
 select * into cur from public.hq_meetings where series_id = src.series_id and status = 'scheduled' and starts_at > src.starts_at order by starts_at limit 1;
 if not found then raise exception 'There is no coming planning meeting to carry it into.'; end if;
 if not (x.owner_id = me or public.mt_can_edit(cur)) then raise exception 'You can only carry over your own part.' using errcode='42501'; end if;
 if exists (select 1 from public.hq_meeting_parts where meeting_id = cur.id and carried_from = x.id) then raise exception 'It is already in the next plan.'; end if;
 if not exists (select 1 from public.hq_meeting_attendees a where a.meeting_id = cur.id and a.profile_id = x.owner_id) then raise exception 'That person is not invited to the next meeting.'; end if;
 insert into public.hq_meeting_parts(meeting_id, owner_id, result, carried_from, created_by) values (cur.id, x.owner_id, x.result, x.id, me) returning id into pid;
 insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (cur.id, 'part_carried', jsonb_build_object('part', pid, 'from', x.id), me);
 return pid;
end $$;

-- Finalise: minutes and decisions saved, the plan locked, and each part becomes a task for its person.
create or replace function public.pl_finalise(meeting_id_ bigint, minutes_ text, decisions_ text, attended_ uuid[]) returns int language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); m public.hq_meetings; x public.hq_meeting_parts; wid bigint; dep bigint; n int := 0;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into m from public.hq_meetings where id = meeting_id_ for update; if not found then raise exception 'Meeting not found.'; end if;
 if m.kind <> 'planning' then raise exception 'Only a planning meeting is finalised.'; end if;
 if not public.mt_can_edit(m) then raise exception 'Only the organiser or a meetings manager can finalise the plan.' using errcode='42501'; end if;
 if m.status <> 'scheduled' then raise exception 'This plan is already %.', case m.status when 'completed' then 'finalised' else m.status end; end if;
 if m.starts_at > now() + interval '12 hours' then raise exception 'Finalise the plan at the meeting, not before it.'; end if;
 if char_length(btrim(coalesce(minutes_,''))) < 3 then raise exception 'Write the minutes (what was discussed).'; end if;
 if not exists (select 1 from public.hq_meeting_parts where meeting_id = m.id) then raise exception 'Add at least one part to the plan first.'; end if;
 update public.hq_meetings set status = 'completed', minutes = btrim(minutes_), decisions = coalesce(btrim(decisions_),''), finalised_at = now(), finalised_by = me, updated_at = now() where id = m.id;
 update public.hq_meeting_attendees set attendance = case when profile_id = any(coalesce(attended_,'{}'::uuid[])) then 'attended' else 'absent' end
  where meeting_id = m.id and profile_id is not null;
 for x in select * from public.hq_meeting_parts where meeting_id = m.id order by id loop
  select dm.department_id into dep from public.department_members dm where dm.profile_id = x.owner_id order by dm.added_at limit 1;
  insert into public.work_items(title, instructions, assignee, assigned_by, reviewer, department_id, priority, due_on)
   values (left('Plan: ' || x.result, 160), left('Your part from "' || m.title || '" (' || to_char(m.starts_at at time zone 'Africa/Accra', 'DD Mon YYYY') || '): ' || x.result ||
     '. Report on it in Meetings & Video, Weekly planning, before the next meeting.', 4000), x.owner_id, me, me, dep, 'normal', x.due_on) returning id into wid;
  insert into public.work_events(item_id, actor, kind, text) values (wid, me, 'assigned', 'Part of the plan agreed at: ' || m.title);
  update public.hq_meeting_parts set work_item_id = wid, updated_at = now() where id = x.id;
  n := n + 1;
 end loop;
 insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (m.id, 'finalised', jsonb_build_object('parts', n, 'decisions', left(coalesce(decisions_,''), 300)), me);
 perform public.pl_ensure(m.series_id);
 return n;
end $$;

-- Report on your own part, until the next plan is finalised.
create or replace function public.pl_report(part_id_ bigint, status_ text, report_ text) returns text language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); x public.hq_meeting_parts; m public.hq_meetings; w public.work_items;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into x from public.hq_meeting_parts where id = part_id_ for update; if not found then raise exception 'Part not found.'; end if;
 select * into m from public.hq_meetings where id = x.meeting_id;
 if x.owner_id <> me then raise exception 'Only the person whose part it is reports on it.' using errcode='42501'; end if;
 if m.status <> 'completed' then raise exception 'Report once the plan is finalised.'; end if;
 if exists (select 1 from public.hq_meetings n where n.series_id = m.series_id and n.status = 'completed' and n.starts_at > m.starts_at) then
  raise exception 'The next plan is already finalised, so this one is closed.'; end if;
 if status_ not in ('done','partly','not_done') then raise exception 'Choose done, partly done or not done.'; end if;
 if status_ <> 'done' and char_length(btrim(coalesce(report_,''))) < 3 then raise exception 'Say what is left and why.'; end if;
 if char_length(coalesce(report_,'')) > 2000 then raise exception 'Keep the note under 2,000 characters.'; end if;
 update public.hq_meeting_parts set status = status_, report = coalesce(btrim(report_),''), reported_at = now(), updated_at = now() where id = x.id;
 insert into public.hq_meeting_events(meeting_id, event_type, detail, actor) values (m.id, 'part_reported', jsonb_build_object('part', x.id, 'status', status_), me);
 -- the task follows: done sends it for review; otherwise the note is added to it
 select * into w from public.work_items where id = x.work_item_id;
 if found and w.assignee = me then
  begin
   if status_ = 'done' and w.status in ('assigned','in_progress','returned') then
    perform public.work_act(w.id, 'submit', coalesce(nullif(btrim(report_),''), 'Done, reported in the planning meeting.'), null);
   elsif status_ <> 'done' and w.status not in ('approved','cancelled') then
    perform public.work_act(w.id, 'comment', (case status_ when 'partly' then 'Partly done: ' else 'Not done: ' end) || btrim(report_), null);
   end if;
  exception when others then null; -- the report itself is saved even if the task cannot move (for example, a link is required)
  end;
 end if;
 return status_;
end $$;

-- Give a task to someone on your own team, for your part (the usual rules on who may give work apply).
create or replace function public.pl_team_task(part_id_ bigint, assignee_ uuid, title_ text, due_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); x public.hq_meeting_parts; m public.hq_meetings;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into x from public.hq_meeting_parts where id = part_id_; if not found then raise exception 'Part not found.'; end if;
 select * into m from public.hq_meetings where id = x.meeting_id;
 if x.owner_id <> me then raise exception 'Only the person whose part it is can share it out.' using errcode='42501'; end if;
 if m.status <> 'completed' then raise exception 'Give out tasks once the plan is finalised.'; end if;
 if assignee_ not in (select public.routine_team(me)) then raise exception 'Choose someone on your own team.'; end if;
 return public.work_assign(assignee_, title_, left('For my part of the plan agreed on ' || to_char(m.starts_at at time zone 'Africa/Accra', 'DD Mon') || ': ' || x.result, 4000), due_, 'normal', null, null);
end $$;

-- Share your part in your Department Room, in your own name.
create or replace function public.pl_share(part_id_ bigint, department_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); x public.hq_meeting_parts; m public.hq_meetings; pid bigint;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 select * into x from public.hq_meeting_parts where id = part_id_ for update; if not found then raise exception 'Part not found.'; end if;
 select * into m from public.hq_meetings where id = x.meeting_id;
 if x.owner_id <> me then raise exception 'Only the person whose part it is can share it.' using errcode='42501'; end if;
 if m.status <> 'completed' then raise exception 'Share it once the plan is finalised.'; end if;
 if not public.dept_member(department_id_) then raise exception 'You can only post in your own Department Room.' using errcode='42501'; end if;
 insert into public.dept_posts(department_id, author, text) values (department_id_, me,
  'My part from the planning meeting on ' || to_char(m.starts_at at time zone 'Africa/Accra', 'DD Mon') || ': ' || x.result ||
  case when x.due_on is not null then ' (due ' || to_char(x.due_on, 'DD Mon') || ')' else '' end || '. I will give each of you your tasks for it in My Tasks.') returning id into pid;
 update public.hq_meeting_parts set shared_at = now() where id = x.id;
 return pid;
end $$;

-- ---------------------------------------------------------------- Leaders Room (group chat for the series)
create or replace function public.pl_chat_post(series_id_ bigint, text_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); cid bigint;
begin
 if me is null or not public.pl_member(series_id_) then raise exception 'Only people invited to these meetings can post here.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(text_,''))) not between 1 and 2000 then raise exception 'Write a message (up to 2,000 characters).'; end if;
 insert into public.hq_meeting_chat(series_id, author, text) values (series_id_, me, btrim(text_)) returning id into cid;
 return cid;
end $$;

create or replace function public.pl_chat_remove(message_id_ bigint) returns void language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); c public.hq_meeting_chat;
begin
 select * into c from public.hq_meeting_chat where id = message_id_; if not found then raise exception 'Message not found.'; end if;
 if not (c.author = me or public.is_admin()) then raise exception 'You can only remove your own message.' using errcode='42501'; end if;
 delete from public.hq_meeting_chat where id = c.id;
end $$;

-- ---------------------------------------------------------------- Needs you: report on your part
create or replace function public.ny_planning() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Meetings & Video','kind','report','title','Report on your part: ' || left(x.result, 80),
   'meta', coalesce('Due ' || to_char(x.due_on, 'DD Mon') || ' · ', '') || 'done, partly done or not done', 'since', coalesce(x.due_on::timestamptz, m.finalised_at), 'link', 'meetings'))
  from public.hq_meeting_parts x join public.hq_meetings m on m.id = x.meeting_id
  where x.owner_id = (select auth.uid()) and x.status = 'planned' and m.status = 'completed'
   and not exists (select 1 from public.hq_meetings n where n.series_id = m.series_id and n.status = 'completed' and n.starts_at > m.starts_at)
   and (x.due_on <= (now() at time zone 'Africa/Accra')::date
        or exists (select 1 from public.hq_meetings n where n.series_id = m.series_id and n.status = 'scheduled' and n.starts_at > m.starts_at and n.starts_at < now() + interval '24 hours'))), '[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn, app_no) values ('public.ny_planning', 70);

-- A planning meeting is finalised, never just "recorded"; cancelling still works as before.
create or replace function public.mt_record(meeting_id_ bigint, status_ text, minutes_ text, decisions_ text, attended_ uuid[]) returns bigint language plpgsql security definer set search_path='' as $$
declare m public.hq_meetings;
begin
 select * into m from public.hq_meetings where id=meeting_id_ for update; if not found then raise exception 'Meeting not found.'; end if;
 if not public.mt_can_edit(m) then raise exception 'Only the organiser or a meetings manager can record this meeting.' using errcode='42501'; end if;
 if status_ not in ('completed','cancelled') then raise exception 'Mark the meeting done or cancelled.'; end if;
 if m.status <> 'scheduled' then raise exception 'This meeting is already %.', m.status; end if;
 if status_ = 'completed' and m.kind = 'planning' then raise exception 'Finalise a planning meeting in Weekly planning, so each part becomes a task.'; end if;
 if status_ = 'completed' and char_length(btrim(coalesce(minutes_,''))) < 3 then raise exception 'Write the minutes (what was discussed).'; end if;
 if status_ = 'cancelled' and char_length(btrim(coalesce(minutes_,''))) < 3 then raise exception 'Say why it was cancelled.'; end if;
 update public.hq_meetings set status=status_, minutes=coalesce(minutes_,''), decisions=coalesce(decisions_,''), updated_at=now() where id=m.id;
 if status_ = 'completed' then
  update public.hq_meeting_attendees set attendance = case when profile_id = any(coalesce(attended_,'{}'::uuid[])) then 'attended' when profile_id is null then attendance else 'absent' end where meeting_id=m.id;
 else
  delete from public.hq_calendar_events where id=m.calendar_event_id;
  perform public.nc_notify(a.profile_id,'Meeting cancelled: '||m.title,btrim(minutes_),'Meetings & Video','meetings','normal') from public.hq_meeting_attendees a where a.meeting_id=m.id and a.profile_id is not null;
 end if;
 insert into public.hq_meeting_events(meeting_id,event_type,detail,actor) values (m.id,status_,jsonb_build_object('decisions',left(coalesce(decisions_,''),300)),auth.uid());
 if m.kind = 'planning' and m.series_id is not null then perform public.pl_ensure(m.series_id); end if;
 return m.id;
end $$;

-- Meetings & Video's list says which meetings are planning meetings; Needs you says "Finalise the plan" for them.
create or replace function public.mt_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); all_ boolean := public.mt_can('view');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me', me, 'can_view_all', all_, 'can_manage', public.mt_can('manage'), 'owner', public.is_admin(),
  'meetings', (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'title',m.title,'purpose',m.purpose,'starts_at',m.starts_at,'ends_at',m.ends_at,'location',m.location,
     'video',m.video,'meeting_url',m.meeting_url,'status',m.status,'kind',m.kind,'series_id',m.series_id,'agenda',m.agenda,'minutes',m.minutes,'decisions',m.decisions,'in_calendar',m.calendar_event_id is not null,
     'organiser',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=m.created_by),'created_by',m.created_by,'can_edit',public.mt_can_edit(m),
     'attendees',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'profile_id',a.profile_id,'name',a.name,'email',a.email,'attendance',a.attendance) order by a.name),'[]'::jsonb) from public.hq_meeting_attendees a where a.meeting_id=m.id),
     'actions',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'owner_id',x.owner_id,'owner',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=x.owner_id),
        'due_on',x.due_on,'task_status',(select w.status from public.work_items w where w.id=x.work_item_id)) order by x.id),'[]'::jsonb) from public.hq_meeting_actions x where x.meeting_id=m.id))
     order by m.starts_at desc),'[]'::jsonb)
     from (select * from public.hq_meetings m where all_ or m.created_by=me or exists (select 1 from public.hq_meeting_attendees a where a.meeting_id=m.id and a.profile_id=me) order by starts_at desc limit 300) m),
  'staff', (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email)) order by p.name),'[]'::jsonb)
     from public.profiles p where p.role in ('admin','staff') and public.is_active_staff_profile(p.id)),
  'events', (select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'meeting',m.title,'event',e.event_type,'actor',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_meeting_events order by created_at desc limit 60) e left join public.hq_meetings m on m.id=e.meeting_id where all_ or m.created_by=me));
end $$;

create or replace function public.ny_meetings() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Meetings & Video','kind','record','title',case when m.kind = 'planning' then 'Finalise the plan: ' else 'Record the meeting: ' end||m.title,
   'meta','Ended '||to_char(m.ends_at at time zone 'Africa/Accra','DD Mon HH24:MI')||' · minutes and actions','since',m.ends_at,'link','meetings'))
   from public.hq_meetings m where m.status='scheduled' and m.ends_at < now() and (m.created_by=(select auth.uid()) or public.mt_can('manage'))),'[]'::jsonb)
$$;

-- ---------------------------------------------------------------- access: only the screen functions are open, and only to signed-in people
revoke all on function public.pl_invitees(bigint), public.pl_member(bigint), public.pl_slot(bigint, timestamptz), public.pl_next_start(bigint), public.pl_ensure(bigint),
  public.pl_part_json(public.hq_meeting_parts), public.pl_meeting_json(public.hq_meetings) from public, anon, authenticated;
revoke all on function public.pl_series_save(bigint, text, int, text, int, int, int, text, text, text, boolean), public.pl_context(),
  public.pl_part_save(bigint, bigint, uuid, text, date), public.pl_part_remove(bigint), public.pl_carry(bigint), public.pl_finalise(bigint, text, text, uuid[]),
  public.pl_report(bigint, text, text), public.pl_team_task(bigint, uuid, text, date), public.pl_share(bigint, bigint),
  public.pl_chat_post(bigint, text), public.pl_chat_remove(bigint), public.ny_planning() from public, anon;
grant execute on function public.pl_series_save(bigint, text, int, text, int, int, int, text, text, text, boolean), public.pl_context(),
  public.pl_part_save(bigint, bigint, uuid, text, date), public.pl_part_remove(bigint), public.pl_carry(bigint), public.pl_finalise(bigint, text, text, uuid[]),
  public.pl_report(bigint, text, text), public.pl_team_task(bigint, uuid, text, date), public.pl_share(bigint, bigint),
  public.pl_chat_post(bigint, text), public.pl_chat_remove(bigint), public.ny_planning() to authenticated;

commit;
