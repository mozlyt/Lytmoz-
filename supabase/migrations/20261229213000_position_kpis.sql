-- Position KPIs, 29 Dec 2026: step 1 of the KPI and "My desk" plan (Gemini's 8 blocks, block 8).
-- 1. A built-in KPI library (kpi_library): each KPI is worked out from records HQ already keeps (tasks, routines,
--    emails, chats, orders, bookings, leads, posts, designs, campaigns, applicants, onboarding, training, site checks).
--    KPIs are tied to the data, not to Lytmoz job titles, so any company's copy of HQ can use them.
-- 2. Each position picks its KPIs and sets its own targets (position_kpis). Only the owner, or a position with
--    "structure.manage", changes them, the same rule as routines. A KPI with no target is shown without a colour.
-- 3. my_kpis(): the signed-in person's KPIs for every position they hold today, with the value, the target and
--    good / close / behind. Person KPIs count only their own work; team KPIs count only their own team
--    (routine_team: the people who report to them, their department and their team); company KPIs count everyone.
-- 4. my_team_kpis(): a leader sees each person on their own team with that person's KPIs. Never the whole company.
-- 5. team_kpis(): the owner (or a trusted admin with the People role) sees everyone, for Team today.
-- 6. Starter KPIs for the roles hired first (Customer Service Representative, Sales Representative, Marketing
--    Officer, Software Developer, HR Officer, HR Manager) and the leaders above them (Head of Business
--    Development, Head of Technology, COO, Department Head, Team Leader). Positions are found by code, not id.
-- Everything here only reads and counts. Nothing changes an order, a mail, a lead or a task, and no right is added.

begin;

create table public.kpi_library (
  key text primary key check (key ~ '^[a-z][a-z0-9_]{1,40}$'),
  measure text not null,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  about text not null default '' check (char_length(about) <= 300),
  unit text not null check (unit in ('percent', 'minutes', 'count')),
  better text not null check (better in ('up', 'down')),
  scope text not null check (scope in ('person', 'team', 'company')),
  period text not null check (period in ('today', '7d', '30d', '90d', 'month', 'now')),
  app text check (app is null or app ~ '^[a-z][a-z0-9_-]{0,30}(:[a-z0-9_-]{1,30})?$'),
  default_target numeric,
  sort integer not null default 0
);
alter table public.kpi_library enable row level security;
revoke all on public.kpi_library from anon;
revoke insert, update, delete, truncate on public.kpi_library from authenticated;
grant select on public.kpi_library to authenticated;
create policy "staff read the kpi library" on public.kpi_library for select to authenticated using ((select public.is_staff()));

create table public.position_kpis (
  id bigint generated always as identity primary key,
  position_id bigint not null references public.positions(id) on delete cascade,
  kpi_key text not null references public.kpi_library(key) on delete cascade,
  target numeric check (target is null or target between 0 and 100000),
  sort integer not null default 0,
  active boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  unique (position_id, kpi_key)
);
create index position_kpis_pos on public.position_kpis (position_id, sort);
alter table public.position_kpis enable row level security;
revoke all on public.position_kpis from anon;
grant select, insert, update, delete on public.position_kpis to authenticated;
create policy "staff read position kpis" on public.position_kpis for select to authenticated using ((select public.is_staff()));
create policy "owner adds position kpis" on public.position_kpis for insert to authenticated
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create policy "owner changes position kpis" on public.position_kpis for update to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')))
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create policy "owner removes position kpis" on public.position_kpis for delete to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create trigger log_position_kpis after insert or delete or update on public.position_kpis
  for each row execute function public.log_activity();

insert into public.kpi_library (key, measure, name, about, unit, better, scope, period, app, default_target, sort) values
 ('routine_done', 'routine_done', 'Routine done', 'Share of your routine steps ticked over the last 7 days.', 'percent', 'up', 'person', '7d', null, 85, 10),
 ('tasks_on_time', 'tasks_on_time', 'Tasks on time', 'Tasks approved by their due date in the last 30 days, counting open tasks past their date as late.', 'percent', 'up', 'person', '30d', 'ws:work', 85, 20),
 ('first_time_ok', 'first_time_ok', 'Approved first time', 'Tasks approved in the last 30 days that were never sent back for changes.', 'percent', 'up', 'person', '30d', 'ws:work', 80, 30),
 ('tasks_done_month', 'tasks_done_month', 'Tasks finished this month', 'Tasks of yours approved since the 1st of the month.', 'count', 'up', 'person', 'month', 'ws:work', null, 40),
 ('reviews_fast', 'reviews_fast', 'Work reviewed within 1 day', 'Work sent to you that you approved or sent back within a day, last 30 days.', 'percent', 'up', 'person', '30d', 'ws:work', 90, 50),
 ('reply_minutes', 'reply_minutes', 'First reply to emails', 'Average minutes from a client''s email to your first reply, last 30 days.', 'minutes', 'down', 'person', '30d', 'mail:inbox', 60, 60),
 ('queue_on_time', 'queue_on_time', 'Chats, orders and bookings on time', 'Those you took in the last 30 days that you acted on before they became overdue.', 'percent', 'up', 'person', '30d', 'mail:chats', 95, 70),
 ('convs_done_today', 'convs_done_today', 'Conversations closed today', 'Email conversations you marked done today.', 'count', 'up', 'person', 'today', 'mail:inbox', null, 80),
 ('lead_first_contact', 'lead_first_contact', 'Leads contacted within 1 hour', 'Your leads from the last 30 days with a first call, message or note within an hour.', 'percent', 'up', 'person', '30d', 'leads', 90, 90),
 ('leads_overdue', 'leads_overdue', 'Leads with an overdue next step', 'Your open leads whose next step date has passed.', 'count', 'down', 'person', 'now', 'leads', 0, 100),
 ('won_month', 'won_month', 'Clients won this month', 'Your leads marked won since the 1st of the month.', 'count', 'up', 'person', 'month', 'leads', 2, 110),
 ('win_rate', 'win_rate', 'Win rate', 'Your leads won out of those won or lost in the last 90 days.', 'percent', 'up', 'person', '90d', 'leads', 25, 120),
 ('posts_week', 'posts_week', 'Posts published this week', 'Your social media posts published in the last 7 days.', 'count', 'up', 'person', '7d', 'socialmedia', 5, 130),
 ('designs_month', 'designs_month', 'Designs approved this month', 'Your designs approved since the 1st of the month.', 'count', 'up', 'person', 'month', 'design', 8, 140),
 ('team_tasks_on_time', 'tasks_on_time', 'Team tasks on time', 'Your team''s tasks approved by their due date in the last 30 days.', 'percent', 'up', 'team', '30d', 'ws:work', 85, 200),
 ('team_routine_done', 'routine_done', 'Team routine done', 'Share of your team''s routine steps ticked over the last 7 days.', 'percent', 'up', 'team', '7d', null, 85, 210),
 ('company_tasks_on_time', 'tasks_on_time', 'Company tasks on time', 'Everyone''s tasks approved by their due date in the last 30 days.', 'percent', 'up', 'company', '30d', 'ws:work', 85, 300),
 ('staff_routine_done', 'routine_done', 'Staff routine done', 'Share of everyone''s routine steps ticked over the last 7 days.', 'percent', 'up', 'company', '7d', null, 85, 310),
 ('queue_on_time_all', 'queue_on_time', 'Chats, orders and bookings on time', 'All chats, orders and bookings from the last 30 days acted on before they became overdue.', 'percent', 'up', 'company', '30d', 'mail:chats', 90, 320),
 ('overdue_now', 'overdue_now', 'Overdue right now', 'Chats, orders and bookings open past their due time.', 'count', 'down', 'company', 'now', 'mail:chats', 0, 330),
 ('consult_1day', 'consult_1day', 'Consultations answered within 1 day', 'Consultations from the last 30 days with a first contact or a stage change within a day.', 'percent', 'up', 'company', '30d', 'leads', 100, 340),
 ('company_win_rate', 'win_rate', 'Company win rate', 'Leads won out of those won or lost in the last 90 days.', 'percent', 'up', 'company', '90d', 'leads', 25, 350),
 ('new_leads_month', 'new_leads_month', 'New enquiries this month', 'Consultations and leads received since the 1st of the month.', 'count', 'up', 'company', 'month', 'leads', 20, 360),
 ('campaigns_month', 'campaigns_month', 'Email campaigns sent this month', 'Email campaigns sent since the 1st of the month.', 'count', 'up', 'company', 'month', 'emailmarketing', 2, 370),
 ('sites_up', 'sites_up', 'Checks passing', 'HQ and site health checks that passed in the last 7 days.', 'percent', 'up', 'company', '7d', 'reports', 99, 380),
 ('open_changes_old', 'open_changes_old', 'Change requests open over 5 days', 'Client change requests still open after 5 days.', 'count', 'down', 'company', 'now', 'requests', 0, 390),
 ('applicants_waiting', 'applicants_waiting', 'Applicants waiting over 3 days', 'Applicants still at "applied" after 3 days.', 'count', 'down', 'company', 'now', 'recruitment', 0, 400),
 ('onboarding_done', 'onboarding_done', 'Onboarding finished in 14 days', 'New people who started over 14 days ago with every onboarding step done.', 'percent', 'up', 'company', '90d', 'recruitment', 100, 410),
 ('training_done', 'training_done', 'Training completed', 'Training assigned in the last 90 days that is completed.', 'percent', 'up', 'company', '90d', 'learning', 90, 420);

-- One KPI worked out for a set of people (person and team KPIs) or for everyone (company KPIs).
-- Returns {v: the value, or null when there is nothing to measure yet; n: how many things it was measured on}.
-- people = null means the whole company: every active staff member, and also work nobody has taken yet.
create or replace function public.kpi_calc(measure text, people uuid[])
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); m0 timestamptz; v numeric; n bigint := 0; ok bigint := 0; w jsonb; allp uuid[] := people;
begin
  if allp is null then allp := array(select s.profile_id from public.staff s where s.status = 'active'); end if;
  m0 := (date_trunc('month', d::timestamp) at time zone 'Africa/Accra');
  case measure
    when 'routine_done' then
      w := public.routine_people(allp);
      select coalesce(sum((x ->> 'due')::int), 0), coalesce(sum((x ->> 'done')::int), 0) into n, ok
        from jsonb_array_elements(coalesce(w, '[]'::jsonb)) p, jsonb_array_elements(coalesce(p -> 'week', '[]'::jsonb)) x;
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'tasks_on_time' then
      select count(*), count(*) filter (where w2.status = 'approved' and (w2.due_on is null or (w2.approved_at at time zone 'Africa/Accra')::date <= w2.due_on))
        into n, ok from public.work_items w2
       where w2.assignee = any (allp)
         and ((w2.status = 'approved' and w2.approved_at >= now() - interval '30 days')
           or (w2.status in ('assigned', 'in_progress', 'returned', 'submitted') and w2.due_on < d));
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'first_time_ok' then
      select count(*), count(*) filter (where not exists (select 1 from public.work_events e where e.item_id = w2.id and e.kind = 'returned'))
        into n, ok from public.work_items w2
       where w2.assignee = any (allp) and w2.status = 'approved' and w2.approved_at >= now() - interval '30 days';
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'tasks_done_month' then
      select count(*) into v from public.work_items w2 where w2.assignee = any (allp) and w2.status = 'approved' and w2.approved_at >= m0;
      n := 1;
    when 'reviews_fast' then
      select count(*), count(*) filter (where r.at - coalesce(r.sub, r.at) <= interval '1 day') into n, ok from (
        select e.created_at at, (select max(s.created_at) from public.work_events s where s.item_id = e.item_id and s.kind = 'submitted' and s.created_at <= e.created_at) sub
          from public.work_events e where e.actor = any (allp) and e.kind in ('approved', 'returned') and e.created_at >= now() - interval '30 days') r;
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'reply_minutes' then
      select count(*), round(avg(extract(epoch from (r.out_at - r.in_at)) / 60)) into n, v from (
        select fi.in_at, fo.created_at out_at, fo.sent_by from (
            select m.conv_id, min(m.created_at) in_at from public.hq_mail m
             where m.direction = 'in' and m.conv_id is not null and m.created_at >= now() - interval '30 days' group by m.conv_id) fi
          cross join lateral (select o.created_at, o.sent_by from public.hq_mail o
             where o.conv_id = fi.conv_id and o.direction = 'out' and o.created_at > fi.in_at order by o.created_at limit 1) fo) r
       where r.sent_by = any (allp);
      if n = 0 then v := null; end if;
    when 'queue_on_time' then
      select count(*), count(*) filter (where c.first_action_at is not null and (c.due_at is null or c.first_action_at <= c.due_at)) into n, ok
        from public.wr_cards c
       where c.opened_at >= now() - interval '30 days' and c.account_ref is null
         and (people is null or c.assigned_to = any (people))
         and (c.first_action_at is not null or (c.open and c.due_at < now()));
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'overdue_now' then
      select count(*) into v from public.wr_cards c where c.open and c.account_ref is null and c.due_at < now();
      n := 1;
    when 'convs_done_today' then
      select count(*) into v from public.hq_mail_convs c where c.assigned_to = any (allp) and c.status = 'done'
         and (c.done_at at time zone 'Africa/Accra')::date = d;
      n := 1;
    when 'lead_first_contact' then
      select count(*), count(*) filter (where exists (select 1 from public.crm_lead_activities a where a.lead_id = l.id and a.created_at <= l.created_at + interval '1 hour'))
        into n, ok from public.leads l join public.crm_lead_details c on c.lead_id = l.id
       where c.assigned_to = any (allp) and l.created_at >= now() - interval '30 days' and l.created_at <= now() - interval '1 hour';
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'consult_1day' then
      select count(*), count(*) filter (where exists (select 1 from public.crm_lead_activities a where a.lead_id = l.id and a.created_at <= l.created_at + interval '1 day')
                                          or (c.stage is not null and c.stage <> 'new_prospect' and c.updated_at <= l.created_at + interval '1 day'))
        into n, ok from public.leads l left join public.crm_lead_details c on c.lead_id = l.id
       where l.created_at >= now() - interval '30 days' and l.created_at <= now() - interval '1 day';
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'leads_overdue' then
      select count(*) into v from public.crm_lead_details c where c.assigned_to = any (allp) and c.stage not in ('won', 'lost') and c.next_action_at < now();
      n := 1;
    when 'won_month' then
      select count(*) into v from public.crm_lead_details c where c.assigned_to = any (allp) and c.stage = 'won' and c.updated_at >= m0;
      n := 1;
    when 'win_rate' then
      select count(*), count(*) filter (where c.stage = 'won') into n, ok from public.crm_lead_details c
       where c.stage in ('won', 'lost') and c.updated_at >= now() - interval '90 days' and (people is null or c.assigned_to = any (people));
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'new_leads_month' then
      select count(*) into v from public.leads l where l.created_at >= m0;
      n := 1;
    when 'posts_week' then
      select count(*) into v from public.social_media_posts p
       where p.created_by = any (allp) and (p.status = 'published' or p.publish_status = 'posted')
         and coalesce(p.published_at, p.updated_at) >= now() - interval '7 days';
      n := 1;
    when 'designs_month' then
      select count(*) into v from public.design_items i where i.created_by = any (allp) and i.status = 'approved' and i.binned_at is null and i.reviewed_at >= m0;
      n := 1;
    when 'campaigns_month' then
      select count(*) into v from public.email_marketing_campaigns c where c.status = 'sent' and coalesce(c.finished_at, c.updated_at) >= m0;
      n := 1;
    when 'sites_up' then
      select count(*), count(*) filter (where h.ok) into n, ok from public.hq_health_checks h where h.at >= now() - interval '7 days';
      v := case when n > 0 then round(ok * 1000.0 / n) / 10 end;
    when 'open_changes_old' then
      select count(*) into v from public.change_requests r where r.status = 'open' and r.created_at < now() - interval '5 days';
      n := 1;
    when 'applicants_waiting' then
      select count(*) into v from public.hq_candidates c where c.stage = 'applied' and c.closed_at is null and c.purged_at is null and c.created_at < now() - interval '3 days';
      n := 1;
    when 'onboarding_done' then
      select count(*), count(*) filter (where not exists (select 1 from public.hq_onboarding_items i where i.onboarding_id = o.id and i.done_at is null)
                                          or o.status = 'done') into n, ok
        from public.hq_onboarding o where o.status <> 'cancelled' and o.start_on <= d - 14 and o.start_on > d - 104;
      v := case when n > 0 then round(ok * 100.0 / n) end;
    when 'training_done' then
      select count(*), count(*) filter (where e.status in ('completed', 'waived')) into n, ok
        from public.learning_enrollments e where e.assigned_at >= now() - interval '90 days';
      v := case when n > 0 then round(ok * 100.0 / n) end;
    else raise exception 'Unknown KPI.';
  end case;
  return jsonb_build_object('v', v, 'n', n);
end $$;
revoke all on function public.kpi_calc(text, uuid[]) from public, anon, authenticated;

-- good, close or behind its target (null without a target or a value).
create or replace function public.kpi_state(v numeric, target numeric, better text)
 returns text language sql immutable set search_path to '' as $$
 select case when v is null or target is null then null
   when better = 'up' then case when v >= target then 'good' when v >= target * 0.8 then 'close' else 'behind' end
   else case when v <= target then 'good' when v <= greatest(target * 1.5, target + 1) then 'close' else 'behind' end end $$;

-- The KPIs of the positions a person holds today, each once, with its value for that person.
create or replace function public.kpi_for(who uuid, with_company boolean)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare res jsonb; team uuid[];
begin
  team := array(select public.routine_team(who));
  with picked as (
    select distinct on (pk.kpi_key) pk.kpi_key, pk.target, pk.sort psort, p.level, p.id pid,
           l.key, l.measure, l.name, l.about, l.unit, l.better, l.scope, l.period, l.app
      from public.position_kpis pk join public.positions p on p.id = pk.position_id and p.is_active
      join public.kpi_library l on l.key = pk.kpi_key
     where pk.active and pk.position_id in (select public.routine_positions(who))
       and (with_company or l.scope <> 'company')
     order by pk.kpi_key, p.level, pk.sort),
  valued as (
    select pk.*, public.kpi_calc(pk.measure, case pk.scope when 'person' then array[who] when 'team' then team end) r from picked pk
     where pk.scope <> 'team' or cardinality(team) > 0)
  select coalesce(jsonb_agg(jsonb_build_object('key', x.key, 'name', x.name, 'about', x.about, 'unit', x.unit, 'better', x.better, 'scope', x.scope,
           'period', x.period, 'app', x.app, 'target', x.target, 'value', x.r -> 'v', 'n', x.r -> 'n',
           'state', public.kpi_state((x.r ->> 'v')::numeric, x.target, x.better)) order by x.level, x.pid, x.psort, x.key), '[]'::jsonb)
    into res from valued x;
  return res;
end $$;
revoke all on function public.kpi_for(uuid, boolean) from public, anon, authenticated;

create or replace function public.my_kpis()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return jsonb_build_object('as_of', now(),
    'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id in (select public.routine_positions(me))),
    'kpis', public.kpi_for(me, true));
end $$;
revoke all on function public.my_kpis() from public, anon;
grant execute on function public.my_kpis() to authenticated;

-- Each person's own KPIs (person and team ones, not company ones), for a list of people.
create or replace function public.kpi_people(people uuid[])
 returns jsonb language sql stable security definer set search_path to '' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id', pr.id, 'name', coalesce(nullif(pr.name, ''), pr.email, 'Staff'),
          'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id in (select public.routine_positions(pr.id))),
          'kpis', public.kpi_for(pr.id, false)) order by coalesce(nullif(pr.name, ''), pr.email)), '[]'::jsonb)
   from public.profiles pr where pr.id = any (people) and exists (select 1 from public.routine_positions(pr.id)) $$;
revoke all on function public.kpi_people(uuid[]) from public, anon, authenticated;

-- A leader's own team only. Empty for someone who leads nobody.
create or replace function public.my_team_kpis()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return jsonb_build_object('as_of', now(), 'people', public.kpi_people(array(select public.routine_team(me))));
end $$;
revoke all on function public.my_team_kpis() from public, anon;
grant execute on function public.my_team_kpis() to authenticated;

-- The owner's view of everyone, for Team today.
create or replace function public.team_kpis()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.gov_has_capability('people')) then raise exception 'Only the owner can see everyone''s KPIs.' using errcode = '42501'; end if;
  return jsonb_build_object('as_of', now(),
    'people', public.kpi_people(array(select s.profile_id from public.staff s where s.status = 'active')),
    'company', (select coalesce(jsonb_agg(jsonb_build_object('key', l.key, 'name', l.name, 'unit', l.unit, 'better', l.better, 'target', l.default_target,
                  'value', r -> 'v', 'n', r -> 'n', 'state', public.kpi_state((r ->> 'v')::numeric, l.default_target, l.better)) order by l.sort), '[]'::jsonb)
                from public.kpi_library l, lateral (select public.kpi_calc(l.measure, null) r) x
               where l.key in ('company_tasks_on_time', 'staff_routine_done', 'queue_on_time_all', 'overdue_now', 'new_leads_month', 'company_win_rate')));
end $$;
revoke all on function public.team_kpis() from public, anon;
grant execute on function public.team_kpis() to authenticated;

-- What a position's holder would see, for the owner's KPI editor (worked out for its current holders together).
create or replace function public.kpi_preview(position_ bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare holders uuid[];
begin
  if not (public.is_admin() or public.has_permission('structure.manage')) then raise exception 'Only the owner can preview KPIs.' using errcode = '42501'; end if;
  holders := array(select a.profile_id from public.position_assignments a where a.position_id = position_
                    and (a.starts_on is null or a.starts_on <= public.owner_desk_today()) and (a.ends_on is null or a.ends_on >= public.owner_desk_today()));
  return jsonb_build_object('holders', cardinality(holders), 'kpis', (
    select coalesce(jsonb_agg(jsonb_build_object('key', l.key, 'name', l.name, 'unit', l.unit, 'target', pk.target, 'value', r -> 'v', 'n', r -> 'n',
             'state', public.kpi_state((r ->> 'v')::numeric, pk.target, l.better)) order by pk.sort), '[]'::jsonb)
      from public.position_kpis pk join public.kpi_library l on l.key = pk.kpi_key,
           lateral (select public.kpi_calc(l.measure, case when l.scope = 'company' then null else holders end) r) x
     where pk.position_id = position_ and pk.active));
end $$;
revoke all on function public.kpi_preview(bigint) from public, anon;
grant execute on function public.kpi_preview(bigint) to authenticated;

-- Starter KPIs, found by position code so another company's copy picks them up too.
insert into public.position_kpis (position_id, kpi_key, target, sort)
select p.id, s.k, l.default_target, s.o
  from (values
    ('csr', 'reply_minutes', 1), ('csr', 'queue_on_time', 2), ('csr', 'convs_done_today', 3), ('csr', 'routine_done', 4),
    ('sales_rep', 'lead_first_contact', 1), ('sales_rep', 'leads_overdue', 2), ('sales_rep', 'won_month', 3), ('sales_rep', 'win_rate', 4),
    ('marketing_officer', 'posts_week', 1), ('marketing_officer', 'new_leads_month', 2), ('marketing_officer', 'designs_month', 3), ('marketing_officer', 'campaigns_month', 4),
    ('developer', 'tasks_on_time', 1), ('developer', 'first_time_ok', 2), ('developer', 'tasks_done_month', 3), ('developer', 'routine_done', 4),
    ('hr_officer', 'applicants_waiting', 1), ('hr_officer', 'onboarding_done', 2), ('hr_officer', 'tasks_on_time', 3), ('hr_officer', 'routine_done', 4),
    ('hr_manager', 'onboarding_done', 1), ('hr_manager', 'training_done', 2), ('hr_manager', 'staff_routine_done', 3), ('hr_manager', 'applicants_waiting', 4),
    ('bizdev_head', 'consult_1day', 1), ('bizdev_head', 'company_win_rate', 2), ('bizdev_head', 'new_leads_month', 3), ('bizdev_head', 'team_tasks_on_time', 4),
    ('tech_manager', 'sites_up', 1), ('tech_manager', 'open_changes_old', 2), ('tech_manager', 'team_tasks_on_time', 3), ('tech_manager', 'reviews_fast', 4),
    ('coo', 'queue_on_time_all', 1), ('coo', 'overdue_now', 2), ('coo', 'company_tasks_on_time', 3), ('coo', 'staff_routine_done', 4),
    ('dept_head', 'team_tasks_on_time', 1), ('dept_head', 'team_routine_done', 2), ('dept_head', 'reviews_fast', 3),
    ('team_lead', 'team_tasks_on_time', 1), ('team_lead', 'team_routine_done', 2), ('team_lead', 'reviews_fast', 3)
  ) s(code, k, o)
  join public.positions p on p.code = s.code
  join public.kpi_library l on l.key = s.k
on conflict (position_id, kpi_key) do nothing;

commit;
