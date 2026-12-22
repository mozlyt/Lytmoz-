-- Free fixes of 22 Dec 2026 (migration 20261222140000). Rolled back at the end.
-- Run as the database admin on a copy of live (or live: nothing is kept). Areas: PAY the owner can approve their own pay
-- run only while nobody else holds payroll.approve, and it is logged; INVITE a request for someone already on the team is
-- refused; GOV the Governance history query reads the trail's time column.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table v (k text primary key, val text); grant all on v to authenticated;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create function pg_temp.t(area text, name text, q text, ok_ boolean, key_ text default null) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
  if key_ is not null then insert into v values (key_,res) on conflict (k) do update set val=excluded.val; end if;
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,120)); end; end $$;
create function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,120)); end; end $$;

insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'log0', count(*)::text from public.gov_security_events where event='approval.owner_self';
insert into auth.users (id,email) values ('00000000-0000-0000-0000-00000000aa02','payapprover@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-00000000aa02','Pat Payroll','payapprover@example.com','staff')
 on conflict (id) do update set role='staff';
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-00000000aa02','active') on conflict (profile_id) do update set status='active';
insert into public.hq_pay_runs (period,currency,status,prepared_by,submitted_at)
 values (date_trunc('month',current_date)::date,'GHS','submitted',pg_temp.g('owner')::uuid,now());
insert into v values ('run1', (select max(id)::text from public.hq_pay_runs));

-- ---------- PAY: owner alone ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('PAY','owner is the only payroll approver', $q$select public.hq_owner_alone('payroll.approve')::text$q$, 'true');
select pg_temp.eq('PAY','Approve button shows for the owner', $q$select (select x->>'can_approve' from jsonb_array_elements(public.pr_context()->'runs') x where (x->>'id')=pg_temp.g('run1'))$q$, 'true');
select pg_temp.eq('PAY','screen says it is a self-approval', $q$select (select x->>'self_approval' from jsonb_array_elements(public.pr_context()->'runs') x where (x->>'id')=pg_temp.g('run1'))$q$, 'true');
select pg_temp.t('PAY','owner approves their own pay run', $q$select public.pr_set(pg_temp.g('run1')::bigint,'approved','')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PAY','pay run is approved', $q$select status from public.hq_pay_runs where id=pg_temp.g('run1')::bigint$q$, 'approved');
select pg_temp.eq('PAY','self-approval is in the security trail', $q$select (count(*)-pg_temp.g('log0')::int)::text from public.gov_security_events where event='approval.owner_self'$q$, '1');

-- ---------- PAY: a second approver exists, so the two-person rule applies again ----------
insert into public.permission_grants (permission,profile_id,reason) values ('payroll.approve','00000000-0000-0000-0000-00000000aa02','test');
insert into public.hq_pay_runs (period,currency,status,prepared_by,submitted_at)
 values ((date_trunc('month',current_date)+interval '1 month')::date,'GHS','submitted',pg_temp.g('owner')::uuid,now());
insert into v values ('run2', (select max(id)::text from public.hq_pay_runs));
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('PAY','owner is no longer the only approver', $q$select public.hq_owner_alone('payroll.approve')::text$q$, 'false');
select pg_temp.eq('PAY','Approve button hidden for the owner', $q$select (select x->>'can_approve' from jsonb_array_elements(public.pr_context()->'runs') x where (x->>'id')=pg_temp.g('run2'))$q$, 'false');
select pg_temp.t('PAY','owner cannot approve their own pay run', $q$select public.pr_set(pg_temp.g('run2')::bigint,'approved','')::text$q$, false);
select pg_temp.as_('00000000-0000-0000-0000-00000000aa02');
select pg_temp.t('PAY','the second approver approves it', $q$select public.pr_set(pg_temp.g('run2')::bigint,'approved','')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PAY','no new self-approval row', $q$select (count(*)-pg_temp.g('log0')::int)::text from public.gov_security_events where event='approval.owner_self'$q$, '1');

-- ---------- INVITE ----------
insert into v select 'member_email', lower(u.email) from auth.users u join public.staff s on s.profile_id=u.id where s.status='active' order by u.created_at desc limit 1;
insert into v select 'dept', min(id)::text from public.departments;
select pg_temp.me();
select pg_temp.t('INVITE','request for someone already on the team is refused', $q$insert into public.invite_requests (name,email,department_id,kind,requested_by) values ('Already here',pg_temp.g('member_email'),pg_temp.g('dept')::bigint,'member',pg_temp.g('owner')::uuid) returning id::text$q$, false);
select pg_temp.t('INVITE','request for a new person still works', $q$insert into public.invite_requests (name,email,department_id,kind,requested_by) values ('New person','new.person.test@example.com',pg_temp.g('dept')::bigint,'member',pg_temp.g('owner')::uuid) returning id::text$q$, true);
select pg_temp.eq('INVITE','trigger function closed to signed-in users', $q$select has_function_privilege('authenticated','public.invite_request_not_member()','execute')::text$q$, 'false');

-- ---------- GOV ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('GOV','history query with the time column works', $q$select count(*)::text from (select id, event, scope, before, after, reason, at as created_at from public.gov_security_events where event like 'structure.%' order by id desc limit 40) x$q$, true);
select pg_temp.t('GOV','old query asked for a column that does not exist', $q$select count(*)::text from (select created_at from public.gov_security_events limit 1) x$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;
