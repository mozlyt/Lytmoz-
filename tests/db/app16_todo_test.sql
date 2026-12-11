-- App 16 To-do tests for supabase/proposals/app16-todo.sql.
-- Private disposable copy of the live structure (including Apps 13, 14 and 15) only. Everything is rolled back.
-- Areas: TODO personal items, LIST named lists, VIEW views, REP repeating, PRIV privacy, DAY My day.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | s1, s2 staff | s9 suspended | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000dd1','s1@example.com'),
 ('00000000-0000-0000-0000-000000000dd2','s2@example.com'),('00000000-0000-0000-0000-000000000dd9','s9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000dd1','S1','s1@example.com','staff',null),('00000000-0000-0000-0000-000000000dd2','S2','s2@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000dd9','S9','s9@example.com','staff',null),('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Acme Bakery')
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000dd1','active'),('00000000-0000-0000-0000-000000000dd2','active'),('00000000-0000-0000-0000-000000000dd9','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
-- other apps' records for My day, written directly as the database owner; "today" is Accra's date
create temp table d as select (now() at time zone 'Africa/Accra')::date as today; grant select on d to authenticated;
create or replace function pg_temp.at(h numeric) returns timestamptz language sql as $$ select ((select today from d)::timestamp + make_interval(mins => (h*60)::int)) at time zone 'Africa/Accra' $$;
grant execute on function pg_temp.at(numeric) to authenticated;
set local session_replication_role = replica;
insert into public.work_items (id,title,assignee,reviewer,due_on,status,submitted_at) overriding system value values
 (9601,'Send invoice to Acme','00000000-0000-0000-0000-000000000dd1',null,(select today from d)-1,'assigned',null),
 (9602,'Draft homepage copy','00000000-0000-0000-0000-000000000dd1',null,(select today from d)+7,'in_progress',null),
 (9603,'Logo options','00000000-0000-0000-0000-000000000dd2','00000000-0000-0000-0000-000000000dd1',(select today from d),'submitted',now()),
 (9604,'Finished thing','00000000-0000-0000-0000-000000000dd1',null,(select today from d)-3,'approved',null);
insert into public.appointments (id,title,client_id,starts_at,ends_at,location_kind,organizer,status) overriding system value values
 (9611,'Quote meeting','00000000-0000-0000-0000-0000000000c1',pg_temp.at(10),pg_temp.at(11),'office','00000000-0000-0000-0000-000000000dd2','confirmed'),
 (9612,'Cancelled call','00000000-0000-0000-0000-0000000000c1',pg_temp.at(12),pg_temp.at(13),'phone','00000000-0000-0000-0000-000000000dd1','cancelled'),
 (9613,'Tomorrow meeting','00000000-0000-0000-0000-0000000000c1',pg_temp.at(34),pg_temp.at(35),'office','00000000-0000-0000-0000-000000000dd1','scheduled');
insert into public.appointment_attendees (appointment_id,profile_id) values (9611,'00000000-0000-0000-0000-000000000dd1');
insert into public.field_jobs (id,title,client_id,job_type,site_address,starts_at,ends_at,lead,status) overriding system value values
 (9621,'Install POS','00000000-0000-0000-0000-0000000000c1','installation','12 Ring Road, Accra',pg_temp.at(14),pg_temp.at(16),'00000000-0000-0000-0000-000000000dd2','scheduled');
insert into public.field_job_crew (job_id,profile_id) values (9621,'00000000-0000-0000-0000-000000000dd1');
insert into public.support_tickets (id,client_id,subject,status,priority,assignee,needs_reply_since) overriding system value values
 (9631,'00000000-0000-0000-0000-0000000000c1','Checkout error','open','urgent','00000000-0000-0000-0000-000000000dd1',now()-interval '5 hours'),
 (9632,'00000000-0000-0000-0000-0000000000c1','Old question','resolved','normal','00000000-0000-0000-0000-000000000dd1',null);
set local session_replication_role = origin;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean,text) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;
-- titles in a view, in order
create or replace function pg_temp.titles(j json) returns text language sql as $$ select string_agg(x->>'title', ',' order by o) from json_array_elements(j->'items') with ordinality y(x, o) $$;
grant execute on function pg_temp.titles(json) to authenticated;

-- ---------- TODO ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000dd1');
select pg_temp.t('TODO','a staff member adds a to-do due today', $q$select public.td_save(null,'Call the printer',null,(select today from d),null,false,'none')$q$, true, 'call');
select pg_temp.t('TODO','an overdue one with notes and a star', $q$select public.td_save(null,'Renew domain','lytmoz.com expires soon',(select today from d)-2,null,true,'none')$q$, true, 'renew');
select pg_temp.t('TODO','one for next week', $q$select public.td_save(null,'Plan Q1 offers',null,(select today from d)+7,null,false,'none')$q$, true, 'plan');
select pg_temp.t('TODO','one with no date', $q$select public.td_save(null,'Read the pricing book',null,null,null,false,'none')$q$, true, 'read');
select pg_temp.t('TODO','an empty to-do is refused', $q$select public.td_save(null,'   ',null,null,null,false,'none')$q$, false);
select pg_temp.t('TODO','more than 200 characters is refused', $q$select public.td_save(null,repeat('x',201),null,null,null,false,'none')$q$, false);
select pg_temp.t('TODO','repeating without a due date is refused', $q$select public.td_save(null,'Daily standup',null,null,null,false,'daily')$q$, false);
select pg_temp.t('TODO','an unknown repeat is refused', $q$select public.td_save(null,'Odd',null,(select today from d),null,false,'hourly')$q$, false);
select pg_temp.t('TODO','a due date more than ten years away is refused', $q$select public.td_save(null,'Far',null,(select today from d)+4000,null,false,'none')$q$, false);
select pg_temp.t('TODO','editing your own to-do', $q$select public.td_save((select v from ids where k='call'),'Call the printer about banners','Ask for 3 quotes',(select today from d),null,true,'none')$q$, true);
select pg_temp.v('TODO','the edit is saved', $q$select title||'|'||notes||'|'||starred from public.todos where id=(select v from ids where k='call')$q$, 'Call the printer about banners|Ask for 3 quotes|true');
select pg_temp.t('TODO','writing to-dos directly is refused', $q$insert into public.todos (title) values ('sneaky')$q$, false);
select pg_temp.t('TODO','changing to-dos directly is refused', $q$update public.todos set done = true$q$, false);

-- ---------- LIST ----------
select pg_temp.t('LIST','create a list', $q$select public.td_list_save(null,'Errands')$q$, true, 'errands');
select pg_temp.t('LIST','the same name in any case is refused', $q$select public.td_list_save(null,' errands ')$q$, false);
select pg_temp.t('LIST','a to-do goes on the list', $q$select public.td_save(null,'Buy printer ink',null,null,(select v from ids where k='errands'),false,'none')$q$, true, 'ink');
select pg_temp.v('LIST','the list view shows it', $q$select pg_temp.titles(public.td_items('list',(select v from ids where k='errands')))$q$, 'Buy printer ink');
select pg_temp.t('LIST','rename the list', $q$select public.td_list_save((select v from ids where k='errands'),'Shopping')$q$, true);
select pg_temp.v('LIST','lists show their open count', $q$select (x->>'name')||':'||(x->>'open') from json_array_elements(public.td_items('all')->'lists') x$q$, 'Shopping:1');
select pg_temp.t('LIST','up to 20 lists', $q$select count(public.td_list_save(null,'List '||g)) from generate_series(1,19) g$q$, true);
select pg_temp.t('LIST','a 21st list is refused', $q$select public.td_list_save(null,'One too many')$q$, false);
select pg_temp.t('LIST','deleting a list', $q$select public.td_list_delete((select v from ids where k='errands'))$q$, true);
select pg_temp.v('LIST','its to-dos move to the main list', $q$select coalesce(list_id::text,'main') from public.todos where id=(select v from ids where k='ink')$q$, 'main');

-- ---------- VIEW ----------
select pg_temp.v('VIEW','Today: overdue first, then due today', $q$select pg_temp.titles(public.td_items('today'))$q$, 'Renew domain,Call the printer about banners');
select pg_temp.v('VIEW','overdue is flagged', $q$select string_agg(x->>'overdue', ',' order by o) from json_array_elements(public.td_items('today')->'items') with ordinality y(x,o)$q$, 'true,false');
select pg_temp.v('VIEW','Upcoming', $q$select pg_temp.titles(public.td_items('upcoming'))$q$, 'Plan Q1 offers');
select pg_temp.v('VIEW','Starred', $q$select pg_temp.titles(public.td_items('starred'))$q$, 'Renew domain,Call the printer about banners');
select pg_temp.v('VIEW','counts', $q$select (c->>'today')||','||(c->>'overdue')||','||(c->>'upcoming')||','||(c->>'starred')||','||(c->>'all') from (select public.td_items()->'counts' c) x$q$, '2,1,1,2,5');
select pg_temp.t('VIEW','tick one done', $q$select public.td_done((select v from ids where k='renew'),true)$q$, true);
select pg_temp.v('VIEW','it leaves Today and shows in Done', $q$select pg_temp.titles(public.td_items('today'))||' / '||pg_temp.titles(public.td_items('done'))$q$, 'Call the printer about banners / Renew domain');
select pg_temp.t('VIEW','untick it', $q$select public.td_done((select v from ids where k='renew'),false)$q$, true);
select pg_temp.v('VIEW','it is open again', $q$select done::text||'|'||(done_at is null) from public.todos where id=(select v from ids where k='renew')$q$, 'false|true');
select pg_temp.t('VIEW','an unknown view is refused', $q$select public.td_items('someday')$q$, false);

-- ---------- REP ----------
select pg_temp.t('REP','a daily to-do that was due three days ago', $q$select public.td_save(null,'Check the inbox',null,(select today from d)-3,null,false,'daily')$q$, true, 'daily');
select pg_temp.t('REP','ticking it adds the next one', $q$select public.td_done((select v from ids where k='daily'),true)$q$, true, 'daily2');
select pg_temp.v('REP','the next one is due tomorrow, not in the past', $q$select (due_on - (select today from d))::text||'|'||repeat from public.todos where id=(select v from ids where k='daily2')$q$, '1|daily');
select pg_temp.v('REP','the finished one stops repeating', $q$select repeat from public.todos where id=(select v from ids where k='daily')$q$, 'none');
select pg_temp.t('REP','unticking and ticking the finished one again', $q$select public.td_done((select v from ids where k='daily'),false), public.td_done((select v from ids where k='daily'),true)$q$, true);
select pg_temp.v('REP','adds no second copy', $q$select count(*)::text from public.todos where title='Check the inbox' and not done$q$, '1');
reset role;
select pg_temp.v('REP','weekdays: Friday is followed by Monday', $q$select public.td_next(date '2030-01-04','weekdays')::text$q$, '2030-01-07');
select pg_temp.v('REP','weekly adds seven days', $q$select public.td_next(date '2030-01-04','weekly')::text$q$, '2030-01-11');
select pg_temp.v('REP','monthly from the 31st lands on the month''s last day, without drifting', $q$select (r = (date_trunc('month', r) + interval '1 month - 1 day')::date and r > (select today from d))::text from (select public.td_next(date '2024-01-31','monthly') r) x$q$, 'true');
select pg_temp.v('REP','monthly from 31 January goes to 28 February', $q$select public.td_next(date '2030-01-31','monthly')::text$q$, '2030-02-28');

-- ---------- PRIV ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000dd2');
select pg_temp.v('PRIV','another staff member sees none of them', $q$select count(*)::text from public.todos$q$, '0');
select pg_temp.t('PRIV','and cannot edit one', $q$select public.td_save((select v from ids where k='call'),'Hacked',null,null,null,false,'none')$q$, false);
select pg_temp.t('PRIV','or tick one', $q$select public.td_done((select v from ids where k='call'),true)$q$, false);
select pg_temp.t('PRIV','or delete one', $q$select public.td_delete((select v from ids where k='call'))$q$, false);
select pg_temp.t('PRIV','or put one on their own list', $q$select public.td_save(null,'x',null,null,(select v from ids where k='errands'),false,'none')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('PRIV','the owner does not see staff to-dos either', $q$select count(*)::text||'|'||json_array_length(public.td_items('all')->'items') from public.todos$q$, '0|0');
select pg_temp.t('PRIV','the owner keeps their own', $q$select public.td_save(null,'Review Q4 numbers',null,(select today from d),null,false,'none')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000dd9');
select pg_temp.t('PRIV','suspended staff cannot use To-do', $q$select public.td_items()$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('PRIV','a client cannot use To-do', $q$select public.td_save(null,'x',null,null,null,false,'none')$q$, false);
select pg_temp.t('PRIV','or My day', $q$select public.td_day()$q$, false);

-- ---------- DAY ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000dd1');
select pg_temp.v('DAY','to-dos due or overdue', $q$select string_agg(x->>'title', ',' order by o) from json_array_elements(public.td_day()->'todos') with ordinality y(x,o)$q$, 'Renew domain,Call the printer about banners');
select pg_temp.v('DAY','assigned work due or overdue (not next week''s, not approved)', $q$select string_agg((x->>'title')||':'||(x->>'overdue'), ',') || ' | open ' || (public.td_day()->>'work_open') from json_array_elements(public.td_day()->'work') x$q$, 'Send invoice to Acme:true | open 2');
select pg_temp.v('DAY','work waiting for my review', $q$select string_agg((x->>'title')||' from '||(x->>'from'), ',') from json_array_elements(public.td_day()->'reviews') x$q$, 'Logo options from s2');
select pg_temp.v('DAY','today''s meetings I attend (not cancelled, not tomorrow''s)', $q$select string_agg(x->>'title', ',') from json_array_elements(public.td_day()->'appointments') x$q$, 'Quote meeting');
select pg_temp.v('DAY','today''s site jobs I am crew on', $q$select string_agg(x->>'title', ',') from json_array_elements(public.td_day()->'site_jobs') x$q$, 'Install POS');
select pg_temp.v('DAY','my open helpdesk tickets, with overdue flag', $q$select string_agg((x->>'subject')||':'||(x->>'overdue'), ',') from json_array_elements(public.td_day()->'tickets') x$q$, 'Checkout error:true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000dd2');
select pg_temp.v('DAY','someone else''s day holds only their own things', $q$select json_array_length(j->'todos')||','||json_array_length(j->'work')||','||json_array_length(j->'reviews')||','||json_array_length(j->'appointments')||','||json_array_length(j->'site_jobs')||','||json_array_length(j->'tickets') from (select public.td_day() j) x$q$, '0,0,0,1,1,0');

-- ---------- delete ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000dd1');
select pg_temp.t('TODO','deleting your own to-do', $q$select public.td_delete((select v from ids where k='read'))$q$, true);
select pg_temp.t('TODO','it is gone', $q$select public.td_delete((select v from ids where k='read'))$q$, false);

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
