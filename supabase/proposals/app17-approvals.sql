-- MIGRATION: App 17 Approvals.
-- Built on the governance engine's approvals (gov_approvals, gov_approval_steps, gov_request_approval, gov_decide,
-- gov_cancel_approval, gov_rule_ok, gov_log): no second approval system.
-- 1. "Waiting for me": one inbox of every decision waiting for the person across HQ - governance approvals they may
--    decide now, leave requests, submitted timesheets, work to review, client payments to confirm, staff invitation
--    requests and finished AI prototypes - each opened in its own app.
-- 2. Requests: active staff raise purchase, document and general requests; the steps come from routing rules by
--    kind and amount (apv_policies), which only the owner changes. Requests are gov_approvals of kind
--    request_purchase / request_document / request_general, decided step by step with gov_decide (separation of
--    duties and step rules unchanged), withdrawn with gov_cancel_approval.
-- 3. My requests, request detail with every step, and the person's decision history.
-- Additive only. Tested only on a disposable private copy (tests/db/app17_approvals_test.sql).

begin;

create table public.apv_policies (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('purchase', 'document', 'general')),
  min_amount_cents bigint not null default 0 check (min_amount_cents >= 0 and min_amount_cents <= 100000000000),
  steps text[] not null,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  unique (kind, min_amount_cents),
  constraint apv_policies_steps check (cardinality(steps) between 1 and 5
    and steps <@ array['owner', 'people_admin', 'security_admin', 'finance_admin', 'dept_head', 'senior']::text[])
);
-- defaults (GHS): purchases under 1,000 need the department head; from 1,000 also finance; from 10,000 also the owner
insert into public.apv_policies (kind, min_amount_cents, steps) values
  ('purchase', 0, array['dept_head']), ('purchase', 100000, array['dept_head', 'finance_admin']), ('purchase', 1000000, array['dept_head', 'finance_admin', 'owner']),
  ('document', 0, array['dept_head']), ('general', 0, array['dept_head']);

alter table public.apv_policies enable row level security;
create policy "staff see approval routing" on public.apv_policies for select to authenticated using ((select public.is_staff()));
revoke all on public.apv_policies from public, anon, authenticated;
grant select on public.apv_policies to authenticated;
create trigger log_apv_policies after insert or update or delete on public.apv_policies for each row execute function public.log_activity();

-- ---------- helpers ----------
create or replace function public.apv_rule_label(rule_ text)
 returns text language sql immutable set search_path to '' as $$
  select case rule_ when 'owner' then 'The owner' when 'dept_head' then 'Department head' when 'finance_admin' then 'Finance'
    when 'people_admin' then 'People admin' when 'security_admin' then 'Security admin' when 'senior' then 'A more senior person' else rule_ end;
$$;
create or replace function public.apv_route(kind_ text, amount_cents_ bigint)
 returns text[] language sql stable security definer set search_path to '' as $$
  select steps from public.apv_policies where kind = kind_ and min_amount_cents <= coalesce(amount_cents_, 0) order by min_amount_cents desc limit 1;
$$;
-- may the current person decide this approval's next step now? (same test as gov_my_approvals)
create or replace function public.apv_can_decide(aid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (
    select 1 from public.gov_approvals a
    join lateral (select * from public.gov_approval_steps x where x.approval_id = a.id and x.decision is null order by x.step_no limit 1) s on true
   where a.id = aid and a.status = 'pending' and a.requested_by <> (select auth.uid())
     and coalesce(nullif(a.subject ->> 'profile_id', '')::uuid, '00000000-0000-0000-0000-000000000000') <> (select auth.uid())
     and not exists (select 1 from public.gov_approval_steps x where x.approval_id = a.id and x.decided_by = (select auth.uid()))
     and public.gov_rule_ok(s.rule, nullif(a.subject ->> 'profile_id', '')::uuid, a.requested_by));
$$;

-- ---------- requests ----------
create or replace function public.apv_request(kind_ text, title_ text, details_ text, amount_cents_ bigint, currency_ text, needed_by_ date, link_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := auth.uid(); t text := btrim(coalesce(title_, '')); d text := btrim(coalesce(details_, '')); l text := nullif(btrim(coalesce(link_, '')), '');
        cur text := upper(coalesce(nullif(btrim(currency_), ''), 'GHS')); steps text[]; r jsonb; today date := (now() at time zone 'Africa/Accra')::date;
begin
  if me is null or public.is_admin() then raise exception 'As the owner you decide requests; you do not need to send one.' using errcode = '42501'; end if;
  if not public.ap_active_staff(me) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  if kind_ is null or kind_ not in ('purchase', 'document', 'general') then raise exception 'Choose what kind of request it is.'; end if;
  if char_length(t) < 3 or char_length(t) > 160 then raise exception 'Give the request a title (3 to 160 characters).'; end if;
  if char_length(d) < 5 or char_length(d) > 4000 then raise exception 'Explain what you need and why (5 to 4000 characters).'; end if;
  if kind_ = 'purchase' and (amount_cents_ is null or amount_cents_ <= 0) then raise exception 'Give the amount for a purchase.'; end if;
  if amount_cents_ is not null and (amount_cents_ <= 0 or amount_cents_ > 100000000000) then raise exception 'Give an amount between 0.01 and 1,000,000,000.'; end if;
  if cur not in ('GHS', 'USD', 'EUR', 'GBP', 'NGN') then raise exception 'Choose the currency.'; end if;
  if needed_by_ is not null and (needed_by_ < today or needed_by_ > today + 730) then raise exception 'The needed-by date must be from today up to two years ahead.'; end if;
  if l is not null and (char_length(l) > 500 or l !~* '^https?://[^\s]+$') then raise exception 'The link must start with http:// or https://.'; end if;
  if (select count(*) from public.gov_approvals where requested_by = me and status = 'pending' and kind like 'request\_%') >= 50 then raise exception 'You have 50 requests waiting. Withdraw some first.'; end if;
  steps := public.apv_route(kind_, amount_cents_);
  if steps is null then raise exception 'There is no approval route for this kind of request. Ask the owner.'; end if;
  r := public.gov_request_approval('request_' || kind_, t,
    jsonb_strip_nulls(jsonb_build_object('details', d, 'amount_cents', amount_cents_, 'currency', case when amount_cents_ is not null then cur end, 'needed_by', needed_by_, 'link', l,
      'departments', (select string_agg(dp.name, ', ' order by dp.name) from public.department_members m join public.departments dp on dp.id = m.department_id where m.profile_id = me))),
    steps);
  if not coalesce((r ->> 'ok')::boolean, false) then raise exception '%', coalesce(r ->> 'error', 'The request could not be sent.'); end if;
  return (r ->> 'id')::bigint;
end $$;

-- returns gov_decide's answer ({ok, status} or {ok:false, error}) without raising, so the engine's record of a
-- refused attempt (own request, same person twice, step rule not met) stays in the security log
create or replace function public.apv_decide(aid bigint, approve_ boolean, note_ text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  if char_length(coalesce(note_, '')) > 500 then return jsonb_build_object('ok', false, 'error', 'Keep the note under 500 characters.'); end if;
  return public.gov_decide(aid, coalesce(approve_, false), nullif(btrim(coalesce(note_, '')), ''));
end $$;

create or replace function public.apv_withdraw(aid bigint, why_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare r jsonb;
begin
  r := public.gov_cancel_approval(aid, nullif(btrim(coalesce(why_, '')), ''));
  if not coalesce((r ->> 'ok')::boolean, false) then raise exception '%', coalesce(r ->> 'error', 'It could not be withdrawn.'); end if;
  return true;
end $$;

-- ---------- reading ----------
create or replace function public.apv_steps(aid bigint)
 returns json language sql stable security definer set search_path to '' as $$
  select coalesce(json_agg(json_build_object('step', s.step_no, 'rule', s.rule, 'who', public.apv_rule_label(s.rule), 'decision', s.decision,
      'decided_by', p.name, 'note', s.note, 'decided_at', s.decided_at) order by s.step_no), '[]'::json)
    from public.gov_approval_steps s left join public.profiles p on p.id = s.decided_by where s.approval_id = aid;
$$;

create or replace function public.apv_get(aid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare a public.gov_approvals;
begin
  select * into a from public.gov_approvals where id = aid;
  if not found or not (public.gov_can_see_approval(aid) or public.apv_can_decide(aid)) then raise exception 'Request not found.' using errcode = '42501'; end if;
  return json_build_object('id', a.id, 'kind', a.kind, 'title', a.title, 'subject', a.subject, 'status', a.status, 'created_at', a.created_at, 'closed_at', a.closed_at,
    'requested_by', a.requested_by, 'requester', (select name from public.profiles where id = a.requested_by), 'steps', public.apv_steps(a.id),
    'can_decide', public.apv_can_decide(a.id), 'can_withdraw', a.requested_by = auth.uid() and a.status = 'pending',
    'waiting_on', (select public.apv_rule_label(s.rule) from public.gov_approval_steps s where s.approval_id = a.id and s.decision is null and a.status = 'pending' order by s.step_no limit 1));
end $$;

create or replace function public.apv_mine()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(json_build_object('id', a.id, 'kind', a.kind, 'title', a.title, 'status', a.status, 'created_at', a.created_at, 'closed_at', a.closed_at,
      'amount_cents', (a.subject ->> 'amount_cents')::bigint, 'currency', a.subject ->> 'currency',
      'steps_total', (select count(*) from public.gov_approval_steps s where s.approval_id = a.id),
      'steps_done', (select count(*) from public.gov_approval_steps s where s.approval_id = a.id and s.decision = 'approve'),
      'waiting_on', (select public.apv_rule_label(s.rule) from public.gov_approval_steps s where s.approval_id = a.id and s.decision is null and a.status = 'pending' order by s.step_no limit 1))
      order by (a.status = 'pending') desc, a.created_at desc), '[]'::json)
    from (select * from public.gov_approvals where requested_by = auth.uid() and (status = 'pending' or created_at > now() - interval '180 days') order by id desc limit 200) a);
end $$;

create or replace function public.apv_history()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(json_build_object('id', a.id, 'kind', a.kind, 'title', a.title, 'requester', p.name, 'status', a.status,
      'decision', s.decision, 'note', s.note, 'decided_at', s.decided_at, 'step', s.step_no) order by s.decided_at desc), '[]'::json)
    from (select * from public.gov_approval_steps where decided_by = auth.uid() and decided_at > now() - interval '180 days' order by decided_at desc limit 200) s
    join public.gov_approvals a on a.id = s.approval_id left join public.profiles p on p.id = a.requested_by);
end $$;

-- everything waiting for the current person's decision, across HQ
create or replace function public.apv_inbox()
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); items jsonb := '[]'::jsonb;
begin
  if not (adm or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  -- governance approvals (including requests) whose next step this person may decide
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'approval', 'id', a.id, 'title', a.title, 'who', p.name, 'since', a.created_at,
      'kind', a.kind, 'step', s.step_no, 'steps', (select count(*) from public.gov_approval_steps z where z.approval_id = a.id), 'as', public.apv_rule_label(s.rule),
      'amount_cents', (a.subject ->> 'amount_cents')::bigint, 'currency', a.subject ->> 'currency'))
    from public.gov_approvals a
    join lateral (select * from public.gov_approval_steps x where x.approval_id = a.id and x.decision is null order by x.step_no limit 1) s on true
    left join public.profiles p on p.id = a.requested_by
   where a.status = 'pending' and public.apv_can_decide(a.id)), '[]'::jsonb);
  -- leave requests (App 06)
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'leave', 'id', r.id, 'title', coalesce(t.name, 'Leave') || ': ' || to_char(r.starts_on, 'DD Mon') ||
      case when r.ends_on <> r.starts_on then ' – ' || to_char(r.ends_on, 'DD Mon') else '' end || ' (' || trim(trailing '.' from trim(trailing '0' from r.days::text)) || ' day' || case when r.days = 1 then '' else 's' end || ')',
      'who', p.name, 'since', r.created_at))
    from public.leave_requests r left join public.leave_types t on t.id = r.type_id left join public.profiles p on p.id = r.profile_id
   where r.status = 'requested' and public.leave_can_decide(r.id)), '[]'::jsonb);
  -- timesheets (App 11)
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'timesheet', 'id', s.id, 'title', 'Timesheet, week of ' || to_char(s.week_start, 'DD Mon') ||
      ' (' || round((select coalesce(sum(minutes), 0) from public.time_entries e where e.sheet_id = s.id) / 60.0, 1) || ' h)', 'who', p.name, 'since', s.submitted_at))
    from public.timesheets s join public.profiles p on p.id = s.profile_id where s.status = 'submitted' and s.profile_id <> me and public.ts_can_decide(s.profile_id)), '[]'::jsonb);
  -- work submitted for review
  items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'work', 'id', w.id, 'title', w.title, 'who', p.name, 'since', coalesce(w.submitted_at, w.updated_at)))
    from public.work_items w left join public.profiles p on p.id = w.assignee
   where w.status = 'submitted' and w.assignee <> me and (w.reviewer = me or (adm and w.reviewer is null))), '[]'::jsonb);
  -- client payments to confirm
  if adm or public.has_permission('finance.approve') then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'payment', 'id', y.id, 'title', 'Payment ' || coalesce(y.reference, '#' || y.id),
        'who', coalesce(nullif(c.company, ''), c.name), 'since', y.created_at, 'amount_cents', y.amount_cents, 'currency', y.currency))
      from public.payments y left join public.profiles c on c.id = y.client_id where y.status = 'pending'), '[]'::jsonb);
  end if;
  if adm then
    -- staff invitation requests
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'invite', 'id', i.id, 'title', 'Invite ' || i.name || coalesce(' as ' || i.title, ''), 'who', p.name, 'since', i.created_at))
      from public.invite_requests i left join public.profiles p on p.id = i.requested_by where i.status = 'requested'), '[]'::jsonb);
    -- finished AI prototypes
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'prototype', 'id', b.id, 'title', 'Prototype: ' || b.title, 'who', p.name, 'since', b.updated_at))
      from public.ai_builds b left join public.profiles p on p.id = b.created_by where b.status = 'ready'), '[]'::jsonb);
  end if;
  return json_build_object('items', (select coalesce(jsonb_agg(x order by (x ->> 'since')::timestamptz nulls last), '[]'::jsonb) from jsonb_array_elements(items) x),
    'counts', (select coalesce(jsonb_object_agg(src, n), '{}'::jsonb) from (select x ->> 'source' src, count(*) n from jsonb_array_elements(items) x group by 1) c),
    'is_owner', adm, 'can_request', not adm and public.ap_active_staff(me));
end $$;

-- ---------- routing rules ----------
create or replace function public.apv_policies_list()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_staff() then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(json_build_object('kind', kind, 'min_amount_cents', min_amount_cents, 'steps', steps,
      'labels', (select json_agg(public.apv_rule_label(x) order by o) from unnest(steps) with ordinality u(x, o))) order by kind, min_amount_cents), '[]'::json)
    from public.apv_policies);
end $$;

-- the owner replaces one kind's routing: rows [{"min_amount_cents": 0, "steps": ["dept_head"]}, ...]; the first must start at 0
create or replace function public.apv_policy_save(kind_ text, rows_ jsonb)
 returns int language plpgsql volatile security definer set search_path to '' as $$
declare x jsonb; n int := 0; mins bigint[] := '{}'; m bigint; st text[];
begin
  if not public.is_admin() then raise exception 'Only the owner changes approval routing.' using errcode = '42501'; end if;
  if kind_ not in ('purchase', 'document', 'general') then raise exception 'Unknown kind of request.'; end if;
  if rows_ is null or jsonb_typeof(rows_) <> 'array' or jsonb_array_length(rows_) not between 1 and 6 then raise exception 'Give 1 to 6 routing rows.'; end if;
  for x in select * from jsonb_array_elements(rows_) loop
    m := (x ->> 'min_amount_cents')::bigint;
    if m is null or m < 0 or m > 100000000000 then raise exception 'Each row needs an amount from 0.'; end if;
    if m = any (mins) then raise exception 'Two rows start at the same amount.'; end if;
    mins := mins || m;
    select array_agg(v) into st from jsonb_array_elements_text(x -> 'steps') v;
    if st is null or cardinality(st) not between 1 and 5 or not st <@ array['owner', 'people_admin', 'security_admin', 'finance_admin', 'dept_head', 'senior']::text[] then
      raise exception 'Each row needs 1 to 5 known steps.'; end if;
  end loop;
  if not 0 = any (mins) then raise exception 'The first row must start at 0.'; end if;
  delete from public.apv_policies where kind = kind_;
  for x in select * from jsonb_array_elements(rows_) loop
    insert into public.apv_policies (kind, min_amount_cents, steps, updated_by)
    values (kind_, (x ->> 'min_amount_cents')::bigint, (select array_agg(v) from jsonb_array_elements_text(x -> 'steps') v), auth.uid());
    n := n + 1;
  end loop;
  perform public.gov_log('approval.routing', 'allowed', 'info', null, jsonb_build_object('kind', kind_), null, rows_, null);
  return n;
end $$;

-- ---------- rights ----------
revoke all on function public.apv_rule_label(text), public.apv_route(text, bigint), public.apv_can_decide(bigint), public.apv_steps(bigint),
  public.apv_request(text, text, text, bigint, text, date, text), public.apv_decide(bigint, boolean, text), public.apv_withdraw(bigint, text),
  public.apv_get(bigint), public.apv_mine(), public.apv_history(), public.apv_inbox(), public.apv_policies_list(), public.apv_policy_save(text, jsonb) from public, anon;
grant execute on function public.apv_request(text, text, text, bigint, text, date, text), public.apv_decide(bigint, boolean, text), public.apv_withdraw(bigint, text),
  public.apv_get(bigint), public.apv_mine(), public.apv_history(), public.apv_inbox(), public.apv_policies_list(), public.apv_policy_save(text, jsonb) to authenticated;
revoke all on function public.apv_route(text, bigint), public.apv_can_decide(bigint), public.apv_steps(bigint) from authenticated;

commit;
