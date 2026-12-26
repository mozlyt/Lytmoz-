\set ON_ERROR_STOP 1
\o /dev/null
create temp table r(n serial, name text, ok boolean, info text);
create or replace function pg_temp.ck(n text, c boolean, i text default '') returns void language sql as $$ insert into r(name, ok, info) values (n, coalesce(c,false), i) $$;
create or replace function pg_temp.as_(u int) returns void language sql as $$ update auth.cur set uid = case u when 0 then null else ('00000000-0000-0000-0000-00000000000'||u)::uuid end $$;
create or replace function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return null; exception when others then return sqlerrm; end $$;
\set O '''00000000-0000-0000-0000-000000000001'''
\set S '''00000000-0000-0000-0000-000000000002'''

-- data: 2 approvals; bell 3 unread (1 high) + 1 read + 1 archived + 1 for staff + 1 from yesterday unread
insert into approvals_stub values (1,'Leave'),(2,'Payment');
insert into hq_notifications(recipient_id, title, priority, read_at, archived_at, created_at) values
 (:O,'a','high',null,null,now()),(:O,'b','normal',null,null,now()),(:O,'c','normal',now(),null,now()),(:O,'d','normal',null,now(),now()),
 (:S,'e','normal',null,null,now()),(:O,'old','normal',null,null,((now() at time zone 'Africa/Accra')::date::timestamp at time zone 'Africa/Accra') - interval '2 hours');
-- work: 2 orders (1 overdue), 1 closed order, 1 booking overdue, 1 chat, 1 franchise stock order, 1 franchise marketing overdue
insert into wr_cards(business, part, title, open, due_at, account_ref) values
 ('mozlyt','orders','Ama',true,now()+interval '1 hour',null),('mozlyt','orders','Kofi',true,now()-interval '1 hour',null),('mozlyt','orders','Old',false,now()-interval '9 hour',null),
 ('mozlyt','bookings','Massage',true,now()-interval '5 minutes',null),('mozlyt','support','Chat',true,now()+interval '2 hour',null),
 ('mozlyt','stock_orders','MOZLYT NG',true,now()+interval '9 hour','fr-1'),('mozlyt','marketing','Flyer',true,now()-interval '1 hour','fr-2');
insert into hq_mail_convs(mailbox, status, assigned_to, unread) values ('info@mozlyt.com','open',null,2),('hello@lytmoz.com','open',:S,1),('x','waiting',null,0),('y','done',null,5);
insert into chat_ai_chats values ('00000000-0000-0000-0000-0000000000a1', true), ('00000000-0000-0000-0000-0000000000a2', false);

-- rights
select pg_temp.as_(2);
select pg_temp.ck('staff cannot read the desk', pg_temp.err('select public.owner_desk()') like 'Only the owner%');
select pg_temp.ck('staff cannot tick', pg_temp.err($q$select public.owner_desk_tick('bell', true)$q$) like 'Only the owner%');
select pg_temp.ck('staff cannot write the note', pg_temp.err($q$select public.owner_desk_note('x')$q$) like 'Only the owner%');
select pg_temp.as_(0);
select pg_temp.ck('signed out cannot read', pg_temp.err('select public.owner_desk()') like 'Only the owner%');

select pg_temp.as_(1);
select public.owner_desk() as d \gset
select pg_temp.ck('day is Accra today', (:'d'::jsonb)->>'day' = (now() at time zone 'Africa/Accra')::date::text, (:'d'::jsonb)->>'day');
select pg_temp.ck('approvals 2', ((:'d'::jsonb)->>'approvals')::int = 2);
select pg_temp.ck('bell unread 3, urgent 1', (:'d'::jsonb)#>>'{bell,unread}' = '3' and (:'d'::jsonb)#>>'{bell,urgent}' = '1', (:'d'::jsonb)->>'bell');
select pg_temp.ck('sales 2 open, 1 overdue', (:'d'::jsonb)#>>'{sales,open}' = '2' and (:'d'::jsonb)#>>'{sales,overdue}' = '1', (:'d'::jsonb)->>'sales');
select pg_temp.ck('bookings 1 open, 1 overdue', (:'d'::jsonb)#>>'{bookings,open}' = '1' and (:'d'::jsonb)#>>'{bookings,overdue}' = '1');
select pg_temp.ck('live chats 1, none overdue', (:'d'::jsonb)#>>'{chats,open}' = '1' and (:'d'::jsonb)#>>'{chats,overdue}' = '0');
select pg_temp.ck('franchise 2 open, 1 overdue (not in sales)', (:'d'::jsonb)#>>'{franchise,open}' = '2' and (:'d'::jsonb)#>>'{franchise,overdue}' = '1');
select pg_temp.ck('mail: 2 open, 1 nobody, 3 unread, 1 handed', (:'d'::jsonb)#>>'{mail,open}' = '2' and (:'d'::jsonb)#>>'{mail,open_nobody}' = '1' and (:'d'::jsonb)#>>'{mail,unread}' = '3' and (:'d'::jsonb)#>>'{mail,handed}' = '1', (:'d'::jsonb)->>'mail');
select pg_temp.ck('evening: 3 since morning (yesterday''s left out)', (:'d'::jsonb)#>>'{evening,since_morning}' = '3' and (:'d'::jsonb)#>>'{evening,unread}' = '2', (:'d'::jsonb)->>'evening');
select pg_temp.ck('no ticks, no note yet', (:'d'::jsonb)->'ticks' = '[]'::jsonb and (:'d'::jsonb)->>'note' = '' and (:'d'::jsonb)->'last_note' = 'null'::jsonb);

-- ticks
select pg_temp.ck('tick bell', public.owner_desk_tick('bell', true) = '["bell"]'::jsonb);
select public.owner_desk_tick('sales', true); select public.owner_desk_tick('sales', true);
select pg_temp.ck('tick twice keeps one', (select ticks from owner_desk_days where owner = :O) = array['bell','sales']);
select pg_temp.ck('untick', public.owner_desk_tick('bell', false) = '["sales"]'::jsonb);
select pg_temp.ck('unknown step refused', pg_temp.err($q$select public.owner_desk_tick('hack', true)$q$) = 'Unknown step.');
select pg_temp.ck('one row per day', (select count(*) from owner_desk_days) = 1);

-- note
select pg_temp.ck('note saved trimmed', public.owner_desk_note('  Call the Kumasi franchise  ') = 'Call the Kumasi franchise');
select pg_temp.ck('long note refused', pg_temp.err(format('select public.owner_desk_note(%L)', repeat('x', 501))) like 'Keep the note%');
select pg_temp.ck('note keeps ticks', (select ticks from owner_desk_days where owner = :O) = array['sales']);

-- next morning: yesterday becomes "last note", ticks start fresh
update owner_desk_days set day = day - 1;
select public.owner_desk() as d2 \gset
select pg_temp.ck('new day: no ticks', (:'d2'::jsonb)->'ticks' = '[]'::jsonb);
select pg_temp.ck('new day: yesterday''s note shown', (:'d2'::jsonb)#>>'{last_note,note}' = 'Call the Kumasi franchise');
select pg_temp.ck('staff rows unreadable directly', has_table_privilege('authenticated', 'public.owner_desk_days', 'select') = false);

\o
select case when bool_and(ok) then 'PASS ' else 'FAIL ' end || count(*) filter (where ok) || '/' || count(*) as result from r;
select n, name, info from r where not ok;
