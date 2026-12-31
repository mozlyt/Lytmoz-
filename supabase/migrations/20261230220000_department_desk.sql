-- Department desk (30 Dec 2026): one desk for the Head of every department, now and for departments added later.
-- Who is a Head: the person set as a department's head in Organization, or whoever holds a level 1-3 position that
-- belongs to that department (for example Head of Business Development). Nothing to set up for a new department.
-- Shared part, for every department: the team and their open, late and waiting-review work; stuck work in the department
-- with a nudge (one alert inside HQ, at most once a day per task, the same rule as the COO's nudge); a weekly note to
-- the CEO, which the owner, the CEO and the COO read.
-- Job tab: departments.desk_kind picks it (business, technology, legal, finance, or none). The owner sets it for each
-- department in the desk. Each tab only reads, and shows its figures only to someone who holds the matching right:
--   business: consultations, leads by stage, follow-ups due, won and lost (consultations.view)
--   technology: change requests by age, client sites, health checks (clients.view)
--   legal: contracts ending within 30 days, drafts, documents waiting for signatures (servicecontracts.view or documents.manage)
--   finance: client payments to confirm, expenses waiting, unpaid invoices past their date, this month's budget (finance.view)
-- Nothing here pays, approves, signs, hires or moves work. Those stay in their own apps with the owner's rules.
-- Also: the Legal Head gets a daily routine, and the Legal and Finance Heads get starter targets; the Heads' weekly
-- chat message to the owner becomes the weekly note in the desk.

begin;

alter table public.departments add column if not exists desk_kind text check (desk_kind in ('business', 'technology', 'legal', 'finance'));
update public.departments d set desk_kind = m.k
  from public.positions p, (values ('bizdev_head', 'business'), ('tech_manager', 'technology'), ('legal_head', 'legal'), ('finance_manager', 'finance')) m(code, k)
 where p.code = m.code and p.department_id = d.id and d.desk_kind is null;

-- ---------- who heads which department ----------
create or replace function public.dept_heads_of(p uuid)
 returns setof bigint language sql stable security definer set search_path to '' as $$
 select d.id from public.departments d
  where d.is_active and p is not null
    and ((d.head = p and exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active'))
      or d.id in (select x.department_id from public.positions x where x.department_id is not null and x.level <= 3
                    and x.id in (select public.routine_positions(p)))) $$;
revoke all on function public.dept_heads_of(uuid) from public, anon, authenticated;

create or replace function public.is_dept_head()
 returns boolean language sql stable security definer set search_path to '' as $$
 select exists (select 1 from public.dept_heads_of((select auth.uid()))) $$;
revoke all on function public.is_dept_head() from public, anon;
grant execute on function public.is_dept_head() to authenticated;

-- may read a department's desk: the owner, the CEO, the COO, or its Head
create or replace function public.dept_can(dept bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_admin() or public.is_ceo() or public.is_coo() or dept in (select public.dept_heads_of((select auth.uid()))) $$;
revoke all on function public.dept_can(bigint) from public, anon, authenticated;

-- the department's people: its members and its Heads
create or replace function public.dept_people(dept bigint)
 returns setof uuid language sql stable security definer set search_path to '' as $$
 select m.profile_id from public.department_members m where m.department_id = dept
 union select d.head from public.departments d where d.id = dept and d.head is not null
 union select a.profile_id from public.positions x join public.position_assignments a on a.position_id = x.id
   where x.department_id = dept and (a.starts_on is null or a.starts_on <= public.owner_desk_today()) and (a.ends_on is null or a.ends_on >= public.owner_desk_today()) $$;
revoke all on function public.dept_people(bigint) from public, anon, authenticated;

-- ---------- the desk ----------
create or replace function public.dept_desk_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); top boolean;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  top := public.is_admin() or public.is_ceo() or public.is_coo();
  if not top and not public.is_dept_head() then raise exception 'The department desk is for department Heads, the CEO, the COO and the owner.' using errcode = '42501'; end if;
  return jsonb_build_object('owner', public.is_admin(), 'week_of', date_trunc('week', (now() at time zone 'Africa/Accra'))::date,
    'departments', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'kind', d.desk_kind,
        'mine', d.id in (select public.dept_heads_of(me)),
        'heads', (select coalesce(jsonb_agg(distinct coalesce(nullif(pr.name, ''), pr.email)), '[]'::jsonb) from public.profiles pr
                   where pr.id in (select h from (select d.head h union select a.profile_id from public.positions x join public.position_assignments a on a.position_id = x.id
                                     where x.department_id = d.id and x.level <= 3 and (a.ends_on is null or a.ends_on >= public.owner_desk_today())) hh where h is not null)))
        order by (d.id in (select public.dept_heads_of(me))) desc, d.name), '[]'::jsonb)
      from public.departments d where d.is_active and (top or d.id in (select public.dept_heads_of(me)))));
end $$;
revoke all on function public.dept_desk_context() from public, anon;
grant execute on function public.dept_desk_context() to authenticated;

create or replace function public.dept_desk(dept bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); d public.departments; today date := public.owner_desk_today(); m0 date := date_trunc('month', today)::date;
  wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date; ppl uuid[]; job jsonb := null; mine boolean;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  select * into d from public.departments where id = dept and is_active;
  if d.id is null then raise exception 'Department not found.'; end if;
  if not public.dept_can(dept) then raise exception 'Only this department''s Head, the CEO, the COO and the owner open this desk.' using errcode = '42501'; end if;
  mine := dept in (select public.dept_heads_of(me));
  ppl := array(select public.dept_people(dept));

  if d.desk_kind = 'business' then
    job := case when not (public.is_admin() or public.has_permission('consultations.view')) then jsonb_build_object('needs', 'consultations') else jsonb_build_object(
      'new', (select count(*) from public.leads l where l.status = 'new'),
      'new_over_day', (select count(*) from public.leads l where l.status = 'new' and l.created_at < now() - interval '1 day'),
      'month', (select count(*) from public.leads l where l.created_at >= m0),
      'stages', (select coalesce(jsonb_agg(jsonb_build_object('stage', s.stage, 'n', s.n) order by s.o), '[]'::jsonb) from (
                   select c.stage, count(*) n, min(array_position(array['new_prospect','contacted','engaged','qualified','proposal_requested','proposal_sent','nurture'], c.stage)) o
                     from public.crm_lead_details c where c.stage not in ('won', 'lost') group by c.stage) s),
      'due', (select count(*) from public.crm_lead_details c where c.stage not in ('won', 'lost') and c.next_action_at < now()),
      'won_90', (select count(*) from public.crm_lead_details c where c.stage = 'won' and c.updated_at > now() - interval '90 days'),
      'lost_90', (select count(*) from public.crm_lead_details c where c.stage = 'lost' and c.updated_at > now() - interval '90 days'),
      'latest', (select coalesce(jsonb_agg(jsonb_build_object('name', left(l.name, 80), 'at', l.created_at, 'status', l.status) order by l.created_at desc), '[]'::jsonb)
                   from (select * from public.leads where status = 'new' order by created_at desc limit 5) l)) end;
  elsif d.desk_kind = 'technology' then
    job := case when not (public.is_admin() or public.has_permission('clients.view')) then jsonb_build_object('needs', 'clients') else jsonb_build_object(
      'changes_open', (select count(*) from public.change_requests c where c.status = 'open'),
      'changes_old', (select count(*) from public.change_requests c where c.status = 'open' and c.created_at < now() - interval '5 days'),
      'oldest', (select coalesce(jsonb_agg(jsonb_build_object('text', left(c.text, 120), 'at', c.created_at, 'project', (select pj.name from public.projects pj where pj.id = c.project_id)) order by c.created_at), '[]'::jsonb)
                   from (select * from public.change_requests where status = 'open' order by created_at limit 5) c),
      'sites', (select coalesce(jsonb_object_agg(s.status, s.n), '{}'::jsonb) from (select status, count(*) n from public.client_sites group by status) s),
      'checks_7d', (select count(*) from public.hq_health_checks h where h.at > now() - interval '7 days' and h.ok is not null),
      'failed_7d', (select count(*) from public.hq_health_checks h where h.at > now() - interval '7 days' and h.ok = false),
      'failing_now', (select coalesce(jsonb_agg(l.label order by l.label), '[]'::jsonb) from (select distinct on (check_key) check_key, label, ok from public.hq_health_checks
                        where at > now() - interval '2 days' and ok is not null order by check_key, at desc) l where not l.ok)) end;
  elsif d.desk_kind = 'legal' then
    job := case when not (public.is_admin() or public.has_permission('servicecontracts.view') or public.has_permission('documents.manage')) then jsonb_build_object('needs', 'contracts') else jsonb_build_object(
      'ending', (select coalesce(jsonb_agg(jsonb_build_object('number', c.contract_number, 'title', c.title, 'ends_on', c.ends_on, 'auto_renew', c.auto_renew, 'notice_days', c.notice_days) order by c.ends_on), '[]'::jsonb)
                   from public.service_contracts c where c.status = 'active' and c.ends_on between today and today + 30),
      'active', (select count(*) from public.service_contracts c where c.status = 'active'),
      'drafts', (select count(*) from public.service_contracts c where c.status = 'draft'),
      'unsigned_active', (select count(*) from public.service_contracts c where c.status = 'active' and c.signed_on is null),
      'signing', (select coalesce(jsonb_agg(jsonb_build_object('ref', r.ref, 'title', r.title, 'at', r.created_at,
                     'waiting', (select count(*) from public.hq_sg_signers g where g.request_id = r.id and g.status in ('waiting', 'current'))) order by r.created_at), '[]'::jsonb)
                   from (select * from public.hq_sg_requests where status = 'sent' order by created_at limit 10) r)) end;
  elsif d.desk_kind = 'finance' then
    job := case when not (public.is_admin() or public.has_permission('finance.view')) then jsonb_build_object('needs', 'finance') else jsonb_build_object(
      'payments', (select coalesce(jsonb_agg(jsonb_build_object('currency', x.currency, 'n', x.n, 'cents', x.c, 'oldest', x.o)), '[]'::jsonb)
                     from (select currency, count(*) n, sum(amount_cents) c, min(created_at) o from public.payments where status = 'pending' group by currency) x),
      'expenses', (select jsonb_build_object('n', count(*), 'amount', coalesce(sum(amount), 0), 'oldest', min(created_at)) from public.exp_expenses where status = 'pending'),
      'spent_month', (select coalesce(sum(amount), 0) from public.exp_expenses where status = 'approved' and day >= m0),
      'overdue', (select coalesce(jsonb_agg(jsonb_build_object('currency', x.currency, 'n', x.n, 'cents', x.c)), '[]'::jsonb)
                    from (select currency, count(*) n, sum(amount_cents - coalesce(paid_cents, 0)) c from public.invoices where status = 'due' and due_on < today group by currency) x),
      'budget', (select jsonb_build_object('title', b.title, 'status', b.status, 'target_profit', b.target_profit,
                    'planned_costs', (select coalesce(sum(l.amount), 0) from public.hq_budget_expense_lines l where l.plan_id = b.id))
                   from public.hq_budget_plans b where b.period_start = m0 and b.status <> 'archived' order by (b.status = 'approved') desc, b.updated_at desc limit 1)) end;
  end if;

  return jsonb_build_object('as_of', now(), 'id', d.id, 'name', d.name, 'kind', d.desk_kind, 'mine', mine, 'owner', public.is_admin(), 'week_of', wk,
    'team', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(nullif(pr.name, ''), pr.email, 'Staff'), 'role', (select m.role_title from public.department_members m where m.department_id = dept and m.profile_id = pr.id limit 1),
               'open', (select count(*) from public.work_items w where w.assignee = pr.id and w.status in ('assigned', 'in_progress', 'returned')),
               'late', (select count(*) from public.work_items w where w.assignee = pr.id and w.status in ('assigned', 'in_progress', 'returned') and w.due_on < today),
               'review', (select count(*) from public.work_items w where w.reviewer = pr.id and w.status = 'submitted')) order by pr.name), '[]'::jsonb)
               from public.profiles pr where pr.id = any (ppl)),
    'work', (select jsonb_build_object('open', count(*) filter (where w.status in ('assigned', 'in_progress', 'returned')),
               'late', count(*) filter (where w.status in ('assigned', 'in_progress', 'returned') and w.due_on < today),
               'review', count(*) filter (where w.status = 'submitted'))
               from public.work_items w where w.department_id = dept or w.assignee = any (ppl)),
    'stuck', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'title', left(s.title, 160), 'reason', s.reason, 'due_on', s.due_on, 'since', s.since,
                'holder', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = s.holder), 'mine', s.holder = me,
                'nudged_today', exists (select 1 from public.hq_coo_nudges n where n.item_id = s.id and n.sent_on = today))
                order by case s.reason when 'late' then 1 when 'review' then 2 else 3 end, s.since nulls last), '[]'::jsonb)
               from (select w.id, w.title, w.due_on, public.coo_stuck_reason(w) as reason,
                            case when w.status = 'submitted' then w.reviewer else w.assignee end as holder,
                            case when w.status = 'submitted' then w.submitted_at else w.due_on::timestamptz end as since
                       from public.work_items w where (w.department_id = dept or w.assignee = any (ppl)) and public.coo_stuck_reason(w) is not null
                      order by w.due_on nulls last limit 50) s),
    'note', (select jsonb_build_object('went_well', n.went_well, 'stuck', n.stuck, 'fixes', n.fixes, 'help', n.help, 'updated_at', n.updated_at,
               'author', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = n.author))
               from public.hq_dept_notes n where n.department_id = dept and n.week_of = wk),
    'job', job);
end $$;
revoke all on function public.dept_desk(bigint) from public, anon;
grant execute on function public.dept_desk(bigint) to authenticated;

-- one nudge from a Head: the same rule and the same record as the COO's nudge (once a day per task, task unchanged)
create or replace function public.dept_nudge(item bigint)
 returns text language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); w public.work_items; why text; who uuid; today date := (now() at time zone 'Africa/Accra')::date; t text; b text; ok boolean;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  select * into w from public.work_items where id = item;
  if not found then raise exception 'Task not found.'; end if;
  ok := public.is_admin() or exists (select 1 from public.dept_heads_of(me) h
          where h = w.department_id or w.assignee in (select public.dept_people(h)) or w.reviewer in (select public.dept_people(h)));
  if not ok then raise exception 'You can nudge only on work in your own department.' using errcode = '42501'; end if;
  why := public.coo_stuck_reason(w);
  if why is null then raise exception 'This task is not stuck any more.'; end if;
  who := case when why = 'review' then w.reviewer else w.assignee end;
  if who is null then raise exception 'Nobody holds this task.'; end if;
  if who = me then raise exception 'This task is yours.'; end if;
  if exists (select 1 from public.hq_coo_nudges n where n.item_id = item and n.sent_on = today) then raise exception 'Already nudged today.'; end if;
  insert into public.hq_coo_nudges (item_id, recipient, sent_by, reason, sent_on) values (item, who, me, why, today);
  t := case why when 'review' then 'Work waits for your review' when 'returned' then 'A task was sent back to you' else 'A task is late' end;
  b := case why when 'review' then '"' || left(w.title, 120) || '" has waited for your review since ' || to_char(w.submitted_at at time zone 'Africa/Accra', 'DD Mon') || '. Please review it or say what is blocking it.'
           when 'returned' then '"' || left(w.title, 120) || '" was sent back to you. Please update it or ask for help.'
           else '"' || left(w.title, 120) || '" was due on ' || to_char(w.due_on, 'DD Mon') || '. Please update it or ask for help.' end;
  perform public.nc_notify(who, t, b, 'Department desk', null, 'normal');
  perform public.gov_log('dept.nudge', 'allowed', 'info', who, jsonb_build_object('item_id', item, 'reason', why), null, null, null);
  return why;
end $$;
revoke all on function public.dept_nudge(bigint) from public, anon;
grant execute on function public.dept_nudge(bigint) to authenticated;

-- ---------- the weekly note to the CEO ----------
create table public.hq_dept_notes (
  id bigint generated always as identity primary key,
  department_id bigint not null references public.departments(id) on delete cascade,
  week_of date not null check (extract(isodow from week_of) = 1),
  author uuid not null references public.profiles(id),
  went_well text not null default '' check (char_length(went_well) <= 3000),
  stuck text not null default '' check (char_length(stuck) <= 3000),
  fixes text not null default '' check (char_length(fixes) <= 3000),
  help text not null default '' check (char_length(help) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (department_id, week_of)
);
alter table public.hq_dept_notes enable row level security;
revoke all on public.hq_dept_notes from anon, authenticated; -- only through dept_note_save and the readers

create or replace function public.dept_note_save(dept bigint, went_well_ text, stuck_ text, fixes_ text, help_ text)
 returns date language plpgsql security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if auth.uid() is null or not public.is_staff() or dept not in (select public.dept_heads_of(auth.uid())) then
    raise exception 'Only this department''s Head writes its weekly note.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(went_well_, '') || coalesce(stuck_, '') || coalesce(fixes_, '') || coalesce(help_, ''))) < 10 then raise exception 'Write a few lines before you save.'; end if;
  insert into public.hq_dept_notes (department_id, week_of, author, went_well, stuck, fixes, help)
  values (dept, wk, auth.uid(), left(btrim(coalesce(went_well_, '')), 3000), left(btrim(coalesce(stuck_, '')), 3000), left(btrim(coalesce(fixes_, '')), 3000), left(btrim(coalesce(help_, '')), 2000))
  on conflict (department_id, week_of) do update set author = excluded.author, went_well = excluded.went_well, stuck = excluded.stuck, fixes = excluded.fixes, help = excluded.help, updated_at = now();
  perform public.gov_log('dept.weekly_note', 'allowed', 'info', null, jsonb_build_object('department_id', dept, 'week_of', wk), null, null, null);
  return wk;
end $$;
revoke all on function public.dept_note_save(bigint, text, text, text, text) from public, anon;
grant execute on function public.dept_note_save(bigint, text, text, text, text) to authenticated;

-- notes: one department's (its Head and the top), or every department's for the owner, the CEO and the COO
create or replace function public.dept_notes(dept bigint default null)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if dept is null and not (public.is_admin() or public.is_ceo() or public.is_coo()) then raise exception 'Only the owner, the CEO and the COO read every department''s notes.' using errcode = '42501'; end if;
  if dept is not null and not public.dept_can(dept) then raise exception 'Only this department''s Head, the CEO, the COO and the owner read its notes.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('department', d.name, 'department_id', d.id, 'week_of', n.week_of,
            'author', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = n.author),
            'went_well', n.went_well, 'stuck', n.stuck, 'fixes', n.fixes, 'help', n.help, 'updated_at', n.updated_at) order by n.week_of desc, d.name), '[]'::jsonb)
    from (select * from public.hq_dept_notes x where dept is null or x.department_id = dept order by x.week_of desc limit 60) n join public.departments d on d.id = n.department_id);
end $$;
revoke all on function public.dept_notes(bigint) from public, anon;
grant execute on function public.dept_notes(bigint) to authenticated;

-- the owner picks each department's job tab
create or replace function public.dept_desk_kind_set(dept bigint, kind_ text)
 returns boolean language plpgsql security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.has_permission('structure.manage')) then raise exception 'Only the owner sets a department''s job tab.' using errcode = '42501'; end if;
  if kind_ is not null and kind_ not in ('business', 'technology', 'legal', 'finance') then raise exception 'Unknown job tab.'; end if;
  update public.departments set desk_kind = kind_ where id = dept;
  if not found then raise exception 'Department not found.'; end if;
  perform public.gov_log('dept.desk_kind', 'allowed', 'info', null, jsonb_build_object('department_id', dept, 'kind', kind_), null, null, null);
  return true;
end $$;
revoke all on function public.dept_desk_kind_set(bigint, text) from public, anon;
grant execute on function public.dept_desk_kind_set(bigint, text) to authenticated;

-- ---------- routines and targets ----------
update public.position_routine_steps s set app = 'dept:note', title = 'Write the weekly note to the CEO',
  hint = 'What went well, what got stuck and why, and the fixes for next week. The owner, the CEO and the COO read it.'
 from public.positions x where x.id = s.position_id and x.code in ('bizdev_head', 'tech_manager', 'finance_manager') and s.app = 'ws:chat' and s.title like 'Weekly % to the owner';
insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select x.id, v.part, v.days, v.sort, v.title, v.hint, v.app, v.counter
  from public.positions x, (values
    ('morning', '{1,2,3,4,5,6}'::smallint[], 1, 'Check your team today', 'Who has late work and who needs help.', null, 'team_open'),
    ('morning', '{1,2,3,4,5,6}'::smallint[], 2, 'Check contracts and signatures', 'Contracts ending within 30 days and documents still waiting for signatures.', 'dept:job', null),
    ('day', '{1,2,3,4,5,6}'::smallint[], 3, 'Review submitted work', 'Approve it or send it back with a clear note.', 'ws:work', 'to_review'),
    ('day', '{1,2,3,4,5,6}'::smallint[], 4, 'Finish or update your tasks', 'Move each task on, or say what blocks it.', 'ws:work', 'my_tasks'),
    ('evening', '{5}'::smallint[], 5, 'Write the weekly note to the CEO', 'What went well, what got stuck and why, and the fixes for next week.', 'dept:note', null)
  ) v(part, days, sort, title, hint, app, counter)
 where x.code = 'legal_head' and not exists (select 1 from public.position_routine_steps s where s.position_id = x.id);

insert into public.position_kpis (position_id, kpi_key, target, sort)
select p.id, s.k, l.default_target, s.o
  from (values ('legal_head', 'team_tasks_on_time', 1), ('legal_head', 'team_routine_done', 2), ('legal_head', 'reviews_fast', 3),
               ('finance_manager', 'team_tasks_on_time', 1), ('finance_manager', 'team_routine_done', 2), ('finance_manager', 'reviews_fast', 3)) s(code, k, o)
  join public.positions p on p.code = s.code join public.kpi_library l on l.key = s.k
on conflict (position_id, kpi_key) do nothing;

commit;
