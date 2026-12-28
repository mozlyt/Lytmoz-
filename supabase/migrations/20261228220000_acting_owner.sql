-- Acting owner (28 Dec 2026). App 01 Owner / Founder.
-- The owner can lend "every approval" to one trusted staff member for a set period (at most 90 days, ends by itself,
-- can be stopped at any time) through the existing Delegations tab (owner_delegations, power 'acting_owner').
-- While it runs, that person sees the Owner dashboard and the Owner approvals, and nothing else of the owner's HQ, and can
-- decide what waits for the owner: requests (Approvals app), time off, timesheets, work reviews, client payment
-- confirmations, designs, videos, staff invitation requests, AI prototypes and Organization Room posts.
-- Signing stays with each signer (sg_sign checks the signer is the person signed in; the saved signature is the owner's own),
-- so the acting owner never signs for the owner; they see how many signatures and owner-only items still wait for the owner.
-- What stays with the owner alone: reported private conversations, permission exceptions, invitations to the board,
-- CEO or COO, pinning or removing posts already visible, and everything that was never an approval (ownership, authority
-- rules, successor, service keys, sign-in security, paying money out, permanent deletes).
-- Nobody decides their own item: the existing "not your own" checks stay, and every acting check adds one of its own.
-- Before: the Delegations tab saved lent powers but no database check read them (has_delegated_power had no caller).
-- Each replaced function below is the live definition of 28 Dec 2026 with only the marked acting-owner lines added.

begin;

-- ---------- the power ----------
alter table public.owner_delegations drop constraint owner_delegations_power_check;
alter table public.owner_delegations add constraint owner_delegations_power_check check (power = any (array[
  'acting_owner', 'appoint_remove_executives', 'approve_leadership_invitations', 'suspend_remove_staff', 'approve_ai_prototype', 'confirm_client_payments']));

-- true for an active staff member who holds a running, unrevoked acting-owner delegation (never for the owner)
create or replace function public.acting_owner()
returns boolean language sql stable security definer set search_path to '' as $$
  select public.has_delegated_power('acting_owner')
     and exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active');
$$;
create or replace function public.owner_or_acting()
returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or public.acting_owner();
$$;
-- the approval-routing steps an acting owner may decide: the owner's own step and the steps the owner may decide anyway,
-- never a permission exception (that changes who may do what)
create or replace function public.acting_rule_ok(kind_ text, rule_ text)
returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce(kind_, '') <> 'exception' and rule_ in ('owner', 'dept_head', 'finance_admin') and public.acting_owner();
$$;
revoke all on function public.acting_owner() from public, anon;
revoke all on function public.owner_or_acting() from public, anon;
revoke all on function public.acting_rule_ok(text, text) from public, anon, authenticated;
grant execute on function public.acting_owner() to authenticated;
grant execute on function public.owner_or_acting() to authenticated;

-- who is acting owner now: for the owner, the running and coming handovers; for anyone else, their own (or nothing)
create or replace function public.owner_acting_status()
returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if public.is_admin() then
    return json_build_object('owner', true, 'acting', false, 'handovers', coalesce((select json_agg(json_build_object(
        'id', d.id, 'person', p.name, 'starts_at', d.starts_at, 'ends_at', d.ends_at, 'running', d.starts_at <= now()) order by d.starts_at)
      from public.owner_delegations d join public.profiles p on p.id = d.delegate_id
     where d.power = 'acting_owner' and d.ends_at > now()
       and not exists (select 1 from public.owner_delegation_revocations r where r.delegation_id = d.id)), '[]'::json));
  end if;
  -- for the acting owner: counts only (no titles) of what still waits for the owner's own decision or signature
  return coalesce((select json_build_object('owner', false, 'acting', d.starts_at <= now(), 'starts_at', d.starts_at, 'ends_at', d.ends_at,
        'given_by', (select o.name from public.profiles o where o.id = d.created_by),
        'needs_owner', case when d.starts_at <= now() then json_build_object(
          'signatures', (select count(*) from public.hq_sg_signers g join public.hq_sg_requests q on q.id = g.request_id
                          join public.profiles o on o.id = g.profile_id and o.role = 'admin' where g.status = 'current' and q.status = 'sent'),
          'leadership_invites', (select count(*) from public.invite_requests i join public.positions x on x.id = i.position_id where i.status = 'requested' and x.level <= 2),
          'exceptions', (select count(*) from public.gov_approvals a where a.status = 'pending' and a.kind = 'exception'),
          'reported_chats', (select count(*) from public.chat_reports c where c.status = 'open')) end)
      from public.owner_delegations d
     where d.power = 'acting_owner' and d.delegate_id = me and d.ends_at > now()
       and exists (select 1 from public.staff s where s.profile_id = me and s.status = 'active')
       and not exists (select 1 from public.owner_delegation_revocations r where r.delegation_id = d.id)
     order by d.starts_at limit 1), json_build_object('owner', false, 'acting', false));
end $$;
revoke all on function public.owner_acting_status() from public, anon;
grant execute on function public.owner_acting_status() to authenticated;

-- confirm or reject a client's reported payment (the Owner approvals screen; the payment guard trigger still checks the change)
create or replace function public.owner_payment_decide(pid bigint, confirm_ boolean)
returns text language plpgsql security definer set search_path to '' as $$
declare y public.payments;
begin
  if not public.owner_or_acting() then raise exception 'Only the owner or the acting owner can do this.' using errcode = '42501'; end if;
  select * into y from public.payments where id = pid for update;
  if not found then raise exception 'Payment not found.'; end if;
  if y.status <> 'pending' then raise exception 'This payment has already been decided.'; end if;
  if y.client_id = auth.uid() then raise exception 'You reported this payment, so someone else has to confirm or reject it.'; end if;
  update public.payments set status = case when confirm_ then 'confirmed' else 'rejected' end where id = pid;
  return case when confirm_ then 'confirmed' else 'rejected' end;
end $$;
revoke all on function public.owner_payment_decide(bigint, boolean) from public, anon;
grant execute on function public.owner_payment_decide(bigint, boolean) to authenticated;

-- ---------- Owner dashboard figures ----------
CREATE OR REPLACE FUNCTION public.owner_health()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m timestamptz := date_trunc('month', now());
begin
  if not public.owner_or_acting() then raise exception 'Only the owner can open the owner dashboard.'; end if; -- acting owner: owner_or_acting
  return json_build_object(
    'people', json_build_object(
      'staff', (select count(*) from public.staff where status = 'active'),
      'suspended', (select count(*) from public.staff where status = 'suspended'),
      'departments', (select count(*) from public.departments),
      'vacant_positions', (select count(*) from public.positions p where p.is_active and not exists (
        select 1 from public.position_assignments a where a.position_id = p.id and (a.ends_on is null or a.ends_on >= current_date)))),
    'work', json_build_object(
      'active', (select count(*) from public.work_items where status in ('assigned', 'in_progress', 'returned')),
      'overdue', (select count(*) from public.work_items where status in ('assigned', 'in_progress', 'returned') and due_on < current_date),
      'waiting_review', (select count(*) from public.work_items where status = 'submitted')),
    'money', json_build_object(
      'paid_this_month', coalesce((select json_object_agg(currency, cents) from (select currency, sum(amount_cents) cents from public.payments
                          where status = 'confirmed' and coalesce(reviewed_at, created_at) >= m group by currency) s), '{}'::json),
      'unpaid', coalesce((select json_object_agg(currency, cents) from (select currency, sum(amount_cents - paid_cents) cents from public.invoices
                          where status = 'due' group by currency) s), '{}'::json),
      'overdue_invoices', (select count(*) from public.invoices where status = 'due' and due_on < current_date),
      'ai_spend_usd_cents', (select coalesce(sum(cost_cents), 0) from public.ai_usage where created_at >= m)),
    'clients', json_build_object(
      'new_requests', (select count(*) from public.service_requests where status = 'new'),
      'open_changes', (select count(*) from public.change_requests where status = 'open'),
      'payments_to_confirm', (select count(*) from public.payments where status = 'pending')),
    'risk', json_build_object(
      'escalated_tasks', (select count(*) from public.work_items w where public.work_escalated(w)),
      'reported_chats', (select count(*) from public.chat_reports where status = 'open'),
      'failed_services', (select count(*) from public.integrations where status = 'failed'),
      'code_required', (select require_code from public.owner_security where id = 1)),
    'as_of', now());
end $function$;

-- ---------- requests (Approvals app) ----------
CREATE OR REPLACE FUNCTION public.apv_can_decide(aid bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.gov_approvals a
    join lateral (select * from public.gov_approval_steps x where x.approval_id = a.id and x.decision is null order by x.step_no limit 1) s on true
   where a.id = aid and a.status = 'pending' and a.requested_by <> (select auth.uid())
     and coalesce(nullif(a.subject ->> 'profile_id', '')::uuid, '00000000-0000-0000-0000-000000000000') <> (select auth.uid())
     and not exists (select 1 from public.gov_approval_steps x where x.approval_id = a.id and x.decided_by = (select auth.uid()))
     and (public.gov_rule_ok(s.rule, nullif(a.subject ->> 'profile_id', '')::uuid, a.requested_by)
          or public.acting_rule_ok(a.kind, s.rule))); -- acting owner
$function$;

CREATE OR REPLACE FUNCTION public.gov_decide(aid bigint, approve boolean, note_ text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.gov_approvals; s public.gov_approval_steps; subj uuid; e public.gov_exceptions; gid bigint;
begin
  select * into a from public.gov_approvals where id = aid for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Not found.'); end if;
  if a.status <> 'pending' then return jsonb_build_object('ok', false, 'error', 'This approval is already closed.'); end if;
  select * into s from public.gov_approval_steps where approval_id = aid and decision is null order by step_no limit 1;
  subj := nullif(a.subject ->> 'profile_id', '')::uuid;
  if a.requested_by = auth.uid() or subj = auth.uid() then
    perform public.gov_log('approval.decide', 'denied', 'warning', subj, jsonb_build_object('approval_id', aid, 'step', s.step_no), null, null, 'own request');
    return jsonb_build_object('ok', false, 'error', 'Nobody decides a request they made or that is about them.'); end if;
  if exists (select 1 from public.gov_approval_steps x where x.approval_id = aid and x.decided_by = auth.uid()) then
    perform public.gov_log('approval.decide', 'denied', 'warning', subj, jsonb_build_object('approval_id', aid, 'step', s.step_no), null, null, 'separation of duties');
    return jsonb_build_object('ok', false, 'error', 'You already decided an earlier step; another person must decide this one.'); end if;
  if not (public.gov_rule_ok(s.rule, subj, a.requested_by) or public.acting_rule_ok(a.kind, s.rule)) then -- acting owner
    perform public.gov_log('approval.decide', 'denied', 'warning', subj, jsonb_build_object('approval_id', aid, 'step', s.step_no, 'rule', s.rule), null, null, 'rule not met');
    return jsonb_build_object('ok', false, 'error', 'This step needs ' || replace(s.rule, '_', ' ') || '.'); end if;
  if not approve and coalesce(btrim(note_), '') = '' then return jsonb_build_object('ok', false, 'error', 'Say why it is rejected.'); end if;
  update public.gov_approval_steps set decided_by = auth.uid(), decision = case when approve then 'approve' else 'reject' end,
    note = left(note_, 500), decided_at = now() where approval_id = aid and step_no = s.step_no;
  if not approve then
    update public.gov_approvals set status = 'rejected', closed_at = now() where id = aid;
  elsif not exists (select 1 from public.gov_approval_steps x where x.approval_id = aid and x.decision is null) then
    update public.gov_approvals set status = 'approved', closed_at = now() where id = aid;
    if a.kind = 'exception' then
      select * into e from public.gov_exceptions where approval_id = aid;
      insert into public.permission_grants (permission, profile_id, deny, expires_at, reason, granted_by)
      values (e.permission, e.profile_id, e.effect = 'deny', now() + make_interval(days => e.days), left('Exception #' || e.id || ': ' || e.reason, 300), auth.uid())
      returning id into gid;
      update public.gov_exceptions set grant_id = gid where id = e.id;
      perform public.gov_log('exception.applied', 'allowed', 'warning', e.profile_id, jsonb_build_object('permission', e.permission, 'exception_id', e.id),
        null, jsonb_build_object('grant_id', gid, 'effect', e.effect, 'days', e.days), e.reason);
    end if;
  end if;
  perform public.gov_log('approval.decide', 'allowed', 'info', subj, jsonb_build_object('approval_id', aid, 'step', s.step_no, 'rule', s.rule,
    'acting_owner', not public.is_admin() and public.acting_rule_ok(a.kind, s.rule)), -- acting owner: marked in the trail
    null, jsonb_build_object('decision', case when approve then 'approve' else 'reject' end), note_);
  return jsonb_build_object('ok', true, 'status', (select status from public.gov_approvals where id = aid));
end $function$;

-- ---------- time off ----------
CREATE OR REPLACE FUNCTION public.leave_can_decide(rid bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.leave_requests r
     where r.id = rid
       and (r.profile_id <> (select auth.uid()) or public.hq_owner_alone('people.records'))
       and (
       public.is_admin()
       or (r.profile_id <> (select auth.uid()) and public.acting_owner()) -- acting owner
       or (exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') and (
            public.has_permission('people.records')
            or exists (select 1 from public.reporting_lines l where l.profile_id = r.profile_id and l.manager_id = (select auth.uid())
                         and l.kind = 'direct' and l.ends_on is null)
            or exists (select 1 from public.departments d join public.department_members m on m.department_id = d.id
                        where d.head = (select auth.uid()) and m.profile_id = r.profile_id)))));
$function$;

-- ---------- timesheets ----------
CREATE OR REPLACE FUNCTION public.ts_can_decide(person uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select (person is distinct from (select auth.uid()) or public.hq_owner_alone('work.review'))
     and (public.is_admin() or (person is distinct from (select auth.uid()) and public.acting_owner()) -- acting owner
          or public.supervises(person, 'work.review'));
$function$;

CREATE OR REPLACE FUNCTION public.ts_decide(sid bigint, approve boolean, note_ text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sh public.timesheets; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  select * into sh from public.timesheets where id = sid for update;
  if not found or not (public.ts_can_see(sh.profile_id) or public.ts_can_decide(sh.profile_id)) then raise exception 'Timesheet not found.'; end if; -- acting owner: or ts_can_decide
  if not public.ts_can_decide(sh.profile_id) then raise exception 'You cannot approve this timesheet.' using errcode = '42501'; end if;
  if sh.status <> 'submitted' then raise exception 'Only a submitted week can be approved or returned.'; end if;
  if not approve and n is null then raise exception 'Say what needs correcting.'; end if;
  update public.timesheets set status = case when approve then 'approved' else 'returned' end, decided_by = auth.uid(), decided_at = now(), decision_note = n where id = sid;
  insert into public.timesheet_events (sheet_id, actor, kind, note) values (sid, auth.uid(), case when approve then 'approved' else 'returned' end, n);
  if sh.profile_id = auth.uid() then
    perform public.gov_log('approval.owner_self','allowed','warning',null,
      jsonb_build_object('app',11,'item','timesheet','id',sh.id,'week_start',sh.week_start),
      jsonb_build_object('status','submitted'),
      jsonb_build_object('status',case when approve then 'approved' else 'returned' end),
      'Nobody else can approve timesheets, so the owner decided their own week.'||coalesce(' Note: '||n,''));
  end if;
  return case when approve then 'approved' else 'returned' end;
end $function$;

-- ---------- work sent for review (only work the owner would review: no reviewer named, or the owner named) ----------
CREATE OR REPLACE FUNCTION public.can_review_work(w work_items)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select w.assignee is distinct from (select auth.uid()) and (public.is_admin() or w.reviewer = (select auth.uid()) or w.assigned_by = (select auth.uid()) or public.supervises(w.assignee, 'work.review')
    or (public.acting_owner() and (w.reviewer is null or exists (select 1 from public.profiles o where o.id = w.reviewer and o.role = 'admin')))); -- acting owner
$function$;

CREATE OR REPLACE FUNCTION public.can_see_work(item bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.work_items w where w.id = item and (
    public.is_admin() or w.assignee = (select auth.uid()) or w.assigned_by = (select auth.uid()) or w.reviewer = (select auth.uid())
    or public.supervises(w.assignee, 'work.review')
    or (w.status = 'submitted' and public.can_review_work(w)) -- acting owner: the work waiting for their review
    or (public.work_escalated(w) and exists (select 1 from public.staff s where s.profile_id = (select auth.uid())) and (
      exists (select 1 from public.positions p where p.id in (select public.my_position_ids((select auth.uid()))) and p.level <= 2)
      or exists (select 1 from public.departments d where d.id = w.department_id and d.head = (select auth.uid()))))));
$function$;

-- ---------- designs and videos ----------
CREATE OR REPLACE FUNCTION public.ds_can(k text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select public.ds_open() and (public.is_admin() or case k
   when 'use' then public.has_permission('design.use') or public.has_permission('design.templates')
   when 'templates' then public.has_permission('design.templates')
   when 'approve' then public.has_permission('design.approve') or public.acting_owner() -- acting owner
   when 'view' then public.has_permission('design.use') or public.has_permission('design.templates') or public.has_permission('design.approve')
   else false end)
$function$;

-- ---------- staff invitation requests (never to the board, CEO or COO, never their own request) ----------
CREATE OR REPLACE FUNCTION public.decide_invite_request(req bigint, approve boolean, note_ text DEFAULT NULL::text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.invite_requests; inv public.staff_invites;
begin
  if not public.owner_or_acting() then raise exception 'Only the owner can approve invitations.'; end if; -- acting owner: owner_or_acting
  select * into r from public.invite_requests where id = req for update;
  if not found then raise exception 'Request not found.'; end if;
  if r.status <> 'requested' then raise exception 'This request has already been decided.'; end if;
  if not public.is_admin() then -- acting owner limits
    if r.requested_by = auth.uid() then raise exception 'You made this request, so the owner decides it.'; end if;
    if exists (select 1 from public.positions p where p.id = r.position_id and p.level <= 2) then
      raise exception 'Only the owner approves an invitation to the board, the CEO or the COO.'; end if;
  end if;
  if approve then
    insert into public.staff_invites (name, email, department_id, kind, title, reports_to, invited_by, position_id)
    values (r.name, r.email, r.department_id, r.kind, r.title, r.reports_to, auth.uid(), r.position_id) returning * into inv;
  end if;
  update public.invite_requests set status = case when approve then 'approved' else 'declined' end,
    decided_by = auth.uid(), decided_at = now(), decision_note = nullif(trim(note_), ''), invite_id = inv.id where id = req;
  return json_build_object('ok', true, 'invite_id', inv.id);
end $function$;

-- ---------- AI prototypes ----------
CREATE OR REPLACE FUNCTION public.ai_build_approve(build_ bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.owner_or_acting() then raise exception 'Only the owner approves a prototype'; end if; -- acting owner: owner_or_acting
  if not public.is_admin() and exists (select 1 from public.ai_builds b where b.id = build_ and b.created_by = auth.uid()) then
    raise exception 'You made this prototype, so the owner approves it.'; end if;
  update public.ai_builds set status = 'approved', approved_by = (select auth.uid()), approved_at = now(), updated_at = now()
  where id = build_ and status in ('ready', 'approved');
  if not found then raise exception 'Only a finished prototype can be approved'; end if;
end $function$;

-- ---------- Organization Room posts waiting (approve or remove a waiting post; pinning stays with the owner) ----------
CREATE OR REPLACE FUNCTION public.org_moderate(post bigint, act text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p public.org_posts;
begin
  select * into p from public.org_posts where id = post for update;
  if not found then raise exception 'Post not found.'; end if;
  if act = 'remove' and p.author = auth.uid() then update public.org_posts set status = 'removed', pinned = false where id = post; return; end if;
  if not (public.is_admin() or (public.acting_owner() and act in ('approve', 'remove') and p.status = 'pending')) then raise exception 'Only the owner can do this.'; end if; -- acting owner
  if act = 'approve' then update public.org_posts set status = 'visible', approved_by = auth.uid() where id = post and status = 'pending';
  elsif act = 'remove' then update public.org_posts set status = 'removed', pinned = false where id = post;
  elsif act = 'pin' then update public.org_posts set pinned = true where id = post;
  elsif act = 'unpin' then update public.org_posts set pinned = false where id = post;
  else raise exception 'Unknown action.'; end if;
end $function$;

-- ---------- the approvals list (the Owner page and App 17 read the same list) ----------
CREATE OR REPLACE FUNCTION public.apv_inbox()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); act boolean := public.acting_owner(); items jsonb := '[]'::jsonb; rev boolean := public.ds_can('approve');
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
   where w.status = 'submitted' and w.assignee <> me and (w.reviewer = me or (adm and w.reviewer is null)
     or (act and (w.reviewer is null or exists (select 1 from public.profiles o where o.id = w.reviewer and o.role = 'admin'))))), '[]'::jsonb); -- acting owner
  -- client payments to confirm
  if adm or act or public.has_permission('finance.approve') then -- acting owner
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'payment', 'id', y.id, 'title', 'Payment ' || coalesce(y.reference, '#' || y.id),
        'who', coalesce(nullif(c.company, ''), c.name), 'since', y.created_at, 'amount_cents', y.amount_cents, 'currency', y.currency))
      from public.payments y left join public.profiles c on c.id = y.client_id where y.status = 'pending' and y.client_id is distinct from me), '[]'::jsonb);
  end if;
  -- designs and Creative House videos sent for approval (App 47); the maker never sees their own, except the owner
  if rev then
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'design', 'id', d.id, 'title', 'Design: ' || d.title, 'who', p.name, 'since', d.updated_at))
      from public.design_items d left join public.profiles p on p.id = d.created_by
     where d.kind = 'design' and d.status = 'submitted' and d.binned_at is null and (adm or d.created_by is distinct from me)), '[]'::jsonb);
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'creative', 'id', s.id, 'title', 'Video: ' || s.title, 'who', p.name, 'since', s.updated_at))
      from public.studio_projects s left join public.profiles p on p.id = s.created_by
     where s.status = 'submitted' and s.binned_at is null and (adm or s.created_by is distinct from me)), '[]'::jsonb);
  end if;
  if adm or act then -- acting owner: invitations (not to the board, CEO or COO, not their own), prototypes and waiting posts
    -- staff invitation requests
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'invite', 'id', i.id, 'title', 'Invite ' || i.name || coalesce(' as ' || i.title, ''), 'who', p.name, 'since', i.created_at))
      from public.invite_requests i left join public.profiles p on p.id = i.requested_by where i.status = 'requested'
       and (adm or (i.requested_by is distinct from me and not exists (select 1 from public.positions x where x.id = i.position_id and x.level <= 2)))), '[]'::jsonb);
    -- finished AI prototypes
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'prototype', 'id', b.id, 'title', 'Prototype: ' || b.title, 'who', p.name, 'since', b.updated_at))
      from public.ai_builds b left join public.profiles p on p.id = b.created_by where b.status = 'ready' and (adm or b.created_by is distinct from me)), '[]'::jsonb);
    -- Organization Room posts waiting (was on the Owner page only)
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'post', 'id', o.id, 'title', coalesce(nullif(o.title, ''), left(o.text, 80)), 'who', p.name, 'since', o.created_at))
      from public.org_posts o left join public.profiles p on p.id = o.author where o.status = 'pending' and (adm or o.author is distinct from me)), '[]'::jsonb);
  end if;
  if adm then
    -- reported conversations (the owner alone)
    items := items || coalesce((select jsonb_agg(jsonb_build_object('source', 'report', 'id', r.id, 'title', 'Reported conversation', 'detail', left(coalesce(r.reason, ''), 120), 'who', p.name, 'since', r.created_at))
      from public.chat_reports r left join public.profiles p on p.id = r.reported_by where r.status = 'open'), '[]'::jsonb);
  end if;
  return json_build_object('items', (select coalesce(jsonb_agg(x order by (x ->> 'since')::timestamptz nulls last), '[]'::jsonb) from jsonb_array_elements(items) x),
    'counts', (select coalesce(jsonb_object_agg(src, n), '{}'::jsonb) from (select x ->> 'source' src, count(*) n from jsonb_array_elements(items) x group by 1) c),
    'is_owner', adm, 'acting_owner', act, 'can_request', not adm and public.ap_active_staff(me));
end $function$;

-- ---------- Governance positions: their summaries ----------
update public.positions set summary = 'Leads the board, sets its agenda and holds the CEO to account for results.' where id = 19 and summary is null;
update public.positions set summary = 'Votes on major decisions and reviews the company''s results and risks.' where id = 20 and summary is null;
update public.positions set summary = 'Keeps board records: meeting notices, minutes and resolutions.' where id = 22 and summary is null;

commit;
