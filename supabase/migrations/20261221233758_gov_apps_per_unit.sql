-- HQ architecture plan, step 3: apps per unit (Google Workspace's "turn a service on for one organizational unit").
-- Additive. Nothing existing is removed or reclassified, and nothing changes for anyone until the owner (or a holder
-- of the Application admin capability for that app) chooses units for an app:
--   gov_application_units   which units may use an app. No rows for an app = everyone, exactly as today.
--   gov_app_open_for        true when a person may use an app: no unit list, or the owner, or the person belongs to one
--                           of the listed units (a team, a department and the departments above it, or a section).
--   gov_set_app_units       the one checked door for changing an app's unit list: capability, reason, logged.
--   gov_check, gov_effective   the existing decision points get one more condition. With an empty unit table both
--                           answer exactly as before (checked for every person and permission before release).
-- Units are the ones HQ already has: governance sections, departments (with their parent departments) and teams.
-- The owner always passes, so the owner can never be locked out of an app.

create table if not exists public.gov_application_units (
  id bigint generated always as identity primary key,
  app_no smallint not null references public.gov_applications(app_no) on delete cascade,
  section_key text references public.governance_sections(key),
  department_id bigint references public.departments(id) on delete cascade,
  team_id bigint references public.teams(id) on delete cascade,
  added_at timestamptz not null default now(),
  added_by uuid,
  constraint gov_application_units_one_unit check (num_nonnulls(section_key, department_id, team_id) = 1)
);
comment on table public.gov_application_units is 'HQ plan step 3: the units an application is switched on for. No rows for an app means everyone. Changed only through gov_set_app_units.';
create unique index if not exists gov_application_units_unique
  on public.gov_application_units (app_no, coalesce(section_key, ''), coalesce(department_id, 0), coalesce(team_id, 0));
create index if not exists gov_application_units_app_idx on public.gov_application_units (app_no);

alter table public.gov_application_units enable row level security;
revoke all on public.gov_application_units from anon, authenticated;
grant select on public.gov_application_units to authenticated;
drop policy if exists gov_app_units_read on public.gov_application_units;
create policy gov_app_units_read on public.gov_application_units for select to authenticated using ((select public.is_staff()));

-- ---------- membership ----------
create or replace function public.gov_app_open_for(uid uuid, app smallint)
 returns boolean language sql stable security definer set search_path to ''
as $function$
  select not exists (select 1 from public.gov_application_units u where u.app_no = app)
      or exists (select 1 from public.profiles p where p.id = uid and p.role = 'admin')
      or exists (
        with recursive pos as (
          select p.department_id, p.team_id, p.section_key from public.positions p
           where p.id in (select public.my_position_ids(uid))),
        tms as (
          select m.team_id as id from public.team_members m join public.teams t on t.id = m.team_id and t.is_active where m.profile_id = uid
          union select t.id from public.teams t where t.leader = uid and t.is_active
          union select pos.team_id from pos where pos.team_id is not null),
        dep(id) as (
          select d.id from public.departments d where d.is_active and (
               d.id in (select m.department_id from public.department_members m where m.profile_id = uid)
            or d.head = uid
            or d.id in (select t.department_id from public.teams t where t.id in (select id from tms))
            or d.id in (select pos.department_id from pos))
          union
          select d.parent_id from public.departments d join dep on d.id = dep.id where d.parent_id is not null),
        secs as (
          select d.section_key as k from public.departments d where d.id in (select id from dep) and d.section_key is not null
          union select pos.section_key from pos where pos.section_key is not null)
        select 1 from public.gov_application_units u
         where u.app_no = app
           and (u.team_id in (select id from tms) or u.department_id in (select id from dep) or u.section_key in (select k from secs)));
$function$;
comment on function public.gov_app_open_for(uuid, smallint) is 'HQ plan step 3: may this person use this app? True when the app has no unit list, for the owner, or when the person is in one of its units.';

-- ---------- the existing decision points, one condition added ----------
create or replace function public.gov_check(app smallint, k text)
 returns boolean language sql stable security definer set search_path to ''
as $function$
  select exists (select 1 from public.gov_applications a where a.app_no = app and (a.is_enabled or public.is_admin()))
     and public.gov_app_open_for((select auth.uid()), app)
     and exists (select 1 from public.org_permissions p where p.key = k and (p.app_no is null or p.app_no = app))
     and public.has_permission(k);
$function$;

create or replace function public.gov_effective(uid uuid, k text)
 returns boolean language sql stable security definer set search_path to ''
as $function$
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
          and not exists (select 1 from public.org_permissions op
                           where op.key = k and op.app_no is not null
                             and exists (select 1 from public.gov_application_units u where u.app_no = op.app_no)
                             and not public.gov_app_open_for(uid, op.app_no))
          and exists (select 1 from g a where not a.deny
                        and not exists (select 1 from g d where d.deny and (d.lvl >= a.lvl or not d.overridable))));
$function$;

-- ---------- the one door for changing an app's units ----------
-- units_: [] (everyone) or a list like [{"section": "management"}, {"department": 4}, {"team": 2}]
create or replace function public.gov_set_app_units(app smallint, units_ jsonb, why text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare a public.gov_applications; u jsonb; before_ jsonb; n int := 0;
begin
  select * into a from public.gov_applications where app_no = app for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'Unknown application.'); end if;
  if not public.gov_has_capability('application', null, app) then
    perform public.gov_log('app.units', 'denied', 'warning', null, jsonb_build_object('app_no', app), null, units_, why);
    return jsonb_build_object('ok', false, 'error', 'You cannot choose who uses this application.'); end if;
  if char_length(btrim(coalesce(why, ''))) < 3 then return jsonb_build_object('ok', false, 'error', 'Give a short reason (it is kept in the security log).'); end if;
  if units_ is null or jsonb_typeof(units_) <> 'array' then return jsonb_build_object('ok', false, 'error', 'Choose units as a list.'); end if;
  if jsonb_array_length(units_) > 100 then return jsonb_build_object('ok', false, 'error', 'Choose at most 100 units.'); end if;
  for u in select value from jsonb_array_elements(units_) loop
    if jsonb_typeof(u) <> 'object' or (select count(*) from jsonb_object_keys(u)) <> 1 then
      return jsonb_build_object('ok', false, 'error', 'Each unit is one section, department or team.'); end if;
    if u ? 'section' then
      if not exists (select 1 from public.governance_sections s where s.key = u ->> 'section' and s.is_active) then
        return jsonb_build_object('ok', false, 'error', 'That section does not exist or is switched off.'); end if;
    elsif u ? 'department' then
      if jsonb_typeof(u -> 'department') <> 'number' or not exists (select 1 from public.departments d where d.id = (u ->> 'department')::bigint and d.is_active) then
        return jsonb_build_object('ok', false, 'error', 'That department does not exist or is inactive.'); end if;
    elsif u ? 'team' then
      if jsonb_typeof(u -> 'team') <> 'number' or not exists (select 1 from public.teams t where t.id = (u ->> 'team')::bigint and t.is_active) then
        return jsonb_build_object('ok', false, 'error', 'That team does not exist or is inactive.'); end if;
    else return jsonb_build_object('ok', false, 'error', 'Each unit is one section, department or team.');
    end if;
  end loop;
  select coalesce(jsonb_agg(case when x.section_key is not null then jsonb_build_object('section', x.section_key)
                                 when x.department_id is not null then jsonb_build_object('department', x.department_id)
                                 else jsonb_build_object('team', x.team_id) end order by x.id), '[]'::jsonb)
    into before_ from public.gov_application_units x where x.app_no = app;
  delete from public.gov_application_units where app_no = app;
  insert into public.gov_application_units (app_no, section_key, department_id, team_id, added_by)
  select distinct app, v ->> 'section', (v ->> 'department')::bigint, (v ->> 'team')::bigint, auth.uid()
    from jsonb_array_elements(units_) v;
  get diagnostics n = row_count;
  perform public.gov_log('app.units', 'allowed', 'warning', null, jsonb_build_object('app_no', app, 'app', a.name),
    jsonb_build_object('units', before_), jsonb_build_object('units', units_), why);
  return jsonb_build_object('ok', true, 'units', n);
end $function$;
comment on function public.gov_set_app_units(smallint, jsonb, text) is 'HQ plan step 3: replace the units an app is on for. Empty list = everyone. Needs the Application capability for the app (the owner always has it) and a reason; logged.';

revoke execute on function public.gov_app_open_for(uuid, smallint) from public, anon, authenticated;
revoke execute on function public.gov_set_app_units(smallint, jsonb, text) from public, anon;
grant execute on function public.gov_set_app_units(smallint, jsonb, text) to authenticated;
