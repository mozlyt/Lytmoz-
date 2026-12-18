-- Wave A, release 2: App 70 Meetings & Video and App 72 Workflow Automation (owner approved the Wave A spec, 18 Dec 2026).
-- Rebuilt from drafts #102 and #104 on current main:
--  * 70: meetings with agenda, attendees, minutes, decisions and follow-up actions. Each meeting gets a free Jitsi link
--    (or a pasted https link) and shows in Calendar; staff attendees are told; each follow-up action becomes a task
--    (work item) for an attendee, who is notified and sees it in My Day. Attendees see their own meetings.
--  * 72: "when this happens, do that" rules. Real actions: notify a person, create a task, and assign a lead or ticket
--    to someone with access. A rule is drafted, then switched on only after someone other than its author approves it.
--    A runner checks enabled rules every 15 minutes; each match fires once per rule and every firing is recorded.
--    "Test" shows what a rule would do without doing it.
begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('meetings.view','See all meeting records and outcomes',70,'normal'),
 ('meetings.manage','Create and run meetings, minutes and follow-up actions',70,'normal'),
 ('workflow.manage','Draft and test workflow rules',72,'normal'),
 ('workflow.approve','Switch workflow rules on or off',72,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- ======================================================================= App 70
create table public.hq_meetings(
 id bigint generated always as identity primary key,
 title text not null check (char_length(btrim(title)) between 2 and 160),
 purpose text not null default '' check (char_length(purpose) <= 1000),
 starts_at timestamptz not null, ends_at timestamptz not null,
 location text not null default '' check (char_length(location) <= 240),
 video text not null default 'jitsi' check (video in ('jitsi','link','none')),
 meeting_url text not null default '' check (meeting_url = '' or (meeting_url ~ '^https://[^[:space:]]+$' and char_length(meeting_url) <= 1000)),
 status text not null default 'scheduled' check (status in ('scheduled','completed','cancelled')),
 agenda text not null default '' check (char_length(agenda) <= 10000),
 minutes text not null default '' check (char_length(minutes) <= 20000),
 decisions text not null default '' check (char_length(decisions) <= 10000),
 calendar_event_id uuid references public.hq_calendar_events(id) on delete set null,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (ends_at > starts_at));
create index hq_meetings_start_idx on public.hq_meetings(starts_at desc);

create table public.hq_meeting_attendees(
 id bigint generated always as identity primary key,
 meeting_id bigint not null references public.hq_meetings(id) on delete cascade,
 profile_id uuid references public.profiles(id) on delete set null,
 name text not null check (char_length(btrim(name)) between 2 and 160),
 email text not null default '' check (char_length(email) <= 254),
 attendance text not null default 'invited' check (attendance in ('invited','attended','absent')),
 unique (meeting_id, profile_id));
create index hq_meeting_attendees_profile_idx on public.hq_meeting_attendees(profile_id);

create table public.hq_meeting_actions(
 id bigint generated always as identity primary key,
 meeting_id bigint not null references public.hq_meetings(id) on delete restrict,
 title text not null check (char_length(btrim(title)) between 2 and 160),
 owner_id uuid not null references public.profiles(id),
 due_on date,
 work_item_id bigint references public.work_items(id) on delete set null,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now());

create table public.hq_meeting_events(
 id bigint generated always as identity primary key,
 meeting_id bigint references public.hq_meetings(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_meeting_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Meeting history cannot be changed.'; end $$;
create trigger hq_meeting_events_immutable before update or delete on public.hq_meeting_events for each row execute function public.hq_meeting_events_immutable();

alter table public.hq_meetings enable row level security;
alter table public.hq_meeting_attendees enable row level security;
alter table public.hq_meeting_actions enable row level security;
alter table public.hq_meeting_events enable row level security;
revoke all on public.hq_meetings, public.hq_meeting_attendees, public.hq_meeting_actions, public.hq_meeting_events from public, anon, authenticated;
revoke all on sequence public.hq_meetings_id_seq, public.hq_meeting_attendees_id_seq, public.hq_meeting_actions_id_seq, public.hq_meeting_events_id_seq from public, anon, authenticated;

create or replace function public.mt_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('meetings.view') or public.has_permission('meetings.manage')
  when 'manage' then public.has_permission('meetings.manage') else false end)
$$;
-- The meeting's organiser, or anyone with meetings.manage, may change it.
create or replace function public.mt_can_edit(m public.hq_meetings) returns boolean language sql stable security definer set search_path='' as $$
 select public.mt_can('manage') or (public.is_staff() and m.created_by = (select auth.uid()))
$$;

create or replace function public.mt_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); all_ boolean := public.mt_can('view');
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 return jsonb_build_object('me', me, 'can_view_all', all_, 'can_manage', public.mt_can('manage'), 'owner', public.is_admin(),
  'meetings', (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'title',m.title,'purpose',m.purpose,'starts_at',m.starts_at,'ends_at',m.ends_at,'location',m.location,
     'video',m.video,'meeting_url',m.meeting_url,'status',m.status,'agenda',m.agenda,'minutes',m.minutes,'decisions',m.decisions,'in_calendar',m.calendar_event_id is not null,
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

-- An active HQ team member (owner or staff) who can be invited or given a task.
create or replace function public.is_active_staff_profile(p uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.profiles x where x.id=p and (x.role='admin' or (x.role='staff' and exists (select 1 from public.staff s where s.profile_id=p and s.status='active'))))
$$;

create or replace function public.mt_save(meeting_id_ bigint, title_ text, purpose_ text, starts_at_ timestamptz, ends_at_ timestamptz, location_ text, video_ text, meeting_url_ text, agenda_ text, attendees_ uuid[], guests_ jsonb default '[]'::jsonb)
returns bigint language plpgsql security definer set search_path='' as $$
declare me uuid := auth.uid(); m public.hq_meetings; mid bigint; url text; ev uuid; p uuid; g jsonb; is_new boolean := meeting_id_ is null;
begin
 if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode='42501'; end if;
 if is_new and not public.mt_can('manage') then raise exception 'You cannot create meetings.' using errcode='42501'; end if;
 if not is_new then
  select * into m from public.hq_meetings where id=meeting_id_ for update; if not found then raise exception 'Meeting not found.'; end if;
  if not public.mt_can_edit(m) then raise exception 'Only the organiser or a meetings manager can change this meeting.' using errcode='42501'; end if;
  if m.status <> 'scheduled' then raise exception 'This meeting is already %.', m.status; end if;
 end if;
 if char_length(btrim(coalesce(title_,''))) not between 2 and 160 then raise exception 'Enter a title.'; end if;
 if starts_at_ is null or ends_at_ is null or ends_at_ <= starts_at_ then raise exception 'The meeting must end after it starts.'; end if;
 if video_ not in ('jitsi','link','none') then raise exception 'Choose how people join.'; end if;
 if video_ = 'link' and coalesce(meeting_url_,'') !~ '^https://[^[:space:]]+$' then raise exception 'Paste a meeting link that starts with https://'; end if;
 if coalesce(array_length(attendees_,1),0) > 60 then raise exception 'Invite at most 60 people.'; end if;
 foreach p in array coalesce(attendees_,'{}'::uuid[]) loop
  if not public.is_active_staff_profile(p) then raise exception 'Invite only active team members (add others as guests).'; end if;
 end loop;
 url := case when video_ = 'link' then btrim(meeting_url_)
             when video_ = 'jitsi' then case when not is_new and m.video = 'jitsi' and m.meeting_url <> '' then m.meeting_url else 'https://meet.jit.si/Lytmoz-' || substr(replace(gen_random_uuid()::text,'-',''),1,18) end
             else '' end;
 if is_new then
  insert into public.hq_meetings(title,purpose,starts_at,ends_at,location,video,meeting_url,agenda,created_by)
   values (btrim(title_),coalesce(btrim(purpose_),''),starts_at_,ends_at_,coalesce(btrim(location_),''),video_,url,coalesce(agenda_,''),me) returning * into m;
  insert into public.hq_calendar_events(created_by,title,description,starts_at,ends_at,event_type,visibility,location)
   values (me,left(btrim(title_),160),left('Meeting · '||coalesce(nullif(btrim(purpose_),''),'')||case when url<>'' then ' · Join: '||url else '' end,2000),starts_at_,ends_at_,'meeting','organisation',nullif(left(coalesce(btrim(location_),''),300),'')) returning id into ev;
  update public.hq_meetings set calendar_event_id=ev where id=m.id;
 else
  update public.hq_meetings set title=btrim(title_),purpose=coalesce(btrim(purpose_),''),starts_at=starts_at_,ends_at=ends_at_,location=coalesce(btrim(location_),''),video=video_,meeting_url=url,agenda=coalesce(agenda_,''),updated_at=now() where id=m.id;
  update public.hq_calendar_events set title=left(btrim(title_),160),description=left('Meeting · '||coalesce(nullif(btrim(purpose_),''),'')||case when url<>'' then ' · Join: '||url else '' end,2000),starts_at=starts_at_,ends_at=ends_at_,location=nullif(left(coalesce(btrim(location_),''),300),''),updated_at=now() where id=m.calendar_event_id;
 end if;
 mid := m.id;
 -- attendees: staff (notified when newly invited) and guests (name + email, no account)
 delete from public.hq_meeting_attendees where meeting_id=mid and ((profile_id is not null and profile_id <> all(coalesce(attendees_,'{}'::uuid[]))) or profile_id is null);
 foreach p in array coalesce(attendees_,'{}'::uuid[]) loop
  if not exists (select 1 from public.hq_meeting_attendees where meeting_id=mid and profile_id=p) then
   insert into public.hq_meeting_attendees(meeting_id,profile_id,name,email) select mid,p,coalesce(nullif(x.name,''),x.email),coalesce(x.email,'') from public.profiles x where x.id=p;
   perform public.nc_notify(p,'Meeting: '||btrim(title_),to_char(starts_at_ at time zone 'Africa/Accra','Dy DD Mon, HH24:MI')||case when url<>'' then ' · join link in Meetings' else '' end,'Meetings & Video','meetings','normal');
  end if;
 end loop;
 for g in select * from jsonb_array_elements(coalesce(guests_,'[]'::jsonb)) loop
  if char_length(btrim(coalesce(g->>'name',''))) >= 2 then
   insert into public.hq_meeting_attendees(meeting_id,name,email) values (mid,left(btrim(g->>'name'),160),left(coalesce(btrim(g->>'email'),''),254));
  end if;
 end loop;
 insert into public.hq_meeting_events(meeting_id,event_type,detail,actor) values (mid,case when is_new then 'scheduled' else 'updated' end,jsonb_build_object('starts_at',starts_at_,'attendees',coalesce(array_length(attendees_,1),0)),me);
 return mid;
end $$;

create or replace function public.mt_record(meeting_id_ bigint, status_ text, minutes_ text, decisions_ text, attended_ uuid[]) returns bigint language plpgsql security definer set search_path='' as $$
declare m public.hq_meetings;
begin
 select * into m from public.hq_meetings where id=meeting_id_ for update; if not found then raise exception 'Meeting not found.'; end if;
 if not public.mt_can_edit(m) then raise exception 'Only the organiser or a meetings manager can record this meeting.' using errcode='42501'; end if;
 if status_ not in ('completed','cancelled') then raise exception 'Mark the meeting done or cancelled.'; end if;
 if m.status <> 'scheduled' then raise exception 'This meeting is already %.', m.status; end if;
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
 return m.id;
end $$;

-- A follow-up action becomes a task for an attendee: it uses the existing task system, so they are told and see it in My Day.
create or replace function public.mt_action_add(meeting_id_ bigint, title_ text, owner_ uuid, due_on_ date) returns bigint language plpgsql security definer set search_path='' as $$
declare m public.hq_meetings; wid bigint; aid bigint; me uuid := auth.uid(); dep bigint;
begin
 select * into m from public.hq_meetings where id=meeting_id_; if not found then raise exception 'Meeting not found.'; end if;
 if not public.mt_can_edit(m) then raise exception 'Only the organiser or a meetings manager can add follow-up actions.' using errcode='42501'; end if;
 if m.status = 'cancelled' then raise exception 'This meeting was cancelled.'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 2 and 160 then raise exception 'Describe the action.'; end if;
 if not exists (select 1 from public.hq_meeting_attendees where meeting_id=m.id and profile_id=owner_) then raise exception 'Give the action to someone who was invited to this meeting.'; end if;
 if not public.is_active_staff_profile(owner_) then raise exception 'That person is no longer an active team member.'; end if;
 if due_on_ is not null and due_on_ < current_date then raise exception 'The due date is in the past.'; end if;
 select dm.department_id into dep from public.department_members dm where dm.profile_id=owner_ order by dm.added_at limit 1;
 insert into public.work_items(title,instructions,assignee,assigned_by,reviewer,department_id,priority,due_on)
  values (btrim(title_),'From the meeting "'||m.title||'" on '||to_char(m.starts_at at time zone 'Africa/Accra','DD Mon YYYY')||'.',owner_,me,me,dep,'normal',due_on_) returning id into wid;
 insert into public.work_events(item_id,actor,kind,text) values (wid,me,'assigned','Follow-up from meeting: '||m.title);
 insert into public.hq_meeting_actions(meeting_id,title,owner_id,due_on,work_item_id,created_by) values (m.id,btrim(title_),owner_,due_on_,wid,me) returning id into aid;
 insert into public.hq_meeting_events(meeting_id,event_type,detail,actor) values (m.id,'action_added',jsonb_build_object('title',btrim(title_),'owner',owner_),me);
 return aid;
end $$;

-- Needs you: meetings that have ended but were never recorded (organiser and meetings managers).
create or replace function public.ny_meetings() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce((select jsonb_agg(jsonb_build_object('app','Meetings & Video','kind','record','title','Record the meeting: '||m.title,
   'meta','Ended '||to_char(m.ends_at at time zone 'Africa/Accra','DD Mon HH24:MI')||' · minutes and actions','since',m.ends_at,'link','meetings'))
   from public.hq_meetings m where m.status='scheduled' and m.ends_at < now() and (m.created_by=(select auth.uid()) or public.mt_can('manage'))),'[]'::jsonb)
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_meetings',70);

-- ======================================================================= App 72
create table public.hq_workflow_rules(
 id bigint generated always as identity primary key,
 name text not null check (char_length(btrim(name)) between 3 and 120),
 trigger_kind text not null check (trigger_kind in ('work_overdue','expense_waiting','debt_overdue','stock_low','lead_unowned','ticket_waiting')),
 wait_hours int not null default 24 check (wait_hours between 0 and 2160),
 action_kind text not null check (action_kind in ('notify','task','assign')),
 target uuid references public.profiles(id) on delete restrict,
 message text not null default '' check (char_length(message) <= 500),
 status text not null default 'draft' check (status in ('draft','submitted','enabled','paused','archived')),
 created_by uuid not null references public.profiles(id),
 approved_by uuid references public.profiles(id), approved_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 check (action_kind <> 'assign' or trigger_kind in ('lead_unowned','ticket_waiting')),
 check (target is not null));

create table public.hq_workflow_runs(
 id bigint generated always as identity primary key,
 rule_id bigint not null references public.hq_workflow_rules(id) on delete restrict,
 entity text not null,
 outcome text not null check (outcome in ('done','failed')),
 detail text not null default '',
 created_at timestamptz not null default now(),
 unique (rule_id, entity));
create index hq_workflow_runs_created_idx on public.hq_workflow_runs(created_at desc);

create table public.hq_workflow_events(
 id bigint generated always as identity primary key,
 rule_id bigint references public.hq_workflow_rules(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
create or replace function public.hq_workflow_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Workflow history cannot be changed.'; end $$;
create trigger hq_workflow_runs_immutable before update or delete on public.hq_workflow_runs for each row execute function public.hq_workflow_immutable();
create trigger hq_workflow_events_immutable before update or delete on public.hq_workflow_events for each row execute function public.hq_workflow_immutable();

alter table public.hq_workflow_rules enable row level security;
alter table public.hq_workflow_runs enable row level security;
alter table public.hq_workflow_events enable row level security;
revoke all on public.hq_workflow_rules, public.hq_workflow_runs, public.hq_workflow_events from public, anon, authenticated;
revoke all on sequence public.hq_workflow_rules_id_seq, public.hq_workflow_runs_id_seq, public.hq_workflow_events_id_seq from public, anon, authenticated;

create or replace function public.wf_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'manage' then public.has_permission('workflow.manage') or public.has_permission('workflow.approve')
  when 'approve' then public.has_permission('workflow.approve') else false end)
$$;

-- What a rule's trigger matches right now: one row per thing (entity key, label, link).
create or replace function public.wf_matches(r public.hq_workflow_rules) returns table(entity text, label text, ref_id text)
language sql stable security definer set search_path='' as $$
 select 'work:'||w.id, 'Task overdue: '||w.title||' (due '||to_char(w.due_on,'DD Mon')||')', w.id::text from public.work_items w
  where r.trigger_kind='work_overdue' and w.due_on is not null and w.status in ('assigned','in_progress','returned') and w.due_on + (r.wait_hours||' hours')::interval < now()
 union all
 select 'expense:'||e.id, 'Expense waiting: GH₵'||to_char(e.amount,'FM999999990.00')||' · '||e.category, e.id::text from public.exp_expenses e
  where r.trigger_kind='expense_waiting' and e.status='pending' and e.created_at + (r.wait_hours||' hours')::interval < now()
 union all
 select 'debt:'||s.id, 'Debt overdue: '||coalesce((select full_name from public.pos_customers c where c.id=s.customer_id),'customer')||' owes GH₵'||to_char(public.sm_debt_left(s.id),'FM999999990.00'), s.id::text from public.pos_sales s
  where r.trigger_kind='debt_overdue' and s.method='credit' and s.due_date is not null and s.due_date + (r.wait_hours||' hours')::interval < now() and public.sm_debt_left(s.id) > 0.004
 union all
 select 'stock:'||p.id||':'||to_char(now(),'IYYY-IW'), 'Low stock: '||p.name||' ('||k.total||' left)', p.id::text from public.inv_products p join public.sm_stock() k on k.product_id=p.id
  where r.trigger_kind='stock_low' and p.active and k.tracked and k.total <= p.low_stock
 union all
 select 'lead:'||d.lead_id, 'New lead with no owner: '||coalesce(l.name,'lead'), d.lead_id::text from public.crm_lead_details d join public.leads l on l.id=d.lead_id
  where r.trigger_kind='lead_unowned' and d.assigned_to is null and d.stage not in ('won','lost') and l.created_at + (r.wait_hours||' hours')::interval < now()
 union all
 select 'ticket:'||t.id, 'Ticket waiting: '||t.subject, t.id::text from public.support_tickets t
  where r.trigger_kind='ticket_waiting' and t.status in ('new','open') and coalesce(t.needs_reply_since,t.opened_at) + (r.wait_hours||' hours')::interval < now()
    and (r.action_kind <> 'assign' or t.assignee is null)
$$;

-- Carry out one rule on one match. Used by the runner only.
create or replace function public.wf_do(r public.hq_workflow_rules, ent text, lbl text, ref text) returns text language plpgsql security definer set search_path='' as $$
declare wid bigint;
begin
 if r.action_kind = 'notify' then
  perform public.nc_notify(r.target, left(lbl,160), coalesce(nullif(r.message,''),'From workflow rule: '||r.name), 'Workflow Automation',
    case split_part(ent,':',1) when 'work' then null when 'expense' then 'expenses' when 'debt' then 'pos:debts' when 'stock' then 'inventory' when 'lead' then 'leads' when 'ticket' then 'hd' end, 'normal');
  return 'Told the person';
 elsif r.action_kind = 'task' then
  insert into public.work_items(title,instructions,assignee,assigned_by,reviewer,priority,due_on)
   values (left(lbl,160), coalesce(nullif(r.message,''),'Created by workflow rule: '||r.name), r.target, r.created_by, r.approved_by, 'normal', current_date + 1) returning id into wid;
  insert into public.work_events(item_id,actor,kind,text) values (wid,r.approved_by,'assigned','Workflow rule: '||r.name);
  return 'Task '||wid||' created';
 elsif r.action_kind = 'assign' and split_part(ent,':',1) = 'lead' then
  if not public.has_permission_for(r.target,'consultations.manage') then raise exception 'the person no longer has CRM access'; end if;
  update public.crm_lead_details set assigned_to=r.target, updated_at=now() where lead_id=ref::bigint and assigned_to is null;
  return 'Lead given to the person';
 elsif r.action_kind = 'assign' and split_part(ent,':',1) = 'ticket' then
  if not (public.has_permission_for(r.target,'support.reply') or public.has_permission_for(r.target,'helpdesk.manage')) then raise exception 'the person no longer has Helpdesk access'; end if;
  update public.support_tickets set assignee=r.target, updated_at=now() where id=ref::bigint and assignee is null;
  return 'Ticket given to the person';
 end if;
 raise exception 'unknown action';
end $$;

-- The runner: every enabled rule, every new match, once. Called by the scheduler every 15 minutes (and by the owner on demand).
create or replace function public.wf_run() returns int language plpgsql security definer set search_path='' as $$
declare r public.hq_workflow_rules; x record; n int := 0; res text;
begin
 if auth.uid() is not null and not public.wf_can('approve') then raise exception 'You cannot run workflow rules.' using errcode='42501'; end if;
 for r in select * from public.hq_workflow_rules where status='enabled' order by id loop
  for x in select * from public.wf_matches(r) m where not exists (select 1 from public.hq_workflow_runs w where w.rule_id=r.id and w.entity=m.entity) limit 50 loop
   begin
    res := public.wf_do(r, x.entity, x.label, x.ref_id);
    insert into public.hq_workflow_runs(rule_id,entity,outcome,detail) values (r.id,x.entity,'done',left(x.label||' → '||res,500));
    n := n + 1;
   exception when others then
    insert into public.hq_workflow_runs(rule_id,entity,outcome,detail) values (r.id,x.entity,'failed',left(x.label||' → '||sqlerrm,500));
   end;
  end loop;
 end loop;
 return n;
end $$;

create or replace function public.wf_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid();
begin
 if me is null or not public.wf_can('manage') then raise exception 'You cannot open Workflow Automation.' using errcode='42501'; end if;
 return jsonb_build_object('me',me,'can_approve',public.wf_can('approve'),'owner',public.is_admin(),
  'rules',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'trigger_kind',r.trigger_kind,'wait_hours',r.wait_hours,'action_kind',r.action_kind,'target',r.target,
     'target_name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.target),'message',r.message,'status',r.status,
     'by',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.created_by),'created_by',r.created_by,
     'approved_by_name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.approved_by),
     'can_approve', r.status='submitted' and public.wf_can('approve') and r.created_by is distinct from me,
     'fired',(select count(*) from public.hq_workflow_runs w where w.rule_id=r.id and w.outcome='done'),
     'failed',(select count(*) from public.hq_workflow_runs w where w.rule_id=r.id and w.outcome='failed'),
     'last_run',(select max(created_at) from public.hq_workflow_runs w where w.rule_id=r.id),'updated_at',r.updated_at) order by r.id desc),'[]'::jsonb) from public.hq_workflow_rules r),
  'runs',(select coalesce(jsonb_agg(jsonb_build_object('at',w.created_at,'rule',r.name,'outcome',w.outcome,'detail',w.detail) order by w.created_at desc),'[]'::jsonb)
     from (select * from public.hq_workflow_runs order by created_at desc limit 100) w join public.hq_workflow_rules r on r.id=w.rule_id),
  'people',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),
     'crm',public.has_permission_for(p.id,'consultations.manage'),'helpdesk',public.has_permission_for(p.id,'support.reply') or public.has_permission_for(p.id,'helpdesk.manage')) order by p.name),'[]'::jsonb)
     from public.profiles p where p.role in ('admin','staff') and public.is_active_staff_profile(p.id)));
end $$;

create or replace function public.wf_save(rule_id_ bigint, name_ text, trigger_kind_ text, wait_hours_ int, action_kind_ text, target_ uuid, message_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_workflow_rules; rid bigint; me uuid := auth.uid();
begin
 if not public.wf_can('manage') then raise exception 'You cannot draft workflow rules.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 3 and 120 then raise exception 'Name the rule.'; end if;
 if trigger_kind_ not in ('work_overdue','expense_waiting','debt_overdue','stock_low','lead_unowned','ticket_waiting') then raise exception 'Choose when the rule runs.'; end if;
 if action_kind_ not in ('notify','task','assign') then raise exception 'Choose what the rule does.'; end if;
 if action_kind_ = 'assign' and trigger_kind_ not in ('lead_unowned','ticket_waiting') then raise exception 'Only new leads and waiting tickets can be assigned by a rule.'; end if;
 if target_ is null or not public.is_active_staff_profile(target_) then raise exception 'Choose an active team member.'; end if;
 if action_kind_ = 'assign' and trigger_kind_='lead_unowned' and not public.has_permission_for(target_,'consultations.manage') then raise exception 'Leads can only go to someone with CRM access.'; end if;
 if action_kind_ = 'assign' and trigger_kind_='ticket_waiting' and not (public.has_permission_for(target_,'support.reply') or public.has_permission_for(target_,'helpdesk.manage')) then raise exception 'Tickets can only go to someone with Helpdesk access.'; end if;
 if rule_id_ is null then
  insert into public.hq_workflow_rules(name,trigger_kind,wait_hours,action_kind,target,message,created_by) values (btrim(name_),trigger_kind_,coalesce(wait_hours_,24),action_kind_,target_,coalesce(btrim(message_),''),me) returning id into rid;
  insert into public.hq_workflow_events(rule_id,event_type,detail,actor) values (rid,'drafted',jsonb_build_object('trigger',trigger_kind_,'action',action_kind_),me);
 else
  select * into r from public.hq_workflow_rules where id=rule_id_ for update; if not found then raise exception 'Rule not found.'; end if;
  if r.status not in ('draft','paused') then raise exception 'Pause the rule before changing it.'; end if;
  update public.hq_workflow_rules set name=btrim(name_),trigger_kind=trigger_kind_,wait_hours=coalesce(wait_hours_,24),action_kind=action_kind_,target=target_,message=coalesce(btrim(message_),''),
    status='draft',approved_by=null,approved_at=null,created_by=me,updated_at=now() where id=r.id returning id into rid;
  insert into public.hq_workflow_events(rule_id,event_type,detail,actor) values (rid,'changed',jsonb_build_object('trigger',trigger_kind_,'action',action_kind_),me);
 end if;
 return rid;
end $$;

-- Test: what the rule would do right now (nothing is done).
create or replace function public.wf_test(rule_id_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r public.hq_workflow_rules;
begin
 if not public.wf_can('manage') then raise exception 'You cannot test workflow rules.' using errcode='42501'; end if;
 select * into r from public.hq_workflow_rules where id=rule_id_; if not found then raise exception 'Rule not found.'; end if;
 return jsonb_build_object('rule',r.name,'matches',(select coalesce(jsonb_agg(jsonb_build_object('entity',m.entity,'label',m.label,
   'already_done',exists (select 1 from public.hq_workflow_runs w where w.rule_id=r.id and w.entity=m.entity))),'[]'::jsonb) from (select * from public.wf_matches(r) limit 100) m));
end $$;

create or replace function public.wf_set(rule_id_ bigint, status_ text, note_ text default '') returns bigint language plpgsql security definer set search_path='' as $$
declare r public.hq_workflow_rules; me uuid := auth.uid(); who text;
begin
 select * into r from public.hq_workflow_rules where id=rule_id_ for update; if not found then raise exception 'Rule not found.'; end if;
 if status_ = 'submitted' then
  if not public.wf_can('manage') or r.status <> 'draft' then raise exception 'Only a draft can be sent for approval.'; end if;
  update public.hq_workflow_rules set status='submitted', updated_at=now() where id=r.id;
  who := coalesce((select coalesce(nullif(name,''),email) from public.profiles where id=me),'A team member');
  perform public.nc_notify(x.id,'Workflow rule to approve: '||r.name,who||' asks to switch it on.','Workflow Automation','workflow','normal')
   from public.profiles x where x.role in ('admin','staff') and x.id <> me and (x.role='admin' or public.has_permission_for(x.id,'workflow.approve'));
 elsif status_ = 'enabled' then
  if not public.wf_can('approve') then raise exception 'You cannot switch rules on.' using errcode='42501'; end if;
  if r.status = 'submitted' then
   if r.created_by = me then raise exception 'Someone other than the author must approve this rule.'; end if;
   update public.hq_workflow_rules set status='enabled', approved_by=me, approved_at=now(), updated_at=now() where id=r.id;
  elsif r.status = 'paused' and r.approved_by is not null then
   update public.hq_workflow_rules set status='enabled', updated_at=now() where id=r.id;
  else raise exception 'Only a rule waiting for approval, or a paused approved rule, can be switched on.'; end if;
  perform public.nc_notify(r.created_by,'Workflow rule switched on: '||r.name,'It now runs every 15 minutes.','Workflow Automation','workflow','normal');
 elsif status_ = 'draft' then
  if not public.wf_can('approve') or r.status <> 'submitted' then raise exception 'Only a rule waiting for approval can be sent back.'; end if;
  if char_length(btrim(coalesce(note_,''))) < 3 then raise exception 'Say why it is sent back.'; end if;
  update public.hq_workflow_rules set status='draft', updated_at=now() where id=r.id;
  perform public.nc_notify(r.created_by,'Workflow rule sent back: '||r.name,btrim(note_),'Workflow Automation','workflow','normal');
 elsif status_ = 'paused' then
  if not (public.wf_can('approve') or (public.wf_can('manage') and r.created_by = me)) or r.status <> 'enabled' then raise exception 'Only a running rule can be paused.'; end if;
  update public.hq_workflow_rules set status='paused', updated_at=now() where id=r.id;
 elsif status_ = 'archived' then
  if not public.wf_can('manage') or r.status = 'enabled' then raise exception 'Pause the rule before archiving it.'; end if;
  update public.hq_workflow_rules set status='archived', updated_at=now() where id=r.id;
 else raise exception 'Unknown change.'; end if;
 insert into public.hq_workflow_events(rule_id,event_type,detail,actor) values (r.id,status_,jsonb_build_object('note',note_),me);
 return r.id;
end $$;

create or replace function public.ny_workflow() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.wf_can('approve') then coalesce((select jsonb_agg(jsonb_build_object('app','Workflow Automation','kind','decide','title','Approve rule: '||r.name,
   'meta',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=r.created_by),'since',r.updated_at,'link','workflow'))
   from public.hq_workflow_rules r where r.status='submitted' and r.created_by is distinct from (select auth.uid())),'[]'::jsonb)
   || coalesce((select jsonb_agg(jsonb_build_object('app','Workflow Automation','kind','check','title','Rule failed: '||r.name,'meta',w.detail,'since',w.created_at,'link','workflow'))
   from public.hq_workflow_runs w join public.hq_workflow_rules r on r.id=w.rule_id where w.outcome='failed' and w.created_at > now() - interval '3 days'),'[]'::jsonb)
 else '[]'::jsonb end
$$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_workflow',72);

-- The runner every 15 minutes, where the scheduler is available (live). Test copies without it skip this.
do $$ begin
 if exists (select 1 from pg_extension where extname='pg_cron') then
  perform cron.schedule('workflow-run','*/15 * * * *','select public.wf_run()');
 end if;
end $$;

-- ======================================================================= access
revoke all on function public.hq_meeting_events_immutable(), public.hq_workflow_immutable(), public.mt_can(text), public.mt_can_edit(public.hq_meetings),
  public.is_active_staff_profile(uuid), public.ny_meetings(), public.wf_can(text), public.wf_matches(public.hq_workflow_rules),
  public.wf_do(public.hq_workflow_rules,text,text,text), public.ny_workflow() from public, anon, authenticated;
revoke all on function public.mt_context(), public.mt_save(bigint,text,text,timestamptz,timestamptz,text,text,text,text,uuid[],jsonb), public.mt_record(bigint,text,text,text,uuid[]),
  public.mt_action_add(bigint,text,uuid,date), public.wf_context(), public.wf_save(bigint,text,text,int,text,uuid,text), public.wf_test(bigint), public.wf_set(bigint,text,text),
  public.wf_run() from public, anon;
grant execute on function public.mt_context(), public.mt_save(bigint,text,text,timestamptz,timestamptz,text,text,text,text,uuid[],jsonb), public.mt_record(bigint,text,text,text,uuid[]),
  public.mt_action_add(bigint,text,uuid,date), public.wf_context(), public.wf_save(bigint,text,text,int,text,uuid,text), public.wf_test(bigint), public.wf_set(bigint,text,text),
  public.wf_run() to authenticated;
commit;
