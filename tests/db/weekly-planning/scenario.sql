-- Stand-in data for the phone pictures (tests/ui/weekly-planning-shots.mjs), on the local copy only. Run after stubs + migrations.
update public.profiles set name = case id::text
  when '00000000-0000-0000-0000-000000000002' then 'Kofi Mensah' when '00000000-0000-0000-0000-000000000003' then 'Esi Owusu'
  when '00000000-0000-0000-0000-000000000004' then 'Yaw Boateng' when '00000000-0000-0000-0000-000000000005' then 'Kojo Asante'
  when '00000000-0000-0000-0000-000000000006' then 'Abena Darko' when '00000000-0000-0000-0000-000000000007' then 'Ama Owusu' else name end;
insert into public.org_permissions(key) values ('work.assign') on conflict do nothing;
insert into public.permission_grants values ('meetings.manage', 1), ('work.assign', 3), ('work.assign', 11);
insert into public.teams values (1, 'Client care', '00000000-0000-0000-0000-000000000005');
insert into public.team_members values (1, '00000000-0000-0000-0000-000000000007');
update auth.cur set uid = '00000000-0000-0000-0000-000000000001';
\o /dev/null
select public.pl_series_save(null, 'Weekly planning meeting', 1, '08:00', 60, 1, 4, 'jitsi', '', 'Bring this week''s client numbers.', true);
\o
create temp table m1 as select id from public.hq_meetings where kind = 'planning';
update auth.cur set uid = '00000000-0000-0000-0000-000000000003';
select public.pl_part_save(null, (select id from m1), null, 'Ravella site preview sent to the client', null) as id \gset p_esi_
update auth.cur set uid = '00000000-0000-0000-0000-000000000005';
select public.pl_part_save(null, (select id from m1), null, 'Every client chat answered within one hour', null) as id \gset p_kojo_
update auth.cur set uid = '00000000-0000-0000-0000-000000000002';
select public.pl_part_save(null, (select id from m1), null, 'Two new paying website clients signed', null) as id \gset p_kofi_
update auth.cur set uid = '00000000-0000-0000-0000-000000000001';
select public.pl_part_save(null, (select id from m1), null, 'First Sales Rep hired', null) as id \gset p_own_
-- the first meeting was last Monday, 21 Dec at 08:00 Accra
update public.hq_meetings set starts_at = '2026-12-21 08:00+00', ends_at = '2026-12-21 09:00+00', title = 'Weekly planning meeting · 21 Dec' where id = (select id from m1);
update public.hq_meeting_parts set due_on = '2026-12-24' where id = :p_esi_id;
update public.hq_meeting_parts set due_on = '2026-12-27' where id in (:p_kojo_id, :p_own_id);
update public.hq_meeting_parts set due_on = '2026-12-31' where id = :p_kofi_id;
\o /dev/null
select public.pl_finalise((select id from m1), 'Went through the client list. Ravella preview first; chats need faster answers.', 'Ravella preview this week. Weekend chats covered by Kojo.',
  array['00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000005']::uuid[]);
\o
update public.hq_meetings set finalised_at = '2026-12-21 08:55+00' where id = (select id from m1);
update auth.cur set uid = '00000000-0000-0000-0000-000000000005';
\o /dev/null
select public.pl_report(:p_kojo_id, 'partly', 'Weekday chats all under an hour. Two Saturday chats waited 3 hours.');
\o
update auth.cur set uid = '00000000-0000-0000-0000-000000000002';
\o /dev/null
select public.pl_report(:p_kofi_id, 'done', 'Both signed on 23 Dec: a school site and a shop.');
\o
update auth.cur set uid = '00000000-0000-0000-0000-000000000001';
\o /dev/null
select public.pl_report(:p_own_id, 'not_done', 'Two interviews held, nobody right yet. Second round on 30 Dec.');
select public.pl_carry(:p_own_id);
\o
-- the coming meeting (Mon 28 Dec): parts written in advance
create temp table m2 as select id from public.hq_meetings where kind = 'planning' and status = 'scheduled';
update auth.cur set uid = '00000000-0000-0000-0000-000000000002';
\o /dev/null
select public.pl_part_save(null, (select id from m2), null, 'MOZLYT franchise pack ready to send to 3 partners', '2027-01-02');
\o
update auth.cur set uid = '00000000-0000-0000-0000-000000000005';
\o /dev/null
select public.pl_part_save(null, (select id from m2), null, 'Saturday chat cover rota agreed with the team', '2026-12-30');
\o
-- Leaders Room
insert into public.hq_meeting_chat(series_id, author, text, created_at) values
 ((select max(id) from public.hq_meeting_series), '00000000-0000-0000-0000-000000000003', 'The Ravella preview is ready on my side. I need their logo file before Wednesday.', '2026-12-26 10:12+00'),
 ((select max(id) from public.hq_meeting_series), '00000000-0000-0000-0000-000000000002', 'I''ll ask them today and post it here.', '2026-12-26 10:40+00'),
 ((select max(id) from public.hq_meeting_series), '00000000-0000-0000-0000-000000000005', 'For Monday: can we agree who covers Saturday chats from now on?', '2026-12-27 18:05+00');
