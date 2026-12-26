\set ON_ERROR_STOP 1
-- people: owner O, staff A (manager), staff B (gig team), staff H (HR, unrelated), client C, client D
insert into profiles(id,name,email,role) values
 ('00000000-0000-0000-0000-00000000000a','Owner','owner@x.com','admin'),
 ('00000000-0000-0000-0000-0000000000a1','Ama Manager','ama@x.com','staff'),
 ('00000000-0000-0000-0000-0000000000b1','Kofi Gig','kofi@x.com','staff'),
 ('00000000-0000-0000-0000-0000000000f1','Chy HR','chy@x.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Abena Client','abena@client.com','client'),
 ('00000000-0000-0000-0000-0000000000d1','Dede Client','dede@client.com','client');
update profiles set chat_visible=true where role='client';
insert into staff(profile_id,title) values ('00000000-0000-0000-0000-00000000000a','Owner'),('00000000-0000-0000-0000-0000000000a1','Account manager'),('00000000-0000-0000-0000-0000000000b1','Marketer'),('00000000-0000-0000-0000-0000000000f1','HR');
insert into subscriptions values (11,'00000000-0000-0000-0000-0000000000c1','Move my stock · Standard','active'),(12,'00000000-0000-0000-0000-0000000000c1','Old gig · Basic','cancelled');
create or replace function t_as(u text) returns void language sql as $$ select set_config('t.uid', u, false) $$;
create or replace function ok(c boolean, what text) returns void language plpgsql as $$ begin if not coalesce(c,false) then raise exception 'FAIL: %', what; end if; raise notice 'ok: %', what; end $$;
create or replace function fails(q text, what text) returns void language plpgsql as $$ begin begin execute q; exception when others then raise notice 'ok: % (%)', what, sqlerrm; return; end; raise exception 'FAIL (no error): %', what; end $$;

-- owner sets manager and gig team
select t_as('00000000-0000-0000-0000-00000000000a');
select set_account_manager('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000a1');
select set_gig_team(11, array['00000000-0000-0000-0000-0000000000b1']::uuid[]);
select set_gig_team(12, array['00000000-0000-0000-0000-0000000000f1']::uuid[]); -- cancelled gig: HR on it must not count
select ok((client_contacts_admin()->'clients')::text like '%Abena%', 'owner sees clients for HQ card');
-- staff cannot set
select t_as('00000000-0000-0000-0000-0000000000a1');
select fails($$select set_account_manager('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000a1')$$, 'staff cannot set account managers');
select fails($$select set_gig_team(11, '{}'::uuid[])$$, 'staff cannot set gig teams');
-- client view
select t_as('00000000-0000-0000-0000-0000000000c1');
select ok(json_array_length(chat_people()) = 2, 'client sees exactly 2 people (manager + gig team)');
select ok(chat_people()::text like '%Your account manager%' and chat_people()::text like '%Your gig team · Move my stock%', 'labels');
select ok(chat_people()::text not like '%Owner%' and chat_people()::text not like '%Chy%' and chat_people()::text not like '%Dede%', 'owner, HR and other clients hidden');
select ok(json_array_length(my_contacts()) = 2, 'my_contacts has both');
select ok(chat_open('00000000-0000-0000-0000-0000000000a1') > 0, 'client opens chat with manager');
select ok(chat_open('00000000-0000-0000-0000-0000000000b1') > 0, 'client opens chat with gig team');
select fails($$select chat_open('00000000-0000-0000-0000-0000000000f1')$$, 'client cannot open chat with HR');
select fails($$select chat_open('00000000-0000-0000-0000-0000000000d1')$$, 'client cannot open chat with other client');
select fails($$select chat_open('00000000-0000-0000-0000-00000000000a')$$, 'client cannot start a chat with the owner');
-- owner can still open with client, and then the client may reply (chat_allowed true)
select t_as('00000000-0000-0000-0000-00000000000a');
select ok(chat_open('00000000-0000-0000-0000-0000000000c1') > 0, 'owner opens chat with client');
select ok(chat_allowed('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-00000000000a'), 'client may reply to owner');
select ok(chat_people()::text like '%Abena%' and chat_people()::text like '%Chy%', 'owner sees clients and staff');
-- staff views
select t_as('00000000-0000-0000-0000-0000000000a1');
select ok(chat_people()::text like '%Abena%', 'manager sees their client');
select t_as('00000000-0000-0000-0000-0000000000f1');
select ok(chat_people()::text not like '%Abena%', 'HR does not see the client');
select ok(chat_people()::text like '%Ama%', 'staff still see staff');
-- leaving staff drops off
update staff set status='left' where profile_id='00000000-0000-0000-0000-0000000000b1';
select t_as('00000000-0000-0000-0000-0000000000c1');
select ok(json_array_length(chat_people()) = 1, 'staff who left drop off the client list');
update staff set status='active' where profile_id='00000000-0000-0000-0000-0000000000b1';

-- email bridge: staff message to client, notify
select t_as('00000000-0000-0000-0000-0000000000a1');
insert into chat_messages(thread_id, text) select id, 'Your designs are ready' from chat_threads where '00000000-0000-0000-0000-0000000000a1' in (a,b) and '00000000-0000-0000-0000-0000000000c1' in (a,b);
create temp table n as select client_notify_prepare('chat', null, (select id from chat_threads where '00000000-0000-0000-0000-0000000000a1' in (a,b) and '00000000-0000-0000-0000-0000000000c1' in (a,b))) j;
select ok((select j->>'reply_to' ~ '^reply\+[0-9a-f]{24}@lytmoz\.com$' from n), 'reply address made');
select ok((select j->>'text' like '%Your designs are ready%' and j->>'text' like '%portal.html#chat%' from n), 'email has message and portal link');
select ok((select j->'to'->>0 = 'abena@client.com' from n), 'goes to client email');
select ok(client_notify_prepare('chat', null, (select id from chat_threads where '00000000-0000-0000-0000-0000000000a1' in (a,b) and '00000000-0000-0000-0000-0000000000c1' in (a,b))) is null, 'no second email within 10 minutes');
select fails($$select client_notify_prepare('chat', null, 999)$$, 'cannot notify a chat you are not in');
-- client online: no email
update profiles set last_seen = now() where id='00000000-0000-0000-0000-0000000000c1';
delete from client_mail_log;
select ok(client_notify_prepare('chat', null, (select id from chat_threads where '00000000-0000-0000-0000-0000000000a1' in (a,b) and '00000000-0000-0000-0000-0000000000c1' in (a,b))) is null, 'no email while client is in the portal');
update profiles set last_seen = now() - interval '1 day' where id='00000000-0000-0000-0000-0000000000c1';
-- client cannot call notify
select t_as('00000000-0000-0000-0000-0000000000c1');
select fails($$select client_notify_prepare('desk', '00000000-0000-0000-0000-0000000000c1', null)$$, 'client cannot send notifications');

-- inbound
select t_as('');
select ok(client_mail_bridge((select j->>'reply_to' from n), 'abena@client.com', 'Thanks, looks great')->>'routed' = 'chat', 'email reply lands in the chat');
select ok(exists(select 1 from chat_messages where text='Thanks, looks great' and sender='00000000-0000-0000-0000-0000000000c1' and via_email), 'posted as client, marked by email');
select ok(client_mail_bridge((select j->>'reply_to' from n), 'someone@else.com', 'spoof') ->>'routed' is null, 'other sender is not posted');
select ok(client_mail_bridge('reply+000000000000000000000000@lytmoz.com', 'abena@client.com', 'x') ->>'routed' is null, 'unknown token ignored');
select ok(client_mail_bridge('hello@lytmoz.com', 'Abena@Client.com', 'Hello from email')->>'routed' = 'desk', 'plain email from saved address goes to support desk');
select ok(exists(select 1 from messages where text='Hello from email' and via_email and not from_admin), 'desk row stored');
select ok(client_mail_bridge('hello@lytmoz.com', 'stranger@x.com', 'hi')->>'routed' is null, 'unknown sender stays in inbox only');
select ok(client_mail_bridge('hello@other.com', 'abena@client.com', 'hi')->>'routed' is null, 'other domain ignored');
-- desk notify by owner
select t_as('00000000-0000-0000-0000-00000000000a');
insert into messages(client_id, text, from_admin, read_by_admin) values ('00000000-0000-0000-0000-0000000000c1','We got it',true,true);
select ok(client_notify_prepare('desk','00000000-0000-0000-0000-0000000000c1',null)->>'text' like '%We got it%', 'support reply emailed');
select 'ALL PASSED';
