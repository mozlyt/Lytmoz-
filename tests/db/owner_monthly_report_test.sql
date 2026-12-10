-- Monthly owner report tests. Private copy only, never the live database. Rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','staff1@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com');
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Test Owner','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000b1','Staff One','staff1@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','Client One','client@example.com','client') on conflict (id) do update set role=excluded.role;
insert into public.staff (profile_id,title,status) values ('00000000-0000-0000-0000-0000000000b1','Designer','active') on conflict do nothing;
create temp table r (n serial, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create or replace function pg_temp.as_user(uid text, aal text default 'aal2') returns void language plpgsql as $$ begin
 if uid is null then perform set_config('request.jwt.claims','{"role":"anon"}',true); execute 'set local role anon';
 else perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); execute 'set local role authenticated'; end if; end $$;
grant execute on function pg_temp.as_user(text,text) to authenticated, anon;

-- Empty month first: nothing invented
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
insert into r(name,ok,info) select 'empty: no vision, zero objectives, nothing made up',
  (x->'vision'->'active') = 'null'::jsonb and (x->'objectives'->>'total')::int = 0 and x->'objectives'->'by_status' = '{}'::jsonb, left(x::text,120)
  from (select public.owner_monthly_report() x) s;

-- Owner records some real items
insert into public.owner_vision_versions (id,title,vision,mission) values ('11111111-1111-1111-1111-111111111111','V1','Grow','Serve');
insert into public.owner_vision_events (vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','activated');
insert into public.owner_objectives (id,title,desired_outcome,accountable_profile_id,target_date) values
  ('33333333-3333-3333-3333-333333333331','10 clients','Revenue','00000000-0000-0000-0000-0000000000b1', current_date - 2),
  ('33333333-3333-3333-3333-333333333332','New site','Brand',null, current_date + 40);
insert into public.owner_objective_events (objective_id,event_type,status,note) values ('33333333-3333-3333-3333-333333333332','status_changed','on_track','Started');
insert into public.owner_objective_events (objective_id,event_type,measured_value,note) values ('33333333-3333-3333-3333-333333333331','progress_update',3,'3 of 10');
insert into public.owner_decisions (id,title,decision,rationale,authority_basis,decision_maker_id,decided_at,review_on) values
  ('44444444-4444-4444-4444-444444444441','Open Kumasi','Open','Demand','Owner-reserved','00000000-0000-0000-0000-0000000000a1',now(), current_date + 3);
insert into public.owner_decision_events (decision_id,event_type,note,due_on) values ('44444444-4444-4444-4444-444444444441','follow_up_added','Find office', current_date);

with x as (select public.owner_monthly_report() x)
insert into r(name,ok,info) select * from (values
 ('active vision shown', (select x->'vision'->'active'->>'title' from x) = 'V1', (select x->'vision'->'active'->>'title' from x)),
 ('objectives counted', (select (x->'objectives'->>'total')::int from x) = 2, (select x->'objectives'->>'total' from x)),
 ('status only from recorded events (no update = not_started)', (select x->'objectives'->'by_status' from x) = '{"on_track":1,"not_started":1}'::jsonb, (select (x->'objectives'->'by_status')::text from x)),
 ('overdue objective listed', (select jsonb_array_length(x->'objectives'->'overdue') from x) = 1, (select (x->'objectives'->'overdue')::text from x)),
 ('missing accountable person flagged', (select (x->'objectives'->>'without_accountable_person')::int from x) = 1, (select x->'objectives'->>'without_accountable_person' from x)),
 ('updates this month counted', (select (x->'objectives'->>'updates_this_month')::int from x) = 2, (select x->'objectives'->>'updates_this_month' from x)),
 ('decision counted', (select (x->'decisions'->>'recorded_this_month')::int from x) = 1, (select x->'decisions'->>'recorded_this_month' from x)),
 ('review due listed', (select jsonb_array_length(x->'decisions'->'reviews_due') from x) = 1, (select (x->'decisions'->'reviews_due')::text from x)),
 ('follow-up due counted', (select (x->'decisions'->>'follow_ups_due_this_month')::int from x) = 1, (select x->'decisions'->>'follow_ups_due_this_month' from x)),
 ('live operations snapshot included', (select x->'operations_now' ? 'people' from x), (select left((x->'operations_now')::text,60) from x))
) v(a,b,c);

insert into public.owner_decision_events (decision_id,event_type,note) values ('44444444-4444-4444-4444-444444444441','reviewed','Checked');
insert into r(name,ok,info) select 'reviewed decision leaves the due list', jsonb_array_length(x->'decisions'->'reviews_due') = 0, (x->'decisions'->'reviews_due')::text from (select public.owner_monthly_report() x) s;

insert into r(name,ok,info) select 'past month: no live snapshot, nothing from later months', x->'operations_now' = 'null'::jsonb and (x->'objectives'->>'total')::int = 0, left(x::text,100)
  from (select public.owner_monthly_report((current_date - interval '2 months')::date) x) s;

-- Who can open it
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
do $$ begin perform public.owner_monthly_report(); insert into r(name,ok) values ('staff refused', false);
exception when others then insert into r(name,ok,info) values ('staff refused', true, sqlerrm); end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
do $$ begin perform public.owner_monthly_report(); insert into r(name,ok) values ('client refused', false);
exception when others then insert into r(name,ok,info) values ('client refused', true, sqlerrm); end $$;
select pg_temp.as_user(null);
do $$ begin perform public.owner_monthly_report(); insert into r(name,ok) values ('signed-out refused', false);
exception when others then insert into r(name,ok,info) values ('signed-out refused', true, sqlerrm); end $$;
reset role;
insert into r(name,ok,info) select 'report is read-only (no SECURITY DEFINER, changes nothing)', not prosecdef and provolatile = 's', 'definer='||prosecdef::text||' volatility='||provolatile::text from pg_proc where proname = 'owner_monthly_report';
select n, case when ok then 'PASS' else 'FAIL' end, name, left(coalesce(info,''),90) from r order by n;
rollback;
