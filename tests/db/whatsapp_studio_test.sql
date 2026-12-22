-- Apps 41 WhatsApp and 52 Studio (migration 20261222070000). Rolled back at the end.
-- Run as the database admin after the migration (nothing is kept). Uses the owner, one active staff member without
-- WhatsApp or Studio rights, and one client. Areas: WA the WhatsApp log; ACCESS who may use it; GOV the app switch;
-- STUDIO the read-only view; KEEP the log is kept and the tables stay closed.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.anon_() returns void language plpgsql as $$ begin execute 'reset role'; perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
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
insert into v select 'client', id::text from public.profiles where role='client' order by created_at limit 1;
-- a client with no active staff row, for the access checks
insert into v select 'cl', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
-- a staff member who holds no WhatsApp or Studio rights
insert into v select 'st', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'whatsapp.log')
   and not public.has_permission_for(s.profile_id,'studio.view') order by s.added_at limit 1;
select pg_temp.eq('SETUP','a staff member without the rights exists', 'select (pg_temp.g(''st'') is not null)::text', 'true');
select pg_temp.eq('SETUP','a client exists', 'select (pg_temp.g(''client'') is not null)::text', 'true');
select pg_temp.eq('SETUP','a client without a staff role exists', 'select (pg_temp.g(''cl'') is not null)::text', 'true');
select pg_temp.eq('SETUP','a client without a staff role exists', 'select (pg_temp.g(''cl'') is not null)::text', 'true');
select pg_temp.eq('SETUP','numbers become WhatsApp digits', $q$select public.wa_digits('+233 53 872 9743')||' '||public.wa_digits('0538729743')$q$, '233538729743 233538729743');

-- ---------- WA ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('WA','owner opens the WhatsApp log', $q$select public.whatsapp_context(null)->>'owner'$q$, true);
select pg_temp.t('WA','owner logs a message sent to a client', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'sent','+233 53 872 9743','Sent the website preview link and asked for feedback.',now()-interval '1 hour')::text$q$, true, 'w1');
select pg_temp.eq('WA','the number is kept as digits only', $q$select public.whatsapp_context(pg_temp.g('client')::uuid)->'log'->0->>'phone'$q$, '233538729743');
select pg_temp.t('WA','a number that is too short is refused', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'sent','12345','x',null)::text$q$, false);
select pg_temp.t('WA','an empty message is refused', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'sent','233538729743','   ',null)::text$q$, false);
select pg_temp.t('WA','a time in the future is refused', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'received','233538729743','x',now()+interval '1 day')::text$q$, false);
select pg_temp.t('WA','a direction other than sent or received is refused', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'forwarded','233538729743','x',null)::text$q$, false);
select pg_temp.t('WA','someone who is not a client is refused', $q$select public.whatsapp_log_add(pg_temp.g('st')::uuid,'sent','233538729743','x',null)::text$q$, false);

-- ---------- ACCESS ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','staff without whatsapp.log cannot open the log', $q$select public.whatsapp_context(null)->>'me'$q$, false);
select pg_temp.t('ACCESS','staff without whatsapp.log cannot log', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'received','233538729743','x',null)::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('whatsapp.log',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','with whatsapp.log, staff log a reply from the client', $q$select public.whatsapp_log_add(pg_temp.g('client')::uuid,'received','233538729743','They like the preview and want the logo bigger.',null)::text$q$, true, 'w2');
select pg_temp.eq('ACCESS','the client shows two logged conversations', $q$select (select x->>'logged' from jsonb_array_elements(public.whatsapp_context(null)->'clients') x where (x->>'id')=pg_temp.g('client'))$q$, '2');
select pg_temp.eq('ACCESS','the client''s log lists the newest first', $q$select public.whatsapp_context(pg_temp.g('client')::uuid)->'log'->0->>'direction'$q$, 'received');
select pg_temp.t('ACCESS','staff cannot void someone else''s entry', $q$select public.whatsapp_log_void(pg_temp.g('w1')::bigint,'wrong client')::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('WA','voiding needs a reason', $q$select public.whatsapp_log_void(pg_temp.g('w1')::bigint,'')::text$q$, false);
select pg_temp.t('WA','owner voids their entry with a reason', $q$select public.whatsapp_log_void(pg_temp.g('w1')::bigint,'Logged for the wrong client')::text$q$, true);
select pg_temp.eq('WA','a voided entry no longer counts', $q$select (select x->>'logged' from jsonb_array_elements(public.whatsapp_context(null)->'clients') x where (x->>'id')=pg_temp.g('client'))$q$, '1');
select pg_temp.t('WA','a voided entry cannot be voided again', $q$select public.whatsapp_log_void(pg_temp.g('w1')::bigint,'again')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('WA','voiding is written to the security log', $q$select count(*)::text from public.gov_security_events where event='whatsapp_log.voided' and scope->>'entry_id'=pg_temp.g('w1')$q$, '1');

-- ---------- GOV: switching WhatsApp off in Governance ----------
update public.gov_applications set is_enabled=false where app_no=41;
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('GOV','staff cannot open WhatsApp while it is switched off', $q$select public.whatsapp_context(null)->>'me'$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('GOV','the owner still can', $q$select public.whatsapp_context(null)->>'me'$q$, true);
select pg_temp.me();
update public.gov_applications set is_enabled=true where app_no=41;

-- ---------- STUDIO ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('STUDIO','owner opens Studio', $q$select public.studio_context()->>'owner'$q$, true);
select pg_temp.eq('STUDIO','HQ figures are listed', $q$select jsonb_array_length(public.studio_context()->'hq')::text$q$, '10');
select pg_temp.me();
insert into v select 'clients', count(*)::text from public.profiles where role='client';
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('STUDIO','the client count matches HQ', $q$select (select x->>'value' from jsonb_array_elements(public.studio_context()->'hq') x where x->>'key'='clients')$q$, (select val from v where k='clients'));
select pg_temp.eq('STUDIO','MOZLYT is listed as a connected business', $q$select (select x->>'name' from jsonb_array_elements(public.studio_context()->'businesses') x where x->>'key'='mozlyt')$q$, 'MOZLYT');
select pg_temp.eq('STUDIO','the owner sees MOZLYT''s parts', $q$select (select (jsonb_array_length(x->'parts')>0)::text from jsonb_array_elements(public.studio_context()->'businesses') x where x->>'key'='mozlyt')$q$, 'true');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('STUDIO','staff without studio.view cannot open Studio', $q$select public.studio_context()->>'owner'$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('studio.view',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('STUDIO','with studio.view, staff open Studio', $q$select public.studio_context()->>'owner'$q$, true);
select pg_temp.me();
update public.gov_applications set is_enabled=false where app_no=52;
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('GOV','staff cannot open Studio while it is switched off', $q$select public.studio_context()->>'owner'$q$, false);
select pg_temp.me();
update public.gov_applications set is_enabled=true where app_no=52;
select pg_temp.as_(pg_temp.g('cl'));
select pg_temp.t('STUDIO','a client cannot open Studio', $q$select public.studio_context()->>'owner'$q$, false);
select pg_temp.t('ACCESS','a client cannot open the WhatsApp log', $q$select public.whatsapp_context(null)->>'me'$q$, false);
select pg_temp.me();
select pg_temp.eq('STUDIO','Studio has no way to change a business: no Studio function calls a door action', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('st_can','studio_context') and p.prosrc ~* '(insert|update|delete|bz_ticket|bz_record|wr_sync)'$q$, '0');

-- ---------- KEEP: the log cannot be rewritten, even by the database admin ----------
select pg_temp.t('KEEP','a logged conversation cannot be changed', $q$update public.hq_whatsapp_log set summary='changed' where id=pg_temp.g('w2')::bigint returning id::text$q$, false);
select pg_temp.t('KEEP','a logged conversation cannot be deleted', $q$delete from public.hq_whatsapp_log where id=pg_temp.g('w2')::bigint returning id::text$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEEP','signed-in users cannot read the table directly', $q$select count(*)::text from public.hq_whatsapp_log$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEEP','visitors cannot call the WhatsApp log', $q$select public.whatsapp_context(null)->>'me'$q$, false);
select pg_temp.t('KEEP','visitors cannot call Studio', $q$select public.studio_context()->>'owner'$q$, false);

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
