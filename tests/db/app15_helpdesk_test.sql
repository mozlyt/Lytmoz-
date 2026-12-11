-- App 15 Helpdesk tests for supabase/proposals/app15-helpdesk.sql.
-- Private disposable copy of the live structure (including Apps 13 and 14) only. Everything is rolled back.
-- Areas: MSG messages land on tickets, WORK replying and status, TEAM assigning and escalation, LIST views and targets, ACC access, HIST history.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | h1 support agent (view + reply) | h2 viewer (view only) | h3 helpdesk manager | h4 staff without support | h9 suspended agent | c1, c2 clients
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000ec1','h1@example.com'),
 ('00000000-0000-0000-0000-000000000ec2','h2@example.com'),('00000000-0000-0000-0000-000000000ec3','h3@example.com'),('00000000-0000-0000-0000-000000000ec4','h4@example.com'),
 ('00000000-0000-0000-0000-000000000ec9','h9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000c2','c2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000ec1','H1','h1@example.com','staff',null),('00000000-0000-0000-0000-000000000ec2','H2','h2@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000ec3','H3','h3@example.com','staff',null),('00000000-0000-0000-0000-000000000ec4','H4','h4@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000ec9','H9','h9@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Acme Bakery'),('00000000-0000-0000-0000-0000000000c2','C2','c2@example.com','client',null)
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000ec1','active'),('00000000-0000-0000-0000-000000000ec2','active'),
 ('00000000-0000-0000-0000-000000000ec3','active'),('00000000-0000-0000-0000-000000000ec4','active'),('00000000-0000-0000-0000-000000000ec9','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('support.view','00000000-0000-0000-0000-000000000ec1','agent'),('support.reply','00000000-0000-0000-0000-000000000ec1','agent'),
 ('support.view','00000000-0000-0000-0000-000000000ec2','viewer'),
 ('support.view','00000000-0000-0000-0000-000000000ec3','manager'),('support.reply','00000000-0000-0000-0000-000000000ec3','manager'),('helpdesk.manage','00000000-0000-0000-0000-000000000ec3','manager'),
 ('support.view','00000000-0000-0000-0000-000000000ec9','suspended'),('support.reply','00000000-0000-0000-0000-000000000ec9','suspended');
-- h5 holds support.reply only through a position (no direct grant)
set local session_replication_role = replica;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-000000000ec5','h5@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-000000000ec5','h5','h5@example.com','staff') on conflict (id) do update set role='staff';
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000ec5','active') on conflict do nothing;
insert into public.positions (id,title,level) overriding system value values (9590,'Support lead',4);
insert into public.position_assignments (position_id,profile_id) values (9590,'00000000-0000-0000-0000-000000000ec5');
insert into public.permission_grants (permission,position_id,reason) values ('support.view',9590,'position'),('support.reply',9590,'position');
set local session_replication_role = origin;
insert into public.projects (id,client_id,name) overriding system value values (9501,'00000000-0000-0000-0000-0000000000c1','Bakery website'),(9502,'00000000-0000-0000-0000-0000000000c2','Tours app');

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
-- the client's newest ticket
create or replace function pg_temp.tk(c text) returns bigint language sql security definer as $$ select max(id) from public.support_tickets where client_id = c::uuid $$;
grant execute on function pg_temp.tk(text) to authenticated;
create or replace function pg_temp.st(id bigint) returns text language sql security definer as $$ select status||'|'||coalesce((needs_reply_since is not null)::text,'') from public.support_tickets where id = $1 $$;
grant execute on function pg_temp.st(bigint) to authenticated;

-- ---------- MSG: messages land on tickets ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('MSG','a client writes from the portal exactly as before', $q$insert into public.messages (client_id,text) values ('00000000-0000-0000-0000-0000000000c1', E'Our checkout page shows an error\nIt started this morning.')$q$, true);
reset role;
select pg_temp.v('MSG','a new ticket opens, titled from the first line, waiting for a reply', $q$select subject||'|'||status||'|'||(needs_reply_since is not null) from public.support_tickets where id = pg_temp.tk('00000000-0000-0000-0000-0000000000c1')$q$, 'Our checkout page shows an error|new|true');
insert into ids values ('t1', pg_temp.tk('00000000-0000-0000-0000-0000000000c1'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2');
select pg_temp.t('MSG','another client writes a very long first line', $q$insert into public.messages (client_id,text) values ('00000000-0000-0000-0000-0000000000c2', repeat('Please help with my booking ', 10))$q$, true);
reset role;
select pg_temp.v('MSG','long subjects are shortened to 80 characters', $q$select char_length(subject)::text from public.support_tickets where id = pg_temp.tk('00000000-0000-0000-0000-0000000000c2')$q$, '78');
insert into ids values ('t2', pg_temp.tk('00000000-0000-0000-0000-0000000000c2'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('MSG','a client naming another client''s ticket is ignored (lands on their own)', $q$insert into public.messages (client_id,text,ticket_id) values ('00000000-0000-0000-0000-0000000000c1','Also the logo is blurry',(select v from ids where k='t2'))$q$, true);
reset role;
select pg_temp.v('MSG','both messages are on the client''s one ticket', $q$select count(*)::text from public.messages where ticket_id = (select v from ids where k='t1')$q$, '2');
select pg_temp.v('MSG','the other client''s ticket is untouched', $q$select count(*)::text from public.messages where ticket_id = (select v from ids where k='t2')$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('MSG','a reply from the existing support screen still works', $q$insert into public.messages (client_id,text,from_admin,read_by_admin) values ('00000000-0000-0000-0000-0000000000c1','We are checking it now.',true,true)$q$, true);
reset role;
select pg_temp.v('MSG','that reply counts as the first response and the ticket is open', $q$select status||'|'||(first_response_at is not null)||'|'||(needs_reply_since is null) from public.support_tickets where id=(select v from ids where k='t1')$q$, 'open|true|true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('MSG','replying from Helpdesk and waiting for the client', $q$select public.hd_reply((select v from ids where k='t1'),'Can you send a screenshot?','waiting_client')$q$, true);
select pg_temp.v('MSG','the ticket waits for the client', $q$select pg_temp.st((select v from ids where k='t1'))$q$, 'waiting_client|false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('MSG','the client answers', $q$insert into public.messages (client_id,text) values ('00000000-0000-0000-0000-0000000000c1','Screenshot attached by email.')$q$, true);
select pg_temp.v('MSG','the client still sees their whole conversation in the portal', $q$select count(*)::text from public.messages where client_id='00000000-0000-0000-0000-0000000000c1'$q$, '5');
select pg_temp.v('MSG','the client cannot see tickets', $q$select count(*)::text from public.support_tickets$q$, '0');
select pg_temp.v('MSG','the client answering puts it back to open, needing a reply', $q$select pg_temp.st((select v from ids where k='t1'))$q$, 'open|true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('MSG','replying and resolving in one step', $q$select public.hd_reply((select v from ids where k='t1'),'Fixed: the payment plug-in was out of date.','resolved')$q$, true);
select pg_temp.v('MSG','resolved with the reply as the resolution', $q$select status||'|'||resolution from public.support_tickets where id=(select v from ids where k='t1')$q$, 'resolved|Fixed: the payment plug-in was out of date.');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('MSG','the client writes again within 7 days', $q$insert into public.messages (client_id,text) values ('00000000-0000-0000-0000-0000000000c1','It is broken again.')$q$, true);
reset role;
select pg_temp.v('MSG','the same ticket is reopened, not a new one', $q$select (pg_temp.tk('00000000-0000-0000-0000-0000000000c1') = (select v from ids where k='t1'))||'|'||pg_temp.st((select v from ids where k='t1'))$q$, 'true|open|true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('MSG','resolve again', $q$select public.hd_status((select v from ids where k='t1'),'resolved','Cleared the cache; working.')$q$, true);
reset role;
update public.support_tickets set resolved_at = now() - interval '8 days' where id = (select v from ids where k='t1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('MSG','the client writes more than 7 days after it was resolved', $q$insert into public.messages (client_id,text) values ('00000000-0000-0000-0000-0000000000c1','New question about invoices')$q$, true);
reset role;
select pg_temp.v('MSG','that opens a new ticket', $q$select (pg_temp.tk('00000000-0000-0000-0000-0000000000c1') <> (select v from ids where k='t1'))::text||'|'||(select subject from public.support_tickets where id=pg_temp.tk('00000000-0000-0000-0000-0000000000c1'))$q$, 'true|New question about invoices');
insert into ids values ('t3', pg_temp.tk('00000000-0000-0000-0000-0000000000c1'));
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec3');
select pg_temp.t('MSG','a manager closes the resolved ticket', $q$select public.hd_status((select v from ids where k='t1'),'closed')$q$, true);
select pg_temp.t('MSG','a closed ticket takes no more replies', $q$select public.hd_reply((select v from ids where k='t1'),'One more thing')$q$, false);
select pg_temp.t('MSG','a staff message naming another client''s ticket is refused', $q$insert into public.messages (client_id,text,from_admin,read_by_admin,ticket_id) values ('00000000-0000-0000-0000-0000000000c1','x',true,true,(select v from ids where k='t2'))$q$, false);
reset role;
select pg_temp.v('MSG','every client message is on a ticket', $q$select count(*)::text from public.messages where ticket_id is null and not from_admin$q$, '0');

-- ---------- TEAM: assigning, triage, escalation ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec2');
select pg_temp.t('TEAM','a viewer (support.view only) cannot take a ticket', $q$select public.hd_assign((select v from ids where k='t3'),'00000000-0000-0000-0000-000000000ec2')$q$, false);
select pg_temp.t('TEAM','a viewer cannot reply', $q$select public.hd_reply((select v from ids where k='t3'),'hi')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('TEAM','an agent takes a ticket', $q$select public.hd_assign((select v from ids where k='t3'),'00000000-0000-0000-0000-000000000ec1')$q$, true);
select pg_temp.t('TEAM','an agent cannot hand it to someone else', $q$select public.hd_assign((select v from ids where k='t3'),'00000000-0000-0000-0000-000000000ec3')$q$, false);
select pg_temp.t('TEAM','an agent can give up their own ticket', $q$select public.hd_assign((select v from ids where k='t3'),null)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec3');
select pg_temp.t('TEAM','a manager assigns it to the manager', $q$select public.hd_assign((select v from ids where k='t3'),'00000000-0000-0000-0000-000000000ec3')$q$, true);
select pg_temp.t('TEAM','a manager cannot give it to staff without support.reply', $q$select public.hd_assign((select v from ids where k='t3'),'00000000-0000-0000-0000-000000000ec4')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('TEAM','an agent cannot take a ticket someone else has', $q$select public.hd_assign((select v from ids where k='t3'),'00000000-0000-0000-0000-000000000ec1')$q$, false);
select pg_temp.t('TEAM','an agent cannot unassign someone else', $q$select public.hd_assign((select v from ids where k='t3'),null)$q$, false);
select pg_temp.t('TEAM','triage: urgent, billing, linked to the client''s project', $q$select public.hd_triage((select v from ids where k='t3'),'urgent','billing',9501)$q$, true);
select pg_temp.t('TEAM','another client''s project cannot be linked', $q$select public.hd_triage((select v from ids where k='t3'),'urgent','billing',9502)$q$, false);
select pg_temp.t('TEAM','an unknown category is refused', $q$select public.hd_triage((select v from ids where k='t3'),'urgent','gossip',null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec5');
select pg_temp.t('TEAM','someone with support.reply through their position can take a ticket', $q$select public.hd_assign((select v from ids where k='t2'),'00000000-0000-0000-0000-000000000ec5')$q$, true);
select pg_temp.t('TEAM','and give it up again', $q$select public.hd_assign((select v from ids where k='t2'),null)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec2');
select pg_temp.t('TEAM','escalating without a reason is refused', $q$select public.hd_escalate((select v from ids where k='t2'),'')$q$, false);
select pg_temp.t('TEAM','a viewer escalates a normal ticket to managers', $q$select public.hd_escalate((select v from ids where k='t2'),'Client says this is the third time.')$q$, true);
select pg_temp.v('TEAM','escalation raises priority to high', $q$select escalation||'|'||priority from public.support_tickets where id=(select v from ids where k='t2')$q$, '1|high');
select pg_temp.t('TEAM','escalate again to the owner', $q$select public.hd_escalate((select v from ids where k='t2'),'Manager is away; client threatening to leave.')$q$, true);
select pg_temp.t('TEAM','no level above the owner', $q$select public.hd_escalate((select v from ids where k='t2'),'Again please')$q$, false);
select pg_temp.t('TEAM','a viewer adds an internal note', $q$select public.hd_note((select v from ids where k='t2'),'Called the client; they will reply tonight.')$q$, true);

-- ---------- WORK: status rules ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec2');
select pg_temp.t('WORK','a viewer cannot change status', $q$select public.hd_status((select v from ids where k='t2'),'waiting_client')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('WORK','resolving without saying how is refused', $q$select public.hd_status((select v from ids where k='t2'),'resolved','ok')$q$, false);
select pg_temp.t('WORK','closing an unresolved ticket is refused', $q$select public.hd_status((select v from ids where k='t2'),'closed')$q$, false);
select pg_temp.t('WORK','an agent resolves it', $q$select public.hd_status((select v from ids where k='t2'),'resolved','Moved the booking to Friday as asked.')$q$, true);
select pg_temp.t('WORK','an agent cannot close (managers close)', $q$select public.hd_status((select v from ids where k='t2'),'closed')$q$, false);
select pg_temp.t('WORK','an agent can reopen a resolved ticket', $q$select public.hd_status((select v from ids where k='t2'),'open','Client called back')$q$, true);
select pg_temp.t('WORK','an agent cannot reopen a closed ticket', $q$select public.hd_status((select v from ids where k='t1'),'open')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec3');
select pg_temp.t('WORK','a manager reopens a closed ticket', $q$select public.hd_status((select v from ids where k='t1'),'open','Client disputes the fix')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.t('WORK','an agent logs a phone request for a client', $q$select public.hd_open('00000000-0000-0000-0000-0000000000c2','Wants a second booking page','Called at 10:00; wants a page for group tours.','normal','website')$q$, true, 't4');
select pg_temp.v('WORK','it opens with the details as a note and sends nothing to the client', $q$select status||'|'||(select count(*) from public.messages where ticket_id=(select v from ids where k='t4'))||'|'||(select note from public.support_ticket_events where ticket_id=(select v from ids where k='t4') and kind='opened') from public.support_tickets where id=(select v from ids where k='t4')$q$, 'open|0|Called at 10:00; wants a page for group tours.');
select pg_temp.t('WORK','a ticket for a non-client is refused', $q$select public.hd_open('00000000-0000-0000-0000-000000000ec2','x subject','details here',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec2');
select pg_temp.t('WORK','a viewer cannot log tickets', $q$select public.hd_open('00000000-0000-0000-0000-0000000000c2','Another','Details here ok',null,null)$q$, false);

-- ---------- LIST: views, targets, reading ----------
reset role;
-- t3 urgent waiting 5 h (target 4 h); t4 normal waiting 30 h (target 24 h); t1 low waiting 30 h (target 72 h)
update public.support_tickets set needs_reply_since = now() - interval '5 hours' where id = (select v from ids where k='t3');
update public.support_tickets set needs_reply_since = now() - interval '30 hours' where id = (select v from ids where k='t4');
update public.support_tickets set needs_reply_since = now() - interval '30 hours', priority = 'low' where id = (select v from ids where k='t1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec1');
select pg_temp.v('LIST','overdue: urgent after 4 h and normal after 24 h, not low after 30 h', $q$select string_agg(x->>'id', ',' order by (x->>'id')::bigint) = (select string_agg(v::text, ',' order by v) from ids where k in ('t3','t4')) from json_array_elements(public.hd_list('overdue')->'tickets') x$q$, 'true');
select pg_temp.v('LIST','overdue tickets come first in the inbox', $q$select (public.hd_list('inbox')->'tickets'->0->>'overdue') || '|' || (public.hd_list('inbox')->'tickets'->0->>'priority')$q$, 'true|urgent');
select pg_temp.v('LIST','counts for each view', $q$select (c->>'inbox')||','||(c->>'unassigned')||','||(c->>'overdue')||','||(c->>'escalated') from (select public.hd_list()->'counts' c) x$q$, '4,3,2,1');
select pg_temp.v('LIST','search by client company', $q$select json_array_length(public.hd_list('all','acme')->'tickets')::text$q$, '2');
select pg_temp.v('LIST','resolved and closed tickets are in Done', $q$select json_array_length(public.hd_list('done')->'tickets')::text$q$, '0');
select pg_temp.v('LIST','a ticket shows its thread in order', $q$select string_agg(left(m->>'text',12), ' / ' order by ord) from json_array_elements(public.hd_get((select v from ids where k='t1'))->'messages') with ordinality x(m, ord)$q$, 'Our checkout / Also the log / We are check / Can you send / Screenshot a / Fixed: the p / It is broken');
select pg_temp.v('LIST','unread client messages are counted', $q$select public.hd_get((select v from ids where k='t3'))->>'unread'$q$, '1');
select pg_temp.t('LIST','opening a ticket marks its client messages read', $q$select public.hd_seen((select v from ids where k='t3'))$q$, true);
select pg_temp.v('LIST','unread is now 0', $q$select public.hd_get((select v from ids where k='t3'))->>'unread'$q$, '0');
select pg_temp.v('LIST','an agent may only assign themselves', $q$select string_agg(a->>'name', ',') from json_array_elements(public.hd_get((select v from ids where k='t3'))->'agents') a$q$, 'h1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec3');
select pg_temp.v('LIST','a manager sees everyone who can take tickets', $q$select string_agg(a->>'name', ',' order by a->>'name') from json_array_elements(public.hd_get((select v from ids where k='t3'))->'agents') a$q$, 'h1,h3,h5,owner');
select pg_temp.v('LIST','mine shows the manager''s ticket', $q$select string_agg(x->>'id', ',') = (select v::text from ids where k='t3') from json_array_elements(public.hd_list('mine')->'tickets') x$q$, 'true');
select pg_temp.v('LIST','figures for the last 30 days', $q$select (s->>'opened')||','||(s->>'active')||','||(s->>'overdue')||','||(s->'by_category'->>'billing') from (select public.hd_stats(30)::jsonb s) x$q$, '4,4,2,1');

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec4');
select pg_temp.t('ACC','staff without support access cannot list tickets', $q$select public.hd_list()$q$, false);
select pg_temp.v('ACC','and see no ticket rows', $q$select count(*)::text from public.support_tickets$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec9');
select pg_temp.t('ACC','a suspended agent cannot reply', $q$select public.hd_reply((select v from ids where k='t3'),'hello')$q$, false);
select pg_temp.t('ACC','a suspended agent cannot list', $q$select public.hd_list()$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client cannot use Helpdesk', $q$select public.hd_list()$q$, false);
select pg_temp.t('ACC','a client cannot read the history', $q$select public.hd_get((select v from ids where k='t3'))$q$, false);
select pg_temp.t('ACC','a client cannot write tickets directly', $q$insert into public.support_tickets (client_id,subject) values ('00000000-0000-0000-0000-0000000000c1','Mine')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ec3');
select pg_temp.t('ACC','even a manager cannot edit tickets directly', $q$update public.support_tickets set status='closed'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('ACC','the owner can reply', $q$select public.hd_reply((select v from ids where k='t4'),'We will build the group page next week.')$q$, true);

-- ---------- HIST ----------
select pg_temp.v('HIST','the first ticket''s history in order, with who', $q$select string_agg((e->>'kind')||'@'||coalesce(e->>'actor_name','-'), ',' order by (e->>'at')::timestamptz, ord desc) from json_array_elements(public.hd_get((select v from ids where k='t1'))->'history') with ordinality x(e, ord)$q$,
  'opened@c1,reply@h1,reply@h1,status@h1,status@c1,reply@h1,resolved@h1,reopened@c1,resolved@h1,closed@h3,reopened@h3');
select pg_temp.v('HIST','escalations keep their reasons and levels', $q$select string_agg((e->'detail'->>'level')||':'||(e->>'note'), ' / ' order by (e->>'at')::timestamptz) from json_array_elements(public.hd_get((select v from ids where k='t2'))->'history') e where e->>'kind'='escalated'$q$,
  '1:Client says this is the third time. / 2:Manager is away; client threatening to leave.');
select pg_temp.v('HIST','assignment changes name who had it', $q$select string_agg(coalesce(e->'detail'->>'from','nobody')||'>'||coalesce(e->'detail'->>'to','nobody'), ',' order by (e->>'at')::timestamptz) from json_array_elements(public.hd_get((select v from ids where k='t3'))->'history') e where e->>'kind'='assigned'$q$, 'nobody>h1,h1>nobody,nobody>h3');
reset role;
select pg_temp.t('HIST','history cannot be edited even by the database owner', $q$update public.support_ticket_events set note='x'$q$, false);
select pg_temp.v('HIST','tickets are also in the existing activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='support_tickets'$q$, 'true');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;
