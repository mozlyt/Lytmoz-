-- App 18 CRM tests for supabase/proposals/app18-crm.sql.
-- Private disposable copy of the live structure (including Apps 13 to 17) only. Everything is rolled back.
-- Areas: FORM website and prototype requests, OLD older Consultations screens, WORK working leads, TEAM owners,
-- STAGE pipeline, LIST views and figures, ACC access, HIST history.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | s1, s2 sales staff (view + manage) | s3 viewer | s4 CRM manager | s5 staff without access | s6 manage through a position | s9 suspended | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000f11','s1@example.com'),
 ('00000000-0000-0000-0000-000000000f12','s2@example.com'),('00000000-0000-0000-0000-000000000f13','s3@example.com'),('00000000-0000-0000-0000-000000000f14','s4@example.com'),
 ('00000000-0000-0000-0000-000000000f15','s5@example.com'),('00000000-0000-0000-0000-000000000f19','s9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000f11','S1','s1@example.com','staff',null),('00000000-0000-0000-0000-000000000f12','S2','s2@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000f13','S3','s3@example.com','staff',null),('00000000-0000-0000-0000-000000000f14','S4','s4@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000f15','S5','s5@example.com','staff',null),('00000000-0000-0000-0000-000000000f19','S9','s9@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Acme Bakery')
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000f11','active'),('00000000-0000-0000-0000-000000000f12','active'),
 ('00000000-0000-0000-0000-000000000f13','active'),('00000000-0000-0000-0000-000000000f14','active'),('00000000-0000-0000-0000-000000000f15','active'),
 ('00000000-0000-0000-0000-000000000f19','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('consultations.view','00000000-0000-0000-0000-000000000f11','sales'),('consultations.manage','00000000-0000-0000-0000-000000000f11','sales'),
 ('consultations.view','00000000-0000-0000-0000-000000000f12','sales'),('consultations.manage','00000000-0000-0000-0000-000000000f12','sales'),
 ('consultations.view','00000000-0000-0000-0000-000000000f13','viewer'),
 ('consultations.view','00000000-0000-0000-0000-000000000f14','manager'),('consultations.manage','00000000-0000-0000-0000-000000000f14','manager'),('crm.manage','00000000-0000-0000-0000-000000000f14','manager'),
 ('consultations.view','00000000-0000-0000-0000-000000000f19','suspended'),('consultations.manage','00000000-0000-0000-0000-000000000f19','suspended');
-- s6 holds consultations.manage only through a position
set local session_replication_role = replica;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-000000000f16','s6@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-000000000f16','S6','s6@example.com','staff') on conflict (id) do update set role='staff', name='S6';
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000f16','active') on conflict do nothing;
insert into public.positions (id,title,level) overriding system value values (9690,'Sales lead',4);
insert into public.position_assignments (position_id,profile_id) values (9690,'00000000-0000-0000-0000-000000000f16');
insert into public.permission_grants (permission,position_id,reason) values ('consultations.view',9690,'position'),('consultations.manage',9690,'position');
set local session_replication_role = origin;
insert into public.organizations (id,name) overriding system value values (9601,'Acme Bakery Ltd');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated, anon;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('role','anon')::text, true); execute 'set local role anon'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean,text) to authenticated, anon;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated, anon;
-- a lead as stored (read past RLS)
create or replace function pg_temp.ld(id bigint) returns public.leads language sql security definer as $$ select * from public.leads where id = $1 $$;
grant execute on function pg_temp.ld(bigint) to authenticated, anon;
create or replace function pg_temp.ev(id bigint) returns text language sql security definer as $$
  select string_agg(e.kind || '@' || coalesce(p.name, '-'), ',' order by e.at, e.id) from public.lead_events e left join public.profiles p on p.id = e.actor where e.lead_id = $1 $$;
grant execute on function pg_temp.ev(bigint) to authenticated, anon;
create or replace function pg_temp.lid(wa text) returns bigint language sql security definer as $$ select max(id) from public.leads where whatsapp = $1 $$;
grant execute on function pg_temp.lid(text) to authenticated, anon;

-- ---------- FORM: the website form and the prototype link write as before ----------
select pg_temp.as_anon();
select pg_temp.t('FORM','a visitor sends the consultation form exactly as before', $q$insert into public.leads (name,website,whatsapp,message) values ('Ama Mensah','amabakes.com','+233 24 000 0001','I need a website for my bakery')$q$, true);
select pg_temp.t('FORM','a visitor who tries to set CRM details is still only sending a request', $q$insert into public.leads (name,whatsapp,message,owner_id,value_cents,email,source,client_id,status,next_step) values ('Kofi','+233 24 000 0002','Shop app please','00000000-0000-0000-0000-000000000f11',999999,'k@x.com','referral','00000000-0000-0000-0000-0000000000c1','won','Pay me')$q$, true);
select pg_temp.t('FORM','a prototype response (as the prototype link sends it)', $q$insert into public.leads (name,whatsapp,message,status) values ('Esi','+233 24 000 0003','ACCEPTED the prototype "Esi Tours". Ready to pay the deposit.','new')$q$, true);
select pg_temp.t('FORM','visitors still cannot read leads', $q$select 1/(count(*))::int from public.leads$q$, false);
reset role;
insert into ids values ('w1', pg_temp.lid('+233 24 000 0001')), ('w2', pg_temp.lid('+233 24 000 0002')), ('w3', pg_temp.lid('+233 24 000 0003'));
select pg_temp.v('FORM','the request arrives new, from the website, unassigned', $q$select status||'|'||source||'|'||coalesce(owner_id::text,'none') from pg_temp.ld((select v from ids where k='w1'))$q$, 'new|website|none');
select pg_temp.v('FORM','CRM details a visitor sends are cleared', $q$select concat_ws('|',status,source,owner_id,value_cents,email,client_id,next_step,'clean') from pg_temp.ld((select v from ids where k='w2'))$q$, 'new|website|clean');
select pg_temp.v('FORM','prototype responses are marked as from the prototype link', $q$select source from pg_temp.ld((select v from ids where k='w3'))$q$, 'prototype');
select pg_temp.v('FORM','each new request starts its history', $q$select pg_temp.ev((select v from ids where k='w1'))$q$, 'created@-');
select pg_temp.as_anon();
select pg_temp.t('FORM','the daily limit per number still applies (5 a day)', $q$insert into public.leads (name,whatsapp,message) select 'Spam','+233 24 000 0009','x' from generate_series(1,6)$q$, false);
reset role;

-- ---------- OLD: the older Consultations screens ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000f12');
select pg_temp.t('OLD','staff can still change a status from the Consultations screen', $q$update public.leads set status='contacted' where id=(select v from ids where k='w2')$q$, true);
select pg_temp.t('OLD','but cannot change CRM details directly', $q$update public.leads set value_cents=5 where id=(select v from ids where k='w2')$q$, false);
select pg_temp.t('OLD','or give the lead to someone directly', $q$update public.leads set owner_id='00000000-0000-0000-0000-000000000f12' where id=(select v from ids where k='w2')$q$, false);
reset role;
select pg_temp.v('OLD','that status change is in the lead''s history with who made it', $q$select pg_temp.ev((select v from ids where k='w2'))$q$, 'created@-,stage@S2');
select pg_temp.v('OLD','and counts as activity', $q$select (last_activity_at is not null)::text from pg_temp.ld((select v from ids where k='w2'))$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000f13');
select pg_temp.t('OLD','a viewer still cannot change a status', $q$update public.leads set status='won' where id=(select v from ids where k='w2')$q$, false);
reset role;

-- ---------- WORK ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000f11');
select pg_temp.t('WORK','sales staff add a lead from a phone call', $q$select public.crm_create('{"name":"Yaw Boateng","whatsapp":"+233 20 111 2222","email":"yaw@boatengfarms.com","company":"Boateng Farms","source":"phone","message":"Wants an online shop for eggs","value_cents":"1500000","currency":"ghs"}'::jsonb)$q$, true, 'k1');
reset role;
select pg_temp.v('WORK','it is theirs, with the details given', $q$select concat_ws('|',status,source,(owner_id='00000000-0000-0000-0000-000000000f11'),company,email,value_cents,currency) from pg_temp.ld((select v from ids where k='k1'))$q$, 'new|phone|t|Boateng Farms|yaw@boatengfarms.com|1500000|GHS');
select pg_temp.v('WORK','history: created and given to them', $q$select pg_temp.ev((select v from ids where k='k1'))$q$, 'created@S1,assigned@S1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000f11');
select pg_temp.t('WORK','a lead needs a phone number', $q$select public.crm_create('{"name":"No Phone","whatsapp":"abc","message":"hello there"}'::jsonb)$q$, false);
select pg_temp.t('WORK','a lead needs to say what they need', $q$select public.crm_create('{"name":"Quiet","whatsapp":"+233201112223","message":""}'::jsonb)$q$, false);
select pg_temp.t('WORK','sales staff cannot give a new lead to someone else', $q$select public.crm_create('{"name":"Other","whatsapp":"+233201112224","message":"Logo","owner_id":"00000000-0000-0000-0000-000000000f12"}'::jsonb)$q$, false);
select pg_temp.t('WORK','they edit the deal value and close date', $q$select public.crm_update((select v from ids where k='k1'),'{"value_cents":"2000000","expected_close":"2027-02-01","message":"Changed words"}'::jsonb)$q$, true);
select pg_temp.t('WORK','a wrong email is refused', $q$select public.crm_update((select v from ids where k='k1'),'{"email":"not-an-email"}'::jsonb)$q$, false);
select pg_temp.t('WORK','an unknown source is refused', $q$select public.crm_update((select v from ids where k='k1'),'{"source":"tv"}'::jsonb)$q$, false);
reset role;
select pg_temp.v('WORK','the value changed; the person''s own words did not', $q$select value_cents||'|'||expected_close||'|'||message from pg_temp.ld((select v from ids where k='k1'))$q$, '2000000|2027-02-01|Wants an online shop for eggs');
select pg_temp.v('WORK','the edit records which fields changed', $q$select e.detail->>'fields' from public.lead_events e where e.lead_id=(select v from ids where k='k1') and e.kind='edited'$q$, '["expected_close", "value_cents"]');
select pg_temp.as_user('00000000-0000-0000-0000-000000000f11');
select pg_temp.t('WORK','a note does not move the stage', $q$select public.crm_log((select v from ids where k='k1'),'note','Has 3 farms')$q$, true);
select pg_temp.v('WORK','still new', $q$select status from public.leads where id=(select v from ids where k='k1')$q$, 'new');
select pg_temp.t('WORK','logging a call moves a new lead to contacted', $q$select public.crm_log((select v from ids where k='k1'),'call','Called, wants a quote by Friday')$q$, true);
select pg_temp.v('WORK','now contacted', $q$select status from public.leads where id=(select v from ids where k='k1')$q$, 'contacted');
select pg_temp.t('WORK','an empty activity is refused', $q$select public.crm_log((select v from ids where k='k1'),'call',' ')$q$, false);
select pg_temp.t('WORK','an unknown activity is refused', $q$select public.crm_log((select v from ids where k='k1'),'fax','sent')$q$, false);
select pg_temp.t('WORK','setting the next step and when', $q$select public.crm_next((select v from ids where k='k1'),'Send the quote',now() - interval '2 hours')$q$, true);
select pg_temp.t('WORK','a next step long in the past is refused', $q$select public.crm_next((select v from ids where k='k1'),'Too late',now() - interval '3 days')$q$, false);
select pg_temp.t('WORK','a next step without a time is refused', $q$select public.crm_next((select v from ids where k='k1'),'Some day',null)$q$, false);
select pg_temp.v('WORK','an overdue next step is flagged', $q$select (public.crm_get((select v from ids where k='k1'))->'lead'->>'overdue')$q$, 'true');
select pg_temp.t('WORK','linking to an existing client and business', $q$select public.crm_link((select v from ids where k='k1'),'00000000-0000-0000-0000-0000000000c1',9601)$q$, true);
select pg_temp.v('WORK','the link shows the names', $q$select (public.crm_get((select v from ids where k='k1'))->'lead'->>'client')||'|'||(public.crm_get((select v from ids where k='k1'))->'lead'->>'organization')$q$, 'Acme Bakery|Acme Bakery Ltd');
select pg_temp.t('WORK','a staff account is not a client to link', $q$select public.crm_link((select v from ids where k='k1'),'00000000-0000-0000-0000-000000000f12',null)$q$, false);
reset role;

-- ---------- TEAM ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000f12');
select pg_temp.t('TEAM','someone else''s lead cannot be edited', $q$select public.crm_update((select v from ids where k='k1'),'{"value_cents":"1"}'::jsonb)$q$, false);
select pg_temp.t('TEAM','or logged on', $q$select public.crm_log((select v from ids where k='k1'),'call','sneaky')$q$, false);
select pg_temp.t('TEAM','or moved along', $q$select public.crm_stage((select v from ids where k='k1'),'won',null)$q$, false);
select pg_temp.t('TEAM','or taken', $q$select public.crm_assign((select v from ids where k='k1'),'00000000-0000-0000-0000-000000000f12')$q$, false);
select pg_temp.v('TEAM','they see it but cannot edit it', $q$select (public.crm_get((select v from ids where k='k1'))->>'can_edit')$q$, 'false');
select pg_temp.t('TEAM','an unassigned website lead can be taken', $q$select public.crm_assign((select v from ids where k='w1'),'00000000-0000-0000-0000-000000000f12')$q$, true);
select pg_temp.t('TEAM','but not given to a colleague', $q$select public.crm_assign((select v from ids where k='w3'),'00000000-0000-0000-0000-000000000f11')$q$, false);
select pg_temp.t('TEAM','they can hand their own lead back', $q$select public.crm_assign((select v from ids where k='w1'),null)$q$, true);
select pg_temp.t('TEAM','and take it again', $q$select public.crm_assign((select v from ids where k='w1'),'00000000-0000-0000-0000-000000000f12')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000f14');
select pg_temp.t('TEAM','a CRM manager moves a lead to a colleague', $q$select public.crm_assign((select v from ids where k='k1'),'00000000-0000-0000-0000-000000000f12')$q$, true);
select pg_temp.t('TEAM','not to staff without consultation work', $q$select public.crm_assign((select v from ids where k='w3'),'00000000-0000-0000-0000-000000000f15')$q$, false);
select pg_temp.t('TEAM','not to someone suspended', $q$select public.crm_assign((select v from ids where k='w3'),'00000000-0000-0000-0000-000000000f19')$q$, false);
select pg_temp.t('TEAM','not to a client', $q$select public.crm_assign((select v from ids where k='w3'),'00000000-0000-0000-0000-0000000000c1')$q$, false);
select pg_temp.t('TEAM','to someone who has it through their position', $q$select public.crm_assign((select v from ids where k='w3'),'00000000-0000-0000-0000-000000000f16')$q$, true);
select pg_temp.t('TEAM','the same person again is refused', $q$select public.crm_assign((select v from ids where k='w3'),'00000000-0000-0000-0000-000000000f16')$q$, false);
reset role;
select pg_temp.v('TEAM','hand-overs record from and to', $q$select string_agg(coalesce(p1.name,'nobody')||'>'||coalesce(p2.name,'nobody'), ',' order by e.at, e.id) from public.lead_events e left join public.profiles p1 on p1.id=(e.detail->>'from')::uuid left join public.profiles p2 on p2.id=(e.detail->>'to')::uuid where e.lead_id=(select v from ids where k='w1') and e.kind='assigned'$q$, 'nobody>S2,S2>nobody,nobody>S2');
select pg_temp.as_user('00000000-0000-0000-0000-000000000f11');
select pg_temp.t('TEAM','the old owner can no longer work the moved lead', $q$select public.crm_log((select v from ids where k='k1'),'note','still mine?')$q$, false);
reset role;

-- ---------- STAGE ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000f12');
select pg_temp.t('STAGE','meeting booked', $q$select public.crm_stage((select v from ids where k='k1'),'call_booked',null)$q$, true);
select pg_temp.t('STAGE','the same stage again is refused', $q$select public.crm_stage((select v from ids where k='k1'),'call_booked',null)$q$, false);
select pg_temp.t('STAGE','an unknown stage is refused', $q$select public.crm_stage((select v from ids where k='k1'),'paid',null)$q$, false);
select pg_temp.t('STAGE','proposal sent', $q$select public.crm_stage((select v from ids where k='k1'),'audit_sent',null)$q$, true);
select pg_temp.t('STAGE','won', $q$select public.crm_stage((select v from ids where k='k1'),'won','Signed the quote')$q$, true);
select pg_temp.v('STAGE','winning clears the next step', $q$select coalesce(next_step,'none') from public.leads where id=(select v from ids where k='k1')$q$, 'none');
select pg_temp.t('STAGE','a won lead has no next step', $q$select public.crm_next((select v from ids where k='k1'),'Upsell',now() + interval '1 day')$q$, false);
select pg_temp.t('STAGE','losing without a reason is refused', $q$select public.crm_stage((select v from ids where k='w1'),'lost','')$q$, false);
select pg_temp.t('STAGE','losing with a reason', $q$select public.crm_stage((select v from ids where k='w1'),'lost','Price too high')$q$, true);
select pg_temp.v('STAGE','the reason is kept', $q$select lost_reason from public.leads where id=(select v from ids where k='w1')$q$, 'Price too high');
select pg_temp.t('STAGE','sales staff cannot reopen a lost lead', $q$select public.crm_stage((select v from ids where k='w1'),'contacted',null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000f14');
select pg_temp.t('STAGE','a CRM manager can reopen it', $q$select public.crm_stage((select v from ids where k='w1'),'contacted','They came back')$q$, true);
select pg_temp.v('STAGE','reopening clears the lost reason', $q$select coalesce(lost_reason,'none')||'|'||status from public.leads where id=(select v from ids where k='w1')$q$, 'none|contacted');
select pg_temp.t('STAGE','and loses it again', $q$select public.crm_stage((select v from ids where k='w1'),'lost','Went with a cheaper agency')$q$, true);
reset role;
select pg_temp.v('STAGE','stage changes keep from, to and the reason', $q$select string_agg((e.detail->>'from')||'>'||(e.detail->>'to')||coalesce(':'||e.note,''), ',' order by e.at, e.id) from public.lead_events e where e.lead_id=(select v from ids where k='k1') and e.kind='stage'$q$,
  'new>contacted,contacted>call_booked,call_booked>audit_sent,audit_sent>won:Signed the quote');

-- ---------- LIST ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000f13');
select pg_temp.v('LIST','a viewer sees the open leads', $q$select json_array_length(public.crm_list('open',null,null))::text$q$, '2');
select pg_temp.v('LIST','won leads', $q$select (public.crm_list('won',null,null)->0->>'name')$q$, 'Yaw Boateng');
select pg_temp.v('LIST','lost leads', $q$select (public.crm_list('lost',null,null)->0->>'lost_reason')$q$, 'Went with a cheaper agency');
select pg_temp.v('LIST','search finds by company', $q$select json_array_length(public.crm_list('all',null,'boateng'))::text$q$, '1');
select pg_temp.v('LIST','search finds by what they asked for', $q$select (public.crm_list('all',null,'BAKERY')->0->>'name')$q$, 'Ama Mensah');
select pg_temp.v('LIST','a stage filter', $q$select json_array_length(public.crm_list('open','contacted',null))::text$q$, '1');
select pg_temp.t('LIST','an unknown view is refused', $q$select public.crm_list('secret',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000f16');
select pg_temp.v('LIST','mine', $q$select (public.crm_list('mine',null,null)->0->>'name')$q$, 'Esi');
select pg_temp.as_user('00000000-0000-0000-0000-000000000f14');
select pg_temp.t('LIST','a follow-up due', $q$select public.crm_next((select v from ids where k='w2'),'Call back',now() + interval '1 minute')$q$, true);
select pg_temp.v('LIST','follow-ups due today', $q$select (public.crm_list('followups',null,null)->0->>'next_step')$q$, 'Call back');
select pg_temp.v('LIST','unassigned', $q$select (public.crm_list('unassigned',null,null)->0->>'name')$q$, 'Kofi');
select pg_temp.v('LIST','figures: open, unassigned, won, lost, win rate', $q$select concat_ws('|',s->>'open',s->>'unassigned',s->>'won',s->>'lost',s->>'win_rate',s->>'due_today') from (select public.crm_stats(30)::jsonb s) x$q$, '2|1|1|1|50|1');
select pg_temp.v('LIST','won value', $q$select (public.crm_stats(30)->'won_value'->0->>'value_cents')$q$, '2000000');
select pg_temp.v('LIST','lost reasons', $q$select (public.crm_stats(30)->'lost_reasons'->0->>'reason')$q$, 'Went with a cheaper agency');
select pg_temp.v('LIST','where leads came from', $q$select (public.crm_stats(30)->'sources')::jsonb::text$q$, '{"phone": 1, "website": 2, "prototype": 1}');
select pg_temp.v('LIST','earlier requests from the same number', $q$select json_array_length(public.crm_get((select v from ids where k='w1'))->'earlier')::text$q$, '0');
select pg_temp.v('LIST','people a lead can go to: the owner, sales staff and the position holder', $q$select string_agg(o->>'name', ',' order by o->>'name') from json_array_elements(public.crm_people()->'owners') o where o->>'name' in ('Owner','S1','S2','S3','S4','S5','S6','S9')$q$, 'Owner,S1,S2,S4,S6');
reset role;

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000f13');
select pg_temp.t('ACC','a viewer cannot add leads', $q$select public.crm_create('{"name":"View Only","whatsapp":"+233201119999","message":"hello"}'::jsonb)$q$, false);
select pg_temp.t('ACC','or log on them', $q$select public.crm_log((select v from ids where k='w3'),'note','hi')$q$, false);
select pg_temp.t('ACC','or take them', $q$select public.crm_assign((select v from ids where k='w2'),'00000000-0000-0000-0000-000000000f13')$q$, false);
select pg_temp.v('ACC','but can read the history', $q$select (count(*) > 0)::text from public.lead_events$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000f15');
select pg_temp.t('ACC','staff without consultation access cannot list', $q$select public.crm_list('open',null,null)$q$, false);
select pg_temp.v('ACC','or read the history', $q$select count(*)::text from public.lead_events$q$, '0');
select pg_temp.t('ACC','or see the figures', $q$select public.crm_stats(30)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000f19');
select pg_temp.t('ACC','a suspended salesperson cannot list', $q$select public.crm_list('open',null,null)$q$, false);
select pg_temp.t('ACC','or work a lead', $q$select public.crm_log((select v from ids where k='w2'),'note','hi')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client cannot use the CRM', $q$select public.crm_get((select v from ids where k='k1'))$q$, false);
select pg_temp.v('ACC','or read lead history', $q$select count(*)::text from public.lead_events$q$, '0');
select pg_temp.as_anon();
select pg_temp.t('ACC','a visitor cannot call the CRM', $q$select public.crm_list('open',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000f14');
select pg_temp.t('ACC','even a manager cannot write history directly', $q$insert into public.lead_events (lead_id,kind,note) values ((select v from ids where k='w2'),'note','fake')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('ACC','the owner can work any lead', $q$select public.crm_log((select v from ids where k='w3'),'whatsapp','Sent the deposit invoice')$q$, true);
select pg_temp.v('ACC','the owner can do everything', $q$select public.crm_who()::jsonb - 'me' #>> '{}'$q$, '{"view": true, "work": true, "owner": true, "manage": true}');

-- ---------- HIST ----------
reset role;
select pg_temp.t('HIST','history cannot be edited even by the database owner', $q$update public.lead_events set note='x'$q$, false);
select pg_temp.t('HIST','or deleted', $q$delete from public.lead_events$q$, false);
select pg_temp.v('HIST','the full history of the phone lead', $q$select pg_temp.ev((select v from ids where k='k1'))$q$,
  'created@S1,assigned@S1,edited@S1,note@S1,call@S1,stage@S1,next_step@S1,linked@S1,assigned@S4,stage@S2,stage@S2,stage@S2');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
