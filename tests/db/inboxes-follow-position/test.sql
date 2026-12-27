-- Inboxes follow the position: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.addrs(who text) returns text language sql as $$
  select coalesce(string_agg(a.local_part || case when m.via_position is null then '(hand)' else '' end, ',' order by a.local_part), '') from public.hq_mail_alias_members m join public.hq_mail_aliases a on a.id = m.alias_id where m.profile_id = who::uuid $$;
insert into public.hq_mail_aliases(id, local_part) values (1,'hr'),(2,'career'),(3,'support'),(4,'hello'),(5,'sales');
update public.positions set pack_addresses = '{1,2}' where code in ('hr_officer','hr_manager');
update public.positions set pack_addresses = '{3,4}' where code = 'csr';
update public.positions set pack_addresses = '{5,4}' where code = 'sales_rep';
-- New Joiner (07) is placed as CSR today: the starter pack gives support@ and hello@, marked with the position.
insert into public.position_assignments(position_id, profile_id, starts_on) values (15, '00000000-0000-0000-0000-000000000007', current_date);
select pg_temp.ok('a new CSR gets support@ and hello@ from the starter pack', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hello,support', pg_temp.addrs('00000000-0000-0000-0000-000000000007'));
select pg_temp.ok('existing holders are not changed by this update', pg_temp.addrs('00000000-0000-0000-0000-000000000002') = '' and pg_temp.addrs('00000000-0000-0000-0000-000000000003') = '');
-- the owner also ticks the joiner on hr@ by hand
insert into public.hq_mail_alias_members(alias_id, profile_id) values (1, '00000000-0000-0000-0000-000000000007');
-- also Sales Rep: hello@ is in both packs
insert into public.position_assignments(position_id, profile_id, starts_on) values (17, '00000000-0000-0000-0000-000000000007', current_date);
select pg_temp.ok('a second position adds sales@; hello@ is not doubled', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hello,hr(hand),sales,support', pg_temp.addrs('00000000-0000-0000-0000-000000000007'));
-- CSR ends today (still theirs today), then ended yesterday
update public.position_assignments set ends_on = current_date where position_id = 15 and profile_id = '00000000-0000-0000-0000-000000000007';
select pg_temp.ok('an end date of today keeps the addresses for today', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hello,hr(hand),sales,support');
update public.position_assignments set ends_on = current_date - 1 where position_id = 15 and profile_id = '00000000-0000-0000-0000-000000000007';
select pg_temp.ok('leaving CSR takes support@ away; hello@ stays with Sales; the hand-ticked hr@ stays', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hello,hr(hand),sales', pg_temp.addrs('00000000-0000-0000-0000-000000000007'));
select pg_temp.ok('the removal is in the security log', exists (select 1 from public.gov_events where event = 'email.pack_inboxes_removed' and target = '00000000-0000-0000-0000-000000000007' and after->>'addresses' = 'support@lytmoz.com'));
-- the owner takes hello@ out of the Sales pack
update public.positions set pack_addresses = '{5}' where code = 'sales_rep';
select pg_temp.ok('taking an address out of a starter pack takes it from holders who got it from the pack', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hr(hand),sales', pg_temp.addrs('00000000-0000-0000-0000-000000000007'));
-- an end date set ahead of time: the daily run
update public.position_assignments set ends_on = current_date + 3 where position_id = 17 and profile_id = '00000000-0000-0000-0000-000000000007';
select pg_temp.ok('an end date ahead keeps the address until then', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hr(hand),sales');
update public.position_assignments set ends_on = current_date - 1 where position_id = 17 and profile_id = '00000000-0000-0000-0000-000000000007';
select pg_temp.ok('after the last day only the hand-ticked address is left', pg_temp.addrs('00000000-0000-0000-0000-000000000007') = 'hr(hand)', pg_temp.addrs('00000000-0000-0000-0000-000000000007'));
select pg_temp.ok('the morning run is scheduled', exists (select 1 from cron.job where jobname = 'inboxes-follow-position' and command = 'select public.pk_inboxes_daily()'));
select pg_temp.ok('the morning run returns a count', public.pk_inboxes_daily() >= 0);
select pg_temp.ok('the giving functions now mark the position', position('via_position) select a.id, person, p.id' in pg_get_functiondef('public.pk_apply(uuid,bigint,uuid)'::regprocedure)) > 0
  and position('via_position) select a.id, pa.profile_id, p.id' in pg_get_functiondef('public.pos_pack_inboxes(bigint,boolean)'::regprocedure)) > 0);
select pg_temp.ok('the inner functions are closed to signed-in people', not has_function_privilege('authenticated','public.pk_inboxes_tidy(uuid)','execute')
  and not has_function_privilege('authenticated','public.chat_ai_auto_to()','execute') and not has_function_privilege('authenticated','public.pk_inboxes_daily()','execute'));

-- Live chats: Ama (04) holds CSR (and Sales) since the routines stand-in.
select pg_temp.ok('the next handed-over chat goes to the CSR holder', public.chat_ai_auto_to() = '00000000-0000-0000-0000-000000000004');
select public.chat_ai_done('10000000-0000-0000-0000-000000000001', 'Esi', 'Where is my order?', '', true, 'Order question', 'm');
select pg_temp.ok('the chat is marked as handed to the CSR, and the CSR is alerted, not the owner', (select handed_to from public.chat_ai_chats where customer = '10000000-0000-0000-0000-000000000001') = '00000000-0000-0000-0000-000000000004'
  and (select array_agg(to_) from public.alerts) = array['00000000-0000-0000-0000-000000000004'::uuid]);
update public.chat_ai_settings set hand_to = '00000000-0000-0000-0000-000000000003';
select public.chat_ai_done('10000000-0000-0000-0000-000000000002', 'Kofi', 'x', '', true, 'r', 'm');
select pg_temp.ok('a person the owner picked still comes first', (select handed_to from public.chat_ai_chats where customer = '10000000-0000-0000-0000-000000000002') = '00000000-0000-0000-0000-000000000003');
update public.chat_ai_settings set hand_to = null;
update public.position_assignments set ends_on = current_date - 1 where position_id = 15;
delete from public.alerts;
select public.chat_ai_done('10000000-0000-0000-0000-000000000003', 'Abena', 'x', '', true, 'r', 'm');
select pg_temp.ok('with nobody in customer service, the owner is alerted', (select array_agg(to_) from public.alerts) = array['00000000-0000-0000-0000-000000000001'::uuid]
  and (select handed_to from public.chat_ai_chats where customer = '10000000-0000-0000-0000-000000000003') is null);
select public.chat_ai_done('10000000-0000-0000-0000-000000000004', 'Yaw', 'Hello', 'Hi there', false, null, 'm');
select pg_temp.ok('a chat the AI answers itself goes to nobody', (select handed_to is null and not person from public.chat_ai_chats where customer = '10000000-0000-0000-0000-000000000004'));
update public.position_assignments set ends_on = null where position_id = 15;
update auth.cur set uid = '00000000-0000-0000-0000-000000000001';
select pg_temp.ok('Live chats settings name the CSR with the fewest chats this week', public.chat_ai_context()->>'auto_to_name' = 'New Joiner', public.chat_ai_context()::text);

-- Head of Finance
select pg_temp.ok('Head of Finance can record expenses, not approve them', exists (select 1 from public.permission_grants g join public.positions p on p.id = g.position_id where p.code = 'finance_manager' and g.permission = 'expenses.record')
  and not exists (select 1 from public.permission_grants g join public.positions p on p.id = g.position_id where p.code = 'finance_manager' and g.permission = 'expenses.approve'));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 300) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;
