-- Team today (27 Dec 2026): a step counts in a day's history only from the day it was added, so days before a routine
-- existed don't read as missed work.

begin;

create or replace function public.team_today()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare d date := public.owner_desk_today(); res jsonb;
begin
  if not (public.is_admin() or public.gov_has_capability('people')) then raise exception 'Only the owner can see Team today.' using errcode = '42501'; end if;
  with people as (
    select s.profile_id who, coalesce(nullif(pr.name, ''), pr.email, 'Staff') as name,
           array(select public.routine_positions(s.profile_id)) poss
      from public.staff s join public.profiles pr on pr.id = s.profile_id where s.status = 'active'),
  days as (select (d - g)::date as on_day from generate_series(0, 6) g),
  due as (
    select distinct on (pe.who, dy.on_day, lower(btrim(st.title)), coalesce(st.app, '')) pe.who, dy.on_day, st.id step_id, st.title, st.part, p.title as position
      from people pe cross join days dy
      join public.position_routine_steps st on st.active and st.position_id = any (pe.poss) and extract(dow from dy.on_day)::smallint = any (st.days)
                                         and (st.created_at at time zone 'Africa/Accra')::date <= dy.on_day
      join public.positions p on p.id = st.position_id
     order by pe.who, dy.on_day, lower(btrim(st.title)), coalesce(st.app, ''), p.level, st.sort, st.id),
  scored as (
    select du.*, exists (select 1 from public.routine_ticks t where t.profile_id = du.who and t.day = du.on_day and t.step_id = du.step_id) done from due du)
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', pe.who, 'name', pe.name,
      'positions', (select coalesce(jsonb_agg(p.title order by p.level), '[]'::jsonb) from public.positions p where p.id = any (pe.poss)),
      'due', (select count(*) from scored x where x.who = pe.who and x.on_day = d),
      'done', (select count(*) from scored x where x.who = pe.who and x.on_day = d and x.done),
      'open', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title, 'part', x.part) order by case x.part when 'morning' then 0 when 'day' then 1 else 2 end), '[]'::jsonb)
                 from scored x where x.who = pe.who and x.on_day = d and not x.done),
      'last_tick', (select max(t.done_at) from public.routine_ticks t where t.profile_id = pe.who),
      'week', (select coalesce(jsonb_agg(jsonb_build_object('day', dy.on_day,
                 'due', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day),
                 'done', (select count(*) from scored x where x.who = pe.who and x.on_day = dy.on_day and x.done)) order by dy.on_day), '[]'::jsonb) from days dy))
      order by pe.name), '[]'::jsonb)
    into res from people pe where cardinality(pe.poss) > 0;
  return jsonb_build_object('day', d, 'as_of', now(), 'people', res,
    'routines', (select count(distinct position_id) from public.position_routine_steps where active));
end $$;

commit;
