-- PROPOSED MIGRATION (not applied anywhere): position & authority integrity fixes for issue #34.
-- Baseline: audit issue #33. Tested only on a private disposable PostgreSQL copy of the live structure.
-- Do not apply to production without the owner's separate approval.
--
-- What it does (smallest changes inside the existing design, no new permission model):
--  P1  Department-head and team helpers require an ACTIVE staff record (owner unaffected).
--  P2  Seat capacity, acting end dates and position activity are enforced by a trigger on every write to
--      position_assignments, under a per-position transaction lock. Position, reporting-line and supervisor
--      graphs are edited under a graph lock and checked without a depth limit.
--  P3  Covered by P2 for the direct table path; the Catalogue button now calls member_change (admin.html).
--  P4  Appointments that took effect cannot be deleted directly (end them instead); invitations refuse
--      inactive positions and a second open invite for a full seat; acceptance re-checks activity;
--      owner_access_summary() gives the Security screen effective access; workspace "acting" flag fixed.
--
-- Lock keys (transaction-scoped advisory locks, released at commit/rollback):
--   (721902, position id)  one writer per position for capacity checks (assignments and invitations)
--   (721903, 1|2|3)        one writer per graph: positions, direct reporting lines, staff supervisors
-- Trade-off: graph edits are serialised organisation-wide. They are rare owner/HR actions, so the cost is
-- negligible; it is what makes the cycle check correct under READ COMMITTED (each statement after the lock
-- sees the other transaction's committed edge). SERIALIZABLE isolation was not used because Supabase
-- requests run under READ COMMITTED and every caller would need retry logic.

begin;

-- ---------- P1: active staff for department-head and team access ----------
create or replace function public.is_dept_head(d bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.departments x where x.id = d and x.head = (select auth.uid()))
     and (public.is_admin() or exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active'));
$$;

create or replace function public.can_see_dept(d bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (
    exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') and (
      public.authority('staff_see_all')
      or (public.authority('head_see_all') and exists (select 1 from public.departments x where x.head = (select auth.uid())))
      or exists (select 1 from public.departments x where x.id = d and x.head = (select auth.uid()))
      or exists (select 1 from public.department_members m where m.department_id = d and m.profile_id = (select auth.uid()))));
$$;

create or replace function public.team_member(t bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') and (
    exists (select 1 from public.teams x where x.id = t and x.leader = (select auth.uid()))
    or exists (select 1 from public.team_members m where m.team_id = t and m.profile_id = (select auth.uid())));
$$;

-- the department edit policy compared head = auth.uid() itself; use the shared helper instead
drop policy if exists "owner or head edits department" on public.departments;
create policy "owner or head edits department" on public.departments for update to authenticated
  using ((select public.is_admin()) or (public.is_dept_head(id) and public.authority('head_edit_department')))
  with check ((select public.is_admin()) or (public.is_dept_head(id) and public.authority('head_edit_department')));

-- ---------- P2: one authoritative check on every appointment write ----------
create or replace function public.position_assignment_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare p public.positions; n integer; widened boolean;
begin
  widened := tg_op = 'INSERT'
    or new.position_id <> old.position_id or new.profile_id <> old.profile_id or new.is_acting <> old.is_acting
    or new.starts_on < old.starts_on
    or (old.ends_on is not null and (new.ends_on is null or new.ends_on > old.ends_on));
  if not widened then return new; end if; -- ending or shortening an appointment is always allowed
  if new.is_acting and new.ends_on is null then
    raise exception 'An acting appointment needs the date it ends.';
  end if;
  if not public.is_staff_profile(new.profile_id) then
    raise exception 'Only staff members can be placed in the organizational structure.';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(721902, (new.position_id % 2147483647)::integer);
  select * into p from public.positions where id = new.position_id;
  if tg_op = 'INSERT' and not p.is_active then
    raise exception '% is no longer in use.', p.title;
  end if;
  if p.max_holders is not null then
    select count(distinct a.profile_id) into n from public.position_assignments a
     where a.position_id = new.position_id and a.profile_id <> new.profile_id and a.id <> new.id
       and (a.ends_on is null or a.ends_on >= new.starts_on)
       and (new.ends_on is null or a.starts_on <= new.ends_on);
    if n >= p.max_holders then
      raise exception '% is already filled. Remove the current holder first.', p.title;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists position_assignment_guard on public.position_assignments;
create trigger position_assignment_guard before insert or update on public.position_assignments
  for each row execute function public.position_assignment_guard();

-- appointments that took effect are history: end them, do not delete them
create or replace function public.position_assignment_keep_history()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  -- depth 1 = a direct DELETE; deeper = cascades (position deleted) and staff_left housekeeping
  if pg_catalog.pg_trigger_depth() <= 1 and old.starts_on < current_date
     and coalesce(current_setting('lytmoz.member_change', true), '') <> '1' then
    raise exception 'This appointment is part of the history. End it instead of deleting it.';
  end if;
  return old;
end $$;
drop trigger if exists position_assignment_keep_history on public.position_assignments;
create trigger position_assignment_keep_history before delete on public.position_assignments
  for each row execute function public.position_assignment_keep_history();

-- position chain: serialised and checked without a depth limit
create or replace function public.position_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.reports_to_position_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.reports_to_position_id is not distinct from old.reports_to_position_id then return new; end if;
  perform pg_catalog.pg_advisory_xact_lock(721903, 1);
  if new.reports_to_position_id = new.id or exists (
    with recursive up(id) as (
      select new.reports_to_position_id
      union
      select p.reports_to_position_id from public.positions p join up on p.id = up.id where p.reports_to_position_id is not null)
    select 1 from up where id = new.id) then
    raise exception 'A position cannot report to itself, directly or through its chain.';
  end if;
  return new;
end $$;

-- direct reporting lines: checked on insert AND update, serialised
create or replace function public.reporting_line_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.ends_on is null and new.kind = 'direct' and (tg_op = 'INSERT'
      or new.manager_id is distinct from old.manager_id or new.profile_id is distinct from old.profile_id
      or old.ends_on is not null or old.kind <> 'direct') then
    perform pg_catalog.pg_advisory_xact_lock(721903, 2);
    if exists (
      with recursive up(id) as (
        select new.manager_id
        union
        select l.manager_id from public.reporting_lines l join up on l.profile_id = up.id
         where l.kind = 'direct' and l.ends_on is null and l.id <> new.id)
      select 1 from up where id = new.profile_id) then
      raise exception 'That reporting line would create a loop.';
    end if;
  end if;
  if tg_op = 'INSERT' and new.ends_on is null then
    if new.kind = 'direct' then
      update public.reporting_lines set ends_on = greatest(new.starts_on, starts_on)
      where profile_id = new.profile_id and kind = 'direct' and ends_on is null;
    elsif new.kind = 'departmental' then
      update public.reporting_lines set ends_on = greatest(new.starts_on, starts_on)
      where profile_id = new.profile_id and kind = 'departmental' and ends_on is null
        and department_id is not distinct from new.department_id;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists reporting_line_guard on public.reporting_lines;
create trigger reporting_line_guard before insert or update on public.reporting_lines
  for each row execute function public.reporting_line_guard();

-- ---------- P4: invitations ----------
create or replace function public.staff_invite_check()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare p public.positions; n integer;
begin
  new.email := lower(trim(new.email));
  if exists (select 1 from public.staff s join public.profiles pr on pr.id = s.profile_id where lower(pr.email) = new.email) then
    raise exception '% is already a member of Lytmoz. Change their position from their profile instead.', new.email; end if;
  if exists (select 1 from public.profiles pr where lower(pr.email) = new.email and pr.role = 'admin') then
    raise exception 'That is the owner''s email.'; end if;
  if exists (select 1 from public.staff_invites i where lower(i.email) = new.email and i.status = 'pending' and i.expires_at > now()) then
    raise exception 'That person already has an open invitation. Use Send again in Invitations.'; end if;
  update public.staff_invites set status = 'revoked' where lower(email) = new.email and status = 'pending' and expires_at <= now();
  if new.position_id is not null then
    perform pg_catalog.pg_advisory_xact_lock(721902, (new.position_id % 2147483647)::integer);
    select * into p from public.positions where id = new.position_id;
    if not found or not p.is_active then
      raise exception '% is no longer in use. Choose another position.', coalesce(p.title, 'That position'); end if;
    if public.seat_full(new.position_id) then
      raise exception '% is already filled. Remove the current holder first if this is a replacement.', p.title; end if;
    if p.max_holders is not null then
      select (select count(distinct a.profile_id) from public.position_assignments a
               where a.position_id = p.id and (a.ends_on is null or a.ends_on >= current_date))
           + (select count(*) from public.staff_invites i
               where i.position_id = p.id and i.status = 'pending' and i.expires_at > now())
        into n;
      if n >= p.max_holders then
        raise exception '% already has an open invitation. Revoke it, or wait until it is accepted or expires.', p.title; end if;
    end if;
  end if;
  return new;
end $$;

-- ---------- P4: effective access for the Security summary (owner only) ----------
create or replace function public.has_permission_for(uid uuid, k text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.profiles x where x.id = uid and x.role = 'admin') or (
    exists (select 1 from public.staff s where s.profile_id = uid and s.status = 'active')
    and exists (
      select 1 from public.permission_grants g
      where g.permission = k and not g.deny
        and (g.expires_at is null or g.expires_at > now())
        and (
          g.profile_id = uid
          or g.position_id in (select public.my_position_ids(uid))
          or g.department_id in (
            select m.department_id from public.department_members m where m.profile_id = uid
            union select d.id from public.departments d where d.head = uid)))
    and not exists (
      select 1 from public.permission_grants g
      where g.permission = k and g.deny and g.profile_id = uid
        and (g.expires_at is null or g.expires_at > now())));
$$;

create or replace function public.owner_access_summary(keys text[])
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner can see this.'; end if;
  return (select coalesce(json_object_agg(k.key, (
      select coalesce(json_agg(json_build_object('id', s.profile_id, 'name', pr.name) order by pr.name), '[]'::json)
      from public.staff s join public.profiles pr on pr.id = s.profile_id
      where s.status = 'active' and public.has_permission_for(s.profile_id, k.key))), '{}'::json)
    from unnest(keys) as k(key));
end $$;

-- ---------- patched existing functions (each change is commented in place) ----------
CREATE OR REPLACE FUNCTION public.member_change(person uuid, kind_ text, pos bigint DEFAULT NULL::bigint, dept bigint DEFAULT NULL::bigint, effective date DEFAULT NULL::date, until date DEFAULT NULL::date, note_ text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p public.positions; cur public.positions; d_from bigint; k text; eff date := coalesce(effective, current_date);
begin
  -- lets the appointment history guard know this delete comes from the validated tool (rows that never took effect)
  perform pg_catalog.set_config('lytmoz.member_change', '1', true);
  if not public.can_edit_member(person) then raise exception 'Only the owner can change this person''s position.'; end if;
  if not exists (select 1 from public.staff where profile_id = person) then raise exception 'This person is not a member of Lytmoz.'; end if;
  if kind_ not in ('change', 'transfer', 'acting', 'add', 'remove') then raise exception 'Unknown change.'; end if;
  if eff < current_date - 31 then raise exception 'The effective date can be at most a month in the past.'; end if;
  if kind_ in ('change', 'acting', 'add', 'remove') then
    select * into p from public.positions where id = pos;
    if not found then raise exception 'Choose a position.'; end if;
  end if;
  if kind_ in ('change', 'acting', 'add') then
    if not p.is_active then raise exception '% is no longer in use.', p.title; end if;
    if p.code in ('dept_head', 'team_lead') then raise exception '% is given automatically to whoever heads a department or leads a team.', p.title; end if;
    if p.level <= 3 and not public.is_admin() then raise exception 'Only the owner can give board, executive or department-head positions.'; end if;
    if public.seat_full(p.id, eff, person) then raise exception '% is already filled. Remove the current holder first.', p.title; end if;
  end if;
  if kind_ = 'acting' and (until is null or until < eff) then raise exception 'Give the date the acting position ends.'; end if;
  select pp.* into cur from public.position_assignments a join public.positions pp on pp.id = a.position_id
   where a.profile_id = person and not a.is_acting and a.starts_on <= current_date and (a.ends_on is null or a.ends_on >= current_date)
   order by pp.level limit 1;

  if kind_ = 'change' then
    delete from public.position_assignments where profile_id = person and not is_acting and starts_on >= eff;
    update public.position_assignments set ends_on = eff - 1 where profile_id = person and not is_acting and (ends_on is null or ends_on >= eff);
    insert into public.position_assignments (position_id, profile_id, starts_on, assigned_by) values (p.id, person, eff, auth.uid());
    update public.staff set title = p.title where profile_id = person;
    k := case when cur.id is not null and p.level < cur.level then 'promoted' else 'changed' end;
  elsif kind_ in ('add', 'acting') then
    if exists (select 1 from public.position_assignments a where a.profile_id = person and a.position_id = p.id and (a.ends_on is null or a.ends_on >= eff)) then
      raise exception 'They already hold %.', p.title; end if;
    insert into public.position_assignments (position_id, profile_id, is_acting, starts_on, ends_on, assigned_by)
    values (p.id, person, kind_ = 'acting', eff, case when kind_ = 'acting' then until end, auth.uid());
    k := case when kind_ = 'acting' then 'acting' else 'added' end;
  elsif kind_ = 'remove' then
    if not exists (select 1 from public.position_assignments a where a.profile_id = person and a.position_id = p.id and (a.ends_on is null or a.ends_on >= eff)) then
      raise exception 'They do not hold %.', p.title; end if;
    delete from public.position_assignments where profile_id = person and position_id = p.id and starts_on >= eff;
    update public.position_assignments set ends_on = eff - 1 where profile_id = person and position_id = p.id and (ends_on is null or ends_on >= eff);
    k := 'removed';
  end if;

  if kind_ = 'transfer' or (kind_ = 'change' and dept is not null) then
    if dept is null or not exists (select 1 from public.departments where id = dept and is_active) then raise exception 'Choose a department.'; end if;
    if exists (select 1 from public.departments d where d.head = person and d.id <> dept) then
      raise exception 'They head %. Appoint a new head there first.', (select name from public.departments d where d.head = person and d.id <> dept limit 1); end if;
    select department_id into d_from from public.department_members where profile_id = person and department_id <> dept limit 1;
    insert into public.department_members (department_id, profile_id, kind, role_title)
      select dept, person, coalesce((select m.kind from public.department_members m where m.profile_id = person limit 1), 'member'), coalesce(p.title, (select s.title from public.staff s where s.profile_id = person))
      on conflict (department_id, profile_id) do nothing;
    delete from public.department_members where profile_id = person and department_id <> dept;
    delete from public.team_members tm using public.teams t where t.id = tm.team_id and tm.profile_id = person and t.department_id is distinct from dept;
    update public.teams set leader = null where leader = person and department_id is distinct from dept;
    if kind_ = 'transfer' then k := 'transferred'; end if;
  end if;

  insert into public.member_changes (profile_id, kind, position_id, from_position_id, department_id, from_department_id, effective_on, ends_on, note)
  values (person, k, case when kind_ = 'transfer' then null else p.id end, case when kind_ = 'change' then cur.id end,
    case when kind_ = 'transfer' or (kind_ = 'change' and dept is not null) then dept end, d_from, eff, until, nullif(trim(note_), ''));
  perform pg_catalog.set_config('lytmoz.member_change', '', true);
end $function$;

CREATE OR REPLACE FUNCTION public.my_workspace()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := auth.uid();
begin
  if not public.is_staff() then raise exception 'Lytmoz staff only'; end if;
  return json_build_object(
    'positions', (select coalesce(json_agg(json_build_object(
        'id', p.id, 'code', p.code, 'title', p.title, 'level', p.level, 'summary', p.summary,
        'responsibilities', p.responsibilities, 'deliverables', p.deliverables, 'blocks', p.blocks,
        'department', (select d.name from public.departments d where d.id = p.department_id),
        'reports_to', (select r.title from public.positions r where r.id = p.reports_to_position_id),
        'acting', exists (select 1 from public.position_assignments a where a.position_id = p.id and a.profile_id = uid and a.is_acting
            and a.starts_on <= current_date and (a.ends_on is null or a.ends_on >= current_date))
          and not exists (select 1 from public.position_assignments a where a.position_id = p.id and a.profile_id = uid and not a.is_acting
            and a.starts_on <= current_date and (a.ends_on is null or a.ends_on >= current_date)))
        order by p.level, p.id), '[]'::json)
      from public.positions p where p.id in (select public.my_position_ids(uid))),
    'permissions', (select coalesce(json_agg(k.key order by k.key), '[]'::json) from public.org_permissions k where public.has_permission(k.key)),
    'settings', (select json_build_object('default_blocks', s.default_blocks, 'welcome', s.welcome, 'self_tasks', s.self_tasks, 'submit_link_required', s.submit_link_required) from public.org_settings s where id = 1));
end $function$;

CREATE OR REPLACE FUNCTION public.accept_invite_as(tok text, uid uuid)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare i public.staff_invites; p public.profiles;
begin
  select * into i from public.staff_invites where token = tok and char_length(tok) >= 40 for update;
  if not found then raise exception 'This invitation link is not valid.'; end if;
  if i.status = 'accepted' then raise exception 'This invitation has already been used.'; end if;
  if i.status = 'revoked' then raise exception 'This invitation was withdrawn. Ask Lytmoz for a new one.'; end if;
  if i.expires_at < now() then raise exception 'This invitation has expired. Ask Lytmoz to send it again.'; end if;
  select * into p from public.profiles where id = uid;
  if not found then raise exception 'Account not found.'; end if;
  if lower(p.email) <> lower(i.email) then raise exception 'This invitation is for %. Sign in with that email.', i.email; end if;
  if p.role = 'admin' then raise exception 'You are already the owner.'; end if;
  if exists (select 1 from public.staff where profile_id = uid) then raise exception 'You are already a member of Lytmoz. Ask the owner to change your position instead.'; end if;
  if i.position_id is not null and not exists (select 1 from public.positions x where x.id = i.position_id and x.is_active) then
    raise exception 'The % position is no longer in use, so this invitation can no longer be used. Ask Lytmoz for a new one.', (select title from public.positions where id = i.position_id); end if;
  if i.position_id is not null and public.seat_full(i.position_id) then
    raise exception 'The % position has already been filled, so this invitation can no longer be used. Ask Lytmoz for a new one.', (select title from public.positions where id = i.position_id); end if;
  if p.role = 'client'
     and not exists (select 1 from public.projects where client_id = uid)
     and not exists (select 1 from public.organization_members where profile_id = uid) then
    update public.profiles set role = 'staff' where id = uid;
  end if;
  if i.phone is not null and coalesce(p.phone, '') = '' then update public.profiles set phone = i.phone where id = uid; end if;
  insert into public.staff (profile_id, title, added_by, mentor, reports_to, responsibilities)
  values (uid, i.title, i.invited_by, i.mentor, i.reports_to, coalesce(i.responsibilities, '{}'));
  if i.department_id is not null then
    insert into public.department_members (department_id, profile_id, kind, role_title, reports_to)
    values (i.department_id, uid, i.kind, i.title, i.reports_to)
    on conflict (department_id, profile_id) do update set kind = excluded.kind, role_title = excluded.role_title, reports_to = excluded.reports_to;
  end if;
  if i.team_id is not null and exists (select 1 from public.teams t where t.id = i.team_id and t.is_active) then
    insert into public.team_members (team_id, profile_id, role_title) values (i.team_id, uid, i.title) on conflict do nothing;
    if i.kind = 'lead' then update public.teams set leader = uid where id = i.team_id and leader is null; end if;
  end if;
  perform set_config('lytmoz.accepting_invite', '1', true);
  update public.staff_invites set status = 'accepted', accepted_at = now(), accepted_by = uid where id = i.id;
  perform set_config('lytmoz.accepting_invite', '', true);
  insert into public.member_changes (profile_id, kind, position_id, department_id, note, by)
  values (uid, 'joined', i.position_id, i.department_id, 'Accepted the invitation from ' || coalesce((select name from public.profiles where id = i.invited_by), 'Lytmoz'), i.invited_by);
  return json_build_object('ok', true,
    'department', (select name from public.departments where id = i.department_id),
    'position', (select title from public.positions where id = i.position_id));
end $function$;

CREATE OR REPLACE FUNCTION public.member_set_links(person uuid, mentor_ uuid, reports_ uuid, responsibilities_ text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.can_edit_member(person) then raise exception 'Only the owner can change this person''s record.'; end if;
  if person in (mentor_, reports_) then raise exception 'Someone cannot mentor or supervise themselves.'; end if;
  if (mentor_ is not null and not public.is_staff_profile(mentor_)) or (reports_ is not null and not public.is_staff_profile(reports_)) then
    raise exception 'Choose someone at Lytmoz.'; end if;
  if reports_ is not null then
    perform pg_catalog.pg_advisory_xact_lock(721903, 3); -- one supervisor-graph change at a time
    if exists (with recursive up(id) as (
        select reports_ union select s.reports_to from public.staff s join up on s.profile_id = up.id where s.reports_to is not null)
      select 1 from up where id = person) then
      raise exception 'That would make a reporting loop.';
    end if;
  end if;
  update public.staff set mentor = mentor_, reports_to = reports_, responsibilities = coalesce(responsibilities_, '{}') where profile_id = person;
  if not found then raise exception 'This person is not a member of Lytmoz.'; end if;
  update public.department_members set reports_to = reports_ where profile_id = person;
  insert into public.member_changes (profile_id, kind, note) values (person, 'relationships',
    concat_ws(' · ', 'Reports to ' || (select name from public.profiles where id = reports_), 'Mentor ' || (select name from public.profiles where id = mentor_),
      case when array_length(responsibilities_, 1) > 0 then 'Also: ' || array_to_string(responsibilities_, ', ') end));
end $function$;

-- ---------- rights ----------
revoke all on function public.position_assignment_guard(), public.position_assignment_keep_history() from public, anon, authenticated;
revoke all on function public.has_permission_for(uuid, text) from public, anon, authenticated;
revoke all on function public.owner_access_summary(text[]) from public, anon;
grant execute on function public.owner_access_summary(text[]) to authenticated;

commit;
