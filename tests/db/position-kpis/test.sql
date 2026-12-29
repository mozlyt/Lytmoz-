-- Position KPIs: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.k(j jsonb, key text) returns jsonb language sql as $$ select x from jsonb_array_elements(j->'kpis') x where x->>'key' = key $$;
update public.position_routine_steps set days = '{0,1,2,3,4,5,6}', created_at = now() - interval '10 days';

-- people: Ama (04) is CSR + Sales Rep; Chy (03) HR Manager; Monad (02) HR Officer; Kojo (05) Team Leader with Ama on his team and Chy reporting to him.
insert into public.position_assignments(position_id, profile_id) values (11,'00000000-0000-0000-0000-000000000005');
insert into public.teams values (1,'Front desk','00000000-0000-0000-0000-000000000005');
insert into public.team_members values (1,'00000000-0000-0000-0000-000000000004');
update public.staff set reports_to = '00000000-0000-0000-0000-000000000005' where profile_id = '00000000-0000-0000-0000-000000000003';

-- Ama's emails: one client mail answered by her after 30 minutes, one answered by someone else.
insert into public.hq_mail(conv_id, direction, sent_by, created_at) values
 (1,'in',null, now() - interval '2 hours'),(1,'out','00000000-0000-0000-0000-000000000004', now() - interval '90 minutes'),
 (2,'in',null, now() - interval '5 hours'),(2,'out','00000000-0000-0000-0000-000000000003', now() - interval '4 hours');
-- Ama's queue: one acted on in time, one open and overdue, one of someone else's.
insert into public.wr_cards(business, part, open, account_ref, assigned_to, opened_at, due_at, first_action_at) values
 ('mozlyt','orders',false,null,'00000000-0000-0000-0000-000000000004', now() - interval '3 hours', now() - interval '1 hour', now() - interval '2 hours'),
 ('mozlyt','orders',true,null,'00000000-0000-0000-0000-000000000004', now() - interval '6 hours', now() - interval '2 hours', null),
 ('mozlyt','bookings',false,null,'00000000-0000-0000-0000-000000000003', now() - interval '6 hours', now() - interval '2 hours', now() - interval '1 hour');
-- Ama's leads: contacted in 10 minutes, never contacted, one won, one lost, one overdue next step.
insert into public.leads(status, name, created_at) values ('new','Fast', now() - interval '2 hours'),('new','Slow', now() - interval '3 hours'),('won','Won', now() - interval '40 days'),('lost','Lost', now() - interval '40 days');
insert into public.crm_lead_details(lead_id, assigned_to, stage, next_action_at, updated_at)
 select id, '00000000-0000-0000-0000-000000000004', case name when 'Won' then 'won' when 'Lost' then 'lost' else 'contacted' end,
        case name when 'Slow' then now() - interval '1 hour' end, now() - interval '1 day' from public.leads where name in ('Fast','Slow','Won','Lost');
insert into public.crm_lead_activities(lead_id, actor, created_at) select id, '00000000-0000-0000-0000-000000000004', created_at + interval '10 minutes' from public.leads where name = 'Fast';
-- Monad's tasks: approved on time, approved late, open past its date.
insert into public.work_items(assignee, status, due_on, approved_at) values
 ('00000000-0000-0000-0000-000000000002','approved', current_date + 1, now() - interval '1 day'),
 ('00000000-0000-0000-0000-000000000002','approved', current_date - 10, now() - interval '2 days'),
 ('00000000-0000-0000-0000-000000000002','in_progress', current_date - 3, null);
insert into public.work_events(item_id, actor, kind) select id, '00000000-0000-0000-0000-000000000005', 'returned' from public.work_items where due_on = current_date - 10;
-- company records
insert into public.hq_candidates(stage, name, created_at) values ('applied','Old applicant', now() - interval '5 days'),('applied','New applicant', now());
insert into public.hq_health_checks(ok) values (true),(true),(true),(false);
insert into public.change_requests(status, created_at) values ('open', now() - interval '9 days'),('open', now()),('done', now() - interval '9 days');
insert into public.hq_onboarding values (1,'open', current_date - 20),(2,'done', current_date - 30),(3,'open', current_date - 2);
insert into public.hq_onboarding_items values (1, null),(1, now()),(2, now());
insert into public.learning_enrollments(profile_id, status) values ('00000000-0000-0000-0000-000000000002','completed'),('00000000-0000-0000-0000-000000000003','assigned');

-- library and starter KPIs
select pg_temp.ok('29 KPIs in the library', (select count(*) = 29 from public.kpi_library));
select pg_temp.ok('starter KPIs for 11 positions, found by code', (select count(distinct position_id) = 11 and count(*) = 42 from public.position_kpis));
do $$ declare r record; begin
  for r in select key, measure from public.kpi_library loop perform public.kpi_calc(r.measure, null); perform public.kpi_calc(r.measure, array['00000000-0000-0000-0000-000000000004'::uuid]); end loop;
  insert into t_res(name, pass) values ('every KPI works out for a person and for the company', true);
exception when others then insert into t_res(name, pass, info) values ('every KPI works out for a person and for the company', false, sqlerrm); end $$;
select pg_temp.ok('good, close and behind', public.kpi_state(90, 85, 'up') = 'good' and public.kpi_state(70, 85, 'up') = 'close' and public.kpi_state(10, 85, 'up') = 'behind'
  and public.kpi_state(0, 0, 'down') = 'good' and public.kpi_state(1, 0, 'down') = 'close' and public.kpi_state(5, 0, 'down') = 'behind' and public.kpi_state(3, null, 'up') is null);

-- Ama: CSR + Sales Rep
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
create temp table m_a as select public.my_kpis() j;
select pg_temp.ok('Ama sees both positions'' KPIs, each once', (select jsonb_array_length(j->'kpis') = 8 and jsonb_array_length(j->'positions') = 2 from m_a), (select j::text from m_a));
select pg_temp.ok('first reply counts only her own replies: 30 minutes, good', (select (pg_temp.k(j,'reply_minutes')->>'value')::numeric = 30 and pg_temp.k(j,'reply_minutes')->>'state' = 'good' from m_a));
select pg_temp.ok('queue on time: 1 of 2, behind', (select (pg_temp.k(j,'queue_on_time')->>'value')::numeric = 50 and pg_temp.k(j,'queue_on_time')->>'state' = 'behind' from m_a));
select pg_temp.ok('leads contacted within 1 hour: 1 of 2', (select (pg_temp.k(j,'lead_first_contact')->>'value')::numeric = 50 from m_a));
select pg_temp.ok('one lead with an overdue next step is close to a target of 0', (select (pg_temp.k(j,'leads_overdue')->>'value')::numeric = 1 and pg_temp.k(j,'leads_overdue')->>'state' = 'close' from m_a));
select pg_temp.ok('win rate 1 of 2 beats 25%', (select (pg_temp.k(j,'win_rate')->>'value')::numeric = 50 and pg_temp.k(j,'win_rate')->>'state' = 'good' from m_a));
select pg_temp.ok('a count with no target has no colour', (select pg_temp.k(j,'convs_done_today')->>'state' is null and pg_temp.k(j,'convs_done_today')->>'value' = '0' from m_a));
select pg_temp.ok('Ama leads nobody, so her team list is empty', (select jsonb_array_length(public.my_team_kpis()->'people') = 0));
do $$ begin perform public.team_kpis(); insert into t_res(name,pass) values ('Ama cannot see everyone''s KPIs', false);
 exception when others then insert into t_res(name,pass,info) values ('Ama cannot see everyone''s KPIs', true, sqlerrm); end $$;
do $$ begin perform public.kpi_preview(15); insert into t_res(name,pass) values ('Ama cannot preview a position''s KPIs', false);
 exception when others then insert into t_res(name,pass,info) values ('Ama cannot preview a position''s KPIs', true, sqlerrm); end $$;

-- Monad: HR Officer
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
create temp table m_m as select public.my_kpis() j;
select pg_temp.ok('tasks on time: 1 of 3 (late approval and open past date count as late)', (select (pg_temp.k(j,'tasks_on_time')->>'value')::numeric = 33 and pg_temp.k(j,'tasks_on_time')->>'state' = 'behind' from m_m), (select j::text from m_m));
select pg_temp.ok('applicants waiting over 3 days: 1', (select (pg_temp.k(j,'applicants_waiting')->>'value')::numeric = 1 from m_m));
select pg_temp.ok('onboarding finished in 14 days: 1 of 2 that started 14+ days ago', (select (pg_temp.k(j,'onboarding_done')->>'value')::numeric = 50 from m_m));
select pg_temp.ok('approved first time counts the returned task', (public.kpi_calc('first_time_ok', array['00000000-0000-0000-0000-000000000002'::uuid])->>'v')::numeric = 50);

-- Kojo: Team Leader with Ama and Chy
select pg_temp.as_('00000000-0000-0000-0000-000000000005');
create temp table m_k as select public.my_kpis() j;
select pg_temp.ok('Kojo gets team KPIs', (select pg_temp.k(j,'team_tasks_on_time') is not null and pg_temp.k(j,'team_routine_done') is not null and pg_temp.k(j,'reviews_fast') is not null from m_k), (select j::text from m_k));
create temp table t_k as select public.my_team_kpis() j;
select pg_temp.ok('Kojo''s team view shows Ama and Chy only', (select string_agg(p->>'name', ',' order by p->>'name') = 'Ama CSR,Chy' from t_k, jsonb_array_elements(j->'people') p), (select j::text from t_k));
select pg_temp.ok('team view leaves out company KPIs', (select not exists (select 1 from t_k, jsonb_array_elements(j->'people') p, jsonb_array_elements(p->'kpis') x where x->>'scope' = 'company')));
select pg_temp.ok('reviews within 1 day counts Kojo''s review', (public.kpi_calc('reviews_fast', array['00000000-0000-0000-0000-000000000005'::uuid])->>'n')::int = 1);

-- company and the owner
select pg_temp.ok('checks passing 3 of 4', (public.kpi_calc('sites_up', null)->>'v')::numeric = 75);
select pg_temp.ok('change requests open over 5 days: 1', (public.kpi_calc('open_changes_old', null)->>'v')::numeric = 1);
select pg_temp.ok('company queue counts everyone''s cards: 1 of 3 (Chy acted after the due time)', (public.kpi_calc('queue_on_time', null)->>'v')::numeric = 33);
select pg_temp.ok('training completed 1 of 2', (public.kpi_calc('training_done', null)->>'v')::numeric = 50);
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
create temp table t_o as select public.team_kpis() j;
select pg_temp.ok('owner sees everyone with a position and 6 company figures', (select jsonb_array_length(j->'company') = 6 and jsonb_array_length(j->'people') = 4 from t_o), (select j::text from t_o));
select pg_temp.ok('owner preview of the CSR position', (select (public.kpi_preview(15)->>'holders')::int = 1 and jsonb_array_length(public.kpi_preview(15)->'kpis') = 4));
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
do $$ begin perform public.my_kpis(); insert into t_res(name,pass) values ('a client cannot see KPIs', false);
 exception when others then insert into t_res(name,pass,info) values ('a client cannot see KPIs', true, sqlerrm); end $$;

-- direct table access
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
set role authenticated;
select pg_temp.ok('staff can read the KPI library and position KPIs', (select count(*) = 29 from public.kpi_library) and (select count(*) = 42 from public.position_kpis));
do $$ begin update public.position_kpis set target = 1; if found then insert into t_res(name,pass) values ('staff cannot change targets', false); else insert into t_res(name,pass) values ('staff cannot change targets', true); end if;
 exception when others then insert into t_res(name,pass,info) values ('staff cannot change targets', true, sqlerrm); end $$;
do $$ begin insert into public.kpi_library(key, measure, name, unit, better, scope, period) values ('x_x','x','x','count','up','person','now'); insert into t_res(name,pass) values ('nobody can add to the library from the app', false);
 exception when others then insert into t_res(name,pass,info) values ('nobody can add to the library from the app', true, sqlerrm); end $$;
do $$ begin perform public.kpi_calc('win_rate', null); insert into t_res(name,pass) values ('staff cannot call the internal calculator', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot call the internal calculator', true, sqlerrm); end $$;
reset role;
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
set role authenticated;
do $$ begin update public.position_kpis set target = 30 where kpi_key = 'reply_minutes'; insert into t_res(name,pass) values ('owner can change a target', found);
 exception when others then insert into t_res(name,pass,info) values ('owner can change a target', false, sqlerrm); end $$;
reset role;
select pg_temp.ok('nothing in work tables changed', (select count(*) = 0 from public.activity where at > now() - interval '1 minute' and tbl not in ('position_routine_steps', 'position_kpis')));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 600) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;
