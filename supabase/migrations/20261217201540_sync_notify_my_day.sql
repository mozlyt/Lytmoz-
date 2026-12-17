-- Sync layer: the apps tell people when work reaches them, and each person gets one "My Day" view.
-- Additive. Nothing existing changes behaviour: notifications are written after the work is saved, and a failed
-- notification never blocks the work (it is skipped with a warning). Nobody is notified about their own action.
-- Only the owner and active staff receive notifications; clients never do (they are not HQ users).

alter table public.hq_notifications add column if not exists link text
  check (link is null or link ~ '^[a-z0-9_-]{1,40}(:[a-z0-9_-]{1,40})?$');
comment on column public.hq_notifications.link is 'HQ screen the notification opens (an app key such as hd, learning or timeoff). Set by the sync layer.';

-- Internal: write one notification. Not callable by any signed-in user directly; only by the triggers below.
create or replace function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text default null, priority_ text default 'normal')
returns void language plpgsql security definer set search_path to '' as $$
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
end $$;

-- One trigger function for every app that hands work to a person.
create or replace function public.nc_on_work() returns trigger language plpgsql security definer set search_path to '' as $$
declare t text; d text;
begin
  begin
    if tg_table_name = 'wr_cards' then
      if new.assigned_to is not null and (tg_op = 'INSERT' or new.assigned_to is distinct from old.assigned_to) then
        perform public.nc_notify(new.assigned_to, 'New work: ' || coalesce(new.title, 'a connected work card'),
          'Assigned to you' || coalesce(' · due ' || to_char(new.due_at at time zone 'Africa/Accra', 'DD Mon HH24:MI'), '') || '.', 'Connected work', null,
          case when coalesce(new.escalation, 0) > 0 then 'high' else 'normal' end);
      end if;
    elsif tg_table_name = 'support_tickets' then
      if new.assignee is not null and (tg_op = 'INSERT' or new.assignee is distinct from old.assignee) then
        perform public.nc_notify(new.assignee, 'Ticket assigned: ' || new.subject, 'A Helpdesk ticket is now yours (' || new.priority || ' priority).', 'Helpdesk', 'hd',
          case when new.priority in ('high','urgent') then 'high' else 'normal' end);
      end if;
    elsif tg_table_name = 'work_items' then
      if new.assignee is not null and (tg_op = 'INSERT' or new.assignee is distinct from old.assignee) then
        perform public.nc_notify(new.assignee, 'Task assigned: ' || new.title, coalesce('Due ' || to_char(new.due_on, 'DD Mon YYYY') || '.', 'No due date.'), 'My Tasks', null);
      end if;
      if tg_op = 'UPDATE' and new.status is distinct from old.status then
        if new.status = 'submitted' then
          perform public.nc_notify(coalesce(new.reviewer, new.assigned_by), 'Work to review: ' || new.title, 'Submitted for your review.', 'My Tasks', null);
        elsif new.status in ('approved', 'returned') then
          perform public.nc_notify(new.assignee, case when new.status = 'approved' then 'Work approved: ' else 'Work returned: ' end || new.title,
            case when new.status = 'approved' then 'Your work was approved.' else 'Your work was returned with changes to make.' end, 'My Tasks', null);
        end if;
      end if;
    elsif tg_table_name = 'team_tasks' then
      if new.assignee is not null and (tg_op = 'INSERT' or new.assignee is distinct from old.assignee) then
        perform public.nc_notify(new.assignee, 'Team task: ' || new.title, coalesce('Due ' || to_char(new.due_on, 'DD Mon YYYY') || '.', 'No due date.'), 'Team tasks', null);
      end if;
    elsif tg_table_name = 'leave_requests' then
      if tg_op = 'UPDATE' and new.status is distinct from old.status and new.status in ('approved', 'declined') then
        perform public.nc_notify(new.profile_id, 'Time off ' || new.status, to_char(new.starts_on, 'DD Mon') || ' to ' || to_char(new.ends_on, 'DD Mon YYYY')
          || coalesce(' · ' || nullif(new.decision_note, ''), '') || '.', 'Time Off', 'timeoff');
      end if;
    elsif tg_table_name = 'learning_enrollments' then
      if tg_op = 'INSERT' then
        select title into t from public.learning_courses where id = new.course_id;
        perform public.nc_notify(new.profile_id, 'Training assigned: ' || coalesce(t, 'a programme'), coalesce('Due ' || to_char(new.due_on, 'DD Mon YYYY') || '.', 'No due date.'), 'Learning & Skills', 'learning');
      end if;
    elsif tg_table_name = 'attendance_shifts' then
      if tg_op = 'INSERT' and new.active then
        d := (array['Sundays','Mondays','Tuesdays','Wednesdays','Thursdays','Fridays','Saturdays'])[new.weekday + 1];
        perform public.nc_notify(new.profile_id, 'Shift scheduled: ' || new.title, d || ', ' || to_char(new.starts_at, 'HH24:MI') || '–' || to_char(new.ends_at, 'HH24:MI') || ', from ' || to_char(new.effective_from, 'DD Mon YYYY') || '.', 'Attendance & Shifts', 'attendance');
      end if;
    elsif tg_table_name = 'appointment_attendees' then
      if tg_op = 'INSERT' then
        select title || ' · ' || to_char(starts_at at time zone 'Africa/Accra', 'Dy DD Mon HH24:MI') into t from public.appointments where id = new.appointment_id;
        perform public.nc_notify(new.profile_id, 'Meeting: ' || coalesce(t, 'you were invited'), 'You were added to this meeting.', 'Appointments', 'ap');
      end if;
    end if;
  exception when others then
    raise warning 'Notification skipped (%): %', tg_table_name, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists nc_on_work on public.wr_cards;
create trigger nc_on_work after insert or update of assigned_to on public.wr_cards for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.support_tickets;
create trigger nc_on_work after insert or update of assignee on public.support_tickets for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.work_items;
create trigger nc_on_work after insert or update of assignee, status on public.work_items for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.team_tasks;
create trigger nc_on_work after insert or update of assignee on public.team_tasks for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.leave_requests;
create trigger nc_on_work after update of status on public.leave_requests for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.learning_enrollments;
create trigger nc_on_work after insert on public.learning_enrollments for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.attendance_shifts;
create trigger nc_on_work after insert on public.attendance_shifts for each row execute function public.nc_on_work();
drop trigger if exists nc_on_work on public.appointment_attendees;
create trigger nc_on_work after insert on public.appointment_attendees for each row execute function public.nc_on_work();

-- The inbox now carries the screen each notification opens.
create or replace function public.nc_context() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare can_manage boolean:=public.is_admin() or public.has_permission('notifications.manage');
begin
 if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 -- Every active staff member and the owner reads their own inbox; publishing still needs notifications.manage (Wave 1 fix).
 return jsonb_build_object(
  'can_manage',can_manage,
  'notifications',(select coalesce(jsonb_agg(jsonb_build_object('id',n.id,'title',n.title,'body',n.body,'category',n.category,'priority',n.priority,'source_app',n.source_app,'link',n.link,'created_at',n.created_at,'read_at',n.read_at,'archived_at',n.archived_at) order by n.created_at desc),'[]'::jsonb) from (select * from public.hq_notifications where recipient_id=auth.uid() order by created_at desc limit 250)n),
  'events',(select coalesce(jsonb_agg(jsonb_build_object('event_type',e.event_type,'created_at',e.created_at) order by e.created_at desc),'[]'::jsonb) from (select * from public.hq_notification_events where recipient_id=auth.uid() order by created_at desc limit 50)e)
 );
end $$;

-- My Day: everything waiting for the signed-in person, from every app, in one call. Reads only their own work.
create or replace function public.my_day() returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); today date := (now() at time zone 'Africa/Accra')::date;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'today', today,
    'unread', (select count(*) from public.hq_notifications where recipient_id = me and read_at is null and archived_at is null),
    'latest', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'title', n.title, 'source_app', n.source_app, 'link', n.link, 'priority', n.priority, 'created_at', n.created_at) order by n.created_at desc), '[]'::jsonb)
               from (select * from public.hq_notifications where recipient_id = me and read_at is null and archived_at is null order by created_at desc limit 5) n),
    'shift', (select jsonb_build_object('title', s.title, 'starts_at', s.starts_at, 'ends_at', s.ends_at) from public.attendance_shifts s
              where s.profile_id = me and s.active and s.weekday = extract(dow from today)::int and today >= s.effective_from
                and (s.effective_until is null or today <= s.effective_until) order by s.starts_at limit 1),
    'attendance', (select jsonb_build_object('check_in_at', a.check_in_at, 'check_out_at', a.check_out_at, 'status', a.status)
                   from public.attendance_records a where a.profile_id = me and a.work_date = today),
    'counts', jsonb_build_object(
      'connected', (select count(*) from public.wr_cards where assigned_to = me and open),
      'tickets', (select count(*) from public.support_tickets where assignee = me and status in ('new', 'open')),
      'tasks', (select count(*) from public.work_items where assignee = me and status in ('assigned', 'in_progress', 'returned'))
             + (select count(*) from public.team_tasks where assignee = me and status in ('todo', 'doing')),
      'reviews', (select count(*) from public.work_items where reviewer = me and status = 'submitted'),
      'todos', (select count(*) from public.todos where owner = me and not done and due_on <= today),
      'learning', (select count(*) from public.learning_enrollments where profile_id = me and status in ('assigned', 'in_progress'))),
    'next', (select coalesce(jsonb_agg(q.x order by q.x->>'at' nulls last), '[]'::jsonb) from (select u.x from (
        select jsonb_build_object('kind', 'Task', 'title', w.title, 'at', w.due_on::text, 'link', null) x from public.work_items w
          where w.assignee = me and w.status in ('assigned', 'in_progress', 'returned') and w.due_on is not null
        union all select jsonb_build_object('kind', 'Team task', 'title', t.title, 'at', t.due_on::text, 'link', null) from public.team_tasks t
          where t.assignee = me and t.status in ('todo', 'doing') and t.due_on is not null
        union all select jsonb_build_object('kind', 'Connected work', 'title', c.title, 'at', (c.due_at at time zone 'Africa/Accra')::date::text, 'link', null) from public.wr_cards c
          where c.assigned_to = me and c.open and c.due_at is not null
        union all select jsonb_build_object('kind', 'Training', 'title', lc.title, 'at', e.due_on::text, 'link', 'learning') from public.learning_enrollments e
          join public.learning_courses lc on lc.id = e.course_id where e.profile_id = me and e.status in ('assigned', 'in_progress') and e.due_on is not null
        union all select jsonb_build_object('kind', 'Meeting', 'title', ap.title, 'at', (ap.starts_at at time zone 'Africa/Accra')::date::text, 'link', 'ap') from public.appointments ap
          where (ap.organizer = me or exists (select 1 from public.appointment_attendees aa where aa.appointment_id = ap.id and aa.profile_id = me))
            and ap.starts_at >= now() and ap.starts_at < now() + interval '7 days' and coalesce(ap.status, '') not in ('cancelled')
        ) u order by u.x->>'at' nulls last limit 8) q),
    'leave_next', (select jsonb_build_object('starts_on', l.starts_on, 'ends_on', l.ends_on) from public.leave_requests l
                   where l.profile_id = me and l.status = 'approved' and l.ends_on >= today order by l.starts_on limit 1)
  );
end $$;

revoke all on function public.nc_notify(uuid, text, text, text, text, text), public.nc_on_work() from public, anon, authenticated;
revoke all on function public.my_day(), public.nc_context() from public, anon;
grant execute on function public.my_day(), public.nc_context() to authenticated;
