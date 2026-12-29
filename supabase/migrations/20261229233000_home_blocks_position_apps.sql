-- HQ home blocks and position apps, 29 Dec 2026: step 2 of the KPI and "My desk" plan (Gemini's 8 blocks).
-- 1. Everyday apps (hq_everyday_apps): the apps every staff member uses (Notifications, Calendar, To-do, Discuss,
--    Contacts, Time Off, Documents, Knowledge, Meetings, Learning).
-- 2. Position apps (position_apps): each position's own apps, at one of two levels. "use" gives the app's everyday
--    rights (view, use, record, sell, write, respond, work, inbox, and sending one's own mail or a document to sign);
--    "manage" also gives its other ordinary rights. Sensitive rights (money, pay, equity, invitations, publishing...)
--    and sending email campaigns are never given by an app tick: they stay with the owner, ticked by hand as before.
-- 3. Owner-only apps can never be ticked for a position: Owner / Founder, Equity, Databases, Organization Settings,
--    General Settings, Security & Access Control, Backup & Recovery.
-- 4. Rights from app ticks are kept in permission_grants with reason 'Position apps', so they are added and taken
--    away with the tick. Rights the owner gave by hand (any other reason) are never touched.
-- 5. home_blocks(): the 8 blocks for the signed-in person. The owner and leaders (levels 1 to 4) see all 8; staff see
--    only the blocks that hold their own work. Each block has a live line and the rows its catalog opens.
-- 6. Starter app lists for all 30 positions (found by code; the five positions without a code by their title).
-- Only the owner, or a position with "structure.manage", changes position apps, the same rule as routines.

begin;

create or replace function public.app_owner_only(n smallint)
 returns boolean language sql immutable set search_path to '' as $$ select n in (1, 38, 50, 51, 53, 74, 76) $$;

create table public.hq_everyday_apps (
  app_no smallint primary key references public.gov_applications(app_no) on delete cascade check (not public.app_owner_only(app_no))
);
alter table public.hq_everyday_apps enable row level security;
revoke all on public.hq_everyday_apps from anon;
grant select, insert, delete on public.hq_everyday_apps to authenticated;
create policy "staff read everyday apps" on public.hq_everyday_apps for select to authenticated using ((select public.is_staff()));
create policy "owner adds everyday apps" on public.hq_everyday_apps for insert to authenticated with check ((select public.is_admin()));
create policy "owner removes everyday apps" on public.hq_everyday_apps for delete to authenticated using ((select public.is_admin()));
insert into public.hq_everyday_apps (app_no) select a.app_no from public.gov_applications a where a.app_no in (71, 46, 16, 40, 45, 6, 43, 44, 70, 56);

create table public.position_apps (
  position_id bigint not null references public.positions(id) on delete cascade,
  app_no smallint not null references public.gov_applications(app_no) on delete cascade check (not public.app_owner_only(app_no)),
  level text not null default 'use' check (level in ('use', 'manage')),
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key (position_id, app_no)
);
alter table public.position_apps enable row level security;
revoke all on public.position_apps from anon;
grant select, insert, update, delete on public.position_apps to authenticated;
create policy "staff read position apps" on public.position_apps for select to authenticated using ((select public.is_staff()));
create policy "owner adds position apps" on public.position_apps for insert to authenticated
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create policy "owner changes position apps" on public.position_apps for update to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')))
  with check ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create policy "owner removes position apps" on public.position_apps for delete to authenticated
  using ((select public.is_admin()) or (select public.has_permission('structure.manage')));
create trigger log_position_apps after insert or delete or update on public.position_apps
  for each row execute function public.log_activity();

-- The rights an app tick gives. Never a sensitive right, never sending email campaigns.
create or replace function public.app_tick_rights(app smallint, lvl text)
 returns setof text language sql stable security definer set search_path to '' as $$
 select o.key from public.org_permissions o
  where o.app_no = app and coalesce(o.sensitivity, 'normal') <> 'sensitive' and o.key <> 'emailmarketing.send'
    and (lvl = 'manage'
         or split_part(o.key, '.', 2) in ('view', 'use', 'record', 'sell', 'write', 'respond', 'work', 'inbox')
         or o.key in ('sign.send', 'email.send')) $$;
revoke all on function public.app_tick_rights(smallint, text) from public, anon, authenticated;

-- Brings a position's 'Position apps' rights in line with its ticks. Hand-given rights are left alone.
create or replace function public.position_apps_sync(pos bigint)
 returns void language plpgsql security definer set search_path to '' as $$
declare want text[];
begin
  want := array(select distinct r from public.position_apps pa, lateral public.app_tick_rights(pa.app_no, pa.level) r where pa.position_id = pos);
  delete from public.permission_grants g where g.position_id = pos and g.reason = 'Position apps' and g.profile_id is null and not (g.permission = any (want));
  insert into public.permission_grants (permission, position_id, reason, granted_by)
  select w, pos, 'Position apps', auth.uid() from unnest(want) w
   where not exists (select 1 from public.permission_grants g where g.position_id = pos and g.permission = w and g.profile_id is null and not coalesce(g.deny, false));
end $$;
revoke all on function public.position_apps_sync(bigint) from public, anon, authenticated;

create or replace function public.position_apps_after()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then perform public.position_apps_sync(old.position_id); end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.position_id <> old.position_id) then perform public.position_apps_sync(new.position_id); end if;
  return null;
end $$;
revoke all on function public.position_apps_after() from public, anon, authenticated;
create trigger position_apps_rights after insert or update or delete on public.position_apps
  for each row execute function public.position_apps_after();

-- A person's apps: everyday apps plus the apps of every position they hold today (the higher level wins).
create or replace function public.apps_for(who uuid)
 returns table (app_no smallint, name text, level text, everyday boolean)
 language sql stable security definer set search_path to '' as $$
 with mine as (
   select pa.app_no, case when bool_or(pa.level = 'manage') then 'manage' else 'use' end lvl from public.position_apps pa where pa.position_id in (select public.routine_positions(who)) group by pa.app_no)
 select a.app_no, a.name, coalesce(m.lvl, 'use'), e.app_no is not null
   from public.gov_applications a left join mine m on m.app_no = a.app_no left join public.hq_everyday_apps e on e.app_no = a.app_no
  where a.is_enabled and (m.app_no is not null or e.app_no is not null)
  order by a.app_no $$;
revoke all on function public.apps_for(uuid) from public, anon, authenticated;

create or replace function public.my_apps()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if public.is_admin() then
    return (select coalesce(jsonb_agg(jsonb_build_object('app_no', a.app_no, 'name', a.name, 'level', 'manage', 'everyday', false) order by a.app_no), '[]'::jsonb)
              from public.gov_applications a where a.is_enabled);
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('app_no', x.app_no, 'name', x.name, 'level', x.level, 'everyday', x.everyday) order by x.app_no), '[]'::jsonb) from public.apps_for(me) x);
end $$;
revoke all on function public.my_apps() from public, anon;
grant execute on function public.my_apps() to authenticated;

-- The 8 blocks of the HQ home for the signed-in person.
create or replace function public.home_blocks()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); own boolean; poss bigint[]; lvl int; lead boolean; w jsonb; r jsonb; ap int; k jsonb;
  n_apps int; n_rights int; n_sensitive int; n_rules int; n_leave int; n_obj int; n_reports int; d date := public.owner_desk_today();
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  own := public.is_admin();
  poss := array(select public.routine_positions(me));
  lvl := (select min(p.level) from public.positions p where p.id = any (poss));
  lead := own or coalesce(lvl <= 4, false);
  w := public.work_list_for(me);
  r := (select x from jsonb_array_elements(coalesce(public.routine_people(array[me]), '[]'::jsonb)) x limit 1);
  ap := coalesce(json_array_length(public.apv_inbox() -> 'items'), 0);
  begin k := public.my_kpis() -> 'kpis'; exception when others then k := '[]'::jsonb; end;
  if own then begin k := public.team_kpis() -> 'company'; exception when others then k := '[]'::jsonb; end; end if;
  n_apps := case when own then (select count(*) from public.gov_applications where is_enabled) else (select count(*) from public.apps_for(me)) end;
  n_rights := case when own then (select count(*) from public.permission_grants where position_id is not null and not coalesce(deny, false))
                   else (select count(distinct g.permission) from public.permission_grants g where g.position_id = any (poss) and not coalesce(g.deny, false)) end;
  n_sensitive := (select count(*) from public.permission_grants g join public.org_permissions o on o.key = g.permission
                   where g.position_id = any (poss) and o.sensitivity = 'sensitive' and not coalesce(g.deny, false));
  n_rules := (select coalesce(sum(coalesce(array_length(p.pack_rules, 1), 0)), 0) from public.positions p where p.id = any (poss));
  n_leave := (select count(*) from public.leave_requests l where l.profile_id = me and l.status = 'requested');
  n_obj := (select count(*) from public.owner_objectives o where own or o.accountable_profile_id = me);
  n_reports := (select count(*) from public.hq_ceo_reports);
  return jsonb_build_object('as_of', now(), 'owner', own, 'leader', lead, 'level', lvl,
    'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id = any (poss)),
    'blocks', jsonb_build_array(
      jsonb_build_object('k', 'apps', 'show', true, 'n', n_apps),
      jsonb_build_object('k', 'tasks', 'show', true, 'mine', coalesce((w ->> 'mine')::int, 0), 'late', coalesce((w ->> 'mine_late')::int, 0),
        'take', coalesce((w ->> 'take')::int, 0), 'due', coalesce((r ->> 'due')::int, 0), 'done', coalesce((r ->> 'done')::int, 0)),
      jsonb_build_object('k', 'approvals', 'show', lead or ap > 0 or exists (select 1 from public.permission_grants g where g.position_id = any (poss) and g.permission like '%.approve' and not coalesce(g.deny, false)), 'n', ap),
      jsonb_build_object('k', 'authority', 'show', lead or n_sensitive > 0, 'n', n_rights, 'sensitive', n_sensitive,
        'positions', case when own then (select count(*) from public.positions where is_active) end),
      jsonb_build_object('k', 'admin', 'show', true, 'rules', n_rules, 'leave', n_leave),
      jsonb_build_object('k', 'insight', 'show', own or coalesce(lvl <= 3, false) or public.has_permission('reports.view'), 'reports', n_reports),
      jsonb_build_object('k', 'growth', 'show', own or coalesce(lvl <= 2, false) or n_obj > 0, 'n', n_obj),
      jsonb_build_object('k', 'kpis', 'show', jsonb_array_length(coalesce(k, '[]'::jsonb)) > 0,
        'good', (select count(*) from jsonb_array_elements(coalesce(k, '[]'::jsonb)) x where x ->> 'state' = 'good'),
        'close', (select count(*) from jsonb_array_elements(coalesce(k, '[]'::jsonb)) x where x ->> 'state' = 'close'),
        'behind', (select count(*) from jsonb_array_elements(coalesce(k, '[]'::jsonb)) x where x ->> 'state' = 'behind'),
        'n', jsonb_array_length(coalesce(k, '[]'::jsonb)))));
end $$;
revoke all on function public.home_blocks() from public, anon;
grant execute on function public.home_blocks() to authenticated;

-- Starter app lists, from the plan agreed on 29 Dec 2026. Found by position code; the five without a code by title.
insert into public.position_apps (position_id, app_no, level)
select p.id, s.app::smallint, s.lvl
  from (values
    ('board_chair', 2, 'use'), ('board_chair', 48, 'use'), ('board_chair', 37, 'use'),
    ('board_member', 2, 'use'), ('board_member', 48, 'use'), ('board_member', 37, 'use'),
    ('board_secretary', 2, 'use'), ('board_secretary', 48, 'use'), ('board_secretary', 37, 'use'), ('board_secretary', 43, 'manage'),
    ('ceo', 3, 'use'), ('ceo', 48, 'use'), ('ceo', 17, 'use'), ('ceo', 67, 'use'), ('ceo', 18, 'use'), ('ceo', 10, 'use'),
    ('coo', 10, 'use'), ('coo', 12, 'use'), ('coo', 15, 'use'), ('coo', 13, 'use'), ('coo', 19, 'use'), ('coo', 57, 'use'), ('coo', 66, 'use'), ('coo', 48, 'use'), ('coo', 17, 'use'),
    ('bizdev_head', 18, 'use'), ('bizdev_head', 19, 'use'), ('bizdev_head', 21, 'use'), ('bizdev_head', 58, 'use'), ('bizdev_head', 59, 'use'), ('bizdev_head', 62, 'use'), ('bizdev_head', 79, 'use'), ('bizdev_head', 48, 'use'),
    ('tech_manager', 22, 'use'), ('tech_manager', 10, 'use'), ('tech_manager', 52, 'use'), ('tech_manager', 47, 'use'), ('tech_manager', 77, 'use'), ('tech_manager', 73, 'use'), ('tech_manager', 78, 'use'),
    ('legal_head', 43, 'manage'), ('legal_head', 37, 'use'), ('legal_head', 57, 'use'), ('legal_head', 75, 'use'), ('legal_head', 39, 'use'),
    ('finance_manager', 34, 'use'), ('finance_manager', 35, 'use'), ('finance_manager', 36, 'use'), ('finance_manager', 67, 'use'), ('finance_manager', 68, 'use'), ('finance_manager', 8, 'use'), ('finance_manager', 29, 'use'),
    ('hr_manager', 5, 'use'), ('hr_manager', 54, 'use'), ('hr_manager', 55, 'use'), ('hr_manager', 56, 'use'), ('hr_manager', 7, 'use'), ('hr_manager', 6, 'manage'), ('hr_manager', 8, 'use'),
    ('dept_head', 10, 'use'), ('dept_head', 12, 'use'), ('dept_head', 11, 'use'), ('dept_head', 17, 'use'), ('dept_head', 7, 'use'),
    ('#Helpdesk Manager', 15, 'manage'), ('#Helpdesk Manager', 42, 'use'), ('#Helpdesk Manager', 69, 'use'), ('#Helpdesk Manager', 41, 'use'), ('#Helpdesk Manager', 44, 'manage'), ('#Helpdesk Manager', 57, 'use'), ('#Helpdesk Manager', 62, 'use'),
    ('#CRM Officer', 18, 'manage'), ('#CRM Officer', 45, 'use'), ('#CRM Officer', 49, 'use'), ('#CRM Officer', 58, 'use'),
    ('team_lead', 10, 'use'), ('team_lead', 12, 'use'), ('team_lead', 11, 'use'), ('team_lead', 17, 'use'),
    ('project_manager', 10, 'use'), ('project_manager', 12, 'use'), ('project_manager', 11, 'use'), ('project_manager', 22, 'use'), ('project_manager', 15, 'use'), ('project_manager', 57, 'use'),
    ('accountant', 34, 'use'), ('accountant', 35, 'use'), ('accountant', 36, 'use'), ('accountant', 68, 'use'), ('accountant', 20, 'use'),
    ('hr_officer', 5, 'use'), ('hr_officer', 55, 'use'), ('hr_officer', 56, 'use'), ('hr_officer', 54, 'use'),
    ('receptionist', 13, 'use'), ('receptionist', 18, 'use'), ('receptionist', 42, 'use'),
    ('csr', 69, 'use'), ('csr', 42, 'use'), ('csr', 41, 'use'), ('csr', 15, 'use'), ('csr', 13, 'use'), ('csr', 18, 'use'),
    ('developer', 22, 'use'), ('developer', 10, 'use'), ('developer', 52, 'use'), ('developer', 47, 'use'), ('developer', 11, 'use'),
    ('sales_rep', 18, 'use'), ('sales_rep', 19, 'use'), ('sales_rep', 20, 'use'), ('sales_rep', 26, 'use'), ('sales_rep', 79, 'use'), ('sales_rep', 21, 'use'),
    ('marketing_officer', 59, 'use'), ('marketing_officer', 58, 'use'), ('marketing_officer', 24, 'use'), ('marketing_officer', 47, 'use'), ('marketing_officer', 62, 'use'), ('marketing_officer', 61, 'use'), ('marketing_officer', 60, 'use'),
    ('operations_officer', 10, 'use'), ('operations_officer', 66, 'use'), ('operations_officer', 26, 'use'), ('operations_officer', 31, 'use'), ('operations_officer', 32, 'use'),
    ('admin_assistant', 43, 'manage'), ('admin_assistant', 37, 'use'), ('admin_assistant', 29, 'use'), ('admin_assistant', 68, 'use'),
    ('office_assistant', 26, 'use'), ('office_assistant', 29, 'use'), ('office_assistant', 31, 'use'),
    ('security_officer', 31, 'use'), ('security_officer', 9, 'use'),
    ('#Helpdesk Agents', 15, 'use'), ('#Helpdesk Agents', 69, 'use'), ('#Helpdesk Agents', 42, 'use'), ('#Helpdesk Agents', 44, 'use'),
    ('#Customer Support Officer', 15, 'use'), ('#Customer Support Officer', 69, 'use'), ('#Customer Support Officer', 42, 'use'), ('#Customer Support Officer', 44, 'use'),
    ('#Messaging Agent', 42, 'use'), ('#Messaging Agent', 41, 'use'), ('#Messaging Agent', 69, 'use')
  ) s(code, app, lvl)
  join public.positions p on (left(s.code, 1) <> '#' and p.code = s.code) or (left(s.code, 1) = '#' and p.code is null and p.title = substr(s.code, 2))
  join public.gov_applications a on a.app_no = s.app
on conflict (position_id, app_no) do nothing;

commit;
