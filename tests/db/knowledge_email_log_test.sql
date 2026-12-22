-- Apps 44 Knowledge and 42 Live Chat email log (migration 20261222060000). Rolled back at the end.
-- Run as the database admin after the migration (nothing is kept). Uses the owner, one active staff member without
-- Knowledge or email rights, and one client. Areas: KB the knowledge base; ACCESS who may read, write and manage;
-- SEARCH finding articles; GOV the app switch in Governance; EMAIL the email log; KEEP history and log are kept.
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
-- a staff member who holds no Knowledge or email rights
insert into v select 'st', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'kb.write') and not public.has_permission_for(s.profile_id,'kb.manage')
   and not public.has_permission_for(s.profile_id,'email.log') order by s.added_at limit 1;
select pg_temp.eq('SETUP','a staff member without the rights exists', 'select (pg_temp.g(''st'') is not null)::text', 'true');
select pg_temp.eq('SETUP','a client exists', 'select (pg_temp.g(''client'') is not null)::text', 'true');

-- ---------- KB ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('KB','owner adds a category', $q$select public.kb_category_add('Client care')::text$q$, true, 'cat');
select pg_temp.t('KB','duplicate category refused', $q$select public.kb_category_add('client care')::text$q$, false);
select pg_temp.t('KB','owner writes a draft', $q$select public.kb_article_save(null,'How refunds work','Refunds are paid back to the card within five days.'||chr(10)||chr(10)||'Ask the client for the receipt number.',pg_temp.g('cat')::bigint,array['Refund','billing','refund'])::text$q$, true, 'a1');
select pg_temp.eq('KB','tags are cleaned and kept once', $q$select string_agg(t,',') from jsonb_array_elements_text(public.kb_article_get(pg_temp.g('a1')::bigint)->'tags') t$q$, 'refund,billing');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('ACCESS','staff do not see a draft in the list', $q$select count(*)::text from jsonb_array_elements(public.kb_context()->'articles') x where (x->>'id')=pg_temp.g('a1')$q$, '0');
select pg_temp.t('ACCESS','staff cannot open a draft', $q$select public.kb_article_get(pg_temp.g('a1')::bigint)->>'title'$q$, false);
select pg_temp.t('ACCESS','staff without kb.write cannot write', $q$select public.kb_article_save(null,'Mine','text',null,null)::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('KB','owner publishes it', $q$select public.kb_article_move(pg_temp.g('a1')::bigint,'published','')$q$, true);
select pg_temp.t('KB','owner pins it', $q$select public.kb_article_pin(pg_temp.g('a1')::bigint,true)::text$q$, true);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('ACCESS','staff now see it, pinned', $q$select (select x->>'pinned' from jsonb_array_elements(public.kb_context()->'articles') x where (x->>'id')=pg_temp.g('a1'))$q$, 'true');
select pg_temp.eq('ACCESS','staff can read it', $q$select public.kb_article_get(pg_temp.g('a1')::bigint)->>'title'$q$, 'How refunds work');
select pg_temp.eq('ACCESS','readers do not get the edit history', $q$select jsonb_array_length(public.kb_article_get(pg_temp.g('a1')::bigint)->'history')::text$q$, '0');
select pg_temp.t('ACCESS','staff cannot pin', $q$select public.kb_article_pin(pg_temp.g('a1')::bigint,false)::text$q$, false);
select pg_temp.t('ACCESS','staff cannot unpublish', $q$select public.kb_article_move(pg_temp.g('a1')::bigint,'draft','not mine')$q$, false);
select pg_temp.eq('SEARCH','finds it by a word in the text', $q$select (public.kb_search('receipt')->0->>'title')$q$, 'How refunds work');
select pg_temp.eq('SEARCH','finds it by part of the title', $q$select (public.kb_search('refun')->0->>'title')$q$, 'How refunds work');
select pg_temp.eq('SEARCH','finds it by a tag', $q$select (public.kb_search('billing')->0->>'title')$q$, 'How refunds work');
select pg_temp.eq('SEARCH','shows a snippet with the word marked', $q$select (position('[receipt]' in public.kb_search('receipt')->0->>'snippet')>0)::text$q$, 'true');
select pg_temp.eq('SEARCH','no match gives an empty list', $q$select jsonb_array_length(public.kb_search('zzqx nothing'))::text$q$, '0');
select pg_temp.t('SEARCH','a one-letter search is refused', $q$select public.kb_search('a')::text$q$, false);

-- a writer: give the staff member kb.write
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('kb.write',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','a writer writes their own draft', $q$select public.kb_article_save(null,'Opening the office','Unlock the front door, then switch off the alarm.',null,array['office'])::text$q$, true, 'a2');
select pg_temp.t('ACCESS','a writer publishes their own article', $q$select public.kb_article_move(pg_temp.g('a2')::bigint,'published','')$q$, true);
select pg_temp.t('ACCESS','a writer cannot edit someone else''s article', $q$select public.kb_article_save(pg_temp.g('a1')::bigint,'How refunds work','changed',null,null)::text$q$, false);
select pg_temp.t('ACCESS','a writer cannot archive', $q$select public.kb_article_move(pg_temp.g('a2')::bigint,'archived','old')$q$, false);
select pg_temp.t('ACCESS','a writer cannot add categories', $q$select public.kb_category_add('Office')::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('KB','unpublishing needs a reason', $q$select public.kb_article_move(pg_temp.g('a2')::bigint,'draft','')$q$, false);
select pg_temp.t('KB','owner archives an article with a reason', $q$select public.kb_article_move(pg_temp.g('a2')::bigint,'archived','Replaced by the new alarm guide')$q$, true);
select pg_temp.t('KB','an archived article cannot be edited', $q$select public.kb_article_save(pg_temp.g('a2')::bigint,'Opening the office','x',null,null)::text$q$, false);
select pg_temp.eq('KB','owner sees the full history', $q$select jsonb_array_length(public.kb_article_get(pg_temp.g('a1')::bigint)->'history')::text$q$, '3');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','staff cannot open an archived article', $q$select public.kb_article_get(pg_temp.g('a2')::bigint)->>'title'$q$, false);
select pg_temp.eq('SEARCH','search leaves archived articles out', $q$select jsonb_array_length(public.kb_search('alarm'))::text$q$, '0');

-- ---------- GOV: switching Knowledge off in Governance ----------
select pg_temp.me();
update public.gov_applications set is_enabled=false where app_no=44;
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('GOV','staff cannot open Knowledge while it is switched off', $q$select public.kb_context()->>'me'$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('GOV','the owner still can', $q$select public.kb_context()->>'me'$q$, true);
select pg_temp.me();
update public.gov_applications set is_enabled=true where app_no=44;

-- ---------- EMAIL ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('EMAIL','owner logs an email sent to a client', $q$select public.email_log_add(pg_temp.g('client')::uuid,'sent','Client@Example.com','Your invoice','I sent the December invoice and asked them to confirm.',now()-interval '1 hour')::text$q$, true, 'e1');
select pg_temp.eq('EMAIL','the address is stored in small letters', $q$select public.email_log_context(pg_temp.g('client')::uuid)->'log'->0->>'address'$q$, 'client@example.com');
select pg_temp.t('EMAIL','a bad address is refused', $q$select public.email_log_add(pg_temp.g('client')::uuid,'sent','not an address','x','y',null)::text$q$, false);
select pg_temp.t('EMAIL','a time in the future is refused', $q$select public.email_log_add(pg_temp.g('client')::uuid,'received','c@example.com','x','y',now()+interval '1 day')::text$q$, false);
select pg_temp.t('EMAIL','someone who is not a client is refused', $q$select public.email_log_add(pg_temp.g('st')::uuid,'sent','c@example.com','x','y',null)::text$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('EMAIL','staff without email.log cannot open the log', $q$select public.email_log_context(null)->>'me'$q$, false);
select pg_temp.t('EMAIL','staff without email.log cannot log', $q$select public.email_log_add(pg_temp.g('client')::uuid,'received','c@example.com','x','y',null)::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('email.log',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('EMAIL','with email.log, staff log a received email', $q$select public.email_log_add(pg_temp.g('client')::uuid,'received','client@example.com','Re: Your invoice','They confirmed and will pay on Friday.',null)::text$q$, true, 'e2');
select pg_temp.eq('EMAIL','the client shows two logged emails', $q$select (select x->>'logged' from jsonb_array_elements(public.email_log_context(null)->'clients') x where (x->>'id')=pg_temp.g('client'))$q$, '2');
select pg_temp.eq('EMAIL','the client''s log lists the newest first', $q$select public.email_log_context(pg_temp.g('client')::uuid)->'log'->0->>'subject'$q$, 'Re: Your invoice');
select pg_temp.t('EMAIL','staff cannot void someone else''s entry', $q$select public.email_log_void(pg_temp.g('e1')::bigint,'wrong client')::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('EMAIL','voiding needs a reason', $q$select public.email_log_void(pg_temp.g('e1')::bigint,'')::text$q$, false);
select pg_temp.t('EMAIL','owner voids their entry with a reason', $q$select public.email_log_void(pg_temp.g('e1')::bigint,'Logged for the wrong client')::text$q$, true);
select pg_temp.eq('EMAIL','a voided entry no longer counts', $q$select (select x->>'logged' from jsonb_array_elements(public.email_log_context(null)->'clients') x where (x->>'id')=pg_temp.g('client'))$q$, '1');
select pg_temp.t('EMAIL','a voided entry cannot be voided again', $q$select public.email_log_void(pg_temp.g('e1')::bigint,'again')::text$q$, false);

-- ---------- KEEP: history and log cannot be rewritten, even by the database admin ----------
select pg_temp.me();
select pg_temp.t('KEEP','Knowledge history cannot be edited', $q$update public.hq_kb_events set note='x' where article_id=pg_temp.g('a1')::bigint returning id::text$q$, false);
select pg_temp.t('KEEP','Knowledge history cannot be deleted', $q$delete from public.hq_kb_events where article_id=pg_temp.g('a1')::bigint returning id::text$q$, false);
select pg_temp.t('KEEP','a logged email cannot be changed', $q$update public.hq_email_log set summary='changed' where id=pg_temp.g('e2')::bigint returning id::text$q$, false);
select pg_temp.t('KEEP','a logged email cannot be deleted', $q$delete from public.hq_email_log where id=pg_temp.g('e2')::bigint returning id::text$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEEP','signed-in users cannot read the tables directly', $q$select count(*)::text from public.hq_email_log$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEEP','visitors cannot call Knowledge', $q$select public.kb_context()->>'me'$q$, false);
select pg_temp.t('KEEP','visitors cannot call the email log', $q$select public.email_log_context(null)->>'me'$q$, false);

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
