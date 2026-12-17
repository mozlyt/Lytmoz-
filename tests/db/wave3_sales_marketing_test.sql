-- Wave 3 (release audit 17 Dec 2026): App 18 CRM and Apps 58–63 Sales & marketing.
-- Run on a private copy of live after the seven Wave 3 migrations. Everything is rolled back.
-- Areas: PUBLIC the lytmoz.com consultation form keeps working, OWNER the owner is never locked out (audit B1),
-- PERM each action needs its own permission, SYNC assigned work reaches the person (notification + My Day),
-- OUT staff without a permission, clients and anonymous visitors are refused, TBL no direct table access,
-- KEY permission keys follow the live naming rule and are registered to their apps.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','staff@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Ama Staff','staff@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000b1','active'),('00000000-0000-0000-0000-0000000000b2','active') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('consultations.manage','00000000-0000-0000-0000-0000000000b1','test'),('emailmarketing.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('content.manage','00000000-0000-0000-0000-0000000000b1','test'),('marketingautomation.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('events.manage','00000000-0000-0000-0000-0000000000b1','test'),('surveys.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('loyalty.manage','00000000-0000-0000-0000-0000000000b1','test'),('surveys.respond','00000000-0000-0000-0000-0000000000b2','test'),
 ('loyalty.redeem','00000000-0000-0000-0000-0000000000b2','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- t: run q; ok_ true = must succeed, false = must be refused
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
-- eq: q must return want
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;



-- ---------- App 18 CRM ----------
insert into public.leads(name,whatsapp,website,message,status) values ('Wave3 Prospect','0240000000','prospect.test','Needs a new website','new');
select pg_temp.eq('PUBLIC','18: a public consultation request gets a CRM record automatically', $q$select stage from public.crm_lead_details d join public.leads l on l.id=d.lead_id where l.name='Wave3 Prospect'$q$, 'new_prospect');
select pg_temp.me(); insert into v values ('lead', (select id::text from public.leads where name='Wave3 Prospect'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','18: owner opens the CRM', $q$select count(*)::text from public.crm_leads_list(null,null,null)$q$, true);
select pg_temp.t('OWNER','18: owner sees who leads can be assigned to', $q$select string_agg(name,',' order by name) from public.crm_team()$q$, true);
select pg_temp.eq('SYNC','18: only people with CRM access can be assigned', $q$select string_agg(name,',' order by name) from public.crm_team() where name in ('Owner','Mana Manager','Ama Staff')$q$, 'Mana Manager,Owner');
select pg_temp.t('PERM','18: a lead cannot go to someone without CRM access', $q$select public.crm_lead_update((select val::bigint from v where k='lead'),'contacted','00000000-0000-0000-0000-0000000000b2','website',null,null,null,null)::text$q$, false);
select pg_temp.t('SYNC','18: owner assigns the lead to the manager with a follow-up', $q$select public.crm_lead_update((select val::bigint from v where k='lead'),'contacted','00000000-0000-0000-0000-0000000000b1','website','Call to scope the site',now()+interval '1 hour',null,null)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SYNC','18: the manager is notified, with a link to the CRM', $q$select title||'|'||link||'|'||source_app from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='CRM' order by id desc limit 1$q$, 'Lead assigned to you|leads|CRM');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SYNC','18: the follow-up shows in the managers My Day', $q$select (public.my_day()->'counts'->>'leads')||'|'||(select count(*) from jsonb_array_elements(public.my_day()->'next') x where x->>'kind'='Lead follow-up' and x->>'link'='leads')$q$, '1|1');
select pg_temp.t('PERM','18: the manager qualifies the lead', $q$select public.crm_lead_update((select val::bigint from v where k='lead'),'qualified',auth.uid(),'referral','Prepare proposal',now()+interval '1 day','Decision maker identified',null)::text$q$, true);
select pg_temp.eq('PERM','18: stage and owner are saved', $q$select stage||'|'||(assigned_to=auth.uid())::text from public.crm_leads_list(null,null,null) where name='Wave3 Prospect'$q$, 'qualified|true');
select pg_temp.t('PERM','18: a lost lead needs a reason', $q$select public.crm_lead_update((select val::bigint from v where k='lead'),'lost',auth.uid(),'referral',null,null,null,null)::text$q$, false);
select pg_temp.t('PERM','18: the manager adds a note', $q$select public.crm_lead_note((select val::bigint from v where k='lead'),'Discovery call booked.')::text$q$, true);
select pg_temp.eq('PERM','18: the note is in the activity history', $q$select count(*)::text from public.crm_lead_notes((select val::bigint from v where k='lead')) where activity_type='note'$q$, '1');
select pg_temp.me();
select pg_temp.eq('SYNC','18: assigning to yourself sends no notification', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='CRM'$q$, '1');
update public.leads set status='won' where name='Wave3 Prospect';
select pg_temp.eq('PUBLIC','18: the older consultation status still syncs into the CRM', $q$select stage from public.crm_lead_details where lead_id=(select val::bigint from v where k='lead')$q$, 'won');
alter table public.crm_lead_details add constraint test_block check (stage <> 'nurture') not valid;
insert into public.leads(name,whatsapp,website,message,status) values ('Wave3 Second','0240000001',null,'Hello','new');
update public.leads set status='lost' where name='Wave3 Second';
select pg_temp.eq('PUBLIC','18: a CRM failure never blocks the public form or the older status update', $q$select count(*)::text from public.leads where name='Wave3 Second' and status='lost'$q$, '1');
alter table public.crm_lead_details drop constraint test_block;
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','18: staff without CRM access are refused', $q$select count(*)::text from public.crm_leads_list(null,null,null)$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','18: a client is refused', $q$select count(*)::text from public.crm_leads_list(null,null,null)$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','18: an anonymous visitor is refused', $q$select count(*)::text from public.crm_leads_list(null,null,null)$q$, false);
select pg_temp.me();

-- ---------- App 58 Email Marketing ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','58: owner opens Email Marketing', $q$select public.email_marketing_context()::text$q$, true);
select pg_temp.t('OWNER','58: owner records a subscribed contact with consent evidence', $q$select public.email_marketing_contact_save(null,'ama@example.com','Ama',array['vip'],'subscribed','Website form',now())::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','58: a subscriber without consent evidence is refused', $q$select public.email_marketing_contact_save(null,'kofi@example.com','Kofi',array[]::text[],'subscribed',null,null)::text$q$, false);
select pg_temp.t('PERM','58: manager drafts a campaign', $q$select public.email_marketing_campaign_save(null,'December offer','Save this month','',  'Hello','vip','ready')::text$q$, true);
select pg_temp.eq('PERM','58: only consenting contacts count toward the audience', $q$select (x->>'eligible_count') from jsonb_array_elements(public.email_marketing_context()->'campaigns') x where x->>'name'='December offer'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','58: staff without an Email Marketing permission are refused', $q$select public.email_marketing_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','58: an anonymous visitor is refused', $q$select public.email_marketing_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 59 Social Media ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','59: owner adds a channel', $q$select public.social_media_channel_save(null,'Instagram','Lytmoz','@lytmoz','https://instagram.com/lytmoz','active')::text$q$, true);
select pg_temp.me(); insert into v values ('ch', (select id::text from public.social_media_channels where channel_name='Lytmoz'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','59: manager with content.manage plans a post', $q$select public.social_media_post_save(null,'Launch',(select val::bigint from v where k='ch'),'We are live','image',now()+interval '2 days','scheduled',null)::text$q$, true);
select pg_temp.t('PERM','59: a scheduled post needs a date', $q$select public.social_media_post_save(null,'No date',(select val::bigint from v where k='ch'),'Hi','text',null,'scheduled',null)::text$q$, false);
select pg_temp.t('PERM','59: the manager opens the app', $q$select public.social_media_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','59: staff without a content permission are refused', $q$select public.social_media_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','59: an anonymous visitor is refused', $q$select public.social_media_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 60 Marketing Automation ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','60: owner designs a journey', $q$select public.marketing_automation_journey_save(null,'Welcome','New subscribers','contact_subscribed',null,'[{"type":"wait","value":"1 day"},{"type":"prepare_email","value":"Welcome email"}]'::jsonb,'testing')::text$q$, true);
select pg_temp.me(); insert into v values ('jr', (select id::text from public.marketing_automation_journeys where name='Welcome'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','60: manager runs a simulation (nothing is sent)', $q$select public.marketing_automation_simulate((select val::bigint from v where k='jr'),'{}'::jsonb)::text$q$, true);
select pg_temp.t('PERM','60: unsupported steps are refused', $q$select public.marketing_automation_journey_save(null,'Bad','','manual',null,'[{"type":"send_sms","value":"x"}]'::jsonb,'draft')::text$q$, false);
select pg_temp.t('PERM','60: the manager opens the app', $q$select public.marketing_automation_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','60: staff without a Marketing Automation permission are refused', $q$select public.marketing_automation_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','60: an anonymous visitor is refused', $q$select public.marketing_automation_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 61 Events ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','61: owner creates an event', $q$select public.events_event_save(null,'Open day','',now()+interval '3 days',now()+interval '3 days 4 hours','Accra','published')::text$q$, true);
select pg_temp.me(); insert into v values ('ev', (select id::text from public.hq_events where name='Open day'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','61: manager registers an attendee', $q$select public.events_attendee_save((select val::bigint from v where k='ev'),'Esi Mensah','esi@example.com',null)::text$q$, true);
select pg_temp.t('PERM','61: an event cannot end before it starts', $q$select public.events_event_save(null,'Bad','',now()+interval '2 days',now()+interval '1 day',null,'draft')::text$q$, false);
select pg_temp.t('PERM','61: the manager opens the app', $q$select public.events_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','61: staff without an Events permission are refused', $q$select public.events_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','61: an anonymous visitor is refused', $q$select public.events_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 62 Surveys & Feedback ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','62: owner opens Surveys & Feedback', $q$select public.surveys_context()::text$q$, true);
select pg_temp.t('OWNER','62: owner builds an active survey', $q$select public.surveys_survey_save(null,'Service check','','[{"prompt":"How was the service?"}]'::jsonb,'active')::text$q$, true);
select pg_temp.me(); insert into v values ('sv', (select id::text from public.hq_surveys where title='Service check'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','62: staff with surveys.respond record a response', $q$select public.surveys_response_save((select val::bigint from v where k='sv'),'Kwame',null,'{"How was the service?":"Great"}'::jsonb,5::smallint,'')::text$q$, true);
select pg_temp.t('PERM','62: a responder opens the app', $q$select public.surveys_context()::text$q$, true);
select pg_temp.eq('PERM','62: a responder does not see response details', $q$select jsonb_array_length(public.surveys_context()->'responses')::text$q$, '0');
select pg_temp.t('PERM','62: a responder cannot build surveys', $q$select public.surveys_survey_save(null,'Mine','','[{"prompt":"Hi there"}]'::jsonb,'draft')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','62: a client is refused', $q$select public.surveys_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','62: an anonymous visitor is refused', $q$select public.surveys_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 63 Loyalty & Gift Cards ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','63: owner issues a gift card', $q$select public.loyalty_giftcard_issue('GC-001','GHS',200,'Ama')::text$q$, true);
select pg_temp.me(); insert into v values ('gc', (select id::text from public.hq_gift_cards where reference='GC-001'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','63: manager opens Loyalty & Gift Cards with balances and history', $q$select (public.loyalty_context()->'stats'->>'card_balance')||'|'||jsonb_array_length(public.loyalty_context()->'ledger')$q$, true);
select pg_temp.t('PERM','63: manager registers a member', $q$select public.loyalty_member_save('Yaw Boateng',null,'0240000002')::text$q$, true);
select pg_temp.me(); insert into v values ('mb', (select id::text from public.hq_loyalty_members where name='Yaw Boateng'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','63: points can never go below zero', $q$select public.loyalty_points_adjust((select val::bigint from v where k='mb'),-10,'Correction')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','63: staff with loyalty.redeem open the app', $q$select public.loyalty_context()::text$q$, true);
select pg_temp.t('PERM','63: staff with loyalty.redeem redeem part of a card', $q$select public.loyalty_giftcard_redeem((select val::bigint from v where k='gc'),50,'Order 12')::text$q$, true);
select pg_temp.t('PERM','63: a redemption cannot exceed the balance', $q$select public.loyalty_giftcard_redeem((select val::bigint from v where k='gc'),500,'Order 13')::text$q$, false);
select pg_temp.t('PERM','63: a redeemer cannot issue gift cards', $q$select public.loyalty_giftcard_issue('GC-002','GHS',100,null)::text$q$, false);
select pg_temp.me();
select pg_temp.t('TBL','63: the gift-card ledger cannot be edited', $q$update public.hq_giftcard_ledger set amount=999 where kind='issue' returning id::text$q$, false);
select pg_temp.eq('PERM','63: the card balance is the issue minus the redemption', $q$select (x->>'balance') from jsonb_array_elements(public.loyalty_context()->'cards') x where x->>'reference'='GC-001'$q$, '150.00');
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','63: an anonymous visitor is refused', $q$select public.loyalty_context()::text$q$, false);
select pg_temp.me();

-- ---------- keys and grants ----------
select pg_temp.eq('KEY','all permission keys for these apps follow the live naming rule', $q$select count(*)::text from public.org_permissions where app_no in (18,58,59,60,61,62,63) and key !~ '^[a-z_]+\.[a-z_]+$'$q$, '0');
select pg_temp.eq('KEY','permission keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (18,58,59,60,61,62,63)$q$, '18:consultations.manage:normal,18:consultations.view:normal,58:emailmarketing.manage:normal,58:emailmarketing.view:normal,59:content.manage:normal,59:content.view:normal,60:marketingautomation.manage:normal,60:marketingautomation.view:normal,61:events.manage:normal,61:events.view:normal,62:surveys.manage:normal,62:surveys.respond:normal,62:surveys.view:normal,63:loyalty.manage:sensitive,63:loyalty.redeem:sensitive,63:loyalty.view:normal');
select pg_temp.eq('KEY','no duplicate social media key was created', $q$select count(*)::text from public.org_permissions where key like 'socialmedia.%'$q$, '0');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(crm_|email_marketing_|social_media_|marketing_automation_|events_|surveys_|loyalty_|hq_event|hq_survey|hq_loyalty)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','no trigger function can be called directly by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prorettype='trigger'::regtype and p.proname ~ '^(crm_|email_marketing_|social_media_|marketing_automation_|hq_event|hq_survey|hq_loyalty)' and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('TBL','a manager cannot read the CRM table directly', $q$select count(*)::text from public.crm_lead_details$q$, false);
select pg_temp.t('TBL','a manager cannot read gift cards directly', $q$select count(*)::text from public.hq_gift_cards$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;
