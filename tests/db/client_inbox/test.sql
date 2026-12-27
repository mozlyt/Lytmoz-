-- Client HQ email checks. Ends with ALL PASSED. Never run against the live project.
\set ON_ERROR_STOP 1
create temp table r (n serial, name text, ok boolean, info text);
create function pg_temp.ok(n text, c boolean, i text default '') returns void language sql as $$ insert into r(name, ok, info) values (n, coalesce(c, false), i) $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return null; exception when others then return sqlerrm; end $$;
insert into public.profiles values
 ('00000000-0000-0000-0000-00000000000a','Owner','owner@lytmoz.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Ama Manager','ama@lytmoz.com','staff'),
 ('00000000-0000-0000-0000-0000000000b2','Kofi Agent','kofi@lytmoz.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Abena Client','Abena@Example.com','client'),
 ('00000000-0000-0000-0000-0000000000c2','Yaw Client','yaw@example.com','client'),
 ('00000000-0000-0000-0000-0000000000c3','New Client','new@example.com','client');
insert into public.staff(profile_id) values ('00000000-0000-0000-0000-0000000000b1'),('00000000-0000-0000-0000-0000000000b2');
insert into auth.users values ('00000000-0000-0000-0000-0000000000c1','Abena@Example.com', now()), ('00000000-0000-0000-0000-0000000000c2','yaw@example.com', now()),
 ('00000000-0000-0000-0000-0000000000c3','new@example.com', null), ('00000000-0000-0000-0000-0000000000b1','ama@lytmoz.com', now());
insert into public.hq_mail_aliases values (1,'hello','lytmoz.com','Receptionist',true),(2,'support','lytmoz.com','Lytmoz support team',false),(24,'support','mozlyt.com','MOZLYT Support',false);
insert into public.client_account_managers values ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000b1');

-- 1. Writing from Client HQ
set t.uid = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.ok('box: support@ on the main domain', (select addr from public.client_mail_box()) = 'support@lytmoz.com');
create temp table s1 as select public.client_mail_send('Website change', 'Please change my logo.') j;
select pg_temp.ok('send: stored as an email received at support@lytmoz.com',
 exists (select 1 from public.hq_mail m, s1 where m.id = (s1.j->>'id')::bigint and m.direction='in' and m.mailbox='support@lytmoz.com' and m.from_addr='abena@example.com'
   and m.from_name='Abena Client' and m.status='received' and m.alias_id=2 and m.provider_id like 'clienthq:%' and m.client_id='00000000-0000-0000-0000-0000000000c1'));
select pg_temp.ok('send: a conversation in Email & Inbox, Open, with the client', exists (select 1 from public.hq_mail_convs c, s1 where c.id=(s1.j->>'conv_id')::bigint and c.party='abena@example.com' and c.status='open' and c.subject='Website change' and c.alias_id=2));
select pg_temp.ok('route: given to the account manager', (select assigned_to from public.hq_mail_convs c, s1 where c.id=(s1.j->>'conv_id')::bigint) = '00000000-0000-0000-0000-0000000000b1');
select pg_temp.ok('route: the account manager is alerted once', (select count(*) from public.notes_sent where recipient='00000000-0000-0000-0000-0000000000b1') = 1);
select pg_temp.ok('send: empty message refused', pg_temp.err($$select public.client_mail_send('x', '   ')$$) like 'Write your message%');
select pg_temp.ok('send: long subject refused', pg_temp.err($$select public.client_mail_send(repeat('a',201), 'hi')$$) like 'Keep the subject%');
select public.client_mail_send('', 'Just a note');
select pg_temp.ok('send: no subject gets a plain one', exists (select 1 from public.hq_mail where subject = 'Message from Client HQ' and body_text = 'Just a note'));

-- 2. Staff reply from HQ, then the client replies from their own inbox and from Client HQ
reset t.uid;
insert into public.hq_mail(direction, mailbox, from_addr, to_addrs, subject, body_text, status, sent_by, in_reply_to)
 select 'out','support@lytmoz.com','support@lytmoz.com', array['abena@example.com'], 'Re: Website change', 'Sure, send the new logo.', 'sent', '00000000-0000-0000-0000-0000000000b2', (s1.j->>'id')::bigint from s1;
insert into public.hq_mail(direction, mailbox, from_addr, to_addrs, subject, body_text, status, sent_by)
 values ('out','support@lytmoz.com','support@lytmoz.com', array['abena@example.com'], 'Draft that failed', 'x', 'failed', '00000000-0000-0000-0000-0000000000b2');
select pg_temp.ok('reply from HQ: stays with the account manager', (select assigned_to from public.hq_mail_convs c, s1 where c.id=(s1.j->>'conv_id')::bigint) = '00000000-0000-0000-0000-0000000000b1');
insert into public.hq_mail(direction, mailbox, from_addr, from_name, to_addrs, subject, body_text, status) values ('in','support@lytmoz.com','ABENA@example.com','Abena', array['support@lytmoz.com'], 'RE: Website change', 'Logo attached.', 'received');
select pg_temp.ok('own inbox: linked to the client and joins the conversation',
 (select count(*) from public.hq_mail m, s1 where m.conv_id=(s1.j->>'conv_id')::bigint) = 3 and exists (select 1 from public.hq_mail where body_text='Logo attached.' and client_id='00000000-0000-0000-0000-0000000000c1'));
set t.uid = '00000000-0000-0000-0000-0000000000c1';
create temp table s2 as select public.client_mail_send('ignored', 'Thanks!', (select (j->>'conv_id')::bigint from s1)) j;
select pg_temp.ok('reply in Client HQ: same conversation, Re: subject, answers the last email',
 exists (select 1 from public.hq_mail m, s1, s2 where m.id=(s2.j->>'id')::bigint and m.conv_id=(s1.j->>'conv_id')::bigint and m.subject='Re: Website change' and m.in_reply_to is not null));

-- 3. What the client sees
create temp table l as select public.client_mail_list() j;
select pg_temp.ok('list: address and where email goes', (select j->>'address' from l)='abena@example.com' and (select j->>'to' from l)='support@lytmoz.com');
select pg_temp.ok('list: two conversations, newest first (the one with only a failed email left out)', jsonb_array_length((select j->'convs' from l)) = 2 and (select j->'convs'->0->>'subject' from l) = 'Website change', (select j::text from l));
select pg_temp.ok('list: four emails in order, the failed one left out',
 (select string_agg(x->>'dir' || ':' || (x->>'via'), ',' order by ord) from l, jsonb_array_elements(l.j->'convs'->0->'mails') with ordinality e(x, ord)) = 'in:hq,out:email,in:email,in:hq');
select pg_temp.ok('list: the conversation is with the Lytmoz support team', (select j->'convs'->0->>'with' from l) = 'Lytmoz support team');

-- 4. Other people, other domains, other clients
insert into public.hq_mail(direction, mailbox, from_addr, to_addrs, subject, body_text, status) values ('in','support@mozlyt.com','abena@example.com', array['support@mozlyt.com'], 'Massage gun order', 'Hi MOZLYT', 'received');
select pg_temp.ok('MOZLYT mail: not linked to the Lytmoz client and not in Client HQ',
 (select client_id from public.hq_mail where subject='Massage gun order') is null and jsonb_array_length(public.client_mail_list()->'convs') = 2
 and (select assigned_to from public.hq_mail_convs where subject='Massage gun order') is null);
set t.uid = '00000000-0000-0000-0000-0000000000c2';
select pg_temp.ok('another client: sees none of Abena''s email', jsonb_array_length(public.client_mail_list()->'convs') = 0);
select pg_temp.ok('another client: cannot reply in Abena''s conversation', pg_temp.err(format('select public.client_mail_send(%L, %L, %s)', 'x', 'y', (select j->>'conv_id' from s1))) like 'That email conversation is not yours%');
create temp table s3 as select public.client_mail_send('Hello', 'No manager yet') j;
select pg_temp.ok('no account manager: left for the team (not taken)', (select assigned_to from public.hq_mail_convs c, s3 where c.id=(s3.j->>'conv_id')::bigint) is null);
set t.uid = '00000000-0000-0000-0000-0000000000c3';
select pg_temp.ok('unconfirmed email: cannot send', pg_temp.err($$select public.client_mail_send('x','y')$$) like 'Confirm your email%');
select pg_temp.ok('unconfirmed email: empty list, still shows where to write', (select public.client_mail_list()->>'to') = 'support@lytmoz.com' and jsonb_array_length(public.client_mail_list()->'convs') = 0);
set t.uid = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.ok('staff: not a client, cannot use Client HQ email', pg_temp.err($$select public.client_mail_send('x','y')$$) like 'Only client accounts%' and pg_temp.err($$select public.client_mail_list()$$) like 'Only client accounts%');
reset t.uid;
select pg_temp.ok('signed out: refused', pg_temp.err($$select public.client_mail_send('x','y')$$) like 'Only client accounts%');

-- 5. Limits and the manager alert rules
set t.uid = '00000000-0000-0000-0000-0000000000c2';
do $$ begin for i in 1..29 loop perform public.client_mail_send('Bulk ' || i, 'x'); end loop; end $$;
select pg_temp.ok('limit: the 31st email in a day is refused', pg_temp.err($$select public.client_mail_send('x','y')$$) like 'You have sent 30 emails today%');
reset t.uid;
insert into public.hq_mail_alias_members values (2, '00000000-0000-0000-0000-0000000000b1');
delete from public.notes_sent;
set t.uid = '00000000-0000-0000-0000-0000000000c1';
select public.client_mail_send('Second topic', 'New question');
select pg_temp.ok('manager given support@: no second alert (the email alert reaches them)', (select count(*) from public.notes_sent) = 0
  and (select assigned_to from public.hq_mail_convs where subject='Second topic') = '00000000-0000-0000-0000-0000000000b1');
reset t.uid;
select pg_temp.ok('rights: clients and the public cannot run the inside helpers',
 not has_function_privilege('authenticated', 'public.client_mail_addr()', 'execute') and not has_function_privilege('anon', 'public.client_mail_send(text,text,bigint)', 'execute')
 and has_function_privilege('authenticated', 'public.client_mail_list()', 'execute'));

select n, case when ok then 'PASS' else 'FAIL' end, name, info from r order by n;
select case when bool_and(ok) then 'ALL PASSED (' || count(*) || ')' else 'FAILED: ' || count(*) filter (where not ok) end from r;
