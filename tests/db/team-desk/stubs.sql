-- Team desk stand-ins (31 Dec 2026): teams, team members, the Team Leader position and a short routine_people.
create table public.teams(id bigint primary key, department_id bigint, name text, description text, leader uuid, is_active boolean default true, created_at timestamptz default now());
create table public.team_members(team_id bigint, profile_id uuid, role_title text, added_at timestamptz default now(), unique (team_id, profile_id));
create table public.routine_ticks(profile_id uuid, day date, step_id bigint);
create or replace function public.routine_people(people uuid[]) returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name,
    'due', (select count(*) from public.position_routine_steps s where s.position_id in (select public.routine_positions(p.id))),
    'done', (select count(*) from public.routine_ticks t where t.profile_id = p.id and t.day = public.owner_desk_today())) order by p.name), '[]'::jsonb)
  from public.profiles p where p.id = any (people) and exists (select 1 from public.routine_positions(p.id)) $$;
revoke all on function public.routine_people(uuid[]) from public, anon, authenticated;
insert into public.positions(id, title, level, code) values (11, 'Team Leader', 4, 'team_lead');
insert into public.position_routine_steps(position_id, part, days, sort, title, app) values (11, 'evening', '{5}', 5, 'Weekly team note to your head', 'ws:chat'),
  (11, 'morning', '{1,2,3,4,5,6}', 1, 'Check your team today', null);
-- L Lami leads Sales (in Business Development); E Esi is in Sales; M Mawuli leads Web & Apps (Technology)
insert into public.profiles(id, name, email, role) values ('00000000-0000-0000-0000-00000000001a','Lami Leader','l@x','staff'),('00000000-0000-0000-0000-00000000001b','Mawuli Web','m@x','staff');
insert into public.staff(profile_id, status) values ('00000000-0000-0000-0000-00000000001a','active'),('00000000-0000-0000-0000-00000000001b','active');
insert into public.position_assignments(position_id, profile_id) values (11,'00000000-0000-0000-0000-00000000001a'),(11,'00000000-0000-0000-0000-00000000001b');
insert into public.teams(id, department_id, name, leader) values (6, 4, 'Sales', '00000000-0000-0000-0000-00000000001a'), (8, 5, 'Web & Apps', '00000000-0000-0000-0000-00000000001b'), (9, 7, 'Billing', null);
insert into public.team_members(team_id, profile_id, role_title) values (6, '00000000-0000-0000-0000-00000000001a', 'Team leader'), (6, '00000000-0000-0000-0000-000000000006', 'Sales Representative');
