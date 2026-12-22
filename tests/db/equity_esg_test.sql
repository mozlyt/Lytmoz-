-- Apps 38 Equity and 39 ESG (migration 20261222050000). Rolled back at the end; nothing is kept.
-- Run as the database admin after the migration. Uses the existing owner and an active staff member who holds neither
-- equity nor ESG permissions (they get a profile grant inside the test, which is rolled back).
-- Areas: EQ-ACCESS who can see and change ownership records; EQ cap table rules (authorized limit, balances, reasons,
-- dates, append-only ledger, logs); ESG-ACCESS; ESG metrics, goals, entries and corrections.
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
insert into v select 'staff', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'equity.view') order by s.added_at limit 1;
insert into v select 'client', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
insert into v select 'sec0', count(*)::text from public.gov_security_events where event like 'equity.%';
select pg_temp.eq('SETUP','a staff member without equity rights exists', 'select (pg_temp.g(''staff'') is not null)::text', 'true');

-- ---------- EQ-ACCESS ----------
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('EQ-ACCESS','staff without rights cannot see Equity', $q$select public.eq_context()::text$q$, false);
select pg_temp.t('EQ-ACCESS','staff without rights cannot add a class', $q$select public.eq_class_save(null,'X','X class',1,0,'GHS',null,'')::text$q$, false);
select pg_temp.t('EQ-ACCESS','tables are closed to direct reads', $q$select count(*)::text from public.hq_eq_ledger$q$, false);
select pg_temp.as_(pg_temp.g('client'));
select pg_temp.t('EQ-ACCESS','a client cannot see Equity', $q$select public.eq_context()::text$q$, false);

-- ---------- EQ: the owner builds a small cap table ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('EQ','owner can see and manage Equity', $q$select public.eq_context()->>'can_manage'$q$, 'true');
select pg_temp.t('EQ','add ordinary class, 1000 authorized', $q$select public.eq_class_save(null,'ord','Ordinary shares',1,1,'GHS',1000,'TEST')::text$q$, true, 'ord');
select pg_temp.t('EQ','add preference class with no votes', $q$select public.eq_class_save(null,'PREF','Preference shares',0,1,'GHS',null,'TEST')::text$q$, true, 'pref');
select pg_temp.t('EQ','bad class code is refused', $q$select public.eq_class_save(null,'bad code!','Bad',1,0,'GHS',null,'')::text$q$, false);
select pg_temp.t('EQ','add shareholder A', $q$select public.eq_holder_save(null,'TEST Holder A','person','a@example.com','','')::text$q$, true, 'ha');
select pg_temp.t('EQ','add shareholder B', $q$select public.eq_holder_save(null,'TEST Holder B','company','','','')::text$q$, true, 'hb');
select pg_temp.t('EQ','bad email is refused', $q$select public.eq_holder_save(null,'TEST Holder C','person','not-an-email','','')::text$q$, false);
select pg_temp.t('EQ','issue 600 ordinary to A', $q$select public.eq_record('issue',pg_temp.g('ord')::bigint,null,pg_temp.g('ha')::bigint,600,1,current_date,'TEST-1','')::text$q$, true);
select pg_temp.t('EQ','issue 500 more to B goes over 1000 authorized', $q$select public.eq_record('issue',pg_temp.g('ord')::bigint,null,pg_temp.g('hb')::bigint,500,1,current_date,'TEST-2','')::text$q$, false);
select pg_temp.t('EQ','issue 400 to B fits', $q$select public.eq_record('issue',pg_temp.g('ord')::bigint,null,pg_temp.g('hb')::bigint,400,1,current_date,'TEST-2','')::text$q$, true);
select pg_temp.t('EQ','fractional shares are refused', $q$select public.eq_record('issue',pg_temp.g('pref')::bigint,null,pg_temp.g('hb')::bigint,1.5,null,current_date,'','')::text$q$, false);
select pg_temp.t('EQ','future date is refused', $q$select public.eq_record('issue',pg_temp.g('pref')::bigint,null,pg_temp.g('hb')::bigint,10,null,current_date+1,'','')::text$q$, false);
select pg_temp.t('EQ','issue 200 preference to B', $q$select public.eq_record('issue',pg_temp.g('pref')::bigint,null,pg_temp.g('hb')::bigint,200,null,current_date,'','')::text$q$, true);
select pg_temp.t('EQ','A cannot transfer 700 (holds 600)', $q$select public.eq_record('transfer',pg_temp.g('ord')::bigint,pg_temp.g('ha')::bigint,pg_temp.g('hb')::bigint,700,null,current_date,'','')::text$q$, false);
select pg_temp.t('EQ','transfer to self is refused', $q$select public.eq_record('transfer',pg_temp.g('ord')::bigint,pg_temp.g('ha')::bigint,pg_temp.g('ha')::bigint,10,null,current_date,'','')::text$q$, false);
select pg_temp.t('EQ','A transfers 100 to B', $q$select public.eq_record('transfer',pg_temp.g('ord')::bigint,pg_temp.g('ha')::bigint,pg_temp.g('hb')::bigint,100,2,current_date,'SPA-1','TEST sale')::text$q$, true);
select pg_temp.t('EQ','cancellation needs a reason', $q$select public.eq_record('cancel',pg_temp.g('ord')::bigint,pg_temp.g('hb')::bigint,null,50,null,current_date,'','')::text$q$, false);
select pg_temp.t('EQ','cancel 50 of B with a reason', $q$select public.eq_record('cancel',pg_temp.g('ord')::bigint,pg_temp.g('hb')::bigint,null,50,null,current_date,'','TEST buy-back')::text$q$, true);
select pg_temp.eq('EQ','A now holds 500 ordinary', $q$select h->'holdings'->0->>'shares' from jsonb_array_elements(public.eq_context()->'holders') h where h->>'name'='TEST Holder A'$q$, '500');
select pg_temp.eq('EQ','B holds 450 ordinary and 200 preference', $q$select string_agg(x->>'shares',',' order by (x->>'class_id')::bigint) from jsonb_array_elements(public.eq_context()->'holders') h, jsonb_array_elements(h->'holdings') x where h->>'name'='TEST Holder B'$q$, '450,200');
select pg_temp.eq('EQ','950 ordinary issued after the cancellation', $q$select c->>'issued' from jsonb_array_elements(public.eq_context()->'classes') c where c->>'code'='ORD'$q$, '950');
select pg_temp.t('EQ','authorized cannot drop below issued', $q$select public.eq_class_save(pg_temp.g('ord')::bigint,'ORD','Ordinary shares',1,1,'GHS',900,'')::text$q$, false);
select pg_temp.t('EQ','authorized can drop to exactly issued', $q$select public.eq_class_save(pg_temp.g('ord')::bigint,'ORD','Ordinary shares',1,1,'GHS',950,'')::text$q$, true);
select pg_temp.eq('EQ','ledger shows 5 entries', $q$select jsonb_array_length(public.eq_context()->'ledger')::text$q$, '5');
select pg_temp.me();
select pg_temp.t('EQ','ledger cannot be edited, even by the database admin', $q$update public.hq_eq_ledger set shares=1 where class_id=pg_temp.g('ord')::bigint returning id::text$q$, false);
select pg_temp.t('EQ','ledger cannot be deleted', $q$delete from public.hq_eq_ledger where class_id=pg_temp.g('ord')::bigint returning id::text$q$, false);
select pg_temp.eq('EQ','each issue, transfer and cancellation is in the security trail', $q$select (count(*)-pg_temp.g('sec0')::int)::text from public.gov_security_events where event in ('equity.issue','equity.transfer','equity.cancel')$q$, '5');
select pg_temp.eq('EQ','ledger entries are in the activity log', $q$select (count(*)>=5)::text from public.activity_logs where table_name='hq_eq_ledger'$q$, 'true');

-- ---------- EQ-ACCESS: view-only grant ----------
insert into public.permission_grants(permission,profile_id,reason) values ('equity.view',pg_temp.g('staff')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.eq('EQ-ACCESS','staff with equity.view sees the cap table, read-only', $q$select public.eq_context()->>'can_manage'$q$, 'false');
select pg_temp.t('EQ-ACCESS','staff with equity.view cannot issue shares', $q$select public.eq_record('issue',pg_temp.g('pref')::bigint,null,pg_temp.g('ha')::bigint,1,null,current_date,'','')::text$q$, false);

-- ---------- ESG-ACCESS ----------
select pg_temp.t('ESG-ACCESS','staff without rights cannot see ESG', $q$select public.esg_context()::text$q$, false);
select pg_temp.t('ESG-ACCESS','staff without rights cannot add a metric', $q$select public.esg_metric_save(null,'E','TEST power','kWh','lower','')::text$q$, false);

-- ---------- ESG ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('ESG','add an environmental metric', $q$select public.esg_metric_save(null,'E','TEST Electricity used','kWh','lower','Office meter')::text$q$, true, 'm1');
select pg_temp.t('ESG','add a social metric', $q$select public.esg_metric_save(null,'S','TEST Staff trained','people','higher','')::text$q$, true, 'm2');
select pg_temp.t('ESG','duplicate metric name is refused', $q$select public.esg_metric_save(null,'G','test electricity USED','kWh','lower','')::text$q$, false);
select pg_temp.t('ESG','bad pillar is refused', $q$select public.esg_metric_save(null,'X','TEST other','','higher','')::text$q$, false);
select pg_temp.t('ESG','add a goal', $q$select public.esg_goal_save(null,pg_temp.g('m1')::bigint,'TEST Cut power use',500,400,current_date+180)::text$q$, true, 'g1');
select pg_temp.t('ESG','record an entry', $q$select public.esg_entry_add(pg_temp.g('m1')::bigint,date_trunc('month',current_date)::date-31,date_trunc('month',current_date)::date-1,480,'TEST','ECG bill')::text$q$, true, 'e1');
select pg_temp.t('ESG','period ending before it starts is refused', $q$select public.esg_entry_add(pg_temp.g('m1')::bigint,current_date,current_date-1,1,'','')::text$q$, false);
select pg_temp.t('ESG','correction needs a reason', $q$select public.esg_entry_add(pg_temp.g('m1')::bigint,date_trunc('month',current_date)::date-31,date_trunc('month',current_date)::date-1,470,'','',pg_temp.g('e1')::bigint)::text$q$, false);
select pg_temp.t('ESG','correction of another metric is refused', $q$select public.esg_entry_add(pg_temp.g('m2')::bigint,current_date-30,current_date,3,'TEST wrong','',pg_temp.g('e1')::bigint)::text$q$, false);
select pg_temp.t('ESG','correct the entry', $q$select public.esg_entry_add(pg_temp.g('m1')::bigint,date_trunc('month',current_date)::date-31,date_trunc('month',current_date)::date-1,470,'TEST meter misread','ECG bill',pg_temp.g('e1')::bigint)::text$q$, true, 'e2');
select pg_temp.t('ESG','the same entry cannot be corrected twice', $q$select public.esg_entry_add(pg_temp.g('m1')::bigint,current_date-30,current_date,460,'TEST again','',pg_temp.g('e1')::bigint)::text$q$, false);
select pg_temp.eq('ESG','the first entry shows as replaced', $q$select e->>'replaced' from jsonb_array_elements(public.esg_context()->'entries') e where (e->>'id')=pg_temp.g('e1')$q$, 'true');
select pg_temp.t('ESG','missed needs a reason', $q$select public.esg_goal_status(pg_temp.g('g1')::bigint,'missed','')::text$q$, false);
select pg_temp.t('ESG','mark the goal achieved', $q$select public.esg_goal_status(pg_temp.g('g1')::bigint,'achieved','')::text$q$, true);
select pg_temp.t('ESG','a finished goal cannot be edited', $q$select public.esg_goal_save(pg_temp.g('g1')::bigint,pg_temp.g('m1')::bigint,'TEST changed',500,300,current_date+10)::text$q$, false);
select pg_temp.me();
select pg_temp.t('ESG','entries cannot be edited', $q$update public.hq_esg_entries set value=1 where id=pg_temp.g('e1')::bigint returning id::text$q$, false);
insert into public.permission_grants(permission,profile_id,reason) values ('esg.manage',pg_temp.g('staff')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('ESG-ACCESS','staff with esg.manage records an entry', $q$select public.esg_entry_add(pg_temp.g('m2')::bigint,current_date-30,current_date,4,'TEST','')::text$q$, true);

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
