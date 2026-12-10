-- PROPOSED MIGRATION (not applied anywhere): Enterprise Governance & Policy Engine.
-- Implements docs/architecture/governance-policy-engine.md (a277549) by EXTENDING the existing decision point
-- public.has_permission(k) (called by 14 functions and 33 RLS policies) instead of adding a second engine.
-- Tested only on a disposable private copy of the live structure (tests/db/governance_engine_test.sql).
-- Production needs the owner's separate approval.
--
-- Parts
--  1  Application registry (78 apps) with a kill switch, permission catalogue metadata (app, delegable, sensitivity)
--  2  Policy inheritance: grants at organization, department, team, position and individual scope; deny precedence
--  3  Authority hierarchy: owner > board > CEO > executive > management > team > staff
--  4  Delegated administration: bounded, dated capabilities (identity, people, finance, security, application,
--     audit, department), granted by the owner only
--  5  Delegated permission grants: delegates may grant only delegable permissions they hold, to people below them,
--     inside their scope, for at most 90 days
--  6  Multi-level approvals (separation of duties) and policy exceptions applied only on final approval
--  7  Security event trail (append-only) for every governance action, allowed or denied
--  8  Session and device governance over auth.sessions (data only; no sign-in/session code)
--  9  Security overview for monitoring
-- 10  Google Workspace foundation (inert: provider, external identities, group mappings; no secrets)
--
-- Backward compatibility: with today's data (allows at any scope, denies only on individuals, no app mapping)
-- has_permission returns exactly what it returned before. New behaviour applies only to new kinds of rows.

begin;

-- ---------- 7 (first, used by everything): security event trail ----------
create table public.gov_security_events (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid,
  actor_tier smallint,
  event text not null check (char_length(event) between 1 and 80),
  outcome text not null check (outcome in ('allowed', 'denied', 'info')),
  severity text not null default 'info' check (severity in ('info', 'warning', 'critical')),
  target_profile uuid,
  scope jsonb not null default '{}'::jsonb,
  before jsonb,
  after jsonb,
  reason text check (reason is null or char_length(reason) <= 500),
  request_id text
);
create index gov_security_events_at_idx on public.gov_security_events (at desc);

create or replace function public.gov_reject_mutation()
 returns trigger language plpgsql set search_path to '' as $$
begin
  raise exception 'Governance records are permanent and cannot be changed or deleted.';
end $$;
create trigger gov_security_events_append_only before update or delete on public.gov_security_events
  for each row execute function public.gov_reject_mutation();

create or replace function public.gov_request_id()
 returns text language plpgsql stable set search_path to '' as $$
declare h json;
begin
  begin h := nullif(current_setting('request.headers', true), '')::json; exception when others then h := null; end;
  return coalesce(h ->> 'x-request-id', h ->> 'cf-ray', h ->> 'x-client-info');
end $$;

-- ---------- 1: application registry and permission catalogue metadata ----------
create table public.gov_applications (
  app_no smallint primary key check (app_no between 1 and 78),
  app_key text not null unique check (app_key ~ '^[a-z0-9_]+$'),
  name text not null,
  department text not null check (department in ('Governance & Human Resources', 'Projects & Services', 'Sales, Marketing & Web',
    'Supply Chain & Operations', 'Finance, Legal & ESG', 'Communication & Knowledge', 'Intelligence & System Control')),
  is_enabled boolean not null default true,
  disabled_reason text check (disabled_reason is null or char_length(disabled_reason) <= 300),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id)
);

alter table public.org_permissions
  add column app_no smallint references public.gov_applications(app_no),
  add column delegable boolean not null default false,
  add column sensitivity text not null default 'normal' check (sensitivity in ('normal', 'sensitive', 'critical'));

-- ---------- 2: policy inheritance ----------
alter table public.permission_grants
  add column team_id bigint references public.teams(id) on delete cascade,
  add column organization_wide boolean not null default false,
  add column overridable boolean not null default false;
alter table public.permission_grants drop constraint permission_grants_check;
alter table public.permission_grants add constraint permission_grants_one_scope check (
  (position_id is not null)::integer + (department_id is not null)::integer + (profile_id is not null)::integer
  + (team_id is not null)::integer + organization_wide::integer = 1);
alter table public.permission_grants add constraint permission_grants_overridable_is_deny check (not overridable or deny);

-- The one decision function. Precedence (most specific first): individual 5, position 4, team 3, department 2, organization 1.
-- An allow counts unless some applicable deny blocks it: a deny blocks an allow at its own or any broader level,
-- and blocks a MORE specific allow too unless the deny is marked overridable. An individual deny always wins.
-- With today's rows (allows anywhere, denies only on individuals) this equals the previous has_permission.
create or replace function public.gov_effective(uid uuid, k text)
 returns boolean language sql stable security definer set search_path to '' as $$
  with g as (
    select gr.deny, gr.overridable,
           case when gr.profile_id is not null then 5 when gr.position_id is not null then 4
                when gr.team_id is not null then 3 when gr.department_id is not null then 2 else 1 end as lvl
      from public.permission_grants gr
     where gr.permission = k and (gr.expires_at is null or gr.expires_at > now())
       and (gr.profile_id = uid
            or gr.position_id in (select public.my_position_ids(uid))
            or gr.team_id in (select m.team_id from public.team_members m join public.teams t on t.id = m.team_id and t.is_active where m.profile_id = uid
                              union select t.id from public.teams t where t.leader = uid and t.is_active)
            or gr.department_id in (select m.department_id from public.department_members m where m.profile_id = uid
                                    union select d.id from public.departments d where d.head = uid)
            or gr.organization_wide))
  select exists (select 1 from public.profiles p where p.id = uid and p.role = 'admin')
      or (exists (select 1 from public.staff s where s.profile_id = uid and s.status = 'active')
          and not exists (select 1 from public.org_permissions op join public.gov_applications ga on ga.app_no = op.app_no
                           where op.key = k and not ga.is_enabled)
          and exists (select 1 from g a where not a.deny
                        and not exists (select 1 from g d where d.deny and (d.lvl >= a.lvl or not d.overridable))));
$$;

-- has_permission keeps its name, signature and callers; it now delegates to the engine
create or replace function public.has_permission(k text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.gov_effective((select auth.uid()), k);
$$;

-- an application may only authorize with its own permissions (or shared, unmapped ones) and only while enabled
create or replace function public.gov_check(app smallint, k text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.gov_applications a where a.app_no = app and (a.is_enabled or public.is_admin()))
     and exists (select 1 from public.org_permissions p where p.key = k and (p.app_no is null or p.app_no = app))
     and public.has_permission(k);
$$;
create or replace function public.gov_require(app smallint, k text)
 returns void language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.gov_check(app, k) then raise exception 'Not permitted: % in application %.', k, app using errcode = '42501'; end if;
end $$;

-- ---------- 3: authority hierarchy ----------
-- 0 owner, 1 board, 2 CEO, 3 executive, 4 management, 5 team, 6 staff, 7 no authority (not active staff)
create or replace function public.gov_authority_tier(uid uuid)
 returns smallint language sql stable security definer set search_path to '' as $$
  select case
    when exists (select 1 from public.profiles p where p.id = uid and p.role = 'admin') then 0
    when not exists (select 1 from public.staff s where s.profile_id = uid and s.status = 'active') then 7
    else coalesce((select min(case when p.level <= 1 then 1 when p.code = 'ceo' then 2 when p.level = 2 then 3
                                   when p.level = 3 then 4 when p.level = 4 then 5 else 6 end)
                     from public.positions p where p.id in (select public.my_position_ids(uid))), 6)
  end::smallint;
$$;
create or replace function public.gov_my_tier()
 returns smallint language sql stable security definer set search_path to '' as $$
  select public.gov_authority_tier((select auth.uid()));
$$;

create or replace function public.gov_log(event_ text, outcome_ text, severity_ text, target_ uuid, scope_ jsonb,
  before_ jsonb, after_ jsonb, reason_ text)
 returns void language sql volatile security definer set search_path to '' as $$
  insert into public.gov_security_events (actor, actor_tier, event, outcome, severity, target_profile, scope, before, after, reason, request_id)
  values ((select auth.uid()), public.gov_authority_tier((select auth.uid())), event_, outcome_, coalesce(severity_, 'info'),
          target_, coalesce(scope_, '{}'::jsonb), before_, after_, left(reason_, 500), public.gov_request_id());
$$;

-- ---------- 4: delegated administration ----------
create table public.gov_admin_roles (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.profiles(id),
  capability text not null check (capability in ('identity', 'people', 'finance', 'security', 'application', 'audit', 'department')),
  department_id bigint references public.departments(id),
  app_no smallint references public.gov_applications(app_no),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  reason text not null check (char_length(btrim(reason)) between 1 and 300),
  granted_by uuid not null references public.profiles(id),
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references public.profiles(id),
  revoke_reason text check (revoke_reason is null or char_length(revoke_reason) <= 300),
  constraint gov_admin_roles_dates check (ends_at > starts_at and ends_at <= starts_at + interval '365 days'),
  constraint gov_admin_roles_department_scope check (capability <> 'department' or department_id is not null),
  constraint gov_admin_roles_application_scope check (capability <> 'application' or app_no is not null)
);

create or replace function public.gov_has_capability(cap text, dept bigint default null, app smallint default null)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (
    exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
    and exists (select 1 from public.gov_admin_roles r
                 where r.profile_id = (select auth.uid()) and r.capability = cap and r.revoked_at is null
                   and r.starts_at <= now() and now() < r.ends_at
                   and (r.department_id is null or r.department_id = dept)
                   and (r.app_no is null or r.app_no = app)));
$$;

-- is this person inside a department-scoped administrator's reach?
create or replace function public.gov_in_department(uid uuid, dept bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.department_members m where m.profile_id = uid and m.department_id = dept)
      or exists (select 1 from public.departments d where d.id = dept and d.head = uid);
$$;

-- administrative reach over a person: owner always; otherwise a live capability whose scope covers them,
-- and the administrator must outrank them (nobody administers a peer, a superior or the owner)
create or replace function public.gov_can_administer(target uuid, cap text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (
    public.gov_authority_tier((select auth.uid())) < public.gov_authority_tier(target)
    and public.gov_authority_tier(target) > 0
    and exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
    and exists (select 1 from public.gov_admin_roles r
                 where r.profile_id = (select auth.uid()) and r.revoked_at is null and r.starts_at <= now() and now() < r.ends_at
                   and (r.capability = cap or (cap = 'people' and r.capability = 'department'))
                   and (r.department_id is null or public.gov_in_department(target, r.department_id))));
$$;

create or replace function public.gov_grant_admin(target uuid, cap text, dept bigint, app smallint, ends timestamptz, why text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare rid bigint;
begin
  if not public.is_admin() or not public.owner_mfa_satisfied() then
    perform public.gov_log('admin_role.grant', 'denied', 'warning', target, jsonb_build_object('capability', cap), null, null, 'only the owner, in a code session');
    return jsonb_build_object('ok', false, 'error', 'Only the owner can give administrative capabilities, after confirming with the authenticator code.');
  end if;
  if not exists (select 1 from public.staff s where s.profile_id = target and s.status = 'active') then
    return jsonb_build_object('ok', false, 'error', 'Administrative capabilities can only be given to active staff.'); end if;
  insert into public.gov_admin_roles (profile_id, capability, department_id, app_no, ends_at, reason, granted_by)
  values (target, cap, dept, app, ends, why, auth.uid()) returning id into rid;
  perform public.gov_log('admin_role.grant', 'allowed', 'warning', target,
    jsonb_build_object('capability', cap, 'department_id', dept, 'app_no', app), null,
    jsonb_build_object('role_id', rid, 'ends_at', ends), why);
  return jsonb_build_object('ok', true, 'id', rid);
exception when check_violation or foreign_key_violation then
  return jsonb_build_object('ok', false, 'error', 'Check the capability, its scope (department or application) and the end date (at most a year).');
end $$;

create or replace function public.gov_revoke_admin(rid bigint, why text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare r public.gov_admin_roles;
begin
  select * into r from public.gov_admin_roles where id = rid for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Not found.'); end if;
  if not public.is_admin() then
    perform public.gov_log('admin_role.revoke', 'denied', 'warning', r.profile_id, jsonb_build_object('role_id', rid), null, null, why);
    return jsonb_build_object('ok', false, 'error', 'Only the owner can remove administrative capabilities.'); end if;
  if r.revoked_at is not null then return jsonb_build_object('ok', false, 'error', 'Already removed.'); end if;
  update public.gov_admin_roles set revoked_at = now(), revoked_by = auth.uid(), revoke_reason = left(why, 300) where id = rid;
  perform public.gov_log('admin_role.revoke', 'allowed', 'warning', r.profile_id, jsonb_build_object('role_id', rid, 'capability', r.capability),
    jsonb_build_object('active', true), jsonb_build_object('active', false), why);
  return jsonb_build_object('ok', true);
end $$;

-- admin roles keep their history: only the revoke columns may change, and only once
create or replace function public.gov_admin_roles_guard()
 returns trigger language plpgsql set search_path to '' as $$
begin
  if tg_op = 'DELETE' then raise exception 'Administrative capabilities are kept for history. Remove them instead.'; end if;
  if old.revoked_at is not null or (to_jsonb(new) - 'revoked_at' - 'revoked_by' - 'revoke_reason') <> (to_jsonb(old) - 'revoked_at' - 'revoked_by' - 'revoke_reason') then
    raise exception 'Only an active capability can be removed; nothing else can be changed.'; end if;
  return new;
end $$;
create trigger gov_admin_roles_guard before update or delete on public.gov_admin_roles
  for each row execute function public.gov_admin_roles_guard();

-- ---------- 5: delegated permission grants ----------
create or replace function public.gov_grant_permission(k text, target uuid, expires timestamptz, why text, is_deny boolean default false)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare p public.org_permissions; gid bigint; owner_ boolean := public.is_admin();
begin
  select * into p from public.org_permissions where key = k;
  if not found then return jsonb_build_object('ok', false, 'error', 'Unknown permission.'); end if;
  if coalesce(btrim(why), '') = '' then return jsonb_build_object('ok', false, 'error', 'Give a reason.'); end if;
  if not owner_ then
    if not public.gov_can_administer(target, 'people') then
      perform public.gov_log('grant.add', 'denied', 'warning', target, jsonb_build_object('permission', k), null, null, 'outside administrative reach');
      return jsonb_build_object('ok', false, 'error', 'That person is outside what you may administer.'); end if;
    if not p.delegable then
      perform public.gov_log('grant.add', 'denied', 'warning', target, jsonb_build_object('permission', k), null, null, 'permission is not delegable');
      return jsonb_build_object('ok', false, 'error', 'Only the owner can give this permission.'); end if;
    if not is_deny and not public.has_permission(k) then
      perform public.gov_log('grant.add', 'denied', 'critical', target, jsonb_build_object('permission', k), null, null, 'grantor does not hold it');
      return jsonb_build_object('ok', false, 'error', 'You can only give permissions you hold yourself.'); end if;
    if expires is null or expires > now() + interval '90 days' or expires <= now() then
      return jsonb_build_object('ok', false, 'error', 'Delegated grants need an end date within 90 days.'); end if;
  end if;
  insert into public.permission_grants (permission, profile_id, deny, expires_at, reason, granted_by, delegated_by)
  values (k, target, is_deny, expires, left(why, 300), auth.uid(), case when owner_ then null else auth.uid() end) returning id into gid;
  perform public.gov_log(case when is_deny then 'grant.deny' else 'grant.add' end, 'allowed',
    case when p.sensitivity = 'normal' then 'info' else 'warning' end, target, jsonb_build_object('permission', k),
    null, jsonb_build_object('grant_id', gid, 'deny', is_deny, 'expires_at', expires), why);
  return jsonb_build_object('ok', true, 'id', gid);
end $$;

create or replace function public.gov_end_grant(gid bigint, why text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare g public.permission_grants;
begin
  select * into g from public.permission_grants where id = gid for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Not found.'); end if;
  if not public.is_admin() and not (g.delegated_by = auth.uid() and g.profile_id is not null and public.gov_can_administer(g.profile_id, 'people')) then
    perform public.gov_log('grant.end', 'denied', 'warning', g.profile_id, jsonb_build_object('grant_id', gid), null, null, why);
    return jsonb_build_object('ok', false, 'error', 'You can only end grants you made, for people you still administer.'); end if;
  update public.permission_grants set expires_at = now() where id = gid;
  perform public.gov_log('grant.end', 'allowed', 'info', g.profile_id, jsonb_build_object('grant_id', gid, 'permission', g.permission),
    jsonb_build_object('expires_at', g.expires_at), jsonb_build_object('expires_at', now()), why);
  return jsonb_build_object('ok', true);
end $$;

-- application kill switch (owner, or an application administrator for that app)
create or replace function public.gov_set_app(app smallint, enabled boolean, why text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare a public.gov_applications;
begin
  select * into a from public.gov_applications where app_no = app for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Unknown application.'); end if;
  if not public.gov_has_capability('application', null, app) then
    perform public.gov_log('app.switch', 'denied', 'warning', null, jsonb_build_object('app_no', app), null, null, why);
    return jsonb_build_object('ok', false, 'error', 'You cannot switch this application on or off.'); end if;
  if not enabled and coalesce(btrim(why), '') = '' then return jsonb_build_object('ok', false, 'error', 'Give a reason for switching it off.'); end if;
  update public.gov_applications set is_enabled = enabled, disabled_reason = case when enabled then null else left(why, 300) end,
    updated_at = now(), updated_by = auth.uid() where app_no = app;
  perform public.gov_log('app.switch', 'allowed', case when enabled then 'info' else 'warning' end, null, jsonb_build_object('app_no', app, 'app', a.name),
    jsonb_build_object('enabled', a.is_enabled), jsonb_build_object('enabled', enabled), why);
  return jsonb_build_object('ok', true);
end $$;

-- ---------- 6: multi-level approvals and policy exceptions ----------
create table public.gov_approvals (
  id bigint generated always as identity primary key,
  kind text not null check (kind ~ '^[a-z_]{3,40}$'),
  title text not null check (char_length(btrim(title)) between 1 and 200),
  subject jsonb not null default '{}'::jsonb,
  requested_by uuid not null references public.profiles(id),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create table public.gov_approval_steps (
  approval_id bigint not null references public.gov_approvals(id),
  step_no smallint not null check (step_no between 1 and 5),
  rule text not null check (rule in ('owner', 'people_admin', 'security_admin', 'finance_admin', 'dept_head', 'senior')),
  decided_by uuid references public.profiles(id),
  decision text check (decision in ('approve', 'reject')),
  note text check (note is null or char_length(note) <= 500),
  decided_at timestamptz,
  primary key (approval_id, step_no)
);
create table public.gov_exceptions (
  id bigint generated always as identity primary key,
  permission text not null references public.org_permissions(key),
  profile_id uuid not null references public.profiles(id),
  effect text not null check (effect in ('allow', 'deny')),
  days smallint not null check (days between 1 and 30),
  reason text not null check (char_length(btrim(reason)) between 1 and 500),
  approval_id bigint not null unique references public.gov_approvals(id),
  grant_id bigint,
  created_at timestamptz not null default now()
);

-- does the caller satisfy an approval rule for this approval's subject person?
create or replace function public.gov_rule_ok(rule_ text, subject_person uuid, requester uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select case rule_
    when 'owner' then public.is_admin()
    when 'people_admin' then subject_person is not null and public.gov_can_administer(subject_person, 'people')
    when 'security_admin' then public.gov_has_capability('security')
    when 'finance_admin' then public.gov_has_capability('finance')
    when 'dept_head' then public.is_admin() or (exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
      and exists (select 1 from public.departments d where d.head = (select auth.uid()) and public.gov_in_department(coalesce(subject_person, requester), d.id)))
    when 'senior' then public.gov_authority_tier((select auth.uid())) < public.gov_authority_tier(requester)
    else false end;
$$;

create or replace function public.gov_request_approval(kind_ text, title_ text, subject_ jsonb, steps text[])
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare aid bigint; i integer;
begin
  if not public.is_staff() then return jsonb_build_object('ok', false, 'error', 'Lytmoz staff only.'); end if;
  if kind_ = 'exception' then return jsonb_build_object('ok', false, 'error', 'Use gov_request_exception for policy exceptions.'); end if;
  if coalesce(array_length(steps, 1), 0) not between 1 and 5 then return jsonb_build_object('ok', false, 'error', 'An approval needs 1 to 5 steps.'); end if;
  insert into public.gov_approvals (kind, title, subject, requested_by) values (kind_, title_, coalesce(subject_, '{}'::jsonb), auth.uid()) returning id into aid;
  for i in 1 .. array_length(steps, 1) loop
    insert into public.gov_approval_steps (approval_id, step_no, rule) values (aid, i, steps[i]);
  end loop;
  perform public.gov_log('approval.request', 'allowed', 'info', null, jsonb_build_object('approval_id', aid, 'kind', kind_), null, null, title_);
  return jsonb_build_object('ok', true, 'id', aid);
exception when check_violation then
  return jsonb_build_object('ok', false, 'error', 'Check the kind, title and step rules.');
end $$;

create or replace function public.gov_request_exception(k text, target uuid, effect_ text, days_ integer, why text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare p public.org_permissions; aid bigint; eid bigint;
begin
  select * into p from public.org_permissions where key = k;
  if not found then return jsonb_build_object('ok', false, 'error', 'Unknown permission.'); end if;
  if not public.is_staff() then return jsonb_build_object('ok', false, 'error', 'Lytmoz staff only.'); end if;
  if target <> auth.uid() and not public.gov_can_administer(target, 'people') then
    perform public.gov_log('exception.request', 'denied', 'warning', target, jsonb_build_object('permission', k), null, null, why);
    return jsonb_build_object('ok', false, 'error', 'You can ask for an exception for yourself, or for people you administer.'); end if;
  if public.gov_authority_tier(target) = 0 then return jsonb_build_object('ok', false, 'error', 'The owner needs no exceptions.'); end if;
  insert into public.gov_approvals (kind, title, subject, requested_by)
  values ('exception', 'Exception: ' || effect_ || ' ' || k, jsonb_build_object('permission', k, 'profile_id', target, 'effect', effect_, 'days', days_), auth.uid())
  returning id into aid;
  insert into public.gov_approval_steps (approval_id, step_no, rule) values (aid, 1, 'people_admin');
  if p.sensitivity <> 'normal' then insert into public.gov_approval_steps (approval_id, step_no, rule) values (aid, 2, 'owner'); end if;
  insert into public.gov_exceptions (permission, profile_id, effect, days, reason, approval_id) values (k, target, effect_, days_, why, aid) returning id into eid;
  perform public.gov_log('exception.request', 'allowed', 'info', target, jsonb_build_object('permission', k, 'approval_id', aid), null, null, why);
  return jsonb_build_object('ok', true, 'id', eid, 'approval_id', aid);
exception when check_violation then
  return jsonb_build_object('ok', false, 'error', 'An exception allows or denies one permission for 1 to 30 days, with a reason.');
end $$;

create or replace function public.gov_decide(aid bigint, approve boolean, note_ text default null)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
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
  if not public.gov_rule_ok(s.rule, subj, a.requested_by) then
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
  perform public.gov_log('approval.decide', 'allowed', 'info', subj, jsonb_build_object('approval_id', aid, 'step', s.step_no, 'rule', s.rule),
    null, jsonb_build_object('decision', case when approve then 'approve' else 'reject' end), note_);
  return jsonb_build_object('ok', true, 'status', (select status from public.gov_approvals where id = aid));
end $$;

create or replace function public.gov_cancel_approval(aid bigint, why text default null)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
begin
  update public.gov_approvals set status = 'cancelled', closed_at = now() where id = aid and requested_by = auth.uid() and status = 'pending';
  if not found then return jsonb_build_object('ok', false, 'error', 'Only your own pending requests can be withdrawn.'); end if;
  perform public.gov_log('approval.cancel', 'allowed', 'info', null, jsonb_build_object('approval_id', aid), null, null, why);
  return jsonb_build_object('ok', true);
end $$;

-- approvals waiting for the caller (any rule they satisfy, not their own, no earlier step decided by them)
create or replace function public.gov_my_approvals()
 returns json language sql stable security definer set search_path to '' as $$
  select coalesce(json_agg(json_build_object('id', a.id, 'kind', a.kind, 'title', a.title, 'subject', a.subject, 'requested_by', a.requested_by,
           'requester', (select name from public.profiles where id = a.requested_by), 'step', s.step_no, 'rule', s.rule, 'created_at', a.created_at)
           order by a.created_at), '[]'::json)
    from public.gov_approvals a
    join lateral (select * from public.gov_approval_steps x where x.approval_id = a.id and x.decision is null order by x.step_no limit 1) s on true
   where a.status = 'pending' and a.requested_by <> (select auth.uid())
     and coalesce(nullif(a.subject ->> 'profile_id', '')::uuid, '00000000-0000-0000-0000-000000000000') <> (select auth.uid())
     and not exists (select 1 from public.gov_approval_steps x where x.approval_id = a.id and x.decided_by = (select auth.uid()))
     and public.gov_rule_ok(s.rule, nullif(a.subject ->> 'profile_id', '')::uuid, a.requested_by);
$$;

-- ---------- 8: sessions and devices (reads and revokes auth.sessions rows; no session code) ----------
create or replace function public.gov_sessions()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.gov_has_capability('security') or public.gov_has_capability('identity')) then raise exception 'Not permitted.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(json_build_object('id', s.id, 'profile_id', s.user_id, 'name', p.name, 'tier', public.gov_authority_tier(s.user_id),
            'created_at', s.created_at, 'last_active', coalesce(s.refreshed_at, s.updated_at, s.created_at), 'aal', s.aal,
            'device', left(coalesce(s.user_agent, 'Unknown device'), 160), 'ip', host(s.ip)) order by coalesce(s.refreshed_at, s.updated_at, s.created_at) desc), '[]'::json)
          from auth.sessions s left join public.profiles p on p.id = s.user_id);
end $$;

create or replace function public.gov_revoke_sessions(target uuid, why text)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare n integer;
begin
  if coalesce(btrim(why), '') = '' then return jsonb_build_object('ok', false, 'error', 'Give a reason.'); end if;
  if not (public.is_admin() or (public.gov_has_capability('security') and public.gov_authority_tier((select auth.uid())) < public.gov_authority_tier(target))) then
    perform public.gov_log('sessions.revoke', 'denied', 'critical', target, '{}'::jsonb, null, null, why);
    return jsonb_build_object('ok', false, 'error', 'You can only sign out people below you, with the security capability.'); end if;
  delete from auth.sessions where user_id = target;
  get diagnostics n = row_count;
  perform public.gov_log('sessions.revoke', 'allowed', 'warning', target, '{}'::jsonb, jsonb_build_object('sessions', n), jsonb_build_object('sessions', 0), why);
  return jsonb_build_object('ok', true, 'ended', n);
end $$;

-- ---------- 9: security overview ----------
create or replace function public.gov_security_overview()
 returns json language plpgsql stable security definer set search_path to '' as $$
declare sess json := '{}'::json;
begin
  if not (public.gov_has_capability('security') or public.gov_has_capability('audit')) then raise exception 'Not permitted.' using errcode = '42501'; end if;
  begin
    execute 'select json_build_object(''active'', count(*), ''people'', count(distinct user_id), ''devices'', count(distinct coalesce(user_agent, '''')),
             ''idle_30d'', count(*) filter (where coalesce(refreshed_at, updated_at, created_at) < now() - interval ''30 days'')) from auth.sessions' into sess;
  exception when others then sess := json_build_object('unavailable', true);
  end;
  return json_build_object(
    'sessions', sess,
    'denied_24h', (select count(*) from public.gov_security_events where outcome = 'denied' and at > now() - interval '24 hours'),
    'critical_7d', (select count(*) from public.gov_security_events where severity = 'critical' and at > now() - interval '7 days'),
    'admin_roles', (select count(*) from public.gov_admin_roles where revoked_at is null and now() < ends_at),
    'admin_roles_ending_7d', (select count(*) from public.gov_admin_roles where revoked_at is null and ends_at between now() and now() + interval '7 days'),
    'grants_ending_7d', (select count(*) from public.permission_grants where expires_at between now() and now() + interval '7 days'),
    'sensitive_holders', (select count(distinct g.profile_id) from public.permission_grants g join public.org_permissions p on p.key = g.permission
                           where p.sensitivity <> 'normal' and not g.deny and g.profile_id is not null and (g.expires_at is null or g.expires_at > now())),
    'pending_approvals', (select count(*) from public.gov_approvals where status = 'pending'),
    'apps_disabled', (select count(*) from public.gov_applications where not is_enabled),
    'my_tier', public.gov_my_tier());
end $$;

-- ---------- 10: Google Workspace foundation (inert) ----------
create table public.gov_identity_providers (
  id bigint generated always as identity primary key,
  provider text not null check (provider in ('google_workspace')),
  primary_domain text not null check (primary_domain ~ '^[a-z0-9.-]+\.[a-z]{2,}$'),
  status text not null default 'planned' check (status in ('planned', 'connected', 'disabled')),
  settings jsonb not null default '{}'::jsonb check (settings::text !~* '(secret|password|token|private_key|client_key)'),
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  unique (provider, primary_domain)
);
create table public.gov_external_identities (
  id bigint generated always as identity primary key,
  provider_id bigint not null references public.gov_identity_providers(id),
  external_subject text not null check (char_length(external_subject) between 1 and 200),
  email text not null check (char_length(email) <= 320),
  profile_id uuid references public.profiles(id),
  last_synced_at timestamptz,
  unique (provider_id, external_subject)
);
create table public.gov_directory_mappings (
  id bigint generated always as identity primary key,
  provider_id bigint not null references public.gov_identity_providers(id),
  external_group text not null check (char_length(external_group) between 1 and 320),
  department_id bigint references public.departments(id),
  team_id bigint references public.teams(id),
  position_id bigint references public.positions(id),
  created_at timestamptz not null default now(),
  constraint gov_directory_mappings_one_target check ((department_id is not null)::integer + (team_id is not null)::integer + (position_id is not null)::integer = 1)
);

-- ---------- row-level security ----------
alter table public.gov_security_events enable row level security;
alter table public.gov_applications enable row level security;
alter table public.gov_admin_roles enable row level security;
alter table public.gov_approvals enable row level security;
alter table public.gov_approval_steps enable row level security;
alter table public.gov_exceptions enable row level security;
alter table public.gov_identity_providers enable row level security;
alter table public.gov_external_identities enable row level security;
alter table public.gov_directory_mappings enable row level security;

create policy gov_events_read on public.gov_security_events for select to authenticated
  using (public.gov_has_capability('audit') or public.gov_has_capability('security'));
create policy gov_apps_read on public.gov_applications for select to authenticated using (public.is_staff());
create policy gov_admin_roles_read on public.gov_admin_roles for select to authenticated
  using (profile_id = (select auth.uid()) or public.is_admin() or public.gov_has_capability('audit') or public.gov_has_capability('security'));
-- one definer helper decides approval visibility, so the two policies do not query each other (no recursion)
create or replace function public.gov_can_see_approval(aid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or public.gov_has_capability('audit')
      or exists (select 1 from public.gov_approvals a where a.id = aid and a.requested_by = (select auth.uid()))
      or exists (select 1 from public.gov_approval_steps s where s.approval_id = aid and s.decided_by = (select auth.uid()));
$$;
create policy gov_approvals_read on public.gov_approvals for select to authenticated using (public.gov_can_see_approval(id));
create policy gov_steps_read on public.gov_approval_steps for select to authenticated using (public.gov_can_see_approval(approval_id));
create policy gov_exceptions_read on public.gov_exceptions for select to authenticated
  using (profile_id = (select auth.uid()) or public.is_admin() or public.gov_has_capability('audit')
         or exists (select 1 from public.gov_approvals a where a.id = approval_id and a.requested_by = (select auth.uid())));
create policy gov_idp_owner on public.gov_identity_providers for all to authenticated
  using (public.is_admin() or public.gov_has_capability('identity')) with check (public.is_admin());
create policy gov_extid_owner on public.gov_external_identities for all to authenticated
  using (public.is_admin() or public.gov_has_capability('identity')) with check (public.is_admin());
create policy gov_dirmap_owner on public.gov_directory_mappings for all to authenticated
  using (public.is_admin() or public.gov_has_capability('identity')) with check (public.is_admin());
-- auditors read the existing activity log too
create policy "audit admins read activity" on public.activity_logs for select to authenticated using (public.gov_has_capability('audit'));

-- ---------- audit triggers on the new tables (existing mechanism) ----------
create trigger log_gov_applications after insert or update on public.gov_applications for each row execute function public.log_activity();
create trigger log_gov_admin_roles after insert or update on public.gov_admin_roles for each row execute function public.log_activity();
create trigger log_gov_approvals after insert or update on public.gov_approvals for each row execute function public.log_activity();
create trigger log_gov_identity_providers after insert or update or delete on public.gov_identity_providers for each row execute function public.log_activity();
create trigger log_gov_directory_mappings after insert or update or delete on public.gov_directory_mappings for each row execute function public.log_activity();

-- ---------- rights: take back Supabase's default ALL on new tables; writes go through the functions ----------
revoke all on public.gov_security_events, public.gov_applications, public.gov_admin_roles, public.gov_approvals, public.gov_approval_steps,
  public.gov_exceptions, public.gov_identity_providers, public.gov_external_identities, public.gov_directory_mappings from public, anon, authenticated;
grant select on public.gov_security_events, public.gov_applications, public.gov_admin_roles, public.gov_approvals, public.gov_approval_steps, public.gov_exceptions to authenticated;
grant select, insert, update, delete on public.gov_identity_providers, public.gov_external_identities, public.gov_directory_mappings to authenticated;

revoke all on function public.gov_effective(uuid, text), public.gov_authority_tier(uuid), public.gov_log(text, text, text, uuid, jsonb, jsonb, jsonb, text),
  public.gov_in_department(uuid, bigint), public.gov_rule_ok(text, uuid, uuid), public.gov_reject_mutation(), public.gov_admin_roles_guard(),
  public.gov_request_id() from public, anon, authenticated;
revoke all on function public.gov_check(smallint, text), public.gov_require(smallint, text), public.gov_my_tier(), public.gov_has_capability(text, bigint, smallint),
  public.gov_can_administer(uuid, text), public.gov_grant_admin(uuid, text, bigint, smallint, timestamptz, text), public.gov_revoke_admin(bigint, text),
  public.gov_grant_permission(text, uuid, timestamptz, text, boolean), public.gov_end_grant(bigint, text), public.gov_set_app(smallint, boolean, text),
  public.gov_request_approval(text, text, jsonb, text[]), public.gov_request_exception(text, uuid, text, integer, text), public.gov_decide(bigint, boolean, text),
  public.gov_cancel_approval(bigint, text), public.gov_my_approvals(), public.gov_sessions(), public.gov_revoke_sessions(uuid, text),
  public.gov_security_overview(), public.gov_can_see_approval(bigint) from public, anon;
grant execute on function public.gov_check(smallint, text), public.gov_require(smallint, text), public.gov_my_tier(), public.gov_has_capability(text, bigint, smallint),
  public.gov_can_administer(uuid, text), public.gov_grant_admin(uuid, text, bigint, smallint, timestamptz, text), public.gov_revoke_admin(bigint, text),
  public.gov_grant_permission(text, uuid, timestamptz, text, boolean), public.gov_end_grant(bigint, text), public.gov_set_app(smallint, boolean, text),
  public.gov_request_approval(text, text, jsonb, text[]), public.gov_request_exception(text, uuid, text, integer, text), public.gov_decide(bigint, boolean, text),
  public.gov_cancel_approval(bigint, text), public.gov_my_approvals(), public.gov_sessions(), public.gov_revoke_sessions(uuid, text),
  public.gov_security_overview(), public.gov_can_see_approval(bigint) to authenticated;

-- ---------- seed: the 78 applications (delivery ledger order) ----------
insert into public.gov_applications (app_no, app_key, name, department) values
 (1,'owner','Owner / Founder','Governance & Human Resources'),(2,'board','Board of Directors','Governance & Human Resources'),
 (3,'ceo_exec','CEO & Executive Management','Governance & Human Resources'),(4,'departments_teams','Departments & Teams','Governance & Human Resources'),
 (5,'recruitment','Recruitment','Governance & Human Resources'),(6,'time_off','Time Off','Governance & Human Resources'),
 (7,'appraisals','Appraisals','Governance & Human Resources'),(8,'payroll','Payroll','Governance & Human Resources'),
 (9,'fleet','Fleet Management','Governance & Human Resources'),(10,'projects_tasks','Projects & Tasks','Projects & Services'),
 (11,'timesheets','Timesheets','Projects & Services'),(12,'planning','Planning','Projects & Services'),(13,'appointments','Appointments','Projects & Services'),
 (14,'field_service','Field Service','Projects & Services'),(15,'helpdesk','Helpdesk','Projects & Services'),(16,'todo','To-do','Projects & Services'),
 (17,'approvals','Approvals','Projects & Services'),(18,'crm','CRM — Customer Relationship Management','Sales, Marketing & Web'),
 (19,'sales','Sales','Sales, Marketing & Web'),(20,'pos','Point of Sale (POS)','Sales, Marketing & Web'),(21,'subscriptions','Subscriptions','Sales, Marketing & Web'),
 (22,'website_builder','Website Builder','Sales, Marketing & Web'),(23,'ecommerce','eCommerce','Sales, Marketing & Web'),(24,'blog','Blog','Sales, Marketing & Web'),
 (25,'forum','Forum','Sales, Marketing & Web'),(26,'inventory','Inventory','Supply Chain & Operations'),(27,'manufacturing','Manufacturing','Supply Chain & Operations'),
 (28,'shop_floor','Shop Floor','Supply Chain & Operations'),(29,'purchase','Purchase','Supply Chain & Operations'),(30,'barcode','Barcode','Supply Chain & Operations'),
 (31,'maintenance','Maintenance','Supply Chain & Operations'),(32,'quality','Quality','Supply Chain & Operations'),(33,'kitchen_display','Kitchen Display','Supply Chain & Operations'),
 (34,'accounting','Accounting','Finance, Legal & ESG'),(35,'invoicing','Invoicing','Finance, Legal & ESG'),(36,'expenses','Expenses','Finance, Legal & ESG'),
 (37,'sign','Sign','Finance, Legal & ESG'),(38,'equity','Equity','Finance, Legal & ESG'),(39,'esg','ESG — Environmental, Social & Governance','Finance, Legal & ESG'),
 (40,'discuss','Discuss & Channels','Communication & Knowledge'),(41,'whatsapp','WhatsApp','Communication & Knowledge'),(42,'live_chat','Live Chat','Communication & Knowledge'),
 (43,'documents','Documents','Communication & Knowledge'),(44,'knowledge','Knowledge','Communication & Knowledge'),(45,'contacts','Contacts','Communication & Knowledge'),
 (46,'calendar','Calendar','Communication & Knowledge'),(47,'ai_studio','AI Studio','Intelligence & System Control'),(48,'reports','Reports & Analytics','Intelligence & System Control'),
 (49,'data_cleaning','Data Cleaning','Intelligence & System Control'),(50,'databases','Databases','Intelligence & System Control'),
 (51,'org_settings','Organization Settings','Intelligence & System Control'),(52,'studio','Studio','Intelligence & System Control'),
 (53,'general_settings','General Settings','Intelligence & System Control'),(54,'employees_contracts','Employees & Contracts','Governance & Human Resources'),
 (55,'attendance_shifts','Attendance & Shifts','Governance & Human Resources'),(56,'learning_skills','Learning & Skills','Governance & Human Resources'),
 (57,'service_contracts','Service Contracts & SLAs','Projects & Services'),(58,'email_marketing','Email Marketing','Sales, Marketing & Web'),
 (59,'social_media','Social Media','Sales, Marketing & Web'),(60,'marketing_automation','Marketing Automation','Sales, Marketing & Web'),(61,'events','Events','Sales, Marketing & Web'),
 (62,'surveys','Surveys & Feedback','Sales, Marketing & Web'),(63,'loyalty','Loyalty & Gift Cards','Sales, Marketing & Web'),
 (64,'plm','Product Lifecycle Management (PLM)','Supply Chain & Operations'),(65,'repairs_returns','Repairs & Returns','Supply Chain & Operations'),
 (66,'shipping','Shipping & Delivery','Supply Chain & Operations'),(67,'budgets','Budgets & Forecasting','Finance, Legal & ESG'),(68,'fixed_assets','Fixed Assets','Finance, Legal & ESG'),
 (69,'email_inbox','Email & Inbox','Communication & Knowledge'),(70,'meetings','Meetings & Video','Communication & Knowledge'),
 (71,'notifications','Notifications Center','Communication & Knowledge'),(72,'workflow_automation','Workflow Automation','Intelligence & System Control'),
 (73,'integrations','Integration Registry & Oversight','Intelligence & System Control'),(74,'security_access','Security & Access Control','Intelligence & System Control'),
 (75,'audit_compliance','Audit & Compliance','Intelligence & System Control'),(76,'backup_recovery','Backup & Recovery','Intelligence & System Control'),
 (77,'system_monitoring','System Monitoring','Intelligence & System Control'),(78,'data_import_export','Data Import & Export','Intelligence & System Control');

-- existing high-impact permission families are marked sensitive (metadata only; evaluation of existing rows is unchanged)
update public.org_permissions set sensitivity = 'sensitive' where key ~ '^(finance|structure|members|people|invites)\.';

commit;
