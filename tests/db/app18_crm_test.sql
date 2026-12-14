-- App 18 CRM regression suite. Run on a private disposable copy after app18-crm.sql.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;

insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','crm-owner@example.com'),
 ('00000000-0000-0000-0000-0000000000e1','crm-manager@example.com'),
 ('00000000-0000-0000-0000-0000000000d1','crm-no-access@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','crm-client@example.com')
on conflict do nothing;
insert into public.profiles(id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','CRM Owner','crm-owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000e1','CRM Manager','crm-manager@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000d1','No CRM Access','crm-no-access@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','CRM Client','crm-client@example.com','client')
on conflict (id) do update set name=excluded.name,email=excluded.email,role=excluded.role;
insert into public.staff(profile_id,status) values
 ('00000000-0000-0000-0000-0000000000e1','active'),
 ('00000000-0000-0000-0000-0000000000d1','active')
on conflict do nothing;
insert into public.permission_grants(permission,profile_id,reason)
values ('consultations.manage','00000000-0000-0000-0000-0000000000e1','CRM regression test')
on conflict do nothing;

insert into public.leads(name,whatsapp,website,message,status)
values ('CRM Test Prospect','0240000000','crm-example.test','Needs a website and a clear proposal','new');

create temp table results(area text, test text, ok boolean, detail text);
grant all on results to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',json_build_object('sub',uid,'role','authenticated')::text,true);
 execute 'set local role authenticated';
end $$;
create or replace function pg_temp.record(area_ text, test_ text, sql_ text, should_pass boolean) returns void language plpgsql as $$
declare ok_ boolean := false; detail_ text;
begin
 begin execute sql_; ok_ := true; detail_ := 'succeeded';
 exception when others then detail_ := sqlerrm; end;
 insert into results values(area_,test_,ok_ = should_pass,detail_);
end $$;
create or replace function pg_temp.assert_value(area_ text,test_ text,sql_ text,expected_ text) returns void language plpgsql as $$
declare got text;
begin
 begin execute sql_ into got;
   insert into results values(area_,test_,got is not distinct from expected_,'got '||coalesce(got,'NULL')||'; expected '||coalesce(expected_,'NULL'));
 exception when others then insert into results values(area_,test_,false,sqlerrm); end;
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

-- OWNER: owner can list existing consultation leads; intake data is preserved.
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.assert_value('ACCESS','owner can see CRM intake','select count(*)::text from public.crm_leads_list(null,null,null) where name=''CRM Test Prospect''','1');
select pg_temp.assert_value('BACKFILL','new consultation gets CRM stage','select stage from public.crm_lead_details where lead_id=(select id from public.leads where name=''CRM Test Prospect'' limit 1)','new_prospect');

-- STAFF: explicit CRM permission allows pipeline work and activity history.
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.record('ACCESS','permitted manager can update a qualified lead',
 $q$select public.crm_lead_update((select id from public.leads where name='CRM Test Prospect' limit 1),'qualified',auth.uid(),'referral','Prepare discovery call',now()+interval '1 day','Decision maker identified; budget and timing fit',null)$q$,true);
select pg_temp.assert_value('PIPELINE','stage and assignee saved',
 $q$select stage||'|'||(assigned_to=auth.uid())::text from public.crm_lead_details where lead_id=(select id from public.leads where name='CRM Test Prospect' limit 1)$q$,'qualified|true');
select pg_temp.record('VALIDATION','lost stage without a reason is rejected',
 $q$select public.crm_lead_update((select id from public.leads where name='CRM Test Prospect' limit 1),'lost',auth.uid(),'referral',null,null,null,null)$q$,false);
select pg_temp.record('ACTIVITY','manager can add a note',
 $q$select public.crm_lead_note((select id from public.leads where name='CRM Test Prospect' limit 1),'Discovery call booked for next week.')$q$,true);
select pg_temp.assert_value('ACTIVITY','note appears in activity history',
 $q$select count(*)::text from public.crm_lead_notes((select id from public.leads where name='CRM Test Prospect' limit 1)) where activity_type='note' and body='Discovery call booked for next week.'$q$,'1');

-- The older consultation workspace keeps its legacy status vocabulary; the CRM stage mirrors it.
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.record('COMPAT','legacy consultation status can still be updated',
 $q$update public.leads set status='contacted' where name='CRM Test Prospect'$q$,true);
select pg_temp.assert_value('COMPAT','legacy status change syncs to CRM stage',
 $q$select stage from public.crm_lead_details where lead_id=(select id from public.leads where name='CRM Test Prospect' limit 1)$q$,'contacted');

-- A signed-in staff member without the explicit CRM permission cannot inspect or mutate leads.
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.record('ACCESS','staff without CRM permission cannot list leads',
 $q$select * from public.crm_leads_list(null,null,null)$q$,false);
select pg_temp.record('ACCESS','staff without CRM permission cannot add a note',
 $q$select public.crm_lead_note((select id from public.leads where name='CRM Test Prospect' limit 1),'Not authorised.')$q$,false);

-- A client cannot use CRM functions.
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.record('ACCESS','client cannot list CRM leads',
 $q$select * from public.crm_leads_list(null,null,null)$q$,false);

reset role;
select area,test,ok,detail from results order by area,test;
do $$ begin if exists(select 1 from results where not ok) then raise exception 'App 18 CRM tests failed'; end if; end $$;
rollback;
