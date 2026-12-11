-- App 22 Website Builder tests for supabase/proposals/app22-website-builder.sql.
-- Private disposable copy of the live structure only. Everything is rolled back.
-- Areas: NEW create a website, PLAN questions and plan, GEN prototypes and checks, PUB approval and publishing,
-- CON connect existing sites, REG the existing Websites & apps list, ACC access, HIST history.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | w1 web builder (websites.manage + ai.generate) | w2 web builder | v1 viewer (clients.view) | x1 staff without access | w9 suspended builder | c1, c2 clients
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000b21','w1@example.com'),
 ('00000000-0000-0000-0000-000000000b22','w2@example.com'),('00000000-0000-0000-0000-000000000b23','v1@example.com'),('00000000-0000-0000-0000-000000000b24','x1@example.com'),
 ('00000000-0000-0000-0000-000000000b29','w9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000c2','c2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000b21','W1','w1@example.com','staff',null),('00000000-0000-0000-0000-000000000b22','W2','w2@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000b23','V1','v1@example.com','staff',null),('00000000-0000-0000-0000-000000000b24','X1','x1@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000b29','W9','w9@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Ama Bakes'),('00000000-0000-0000-0000-0000000000c2','C2','c2@example.com','client',null)
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000b21','active'),('00000000-0000-0000-0000-000000000b22','active'),
 ('00000000-0000-0000-0000-000000000b23','active'),('00000000-0000-0000-0000-000000000b24','active'),('00000000-0000-0000-0000-000000000b29','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key, description) values ('clients.view','See clients'),('ai.generate','Generate prototypes') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('websites.manage','00000000-0000-0000-0000-000000000b21','web'),('ai.generate','00000000-0000-0000-0000-000000000b21','web'),
 ('websites.manage','00000000-0000-0000-0000-000000000b22','web'),
 ('clients.view','00000000-0000-0000-0000-000000000b23','viewer'),
 ('websites.manage','00000000-0000-0000-0000-000000000b29','suspended');
insert into public.projects (id,client_id,name) overriding system value values (9701,'00000000-0000-0000-0000-0000000000c1','Bakery website'),(9702,'00000000-0000-0000-0000-0000000000c2','Tours');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_role(rl text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('role',rl)::text, true); execute 'set local role ' || rl; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;
create or replace function pg_temp.pf(id bigint) returns public.platforms language sql security definer as $$ select * from public.platforms where id = $1 $$;
create or replace function pg_temp.ev(id bigint) returns text language sql security definer as $$ select string_agg(kind, ',' order by at, id) from public.platform_events where platform_id = $1 $$;
-- a prototype as the ai-build function makes it
create or replace function pg_temp.build(who text, html_ text, status_ text default 'ready') returns bigint language sql security definer as $$
  insert into public.ai_builds (title, brief, provider, model, status, html, created_by) values ('Ama Bakes site', 'A website for a bakery in Accra with menu and contact page.', 'anthropic', 'claude-sonnet-5-5', status_, html_, who::uuid) returning id $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

\set good '''<!DOCTYPE html><html lang="en"><head><meta name="viewport" content="width=device-width"><title>Ama Bakes</title></head><body><h1>Ama Bakes</h1><img src="a.svg" alt="Bread"><form action="#" onsubmit="return false"></form><div class="tag">Draft prototype · Lytmoz</div></body></html>'''
\set bad '''<!DOCTYPE html><html><head><title>Ama Bakes</title><script src="https://cdn.example.com/x.js"></script></head><body><form action="https://collect.example.com"></form><p>[confirm: opening hours]</p><img src="b.png"></body></html>'''

-- ---------- NEW ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('NEW','a web builder starts a new website for a client project', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Ama Bakes","project_id":9701}'::jsonb)$q$, true, 'p1');
select pg_temp.v('NEW','it takes the client from the project and a link name from its name', $q$select status||'|'||slug||'|'||(client_id='00000000-0000-0000-0000-0000000000c1') from pg_temp.pf((select v from ids where k='p1'))$q$, 'planning|ama-bakes|true');
select pg_temp.t('NEW','a second one with the same name gets its own link name', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Ama Bakes"}'::jsonb)$q$, true, 'p2');
select pg_temp.v('NEW','link names are unique', $q$select (slug <> 'ama-bakes' and slug like 'ama-bakes-%')::text from pg_temp.pf((select v from ids where k='p2'))$q$, 'true');
select pg_temp.t('NEW','a chosen link name that is taken is refused', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Other","slug":"ama-bakes"}'::jsonb)$q$, false);
select pg_temp.t('NEW','a project of another client is refused', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Mix","client_id":"00000000-0000-0000-0000-0000000000c1","project_id":9702}'::jsonb)$q$, false);
select pg_temp.t('NEW','a staff account is not a client', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Mix","client_id":"00000000-0000-0000-0000-000000000b22"}'::jsonb)$q$, false);
select pg_temp.t('NEW','a name is needed', $q$select public.pf_create('{"kind":"website","mode":"create","name":"x"}'::jsonb)$q$, false);
select pg_temp.t('NEW','web builders cannot make marketplaces', $q$select public.pf_create('{"kind":"marketplace","mode":"create","name":"Shop"}'::jsonb)$q$, false);
reset role;

-- ---------- PLAN ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('PLAN','a plan needs the required answers', $q$select public.pf_spec_build((select v from ids where k='p1'), null)$q$, false);
select pg_temp.t('PLAN','an unknown question is refused', $q$select public.pf_answers_save((select v from ids where k='p1'),'{"budget":"lots"}'::jsonb)$q$, false);
select pg_temp.t('PLAN','an option not offered is refused', $q$select public.pf_answers_save((select v from ids where k='p1'),'{"pages":["Home","Casino"]}'::jsonb)$q$, false);
select pg_temp.t('PLAN','a single-choice answer must be one of the options', $q$select public.pf_answers_save((select v from ids where k='p1'),'{"style":"Neon"}'::jsonb)$q$, false);
select pg_temp.t('PLAN','saving the answers', $q$select public.pf_answers_save((select v from ids where k='p1'),'{"business_name":"Ama Bakes","business_about":"Fresh bread and cakes baked daily in Madina since 2015.","purpose":["Bring in enquiries","Take booking requests"],"audience":"Families and offices in Madina and East Legon","location":"Madina, Accra","pages":["Home","Products","Contact"],"features":["WhatsApp button","Map"],"style":"Warm and friendly","colours":"Brown and cream","content_ready":"Some of it","contact":"WhatsApp 024 000 0001, open 6am to 8pm","extra":"   "}'::jsonb)$q$, true);
select pg_temp.v('PLAN','empty answers are not kept', $q$select (answers ? 'extra')::text from pg_temp.pf((select v from ids where k='p1'))$q$, 'false');
select pg_temp.t('PLAN','making the plan', $q$select public.pf_spec_build((select v from ids where k='p1'),'Keep it simple; bakery photos to follow.')$q$, true);
select pg_temp.v('PLAN','the plan has the pages in order with their sections', $q$select string_agg(x->>'name'||':'||jsonb_array_length(x->'sections'), ',') from public.platform_specs s, jsonb_array_elements(s.spec->'pages') x where s.platform_id=(select v from ids where k='p1')$q$, 'Home:4,Products:3,Contact:3');
select pg_temp.v('PLAN','the AI brief is written from the plan', $q$select (brief like 'Website for Ama Bakes.%' and brief like '%- Products: Product range; Highlights; How to order%' and brief like '%Lytmoz notes: Keep it simple%')::text from public.platform_specs where platform_id=(select v from ids where k='p1')$q$, 'true');
select pg_temp.v('PLAN','status: plan ready', $q$select status from pg_temp.pf((select v from ids where k='p1'))$q$, 'spec_ready');
select pg_temp.t('PLAN','planning again makes version 2', $q$select public.pf_spec_build((select v from ids where k='p1'), null)$q$, true);
select pg_temp.v('PLAN','the current plan is the newest', $q$select (public.pf_get((select v from ids where k='p1'))->'spec'->>'version')$q$, '2');
reset role;

-- ---------- GEN ----------
insert into ids values ('bbad', pg_temp.build('00000000-0000-0000-0000-000000000b21', :bad));
insert into ids values ('bgood', pg_temp.build('00000000-0000-0000-0000-000000000b21', :good));
insert into ids values ('bother', pg_temp.build('00000000-0000-0000-0000-000000000b22', :good));
insert into ids values ('brun', pg_temp.build('00000000-0000-0000-0000-000000000b21', null, 'running'));
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('GEN','a plan is needed before linking prototypes', $q$select public.pf_link_build((select v from ids where k='p2'),(select v from ids where k='bbad'))$q$, false);
select pg_temp.t('GEN','linking the first prototype', $q$select public.pf_link_build((select v from ids where k='p1'),(select v from ids where k='bbad'))$q$, true);
select pg_temp.t('GEN','linking the revised prototype', $q$select public.pf_link_build((select v from ids where k='p1'),(select v from ids where k='bgood'))$q$, true);
select pg_temp.t('GEN','someone else''s prototype cannot be linked', $q$select public.pf_link_build((select v from ids where k='p1'),(select v from ids where k='bother'))$q$, false);
select pg_temp.v('GEN','status: being built; the prototype takes the client', $q$select p.status||'|'||(b.client_id = p.client_id) from pg_temp.pf((select v from ids where k='p1')) p, public.ai_builds b where b.id=(select v from ids where k='bgood')$q$, 'building|true');
select pg_temp.t('GEN','a prototype still being made cannot be checked', $q$select public.pf_link_build((select v from ids where k='p1'),(select v from ids where k='brun')); select public.pf_check_build((select v from ids where k='p1'),(select v from ids where k='brun'))$q$, false);
select pg_temp.t('GEN','checking the first prototype', $q$select public.pf_check_build((select v from ids where k='p1'),(select v from ids where k='bbad'))$q$, true);
select pg_temp.v('GEN','its failures are found', $q$select string_agg(x->>'check', ', ' order by x->>'check') from public.platform_checks c, jsonb_array_elements(c.results) x where c.build_id=(select v from ids where k='bbad') and x->>'level'='fail'$q$,
  'Facts confirmed, Forms do not send data anywhere yet, No outside scripts, Works on phones');
select pg_temp.v('GEN','and its warnings', $q$select string_agg(x->>'check', ', ' order by x->>'check') from public.platform_checks c, jsonb_array_elements(c.results) x where c.build_id=(select v from ids where k='bbad') and x->>'level'='warn'$q$,
  'Image descriptions, Language set');
select pg_temp.t('GEN','checking the revised prototype', $q$select public.pf_check_build((select v from ids where k='p1'),(select v from ids where k='bgood'))$q$, true);
select pg_temp.v('GEN','it passes (the draft label only warns)', $q$select failed||'|'||warned from public.platform_checks where build_id=(select v from ids where k='bgood')$q$, '0|1');
select pg_temp.v('GEN','status: in review', $q$select status||'|'||check_state from pg_temp.pf((select v from ids where k='p1'))$q$, 'in_review|warn');
reset role;

-- ---------- PUB ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('PUB','publishing needs the client''s approval', $q$select public.pf_publish((select v from ids where k='p1'))$q$, false);
select pg_temp.t('PUB','approval without the share link needs to say how it was given', $q$select public.pf_approve((select v from ids where k='p1'),(select v from ids where k='bbad'),'')$q$, false);
select pg_temp.t('PUB','recording the client''s approval of the first prototype', $q$select public.pf_approve((select v from ids where k='p1'),(select v from ids where k='bbad'),'Approved on WhatsApp on 12 Dec')$q$, true);
select pg_temp.t('PUB','a prototype that failed its checks cannot be published', $q$select public.pf_publish((select v from ids where k='p1'))$q$, false);
reset role;
update public.ai_builds set client_response='accepted', responded_at=now() where id=(select v from ids where k='bgood');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('PUB','the client accepted the revised prototype through the share link', $q$select public.pf_approve((select v from ids where k='p1'),(select v from ids where k='bgood'),null)$q$, true);
select pg_temp.t('PUB','publishing', $q$select public.pf_publish((select v from ids where k='p1'))$q$, true);
select pg_temp.v('PUB','live, with its own link', $q$select status||'|'||(public.pf_get((select v from ids where k='p1'))->'platform'->>'public_url') from pg_temp.pf((select v from ids where k='p1'))$q$, 'live|https://lytmoz.com/site/?p=ama-bakes');
select pg_temp.t('PUB','answers cannot change while live', $q$select public.pf_answers_save((select v from ids where k='p1'),'{"business_name":"New"}'::jsonb)$q$, false);
reset role;
select pg_temp.as_role('anon');
select pg_temp.v('PUB','visitors open the published site by its link', $q$select (public.site_public('ama-bakes')->>'name')$q$, 'Ama Bakes');
select pg_temp.v('PUB','the draft label is removed for visitors', $q$select (public.site_public('AMA-BAKES')->>'html' like '%Draft prototype%')::text$q$, 'false');
select pg_temp.v('PUB','an unpublished site shows nothing', $q$select coalesce(public.site_public((pg_temp.pf((select v from ids where k='p2'))).slug)::text,'none')$q$, 'none');
select pg_temp.t('PUB','visitors cannot read platforms', $q$select count(*) from public.platforms$q$, false);
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('PUB','pausing needs a reason', $q$select public.pf_set_state((select v from ids where k='p1'),'pause','')$q$, false);
select pg_temp.t('PUB','pausing', $q$select public.pf_set_state((select v from ids where k='p1'),'pause','Client asked to hide it during renovation')$q$, true);
reset role;
select pg_temp.as_role('anon');
select pg_temp.v('PUB','a paused site is hidden', $q$select coalesce(public.site_public('ama-bakes')::text,'none')$q$, 'none');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('PUB','resuming', $q$select public.pf_set_state((select v from ids where k='p1'),'resume','Renovation done')$q$, true);
select pg_temp.v('PUB','live again', $q$select status from pg_temp.pf((select v from ids where k='p1'))$q$, 'live');
reset role;

-- ---------- REG ----------
select pg_temp.v('REG','the published site is in the client''s Websites & apps list', $q$select name||'|'||url||'|'||kind||'|'||status from public.client_sites where platform_id=(select v from ids where k='p1')$q$, 'Ama Bakes|https://lytmoz.com/site/?p=ama-bakes|website|live');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.v('REG','the client sees it in their portal list', $q$select count(*)::text from public.client_sites where platform_id=(select v from ids where k='p1')$q$, '1');
select pg_temp.v('REG','but not the builder''s workings', $q$select count(*)::text from public.platforms$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('REG','the owner can still add entries by hand as before', $q$insert into public.client_sites (client_id,name,url,kind,status) values ('00000000-0000-0000-0000-0000000000c2','Tours app','https://tours.example.com','app','building')$q$, true);
reset role;

-- ---------- CON ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b22');
select pg_temp.t('CON','connecting an existing site (address tidied)', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Ama Bakes (old site)","client_id":"00000000-0000-0000-0000-0000000000c1","url":"HTTP://AmaBakes.com/"}'::jsonb)$q$, true, 'k1');
select pg_temp.v('CON','stored as https, waiting for verification, with a token', $q$select connected_url||'|'||status||'|'||(verify_token ~ '^lytmoz-[0-9a-f]{32}$') from pg_temp.pf((select v from ids where k='k1'))$q$, 'https://amabakes.com|connecting|true');
select pg_temp.t('CON','the same site twice is refused', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Again","url":"https://amabakes.com"}'::jsonb)$q$, false);
select pg_temp.t('CON','a second site for the same client', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Ama Catering","client_id":"00000000-0000-0000-0000-0000000000c1","url":"ama-catering.com.gh"}'::jsonb)$q$, true, 'k2');
select pg_temp.t('CON','an IP address is refused', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Box","url":"https://10.1.2.3"}'::jsonb)$q$, false);
select pg_temp.t('CON','Lytmoz''s own site is refused', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Us","url":"https://www.lytmoz.com"}'::jsonb)$q$, false);
select pg_temp.t('CON','a nonsense address is refused', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Bad","url":"not a site"}'::jsonb)$q$, false);
select pg_temp.t('CON','connected sites are not planned or generated', $q$select public.pf_answers_save((select v from ids where k='k1'),'{"business_name":"x"}'::jsonb)$q$, false);
select pg_temp.v('CON','the check ticket gives the address and token', $q$select (public.pf_scan_ticket((select v from ids where k='k1'))->>'url')$q$, 'https://amabakes.com');
select pg_temp.t('CON','staff cannot write check results themselves', $q$select public.pf_record_scan((select v from ids where k='k1'),'{"reachable":true,"verified":true}'::jsonb)$q$, false);
reset role;
select pg_temp.as_role('service_role');
select pg_temp.t('CON','first check: reachable, tag not added yet', $q$select public.pf_record_scan((select v from ids where k='k1'),'{"reachable":true,"status_code":200,"ms":420,"verified":false,"title":"Ama","tech":{"platform":"wordpress"},"pages":[{"url":"https://amabakes.com/secret"}]}'::jsonb)$q$, true);
reset role;
select pg_temp.v('CON','still waiting; nothing read before ownership is proven', $q$select status||'|'||check_state||'|'||tech::text||'|'||(select count(*) from public.platform_pages where platform_id=(select v from ids where k='k1')) from pg_temp.pf((select v from ids where k='k1'))$q$, 'connecting|fail|{}|0');
select pg_temp.as_role('service_role');
select pg_temp.t('CON','next check: the tag is on the home page', $q$select public.pf_record_scan((select v from ids where k='k1'),'{"reachable":true,"status_code":200,"ms":380,"verified":true,"title":"Ama Bakes","tech":{"platform":"wordpress","blog":{"type":"wordpress"},"sitemap":true},"pages":[{"url":"https://amabakes.com/"},{"url":"https://amabakes.com/menu"},{"url":"javascript:alert(1)"}]}'::jsonb)$q$, true);
reset role;
select pg_temp.v('CON','connected: pages listed (only https), blog detected for the Blog app', $q$select status||'|'||check_state||'|'||(verified_at is not null)||'|'||(tech->'blog'->>'type')||'|'||(select count(*) from public.platform_pages where platform_id=(select v from ids where k='k1')) from pg_temp.pf((select v from ids where k='k1'))$q$, 'connected|ok|true|wordpress|2');
select pg_temp.v('CON','the connected site joins the client''s Websites & apps list with its own address', $q$select url||'|'||status from public.client_sites where platform_id=(select v from ids where k='k1')$q$, 'https://amabakes.com|live');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b22');
select pg_temp.t('CON','checks are spaced out', $q$select public.pf_scan_ticket((select v from ids where k='k1'))$q$, false);
reset role;
update public.platforms set last_check_at = now() - interval '1 minute' where id=(select v from ids where k='k1');
select pg_temp.as_role('service_role');
select pg_temp.t('CON','the site goes down', $q$select public.pf_record_scan((select v from ids where k='k1'),'{"reachable":false,"error":"The site could not be reached."}'::jsonb)$q$, true);
reset role;
select pg_temp.v('CON','needs attention; pages and technology are kept', $q$select status||'|'||(tech->>'platform')||'|'||(select count(*) from public.platform_pages where platform_id=(select v from ids where k='k1')) from pg_temp.pf((select v from ids where k='k1'))$q$, 'needs_attention|wordpress|2');
select pg_temp.as_role('service_role');
select pg_temp.t('CON','back up, tag since removed', $q$select public.pf_record_scan((select v from ids where k='k1'),'{"reachable":true,"status_code":200,"ms":5200,"verified":false,"tech":{"platform":"wordpress"},"pages":[{"url":"https://amabakes.com/menu"}]}'::jsonb)$q$, true);
reset role;
select pg_temp.v('CON','connected again, with warnings (tag removed, slow)', $q$select status||'|'||check_state from pg_temp.pf((select v from ids where k='k1'))$q$, 'connected|warn');
select pg_temp.v('CON','both of the client''s sites are connected or connecting at once', $q$select count(*)::text from public.platforms where client_id='00000000-0000-0000-0000-0000000000c1' and mode='connect'$q$, '2');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b22');
select pg_temp.t('CON','connected sites cannot be published from here', $q$select public.pf_publish((select v from ids where k='k1'))$q$, false);
select pg_temp.t('CON','archiving a connection', $q$select public.pf_set_state((select v from ids where k='k2'),'archive','Client closed this business')$q$, true);
select pg_temp.t('CON','an archived site is not checked', $q$select public.pf_scan_ticket((select v from ids where k='k2'))$q$, false);
select pg_temp.t('CON','after archiving, the address can be connected again', $q$select public.pf_create('{"kind":"website","mode":"connect","name":"Ama Catering","url":"https://ama-catering.com.gh"}'::jsonb)$q$, true);
reset role;

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b23');
select pg_temp.v('ACC','a viewer with client access sees the list', $q$select (json_array_length(public.pf_list('website',null)) >= 4)::text$q$, 'true');
select pg_temp.v('ACC','search by client', $q$select json_array_length(public.pf_list('website','ama bakes'))::text$q$, '4');
select pg_temp.v('ACC','a viewer does not see the verification token', $q$select coalesce(public.pf_get((select v from ids where k='k1'))->>'verify_token','hidden')$q$, 'hidden');
select pg_temp.t('ACC','a viewer cannot create', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Nope"}'::jsonb)$q$, false);
select pg_temp.t('ACC','or check a connection', $q$select public.pf_scan_ticket((select v from ids where k='k1'))$q$, false);
select pg_temp.t('ACC','or pause', $q$select public.pf_set_state((select v from ids where k='p1'),'pause','test test')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000b24');
select pg_temp.t('ACC','staff without access cannot list', $q$select public.pf_list('website',null)$q$, false);
select pg_temp.v('ACC','or read the tables', $q$select count(*)::text from public.platforms$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b29');
select pg_temp.t('ACC','a suspended builder cannot create', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Nope"}'::jsonb)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client cannot use the builder', $q$select public.pf_get((select v from ids where k='p1'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('ACC','even a builder cannot write platforms directly', $q$update public.platforms set status='live' where id=(select v from ids where k='p2')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('ACC','the owner can do everything', $q$select (public.pf_who()::jsonb - 'view' - 'owner' - 'generate')::text$q$, '{"websites": true, "marketplaces": true}');

-- ---------- HIST ----------
reset role;
select pg_temp.t('HIST','history cannot be edited', $q$update public.platform_events set note='x'$q$, false);
select pg_temp.t('HIST','plans cannot be edited', $q$update public.platform_specs set brief='x'$q$, false);
select pg_temp.t('HIST','checks cannot be deleted', $q$delete from public.platform_checks$q$, false);
select pg_temp.v('HIST','the new website''s history', $q$select pg_temp.ev((select v from ids where k='p1'))$q$,
  'created,answers,spec,spec,build_linked,build_linked,checked,checked,approved,approved,published,paused,resumed');
select pg_temp.v('HIST','the connected site''s history', $q$select pg_temp.ev((select v from ids where k='k1'))$q$, 'created,scanned,verified,scanned,connection_lost,scanned');
select pg_temp.v('HIST','platforms are in the activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='platforms'$q$, 'true');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
