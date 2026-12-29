-- One work list, 28 Dec 2026 (builds on position routines and leadership routines).
-- Every kind of work in HQ that waits for a person now shows in one place: "Waiting for you" at the top of My Workspace.
-- 1. work_list_for(who): one list, grouped by app, of what is assigned to the person ("yours") and what nobody has taken
--    yet that the person has the right to take ("to take"), with what is late or urgent, newest-first examples and the
--    app to open. Sources: tasks and team tasks, work to review, to-dos due, training, lead follow-ups and new
--    consultations, email conversations, live chats, MOZLYT orders, bookings and franchise requests (Work Router),
--    Helpdesk tickets, field service jobs, maintenance jobs, manufacturing orders, repair and return cases, deliveries,
--    expenses waiting for approval, unpaid invoices past their date, new applicants, designs and posts to approve, and
--    approvals that wait for the person's yes. A pool shows only to people holding that app's right (the owner holds all).
-- 2. my_work_list(): the signed-in person's own list (active staff only).
-- 3. Routine counts for the apps that had none: tickets, field jobs, maintenance, production, repairs, deliveries,
--    expenses, overdue invoices, and "all_work" (everything assigned to the person).
-- 4. Team today and My team today also show each person's open and late assigned work, so a leader sees who is overloaded.
-- Read only: nothing here assigns, moves or changes any work. Each app still checks every action.

begin;

create or replace function public.work_list_for(who uuid)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  d date := public.owner_desk_today();
  self boolean := who is not distinct from auth.uid();
  r_hd boolean := public.has_permission_for(who, 'support.reply');
  r_fs boolean := public.has_permission_for(who, 'fieldservice.manage');
  r_mn boolean := public.has_permission_for(who, 'maintenance.manage');
  r_mf boolean := public.has_permission_for(who, 'production.confirm');
  r_rr boolean := public.has_permission_for(who, 'repairs.manage');
  r_sd boolean := public.has_permission_for(who, 'deliveries.manage');
  r_exp boolean := public.has_permission_for(who, 'expenses.approve');
  r_fin boolean := public.has_permission_for(who, 'finance.view');
  r_cons boolean := public.has_permission_for(who, 'consultations.view');
  r_rec boolean := public.has_permission_for(who, 'recruitment.view');
  r_des boolean := public.has_permission_for(who, 'design.approve');
  r_post boolean := public.has_permission_for(who, 'content.manage');
  r_ord boolean := public.has_permission_for(who, 'orders.manage');
  r_chat boolean := public.has_permission_for(who, 'email.inbox');
  r_book boolean := public.has_permission_for(who, 'appointments.manage');
  r_fran boolean := public.has_permission_for(who, 'orders.franchise');
  apv jsonb := '[]'::jsonb;
  res jsonb;
begin
  if who is null then return jsonb_build_object('as_of', now(), 'groups', '[]'::jsonb, 'mine', 0, 'mine_late', 0, 'take', 0); end if;
  if self then
    begin apv := coalesce((public.apv_inbox())::jsonb -> 'items', '[]'::jsonb); exception when others then apv := '[]'::jsonb; end;
  end if;

  with meta(k, label, go, ord) as (values
    ('approvals', 'Waiting for your yes', 'av', 1), ('tasks', 'My tasks', 'ws:work', 2), ('review', 'Work to review', 'ws:work', 3),
    ('tickets', 'Helpdesk tickets', 'hd', 4), ('chats', 'Live chats', 'mail:chats', 5), ('inbox', 'Email', 'mail:inbox', 6),
    ('orders', 'MOZLYT orders', 'sl', 7), ('bookings', 'Bookings', 'ap', 8), ('franchise', 'Franchise requests', 'partners:franchises', 9),
    ('connected', 'Other connected work', 'ws:work', 10), ('leads', 'Leads and consultations', 'leads', 11),
    ('field', 'Field service jobs', 'fs', 12), ('deliveries', 'Deliveries', 'shippingdelivery', 13), ('repairs', 'Repairs and returns', 'repairsreturns', 14),
    ('maintenance', 'Maintenance jobs', 'maintenance', 15), ('production', 'Manufacturing orders', 'manufacturing', 16),
    ('expenses', 'Expenses to approve', 'expenses', 17), ('invoices', 'Unpaid invoices past their date', 'payments', 18),
    ('candidates', 'New applicants', 'recruitment', 19), ('designs', 'Designs to approve', 'design', 20), ('posts', 'Posts to approve', 'socialmedia', 21),
    ('learning', 'Training', 'learning', 22), ('todo', 'To-dos due', 'td', 23)),
  wr as (
    select w.*, (public.bz_part_kind(w.business, w.part)).app_no as app_no from public.wr_cards w
     where w.open and (w.assigned_to = who or w.assigned_to is null)),
  src(k, title, at, late, mine) as (
    -- tasks given to the person, and team tasks inside a client business
    select 'tasks', w.title, w.due_on::timestamptz, coalesce(w.due_on < d, false), true from public.work_items w
     where w.assignee = who and w.status in ('assigned', 'in_progress', 'returned')
    union all select 'tasks', t.title, t.due_on::timestamptz, coalesce(t.due_on < d, false), true from public.team_tasks t
     where t.assignee = who and t.status in ('todo', 'doing')
    union all select 'review', w.title, w.submitted_at, false, true from public.work_items w where w.reviewer = who and w.status = 'submitted'
    union all select 'todo', t.title, t.due_on::timestamptz, t.due_on < d, true from public.todos t where t.owner = who and not t.done and t.due_on <= d
    union all select 'learning', coalesce(c.title, 'Course'), e.due_on::timestamptz, coalesce(e.due_on < d, false), true
      from public.learning_enrollments e left join public.learning_courses c on c.id = e.course_id
     where e.profile_id = who and e.status in ('assigned', 'in_progress')
    -- leads: my follow-ups due, and new consultations nobody has picked up
    union all select 'leads', coalesce(nullif(c.next_action, ''), 'Follow up') || ' · ' || coalesce(l.name, 'Lead'), c.next_action_at, c.next_action_at < now(), true
      from public.crm_lead_details c join public.leads l on l.id = c.lead_id
     where c.assigned_to = who and c.stage not in ('won', 'lost') and c.next_action_at is not null and (c.next_action_at at time zone 'Africa/Accra')::date <= d
    union all select 'leads', 'New consultation · ' || coalesce(l.name, 'Visitor'), l.created_at, false, false
      from public.leads l left join public.crm_lead_details c on c.lead_id = l.id
     where r_cons and l.status = 'new' and c.assigned_to is null
    -- email conversations: mine, and (for the signed-in person) open ones in inboxes they can read that nobody has taken
    union all select 'inbox', coalesce(nullif(v.subject, ''), v.party_name, v.party, 'Email'), v.last_at, false, true
      from public.hq_mail_convs v where v.status = 'open' and v.assigned_to = who
    union all select 'inbox', coalesce(nullif(v.subject, ''), v.party_name, v.party, 'Email'), v.last_at, false, false
      from public.hq_mail_convs v where self and v.status = 'open' and v.assigned_to is null
       and (public.mail_can('read') or (v.alias_id is not null and public.mail_alias_member(v.alias_id)))
    -- live chats the website assistant handed to a person
    union all select 'chats', coalesce(nullif(a.name, ''), 'Chat'), a.handed_at, false, a.handed_to = who
      from public.chat_ai_chats a where a.person and (a.handed_to = who or (a.handed_to is null and r_chat))
    -- Work Router: connected businesses (MOZLYT orders, bookings, conversations, franchise requests)
    union all select case when w.account_ref is not null then 'franchise' when w.app_no = 19 then 'orders' when w.app_no = 13 then 'bookings'
                          when w.app_no = 15 then 'chats' else 'connected' end,
           w.title, coalesce(w.due_at, w.opened_at), coalesce(w.due_at < now(), false) or coalesce(w.escalation, 0) > 0, w.assigned_to = who
      from wr w
     where w.assigned_to = who
        or (w.assigned_to is null and case when w.account_ref is not null then r_fran when w.app_no = 19 then r_ord when w.app_no = 13 then r_book
                                           when w.app_no = 15 then r_chat else false end)
    -- Helpdesk
    union all select 'tickets', t.subject, coalesce(t.needs_reply_since, t.opened_at), coalesce(t.escalation, 0) > 0 or t.priority = 'urgent', t.assignee = who
      from public.support_tickets t where t.status in ('new', 'open') and (t.assignee = who or (t.assignee is null and r_hd))
    -- Field service: jobs I lead or crew, today or earlier; unscheduled jobs for whoever schedules them
    union all select 'field', f.title, f.starts_at, f.status = 'scheduled' and f.starts_at < now(), true
      from public.field_jobs f where f.status in ('scheduled', 'en_route', 'on_site')
       and (f.starts_at at time zone 'Africa/Accra')::date <= d
       and (f.lead = who or exists (select 1 from public.field_job_crew c where c.job_id = f.id and c.profile_id = who))
    union all select 'field', f.title, f.created_at, f.priority = 'urgent', false from public.field_jobs f where r_fs and f.status = 'unscheduled'
    -- Shipping & Delivery
    union all select 'deliveries', j.reference || ' · ' || j.recipient_name, j.scheduled_date::timestamptz, coalesce(j.scheduled_date < d, false) or j.status = 'failed', j.handler = who
      from public.hq_delivery_jobs j
     where (j.handler = who and j.status in ('queued', 'assigned', 'picked_up', 'in_transit', 'failed'))
        or (j.handler is null and j.status = 'queued' and r_sd)
    -- Repairs & Returns
    union all select 'repairs', r.case_ref || ' · ' || r.customer_name, r.created_at, false, r.handler = who
      from public.hq_repairs_cases r
     where r.status not in ('rejected', 'refunded', 'exchanged', 'closed', 'returned', 'cancelled') and (r.handler = who or (r.handler is null and r_rr))
    -- Maintenance
    union all select 'maintenance', j.ref || ' · ' || coalesce(nullif(j.what, ''), 'Job'), coalesce(j.assigned_at, j.created_at), j.priority = 'urgent', j.assigned_to = who
      from public.hq_mn_jobs j
     where (j.assigned_to = who and j.status in ('assigned', 'in_progress')) or (j.assigned_to is null and j.status = 'open' and r_mn)
    -- Manufacturing: orders given to me; finished orders waiting for a check by whoever confirms production
    union all select 'production', o.ref, o.due_on::timestamptz, coalesce(o.due_on < d, false), true
      from public.hq_mf_orders o where o.assigned_to = who and o.status in ('planned', 'in_progress')
    union all select 'production', o.ref || ' · finished, to check', o.finished_at, false, false
      from public.hq_mf_orders o where r_mf and o.status = 'finished'
    -- Money: expenses waiting for a decision, invoices past their date
    union all select 'expenses', coalesce(nullif(e.category, ''), 'Expense') || ' · ' || e.amount::text, e.created_at, false, false
      from public.exp_expenses e where r_exp and e.status = 'pending'
    union all select 'invoices', coalesce(nullif(i.description, ''), 'Invoice ' || i.id), i.due_on::timestamptz, true, false
      from public.invoices i where r_fin and i.status = 'due' and i.due_on < d
    -- Recruitment, design, social media
    union all select 'candidates', c.name, c.created_at, false, false
      from public.hq_candidates c where r_rec and c.closed_at is null and c.purged_at is null and c.stage in ('applied', 'screening')
    union all select 'designs', coalesce(nullif(x.title, ''), 'Design'), x.updated_at, false, false
      from public.design_items x where r_des and x.binned_at is null and x.status = 'submitted'
    union all select 'posts', coalesce(nullif(p.title, ''), 'Post'), p.updated_at, false, false
      from public.social_media_posts p where r_post and p.status = 'review'
    -- Approvals that wait for the signed-in person's yes (time off, timesheets, payments, designs, governed changes)
    union all select 'approvals', coalesce(nullif(a ->> 'title', ''), 'Request'), (a ->> 'since')::timestamptz, false, true
      from jsonb_array_elements(apv) a),
  rs as (select r.k, r.title, r.at, coalesce(r.late, false) as late, coalesce(r.mine, false) as mine from src r),
  grp as (
    select m.k, m.label, m.go, m.ord,
           count(*) filter (where r.mine) as mine, count(*) filter (where not r.mine) as take,
           count(*) filter (where r.late) as late, count(*) filter (where r.late and r.mine) as mine_late
      from meta m join rs r on r.k = m.k group by m.k, m.label, m.go, m.ord)
  select jsonb_build_object(
    'as_of', now(),
    'mine', coalesce(sum(g.mine), 0), 'mine_late', coalesce(sum(g.mine_late), 0), 'take', coalesce(sum(g.take), 0),
    'groups', coalesce(jsonb_agg(jsonb_build_object('k', g.k, 'label', g.label, 'go', g.go, 'mine', g.mine, 'take', g.take, 'late', g.late,
        'items', (select coalesce(jsonb_agg(jsonb_build_object('title', left(x.title, 120), 'at', x.at, 'late', x.late, 'mine', x.mine)), '[]'::jsonb)
                    from (select * from rs x where x.k = g.k order by x.mine desc, x.late desc, x.at nulls last limit 3) x))
      order by (g.late > 0) desc, (g.mine > 0) desc, g.ord), '[]'::jsonb))
    into res from grp g;
  return res;
end $$;
revoke all on function public.work_list_for(uuid) from public, anon, authenticated;

create or replace function public.my_work_list()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  return public.work_list_for(me);
end $$;
revoke all on function public.my_work_list() from public, anon;
grant execute on function public.my_work_list() to authenticated;

-- New routine counts.
alter table public.position_routine_steps drop constraint position_routine_steps_counter_check;
alter table public.position_routine_steps add constraint position_routine_steps_counter_check check (counter is null or counter in (
  'my_tasks','to_review','alerts','learning','inbox','chats','orders','bookings','franchise','consultations','leads_due','candidates','posts','designs',
  'approvals','team_open',
  'all_work','tickets','field_jobs','maintenance','production','repairs','deliveries','expenses','invoices_due'));

create or replace function public.routine_counter_right(key text)
 returns text language sql immutable set search_path to '' as $$
 select case key
   when 'inbox' then null
   when 'chats' then 'email.inbox'
   when 'orders' then 'orders.manage'
   when 'bookings' then 'appointments.manage'
   when 'franchise' then 'orders.franchise'
   when 'consultations' then 'consultations.view'
   when 'candidates' then 'recruitment.view'
   when 'posts' then 'content.view'
   when 'designs' then 'design.approve'
   when 'expenses' then 'expenses.approve'
   when 'invoices_due' then 'finance.view'
   else null end $$;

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
    -- 28 Dec 2026: one work list. Mine, plus what nobody has taken that the person has the right to take.
    when 'all_work' then n := coalesce((public.work_list_for(who) ->> 'mine')::int, 0);
    when 'tickets' then n := (select count(*) from public.support_tickets s where s.status in ('new', 'open')
                                and (s.assignee = who or (s.assignee is null and public.has_permission_for(who, 'support.reply'))));
    when 'field_jobs' then n := (select count(*) from public.field_jobs f where f.status in ('scheduled', 'en_route', 'on_site')
                                   and (f.starts_at at time zone 'Africa/Accra')::date <= d
                                   and (f.lead = who or exists (select 1 from public.field_job_crew c where c.job_id = f.id and c.profile_id = who)))
                              + (select count(*) from public.field_jobs f where f.status = 'unscheduled' and public.has_permission_for(who, 'fieldservice.manage'));
    when 'maintenance' then n := (select count(*) from public.hq_mn_jobs j where (j.assigned_to = who and j.status in ('assigned', 'in_progress'))
                                    or (j.assigned_to is null and j.status = 'open' and public.has_permission_for(who, 'maintenance.manage')));
    when 'production' then n := (select count(*) from public.hq_mf_orders o where o.assigned_to = who and o.status in ('planned', 'in_progress'))
                              + (select count(*) from public.hq_mf_orders o where o.status = 'finished' and public.has_permission_for(who, 'production.confirm'));
    when 'repairs' then n := (select count(*) from public.hq_repairs_cases r where r.status not in ('rejected', 'refunded', 'exchanged', 'closed', 'returned', 'cancelled')
                                and (r.handler = who or (r.handler is null and public.has_permission_for(who, 'repairs.manage'))));
    when 'deliveries' then n := (select count(*) from public.hq_delivery_jobs j where (j.handler = who and j.status in ('queued', 'assigned', 'picked_up', 'in_transit', 'failed'))
                                   or (j.handler is null and j.status = 'queued' and public.has_permission_for(who, 'deliveries.manage')));
    when 'expenses' then n := (select count(*) from public.exp_expenses where status = 'pending');
    when 'invoices_due' then n := (select count(*) from public.invoices where status = 'due' and due_on < d);
    else n := 0;
  end case;
  return n::integer;
end $$;
revoke all on function public.routine_count(text, uuid) from public, anon, authenticated;

-- Team today / My team today: each person's open assigned work and how much of it is late.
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
    select du.*, exists (select 1 from public.routine_ticks t where t.profile_id = du.who and t.day = du.on_day and t.step_id = du.step_id) done from due du),
  load as (select pe.who, public.work_list_for(pe.who) w from ppl pe where cardinality(pe.poss) > 0)
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', pe.who, 'name', pe.name,
      'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id = any (pe.poss)),
      'due', (select count(*) from scored x where x.who = pe.who and x.on_day = d),
      'done', (select count(*) from scored x where x.who = pe.who and x.on_day = d and x.done),
      'open', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title, 'part', x.part) order by case x.part when 'morning' then 0 when 'day' then 1 else 2 end), '[]'::jsonb)
                 from scored x where x.who = pe.who and x.on_day = d and not x.done),
      'work_open', coalesce((select (l.w ->> 'mine')::int from load l where l.who = pe.who), 0),
      'work_late', coalesce((select (l.w ->> 'mine_late')::int from load l where l.who = pe.who), 0),
      'last_tick', (select max(t.done_at) from public.routine_ticks t where t.profile_id = pe.who),
      'week', (select coalesce(jsonb_agg(jsonb_build_object('day', dy.on_day,
                 'due', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day),
                 'done', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day and x.done)) order by dy.on_day), '[]'::jsonb) from days dy))
      order by pe.name), '[]'::jsonb)
    into res from ppl pe where cardinality(pe.poss) > 0;
  return res;
end $$;
revoke all on function public.routine_people(uuid[]) from public, anon, authenticated;

commit;
