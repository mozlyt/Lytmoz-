-- Governance, structure and recruitment: Stage 2, nine-section foundation (PR #122, Stage 1 report repairs R1, R2, R5, R7).
-- Additive and migration-safe. Nothing existing is changed or reclassified: every department and position starts
-- unclassified (section_key null) until the owner approves the reviewed mapping (gs_apply_mapping).
--   governance_sections   the nine institutional sections, each with the org level range its offices may sit in, so a
--                         section can never contradict org_levels, which HR and authority rules depend on (R2)
--   departments.section_key, positions.section_key   nullable classification (positions.team_id already exists: R1)
--   guards                section/level consistency, team/department consistency, no deleting sections,
--                         no deactivating or narrowing a section that classified records depend on
--   gs_sections, gs_section   read functions for the section dashboards; they run as the caller, so existing read
--                         rules (can_see_dept, can_see_position, assignments) decide what each person sees
--   gs_classify, gs_apply_mapping, gs_section_update   owner-only writes (owner sign-in code where required), with a
--                         written reason, recorded in the append-only governance log. Existing table policies let
--                         structure.manage holders edit positions and department heads their department, so a column
--                         guard makes section changes possible only inside these functions (Stage 1 audit A5, corrected)

create table if not exists public.governance_sections (
  key text primary key check (key ~ '^[a-z_]{3,30}$'),
  name text not null check (char_length(btrim(name)) between 2 and 60),
  description text check (description is null or char_length(description) <= 1000),
  sort smallint not null unique check (sort between 1 and 99),
  min_level integer not null references public.org_levels(level),
  max_level integer not null references public.org_levels(level),
  is_active boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  check (min_level <= max_level)
);
comment on table public.governance_sections is 'The nine institutional governance sections (PR #122). Categories, not a legal chain of command. min_level/max_level bound the org level of positions classified in the section.';

insert into public.governance_sections (key, name, description, sort, min_level, max_level) values
  ('founder',        'Founder',          'Founding office, founding mandate, reserved powers and succession.', 1, 1, 1),
  ('ownership',      'Ownership',        'Owners, members or shareholders where applicable, their interests and rights.', 2, 1, 1),
  ('board',          'Board',            'Board membership, chair, committees, resolutions and oversight.', 3, 1, 1),
  ('directors',      'Directors',        'Director appointments, portfolios, duties and accountability.', 4, 1, 2),
  ('executives',     'Executives',       'CEO and executive officers, strategic leadership and departmental direction.', 5, 2, 2),
  ('management',     'Management',       'Department and operational managers, plans, targets and delivery.', 6, 3, 3),
  ('administration', 'Administration',   'Administrative offices, records, procedures and coordination.', 7, 3, 5),
  ('supervision',    'Supervision',      'Supervisors, team leaders, work allocation and monitoring.', 8, 4, 4),
  ('workforce',      'Workforce / Labor','Employees, workers, training, assignments and performance.', 9, 5, 5)
on conflict (key) do nothing;

alter table public.governance_sections enable row level security;
revoke all on public.governance_sections from anon, authenticated;
grant select on public.governance_sections to authenticated;
drop policy if exists "staff read governance sections" on public.governance_sections;
create policy "staff read governance sections" on public.governance_sections for select to authenticated using ((select public.is_staff()));

alter table public.departments add column if not exists section_key text references public.governance_sections(key);
alter table public.positions   add column if not exists section_key text references public.governance_sections(key);
create index if not exists departments_section_key_idx on public.departments(section_key) where section_key is not null;
create index if not exists positions_section_key_idx on public.positions(section_key) where section_key is not null;
comment on column public.positions.section_key is 'Governance section (PR #122). Independent of org level, which stays the rank used by HR and authority rules; must lie within the section''s level range.';

-- Positions: section must be active and fit the level range; a team must belong to the position's department.
create or replace function public.gs_position_guard()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
declare s public.governance_sections; tdept bigint;
begin
  -- Through the app, a section changes only inside the owner's Classify functions (they record who and why).
  -- Needed because structure.manage holders may edit positions and department heads their department directly.
  if ((tg_op = 'INSERT' and new.section_key is not null) or (tg_op = 'UPDATE' and new.section_key is distinct from old.section_key))
     and coalesce((select auth.jwt()) ->> 'role', '') in ('authenticated', 'anon')
     and coalesce(current_setting('lytmoz.gs_write', true), '') <> 'on' then
    raise exception 'Sections are set with Classify, which records who made the change and why.' using errcode = '42501';
  end if;
  if new.section_key is not null and (tg_op = 'INSERT' or new.section_key is distinct from old.section_key or new.level is distinct from old.level) then
    select * into s from public.governance_sections where key = new.section_key;
    if (tg_op = 'INSERT' or new.section_key is distinct from old.section_key) and not s.is_active then
      raise exception 'The % section is switched off. Switch it on before placing positions in it.', s.name;
    end if;
    if new.level < s.min_level or new.level > s.max_level then
      raise exception '% is a level % position, but the % section only holds levels % to %.', new.title, new.level, s.name, s.min_level, s.max_level;
    end if;
  end if;
  if new.team_id is not null and (tg_op = 'INSERT' or new.team_id is distinct from old.team_id or new.department_id is distinct from old.department_id) then
    select department_id into tdept from public.teams where id = new.team_id;
    if new.department_id is null then new.department_id := tdept;
    elsif new.department_id <> tdept then raise exception 'That team belongs to another department. Choose the team''s own department.';
    end if;
  end if;
  return new;
end $function$;
drop trigger if exists gs_position_guard on public.positions;
create trigger gs_position_guard before insert or update of section_key, level, team_id, department_id on public.positions
  for each row execute function public.gs_position_guard();

create or replace function public.gs_department_guard()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  -- Through the app, a section changes only inside the owner's Classify functions (they record who and why).
  -- Needed because structure.manage holders may edit positions and department heads their department directly.
  if ((tg_op = 'INSERT' and new.section_key is not null) or (tg_op = 'UPDATE' and new.section_key is distinct from old.section_key))
     and coalesce((select auth.jwt()) ->> 'role', '') in ('authenticated', 'anon')
     and coalesce(current_setting('lytmoz.gs_write', true), '') <> 'on' then
    raise exception 'Sections are set with Classify, which records who made the change and why.' using errcode = '42501';
  end if;
  if new.section_key is not null and (tg_op = 'INSERT' or new.section_key is distinct from old.section_key)
     and not (select is_active from public.governance_sections where key = new.section_key) then
    raise exception 'That section is switched off. Switch it on before placing departments in it.';
  end if;
  return new;
end $function$;
drop trigger if exists gs_department_guard on public.departments;
create trigger gs_department_guard before insert or update of section_key on public.departments
  for each row execute function public.gs_department_guard();

-- Sections are never deleted (their history must stay readable) and cannot be switched off or narrowed under live records.
create or replace function public.gs_section_guard()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  if tg_op = 'DELETE' then raise exception 'Governance sections are never deleted. Switch it off instead.'; end if;
  if new.key <> old.key then raise exception 'A section''s key never changes.'; end if;
  if old.is_active and not new.is_active and (
       exists (select 1 from public.positions where section_key = old.key and is_active)
    or exists (select 1 from public.departments where section_key = old.key and is_active)) then
    raise exception 'The % section still has active departments or positions. Move them first.', old.name;
  end if;
  if (new.min_level, new.max_level) is distinct from (old.min_level, old.max_level)
     and exists (select 1 from public.positions where section_key = old.key and (level < new.min_level or level > new.max_level)) then
    raise exception 'Some positions in % fall outside levels % to %. Move them first.', old.name, new.min_level, new.max_level;
  end if;
  new.updated_at := now(); new.updated_by := (select auth.uid());
  return new;
end $function$;
drop trigger if exists gs_section_guard on public.governance_sections;
create trigger gs_section_guard before update or delete on public.governance_sections
  for each row execute function public.gs_section_guard();
drop trigger if exists log_governance_sections on public.governance_sections;
create trigger log_governance_sections after insert or update or delete on public.governance_sections
  for each row execute function public.log_activity();

-- ---------- reads (run as the caller: existing read rules decide what each person sees) ----------
create or replace function public.gs_sections()
 returns jsonb language sql stable set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', s.key, 'name', s.name, 'description', s.description, 'sort', s.sort, 'active', s.is_active,
      'levels', jsonb_build_array(s.min_level, s.max_level),
      'departments', (select count(*) from public.departments d where d.section_key = s.key and d.is_active),
      'positions', (select count(*) from public.positions p where p.section_key = s.key and p.is_active),
      'filled', (select count(distinct p.id) from public.positions p join public.position_assignments a on a.position_id = p.id
                  where p.section_key = s.key and p.is_active and a.starts_on <= current_date and (a.ends_on is null or a.ends_on >= current_date)))
    order by s.sort), '[]'::jsonb)
  from public.governance_sections s;
$function$;

create or replace function public.gs_section(key_ text)
 returns jsonb language sql stable set search_path to ''
as $function$
  select case when s.key is null then null else jsonb_build_object(
    'section', jsonb_build_object('key', s.key, 'name', s.name, 'description', s.description, 'active', s.is_active,
                                  'levels', jsonb_build_array(s.min_level, s.max_level)),
    'departments', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'purpose', d.purpose, 'head', d.head, 'active', d.is_active,
        'teams', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'leader', t.leader, 'active', t.is_active) order by t.name)
                           from public.teams t where t.department_id = d.id), '[]'::jsonb)) order by d.name)
      from public.departments d where d.section_key = s.key), '[]'::jsonb),
    'positions', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'title', p.title, 'code', p.code, 'level', p.level,
        'department_id', p.department_id, 'team_id', p.team_id, 'reports_to', p.reports_to_position_id, 'active', p.is_active,
        'max_holders', p.max_holders, 'summary', p.summary,
        'holders', coalesce((select jsonb_agg(jsonb_build_object('profile_id', a.profile_id, 'acting', a.is_acting, 'since', a.starts_on, 'until', a.ends_on) order by a.starts_on)
                             from public.position_assignments a where a.position_id = p.id and a.starts_on <= current_date
                               and (a.ends_on is null or a.ends_on >= current_date)), '[]'::jsonb)) order by p.level, p.title)
      from public.positions p where p.section_key = s.key), '[]'::jsonb),
    'unclassified', case when public.is_admin() then jsonb_build_object(
        'departments', (select count(*) from public.departments where section_key is null),
        'positions', (select count(*) from public.positions where section_key is null)) end)
  end
  from (select 1) one left join public.governance_sections s on s.key = key_;
$function$;

-- ---------- owner-only writes ----------
create or replace function public.gs_owner_check(reason_ text)
 returns void language plpgsql stable security definer set search_path to ''
as $function$
begin
  if not public.is_admin() then raise exception 'Only the owner can classify the organization''s structure.' using errcode = '42501'; end if;
  if not public.owner_mfa_satisfied() then raise exception 'Enter your sign-in code first.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(reason_, ''))) < 3 then raise exception 'Give a short reason (it is kept in the governance record).'; end if;
end $function$;

create or replace function public.gs_classify(kind_ text, id_ bigint, section_ text, reason_ text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare before_ text;
begin
  perform public.gs_owner_check(reason_);
  if section_ is not null and not exists (select 1 from public.governance_sections where key = section_) then raise exception 'Unknown section.'; end if;
  perform set_config('lytmoz.gs_write', 'on', true);
  if kind_ = 'position' then
    select section_key into before_ from public.positions where id = id_ for update;
    if not found then raise exception 'Position not found.'; end if;
    update public.positions set section_key = section_ where id = id_;
  elsif kind_ = 'department' then
    select section_key into before_ from public.departments where id = id_ for update;
    if not found then raise exception 'Department not found.'; end if;
    update public.departments set section_key = section_ where id = id_;
  else raise exception 'Choose a position or a department.';
  end if;
  perform set_config('lytmoz.gs_write', 'off', true);
  perform public.gov_log('structure.classify', 'allowed', 'info', null, jsonb_build_object('kind', kind_, 'id', id_),
    jsonb_build_object('section', before_), jsonb_build_object('section', section_), reason_);
  return jsonb_build_object('kind', kind_, 'id', id_, 'from', before_, 'to', section_);
end $function$;

-- The reviewed mapping in one step, all or nothing: {"departments": {"4": "management"}, "positions": {"19": "board"}}
create or replace function public.gs_apply_mapping(map_ jsonb, reason_ text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare k text; v text; n int := 0; before_ jsonb := '{}'::jsonb;
begin
  perform public.gs_owner_check(reason_);
  if jsonb_typeof(map_) <> 'object' or exists (select 1 from jsonb_object_keys(map_) x where x not in ('departments', 'positions')) then
    raise exception 'The mapping lists departments and positions only.'; end if;
  perform set_config('lytmoz.gs_write', 'on', true);
  for k, v in select key, value #>> '{}' from jsonb_each(coalesce(map_ -> 'departments', '{}'::jsonb)) loop
    if k !~ '^[0-9]+$' then raise exception 'Department ids must be numbers.'; end if;
    before_ := before_ || jsonb_build_object('department:' || k, (select section_key from public.departments where id = k::bigint));
    update public.departments set section_key = v where id = k::bigint;
    if not found then raise exception 'Department % not found. Nothing was changed.', k; end if;
    n := n + 1;
  end loop;
  for k, v in select key, value #>> '{}' from jsonb_each(coalesce(map_ -> 'positions', '{}'::jsonb)) loop
    if k !~ '^[0-9]+$' then raise exception 'Position ids must be numbers.'; end if;
    before_ := before_ || jsonb_build_object('position:' || k, (select section_key from public.positions where id = k::bigint));
    update public.positions set section_key = v where id = k::bigint;
    if not found then raise exception 'Position % not found. Nothing was changed.', k; end if;
    n := n + 1;
  end loop;
  perform set_config('lytmoz.gs_write', 'off', true);
  perform public.gov_log('structure.mapping', 'allowed', 'info', null, jsonb_build_object('changes', n), before_, map_, reason_);
  return jsonb_build_object('changed', n);
end $function$;

create or replace function public.gs_section_update(key_ text, name_ text, description_ text, active_ boolean, reason_ text)
 returns jsonb language plpgsql security definer set search_path to ''
as $function$
declare b public.governance_sections;
begin
  perform public.gs_owner_check(reason_);
  select * into b from public.governance_sections where key = key_ for update;
  if not found then raise exception 'Unknown section.'; end if;
  update public.governance_sections set name = coalesce(nullif(btrim(name_), ''), name), description = nullif(btrim(coalesce(description_, '')), ''),
    is_active = coalesce(active_, is_active) where key = key_;
  perform public.gov_log('structure.section', 'allowed', 'info', null, jsonb_build_object('section', key_),
    jsonb_build_object('name', b.name, 'description', b.description, 'active', b.is_active),
    jsonb_build_object('name', name_, 'description', description_, 'active', active_), reason_);
  return public.gs_section(key_) -> 'section';
end $function$;

revoke execute on function public.gs_position_guard(), public.gs_department_guard(), public.gs_section_guard(), public.gs_owner_check(text) from public, anon, authenticated;
revoke execute on function public.gs_sections(), public.gs_section(text), public.gs_classify(text, bigint, text, text),
  public.gs_apply_mapping(jsonb, text), public.gs_section_update(text, text, text, boolean, text) from public, anon;
grant execute on function public.gs_sections(), public.gs_section(text), public.gs_classify(text, bigint, text, text),
  public.gs_apply_mapping(jsonb, text), public.gs_section_update(text, text, text, boolean, text) to authenticated;
