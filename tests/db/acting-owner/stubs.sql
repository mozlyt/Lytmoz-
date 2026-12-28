-- Acting owner (28 Dec 2026): a throw-away local stand-in for the parts of live Lytmoz HQ this migration touches.
-- Never point this at Supabase. Table columns are the ones the replaced functions use; helper functions the migration
-- does not change are simple stand-ins (has_permission false, supervises false, gov_log writes to a list).
do $$ begin if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if; if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if; end $$;
create schema auth;
create table auth.users(id uuid primary key, email text);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claims', true)::json ->> 'sub', '')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(current_setting('request.jwt.claims', true), '{}')::jsonb $$;
grant usage on schema auth, public to anon, authenticated;
create table public.profiles(id uuid primary key, name text, email text, role text, company text);
create table public.staff(profile_id uuid primary key, status text default 'active');
create table public.owner_security(id int primary key, require_code boolean default false); insert into public.owner_security values (1, false);
create table public.positions(id bigint primary key, title text, level int, is_active boolean default true, summary text);
insert into public.positions values (19,'Board Chair',1,true,null),(20,'Board Member',1,true,null),(22,'Board Secretary',1,true,null);
create table public.position_assignments(position_id bigint, profile_id uuid, ends_on date);
create table public.departments(id bigint primary key, name text, head uuid);
create table public.department_members(department_id bigint, profile_id uuid);
create table public.reporting_lines(profile_id uuid, manager_id uuid, kind text, ends_on date);
create table public.owner_delegations (
  id uuid primary key default gen_random_uuid(), power text not null, delegate_id uuid not null references public.profiles(id),
  starts_at timestamptz not null, ends_at timestamptz not null, reason text not null, created_by uuid not null references public.profiles(id), created_at timestamptz,
  constraint owner_delegation_creator_is_session check (created_by = auth.uid()), constraint owner_delegation_max_90_days check (ends_at <= starts_at + interval '90 days'),
  constraint owner_delegation_not_self check (delegate_id <> created_by), constraint owner_delegation_order check (ends_at > starts_at),
  constraint owner_delegations_power_check check (power = any (array['appoint_remove_executives','approve_leadership_invitations','suspend_remove_staff','approve_ai_prototype','confirm_client_payments'])));
create table public.owner_delegation_revocations(id uuid primary key default gen_random_uuid(), delegation_id uuid references public.owner_delegations(id), revoked_by uuid, reason text, revoked_at timestamptz);
create table public.work_items(id bigint primary key, title text, status text, assignee uuid, assigned_by uuid, reviewer uuid, department_id bigint, due_on date,
  submitted_at timestamptz, started_at timestamptz, approved_at timestamptz, updated_at timestamptz default now());
create table public.work_events(item_id bigint, actor uuid, kind text, text text, link text);
create table public.leave_types(id bigint primary key, name text);
create table public.leave_requests(id bigint primary key, profile_id uuid, type_id bigint, starts_on date, ends_on date, days numeric, status text, created_at timestamptz default now(),
  decided_by uuid, decided_at timestamptz, decision_note text);
create table public.timesheets(id bigint primary key, profile_id uuid, week_start date, status text, submitted_at timestamptz default now(), decided_by uuid, decided_at timestamptz, decision_note text);
create table public.time_entries(sheet_id bigint, minutes int);
create table public.timesheet_events(sheet_id bigint, actor uuid, kind text, note text);
create table public.invoices(id bigint primary key, status text, currency text, amount_cents bigint, paid_cents bigint default 0, due_on date);
create table public.payments(id bigint primary key, client_id uuid, invoice_id bigint, amount_cents bigint, currency text, status text, reference text,
  created_at timestamptz default now(), reviewed_at timestamptz, reviewed_by uuid);
create table public.design_items(id bigint primary key, kind text, title text, status text, created_by uuid, binned_at timestamptz, updated_at timestamptz default now(),
  review_note text, reviewed_by uuid, reviewed_at timestamptz);
create table public.studio_projects(id bigint primary key, kind text, title text, status text, created_by uuid, binned_at timestamptz, updated_at timestamptz default now(),
  review_note text, reviewed_by uuid, reviewed_at timestamptz);
create table public.invite_requests(id bigint primary key, name text, email text, department_id bigint, kind text, title text, reports_to uuid, position_id bigint,
  requested_by uuid, status text, created_at timestamptz default now(), decided_by uuid, decided_at timestamptz, decision_note text, invite_id bigint);
create table public.staff_invites(id bigint generated always as identity primary key, name text, email text, department_id bigint, kind text, title text, reports_to uuid,
  invited_by uuid, position_id bigint);
create table public.ai_builds(id bigint primary key, title text, status text, created_by uuid, approved_by uuid, approved_at timestamptz, updated_at timestamptz default now());
create table public.org_posts(id bigint primary key, title text, text text, author uuid, status text, pinned boolean default false, approved_by uuid, created_at timestamptz default now());
create table public.chat_reports(id bigint primary key, reason text, reported_by uuid, status text, created_at timestamptz default now(), closed_at timestamptz, note text);
create table public.gov_approvals(id bigint primary key, kind text, title text, status text, requested_by uuid, subject jsonb default '{}', created_at timestamptz default now(), closed_at timestamptz);
create table public.gov_approval_steps(approval_id bigint, step_no int, rule text, decision text, decided_by uuid, note text, decided_at timestamptz);
create table public.gov_exceptions(id bigint primary key, approval_id bigint, permission text, profile_id uuid, effect text, days int, reason text, grant_id bigint);
create table public.permission_grants(id bigint generated always as identity primary key, permission text, profile_id uuid, deny boolean, expires_at timestamptz, reason text, granted_by uuid);
create table public.service_requests(status text); create table public.change_requests(status text);
create table public.ai_usage(cost_cents int, created_at timestamptz); create table public.integrations(status text);
create table public.trail(event text, details jsonb);
create table public.hq_sg_requests(id bigint primary key, status text); create table public.hq_sg_signers(id bigint primary key, request_id bigint, profile_id uuid, status text);
-- live helpers, unchanged by the migration
create function public.is_admin() returns boolean language sql stable security definer set search_path to '' as $$ select exists (select 1 from public.profiles where id = (select auth.uid()) and role = 'admin'); $$;
create function public.ap_active_staff(p uuid) returns boolean language sql stable security definer set search_path to '' as $$ select exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active'); $$;
create function public.has_delegated_power(power_ text) returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.owner_delegations d join public.profiles p on p.id = d.delegate_id and p.role = 'staff'
    where d.delegate_id = (select auth.uid()) and d.power = power_ and d.starts_at <= now() and now() < d.ends_at
      and not exists (select 1 from public.owner_delegation_revocations r where r.delegation_id = d.id)); $$;
create function public.hq_other_approver(k text) returns boolean language sql stable as $$ select false $$;
create function public.hq_owner_alone(key_ text) returns boolean language sql stable security definer set search_path to '' as $$ select coalesce(public.is_admin(), false) and not public.hq_other_approver(key_); $$;
create function public.owner_mfa_satisfied() returns boolean language sql stable as $$ select true $$;
-- stand-ins
create function public.has_permission(k text) returns boolean language sql stable as $$ select false $$;
create function public.supervises(p uuid, k text) returns boolean language sql stable as $$ select false $$;
create function public.ds_open() returns boolean language sql stable as $$ select true $$;
create function public.work_escalated(w public.work_items) returns boolean language sql stable as $$ select false $$;
create function public.my_position_ids(p uuid) returns setof bigint language sql stable as $$ select null::bigint where false $$;
create function public.apv_rule_label(r text) returns text language sql stable as $$ select r $$;
create function public.gov_can_administer(p uuid, k text) returns boolean language sql stable as $$ select public.is_admin() $$;
create function public.gov_has_capability(k text) returns boolean language sql stable as $$ select public.is_admin() $$;
create function public.gov_in_department(p uuid, d bigint) returns boolean language sql stable as $$ select false $$;
create function public.gov_authority_tier(p uuid) returns int language sql stable as $$ select 9 $$;
create function public.gov_rule_ok(rule_ text, subject_person uuid, requester uuid) returns boolean language sql stable security definer set search_path to '' as $$
  select case rule_ when 'owner' then public.is_admin() when 'people_admin' then subject_person is not null and public.gov_can_administer(subject_person, 'people')
    when 'security_admin' then public.gov_has_capability('security') when 'finance_admin' then public.gov_has_capability('finance')
    when 'dept_head' then public.is_admin() or (exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
      and exists (select 1 from public.departments d where d.head = (select auth.uid()) and public.gov_in_department(coalesce(subject_person, requester), d.id)))
    when 'senior' then public.gov_authority_tier((select auth.uid())) < public.gov_authority_tier(requester) else false end; $$;
create function public.gov_log(e text, o text, sev text, p uuid, scope jsonb, b jsonb, a jsonb, r text) returns void language sql security definer set search_path to '' as $$
  insert into public.trail values (e, scope) $$;
create function public.ts_can_see(person uuid) returns boolean language sql stable security definer set search_path to '' as $$
  select person = (select auth.uid()) or public.is_admin() or public.has_permission('timesheets.view') or public.supervises(person, 'work.review'); $$;
create function public.apv_decide(aid bigint, approve_ boolean, note_ text) returns jsonb language plpgsql security definer set search_path to '' as $$
begin if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return public.gov_decide(aid, coalesce(approve_, false), nullif(btrim(coalesce(note_, '')), '')); end $$;
create function public.chat_report_close(r bigint, note_ text default null) returns void language plpgsql security definer set search_path to '' as $$
begin if not public.is_admin() then raise exception 'Only the owner can do this.'; end if; update public.chat_reports set status = 'closed' where id = r; end $$;
create function public.design_review(id_ bigint, decision_ text, note_ text) returns bigint language plpgsql security definer set search_path to '' as $$
declare d public.design_items%rowtype; begin
 if not public.ds_can('approve') then raise exception 'You cannot approve designs.' using errcode='42501'; end if;
 select * into d from public.design_items where id=id_ for update;
 if d.status<>'submitted' then raise exception 'This design is not waiting for approval.'; end if;
 if d.created_by=auth.uid() and not public.is_admin() then raise exception 'Someone else must approve your own design.' using errcode='42501'; end if;
 update public.design_items set status=decision_, reviewed_by=auth.uid() where id=id_; return id_; end $$;
create function public.leave_decide(rid bigint, approve boolean, note text default null) returns void language plpgsql security definer set search_path to '' as $$
begin if not public.leave_can_decide(rid) then raise exception 'You cannot decide this request.'; end if;
  update public.leave_requests set status = case when approve then 'approved' else 'declined' end, decided_by = auth.uid() where id = rid and status = 'requested'; end $$;
create function public.org_setting(k text) returns text language sql stable as $$ select null::text $$;
create function public.work_act(item bigint, act text, note text default null, link_ text default null) returns text language plpgsql security definer set search_path to '' as $$
declare w public.work_items; me uuid := auth.uid(); n text := nullif(trim(note), ''); l text := nullif(trim(link_), '');
begin
  select * into w from public.work_items where id = item for update;
  if not found or not public.can_see_work(item) then raise exception 'Task not found.'; end if;
  if act in ('approve', 'return') then
    if w.status <> 'submitted' then raise exception 'Only submitted work can be reviewed.'; end if;
    if not public.can_review_work(w) then raise exception 'You cannot review this work.'; end if;
    if act = 'return' and n is null then raise exception 'Say what needs correcting.'; end if;
    update public.work_items set status = case when act = 'approve' then 'approved' else 'returned' end, approved_at = case when act = 'approve' then now() end, updated_at = now() where id = item;
  else raise exception 'Unknown action.'; end if;
  insert into public.work_events (item_id, actor, kind, text, link) values (item, me, act, n, l);
  return (select status from public.work_items where id = item);
end $$;
-- the payment guards (live)
create function public.payment_staff_guard() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if public.is_admin() then return new; end if;
  if old.status <> 'pending' or new.status not in ('confirmed', 'rejected')
     or (to_jsonb(new) - array['status', 'reviewed_at', 'reviewed_by']) is distinct from (to_jsonb(old) - array['status', 'reviewed_at', 'reviewed_by']) then
    raise exception 'You can only confirm or reject a payment that is waiting.'; end if;
  if old.client_id = (select auth.uid()) then raise exception 'You reported this payment, so someone else has to confirm or reject it.'; end if;
  return new; end $$;
create function public.on_payment_reviewed() returns trigger language plpgsql security definer set search_path to '' as $$
begin if new.status <> old.status then new.reviewed_at := now(); new.reviewed_by := (select auth.uid()); end if; return new; end $$;
create trigger payment_reviewed before update on public.payments for each row execute function public.on_payment_reviewed();
create trigger payment_staff_guard before update on public.payments for each row execute function public.payment_staff_guard();
-- the delegation rules (live)
create function public.owner_delegation_guard() returns trigger language plpgsql security definer set search_path to '' as $$
begin new.created_at := now();
  if not exists (select 1 from public.profiles p where p.id = new.delegate_id and p.role = 'staff') then raise exception 'A power can be lent only to a staff member.'; end if;
  if new.starts_at < now() - interval '1 hour' then raise exception 'A delegation cannot start in the past.'; end if; return new; end $$;
create trigger owner_delegation_guard_before_insert before insert on public.owner_delegations for each row execute function public.owner_delegation_guard();
create function public.owner_revocation_guard() returns trigger language plpgsql set search_path to '' as $$
begin new.revoked_at := now(); if exists (select 1 from public.owner_delegations d where d.id = new.delegation_id and d.ends_at <= now()) then raise exception 'This delegation has already ended.'; end if; return new; end $$;
create trigger owner_revocation_guard_before_insert before insert on public.owner_delegation_revocations for each row execute function public.owner_revocation_guard();
alter table public.owner_delegations enable row level security; alter table public.owner_delegation_revocations enable row level security;
create policy owner_delegations_insert on public.owner_delegations for insert to authenticated with check ((select public.is_admin()) and created_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));
create policy owner_delegations_select on public.owner_delegations for select to authenticated using ((select public.is_admin()) or delegate_id = (select auth.uid()));
create policy owner_delegation_revocations_insert on public.owner_delegation_revocations for insert to authenticated with check ((select public.is_admin()) and revoked_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));
create policy owner_delegation_revocations_select on public.owner_delegation_revocations for select to authenticated using ((select public.is_admin()));
grant select, insert on public.owner_delegations, public.owner_delegation_revocations to authenticated;
-- functions created later get EXECUTE for everyone, as on Supabase
alter default privileges in schema public grant execute on functions to anon, authenticated;
