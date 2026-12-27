-- Leadership routines and the weekly safety check, 27 Dec 2026 (builds on 20261227180000_position_routines).
-- 1. Daily and weekly routines for the leadership positions: CEO, COO, Head of Business Development, Head of
--    Technology, Head of Finance & Administration, Department Head, Team Leader and Project Manager, plus the few
--    ordinary (non-sensitive) rights the steps open: meetings, orders, websites, projects, giving out work. Money, pay,
--    staff records, invitations and settings stay with the owner. A count shows only where the person holds the right.
-- 2. Two new counts: "approvals" (what waits for the person's yes) and "team_open" (steps their team has not ticked).
-- 3. A leader's team: people who report to them, members of a department they head and of a team they lead.
--    my_team_today() shows a leader only their own team's progress, never the whole company.
-- 4. The owner's weekly safety check on the Owner's desk (Mondays): who holds sensitive rights, trusted admins,
--    who joined or left, changes by others to access and settings, invitations waiting, whether trusted admins must
--    use a sign-in code, and when the last access review was done. It only reads and opens the right screen.

begin;

alter table public.position_routine_steps drop constraint position_routine_steps_counter_check;
alter table public.position_routine_steps add constraint position_routine_steps_counter_check check (counter is null or counter in (
  'my_tasks','to_review','alerts','learning','inbox','chats','orders','bookings','franchise','consultations','leads_due','candidates','posts','designs',
  'approvals','team_open'));

-- A leader's team today (not themselves).
create or replace function public.routine_team(who uuid)
 returns setof uuid language sql stable security definer set search_path to '' as $$
 select distinct x.pid from (
   select s.profile_id pid from public.staff s where s.reports_to = who
   union select m.profile_id from public.department_members m where m.reports_to = who
   union select m.profile_id from public.department_members m join public.departments d on d.id = m.department_id and d.is_active where d.head = who
   union select tm.profile_id from public.team_members tm join public.teams t on t.id = tm.team_id and t.is_active where t.leader = who
 ) x join public.staff s on s.profile_id = x.pid and s.status = 'active'
 where x.pid <> who $$;
revoke all on function public.routine_team(uuid) from public, anon, authenticated;

-- Each person's progress today and over the last 7 days (shared by Team today and My team today).
create or replace function public.routine_people(people uuid[])
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); res jsonb;
begin
  with ppl as (
    select pr.id who, coalesce(nullif(pr.name, ''), pr.email, 'Staff') as name, array(select public.routine_positions(pr.id)) poss
      from public.profiles pr where pr.id = any (people)),
  days as (select (d - g)::date as on_day from generate_series(0, 6) g),
  due as (
    select distinct on (pe.who, dy.on_day, lower(btrim(st.title)), coalesce(st.app, '')) pe.who, dy.on_day, st.id step_id, st.title, st.part
      from ppl pe cross join days dy
      join public.position_routine_steps st on st.active and st.position_id = any (pe.poss) and extract(dow from dy.on_day)::smallint = any (st.days)
                                         and (st.created_at at time zone 'Africa/Accra')::date <= dy.on_day
      join public.positions p on p.id = st.position_id
     order by pe.who, dy.on_day, lower(btrim(st.title)), coalesce(st.app, ''), p.level, st.sort, st.id),
  scored as (
    select du.*, exists (select 1 from public.routine_ticks t where t.profile_id = du.who and t.day = du.on_day and t.step_id = du.step_id) done from due du)
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', pe.who, 'name', pe.name,
      'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id = any (pe.poss)),
      'due', (select count(*) from scored x where x.who = pe.who and x.on_day = d),
      'done', (select count(*) from scored x where x.who = pe.who and x.on_day = d and x.done),
      'open', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title, 'part', x.part) order by case x.part when 'morning' then 0 when 'day' then 1 else 2 end), '[]'::jsonb)
                 from scored x where x.who = pe.who and x.on_day = d and not x.done),
      'last_tick', (select max(t.done_at) from public.routine_ticks t where t.profile_id = pe.who),
      'week', (select coalesce(jsonb_agg(jsonb_build_object('day', dy.on_day,
                 'due', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day),
                 'done', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day and x.done)) order by dy.on_day), '[]'::jsonb) from days dy))
      order by pe.name), '[]'::jsonb)
    into res from ppl pe where cardinality(pe.poss) > 0;
  return res;
end $$;
revoke all on function public.routine_people(uuid[]) from public, anon, authenticated;

create or replace function public.team_today()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.gov_has_capability('people')) then raise exception 'Only the owner can see Team today.' using errcode = '42501'; end if;
  return jsonb_build_object('day', public.owner_desk_today(), 'as_of', now(),
    'people', public.routine_people(array(select s.profile_id from public.staff s where s.status = 'active')),
    'routines', (select count(distinct position_id) from public.position_routine_steps where active));
end $$;

-- A leader's own team, for their workspace. Empty for someone who leads nobody.
create or replace function public.my_team_today()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return jsonb_build_object('day', public.owner_desk_today(), 'as_of', now(), 'people', public.routine_people(array(select public.routine_team(me))));
end $$;
revoke all on function public.my_team_today() from public, anon;
grant execute on function public.my_team_today() to authenticated;

-- The two new counts. Everything else is as before.
create or replace function public.routine_count(key text, who uuid)
 returns integer language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); n bigint := 0; t jsonb;
begin
  case key
    when 'my_tasks' then
      n := (select count(*) from public.work_items where assignee = who and status in ('assigned', 'in_progress', 'returned'))
         + (select count(*) from public.team_tasks where assignee = who and status in ('todo', 'doing'));
    when 'to_review' then n := (select count(*) from public.work_items where reviewer = who and status = 'submitted');
    when 'alerts' then n := (select count(*) from public.hq_notifications where recipient_id = who and read_at is null and archived_at is null);
    when 'learning' then n := (select count(*) from public.learning_enrollments where profile_id = who and status in ('assigned', 'in_progress'));
    when 'inbox' then n := (select count(*) from public.hq_mail_convs v where v.status = 'open'
                              and (public.mail_can('read') or (v.alias_id is not null and public.mail_alias_member(v.alias_id))));
    when 'chats' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is null
                              and (public.bz_part_kind(w.business, w.part)).app_no = 15)
                         + (select count(*) from public.chat_ai_chats a where a.person);
    when 'orders' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is null
                               and (public.bz_part_kind(w.business, w.part)).app_no = 19);
    when 'bookings' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is null
                                 and (public.bz_part_kind(w.business, w.part)).app_no = 13);
    when 'franchise' then n := (select count(*) from public.wr_cards w where w.open and w.account_ref is not null);
    when 'consultations' then n := (select count(*) from public.leads where status = 'new');
    when 'leads_due' then n := (select count(*) from public.crm_lead_details c where c.assigned_to = who and c.stage not in ('won', 'lost')
                                  and c.next_action_at is not null and (c.next_action_at at time zone 'Africa/Accra')::date <= d);
    when 'candidates' then n := (select count(*) from public.hq_candidates where closed_at is null and purged_at is null and stage in ('applied', 'screening'));
    when 'posts' then n := (select count(*) from public.social_media_posts where status in ('draft', 'review'));
    when 'designs' then n := (select count(*) from public.design_items where binned_at is null and status = 'submitted');
    when 'approvals' then n := coalesce(json_array_length(public.apv_inbox() -> 'items'), 0);  -- the signed-in person's own approvals
    when 'team_open' then
      t := public.routine_people(array(select public.routine_team(who)));
      n := coalesce((select sum((p->>'due')::int - (p->>'done')::int) from jsonb_array_elements(t) p), 0);
    else n := 0;
  end case;
  return n::integer;
end $$;
revoke all on function public.routine_count(text, uuid) from public, anon, authenticated;

-- ---------- The owner's weekly safety check ----------
create or replace function public.owner_desk_steps()
 returns text[] language sql immutable set search_path to '' as $$
 select array['bell','sales','bookings','inbox','franchise','evening_bell','tomorrow','safety']::text[] $$;

create or replace function public.owner_safety_check()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); week timestamptz := now() - interval '7 days'; sens jsonb;
begin
  if not public.is_admin() then raise exception 'Only the owner has the safety check.' using errcode = '42501'; end if;
  with holders as (
    select a.profile_id pid from public.permission_grants g
      join public.org_permissions k on k.key = g.permission and k.sensitivity = 'sensitive'
      join public.position_assignments a on a.position_id = g.position_id
       and (a.starts_on is null or a.starts_on <= d) and (a.ends_on is null or a.ends_on >= d)
     where not g.deny and (g.expires_at is null or g.expires_at > now())
    union
    select g.profile_id from public.permission_grants g join public.org_permissions k on k.key = g.permission and k.sensitivity = 'sensitive'
     where g.profile_id is not null and not g.deny and (g.expires_at is null or g.expires_at > now())
    union
    select r.profile_id from public.gov_admin_roles r where r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at)
  select coalesce(jsonb_agg(coalesce(nullif(pr.name, ''), pr.email) order by pr.name), '[]'::jsonb) into sens
    from holders h join public.staff s on s.profile_id = h.pid and s.status = 'active' join public.profiles pr on pr.id = h.pid;
  return jsonb_build_object(
    'day', d, 'as_of', now(),
    'sensitive_people', sens,
    'admins', (select count(*) from public.gov_admin_roles r where r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at),
    'joined', (select count(*) from public.staff s where s.added_at >= week),
    'left', (select count(*) from public.staff s where s.status <> 'active' and s.status_at >= week),
    'changes', (select count(*) from public.activity_logs l where l.created_at >= week and l.actor is distinct from me
                  and l.table_name in ('permission_grants','position_assignments','staff','gov_admin_roles','positions','position_routine_steps',
                                       'org_settings','owner_security','gov_policy','staff_invites','department_members','teams')),
    'invites', (select count(*) from public.staff_invites i where i.status = 'pending' and (i.expires_at is null or i.expires_at > now())),
    'admin_code_rule', coalesce((select p.require_admin_code from public.gov_policy p where p.id = 1), false),
    'last_review', (select max(r.finished_at) from public.gov_access_reviews r),
    'last_done', (select max(o.day) from public.owner_desk_days o where o.owner = me and 'safety' = any (o.ticks)));
end $$;
revoke all on function public.owner_safety_check() from public, anon;
grant execute on function public.owner_safety_check() to authenticated;

-- ---------- Leadership routines (practice on MOZLYT and Lytmoz's own work until a paying client comes) ----------
create temporary table _r (code text, part text, days smallint[], sort int, title text, hint text, app text, counter text) on commit drop;
insert into _r values
 -- CEO
 ('ceo','morning','{1,2,3,4,5,6}',1,'Clear what waits for your yes','Approve or answer each request, so your team is never stuck waiting on you.','av','approvals'),
 ('ceo','morning','{1,2,3,4,5,6}',2,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('ceo','day','{1,2,3,4,5,6}',3,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('ceo','day','{1,2,3,4,5,6}',4,'Look at the company figures','Clients, projects, income and what is due. Note anything that needs a decision.','reports',null),
 ('ceo','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('ceo','morning','{1}',6,'Run the Monday planning meeting','15 minutes with the heads: last week, this week''s three goals, and who does what.','meetings',null),
 ('ceo','evening','{5}',7,'Weekly summary to the owner','Send the owner five lines in Messages: wins, problems, money, people, next week''s focus.','ws:chat',null),
 -- COO
 ('coo','morning','{1,2,3,4,5,6}',1,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('coo','morning','{0,1,2,3,4,5,6}',2,'Check orders are moving','Make sure new MOZLYT orders are confirmed before they turn overdue.','sl','orders'),
 ('coo','morning','{1,2,3,4,5,6}',3,'Clear what waits for your yes','Approve or answer each request, so work keeps moving.','av','approvals'),
 ('coo','day','{1,2,3,4,5,6}',4,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('coo','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('coo','morning','{1}',6,'Plan the week''s operations','Agree each section''s main job for the week with its head.','meetings',null),
 ('coo','evening','{5}',7,'Weekly operations note to the owner','Send the owner three lines in Messages: what ran well, what was late, what to fix.','ws:chat',null),
 -- Head of Business Development
 ('bizdev_head','morning','{1,2,3,4,5,6}',1,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('bizdev_head','morning','{1,2,3,4,5,6}',2,'Answer new consultations','Make sure each new website request is contacted the same day.','leads','consultations'),
 ('bizdev_head','day','{1,2,3,4,5,6}',3,'Follow up open leads','Call or message each lead whose follow-up is due.','leads','leads_due'),
 ('bizdev_head','day','{1,2,3,4,5,6}',4,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('bizdev_head','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('bizdev_head','evening','{5}',6,'Weekly sales summary to the owner','Send the owner three lines in Messages: new leads, clients won, what buyers asked for.','ws:chat',null),
 -- Head of Technology
 ('tech_manager','morning','{1,2,3,4,5,6}',1,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('tech_manager','morning','{1,2,3,4,5,6}',2,'Read new change requests','Decide who builds each one and by when.','requests',null),
 ('tech_manager','day','{1,2,3,4,5,6}',3,'Review submitted work','Check each build works on a phone before you approve it.','ws:work','to_review'),
 ('tech_manager','day','{1,2,3,4,5,6}',4,'Check the websites are up','Open each client and Lytmoz site in Website Builder and fix anything broken.','wb',null),
 ('tech_manager','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('tech_manager','evening','{5}',6,'Weekly tech note to the owner','Send the owner three lines in Messages: what shipped, what broke, what is next.','ws:chat',null),
 -- Head of Finance & Administration
 ('finance_manager','morning','{1,2,3,4,5,6}',1,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('finance_manager','morning','{1,2,3,4,5,6}',2,'Check reported payments','Compare each payment a client reported with the money received, and tell the owner about any that do not match.','payments',null),
 ('finance_manager','day','{1,2,3,4,5,6}',3,'Check expenses','Look at expenses recorded today and ask for a receipt where one is missing.','expenses',null),
 ('finance_manager','day','{1,2,3,4,5,6}',4,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('finance_manager','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('finance_manager','evening','{5}',6,'Weekly money summary to the owner','Send the owner three lines in Messages: money in, money out, what is overdue.','ws:chat',null),
 -- Department Head
 ('dept_head','morning','{1,2,3,4,5,6}',1,'Check your department today','See who is behind on their routine and help them first.',null,'team_open'),
 ('dept_head','morning','{1,2,3,4,5,6}',2,'Clear your alerts','Read new alerts and answer anything that waits for you.','notifications','alerts'),
 ('dept_head','day','{1,2,3,4,5,6}',3,'Review your department''s work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('dept_head','evening','{1,2,3,4,5,6}',4,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('dept_head','morning','{1}',5,'Plan the week with your department','Post the week''s three goals in the Department Room.','ws:messages',null),
 ('dept_head','evening','{5}',6,'Weekly department note to the owner','Send the owner three lines in Messages: done, late, and help needed.','ws:chat',null),
 -- Team Leader
 ('team_lead','morning','{1,2,3,4,5,6}',1,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('team_lead','morning','{1,2,3,4,5,6}',2,'Give each person their task for the day','Make sure everyone on your team knows their first job.','ws:work',null),
 ('team_lead','day','{1,2,3,4,5,6}',3,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('team_lead','evening','{1,2,3,4,5,6}',4,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('team_lead','evening','{5}',5,'Weekly team note to your head','Send your head three lines in Messages: done, late, and help needed.','ws:chat',null),
 -- Project Manager
 ('project_manager','morning','{1,2,3,4,5,6}',1,'Check project deadlines','Open each project and move anything that is at risk of being late.','pt',null),
 ('project_manager','morning','{1,2,3,4,5,6}',2,'Check your team today','See who is behind on their routine and help them first.',null,'team_open'),
 ('project_manager','day','{1,2,3,4,5,6}',3,'Client change requests','Agree each change with the client and pass it to a builder.','requests',null),
 ('project_manager','day','{1,2,3,4,5,6}',4,'Review submitted work','Approve finished work or return it with what to fix.','ws:work','to_review'),
 ('project_manager','evening','{1,2,3,4,5,6}',5,'Finish or update your tasks','Send finished work for review, with a link, in My Tasks.','ws:work','my_tasks'),
 ('project_manager','evening','{5}',6,'Weekly project update to the owner','Send the owner one line per project in Messages: on time or late, and why.','ws:chat',null);

insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select p.id, r.part, r.days, r.sort, r.title, r.hint, r.app, r.counter from _r r join public.positions p on p.code = r.code
 where not exists (select 1 from public.position_routine_steps x where x.position_id = p.id);

create temporary table _g (code text, perm text) on commit drop;
insert into _g values
 ('ceo','meetings.view'),('ceo','meetings.manage'),
 ('coo','meetings.view'),('coo','meetings.manage'),('coo','orders.manage'),
 ('bizdev_head','meetings.view'),
 ('tech_manager','meetings.view'),('tech_manager','websites.manage'),
 ('finance_manager','meetings.view'),
 ('dept_head','meetings.view'),
 ('team_lead','meetings.view'),('team_lead','work.assign'),
 ('project_manager','meetings.view'),('project_manager','projects.manage'),('project_manager','work.assign');
insert into public.permission_grants (permission, position_id, reason)
select g.perm, p.id, 'Needed for the leadership routine (27 Dec 2026)'
  from _g g join public.positions p on p.code = g.code
  join public.org_permissions k on k.key = g.perm and k.sensitivity <> 'sensitive'
 where not exists (select 1 from public.permission_grants x where x.position_id = p.id and x.permission = g.perm);

commit;
