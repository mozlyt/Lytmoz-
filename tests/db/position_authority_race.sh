#!/bin/sh
# Position & authority audit: simultaneous actions. Run ONLY against a disposable database made from a private copy.
# Usage: PGHOST=... PGPORT=... sh tests/db/position_authority_race.sh <scratch-db>
# Each case runs two sessions that overlap by ~2 seconds, then counts the result. PASS = the rule held.
set -u
DB=${1:?scratch database name}
Q="psql -U postgres -d $DB -qtA"
OWNER=00000000-0000-0000-0000-0000000000a1
as_owner="select set_config('request.jwt.claims', '{\"sub\":\"$OWNER\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"
as_user() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }

$Q >/dev/null <<SQL
insert into auth.users (id,email) values ('$OWNER','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','s1@example.com'),('00000000-0000-0000-0000-0000000000b2','s2@example.com'),
 ('00000000-0000-0000-0000-0000000000e1','new1@example.com'),('00000000-0000-0000-0000-0000000000e2','new2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('$OWNER','Owner','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000b1','S1','s1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b2','S2','s2@example.com','staff'),('00000000-0000-0000-0000-0000000000e1','New1','new1@example.com','client'),
 ('00000000-0000-0000-0000-0000000000e2','New2','new2@example.com','client') on conflict (id) do update set role=excluded.role, email=excluded.email;
insert into public.staff (profile_id) values ('00000000-0000-0000-0000-0000000000b1'),('00000000-0000-0000-0000-0000000000b2') on conflict do nothing;
insert into public.org_levels (level,name) values (2,'Executive'),(5,'Staff') on conflict do nothing;
insert into public.positions (id,title,level,max_holders) overriding system value values (9301,'Race CEO',2,1),(9302,'Race COO',2,1),(9311,'Chain A',2,null),(9312,'Chain B',2,null) on conflict do nothing;
SQL

# 1. two appointments to a one-person seat at the same moment (owner tool member_change)
$Q -c "begin; $as_owner select public.member_change('00000000-0000-0000-0000-0000000000b1','add',9301); select pg_sleep(3); commit;" >/dev/null 2>&1 &
sleep 1
$Q -c "begin; $as_owner select public.member_change('00000000-0000-0000-0000-0000000000b2','add',9301); commit;" >/dev/null 2>&1
wait
$Q -c "select case when count(*) <= 1 then 'PASS' else 'FAIL' end || ' | one-person seat, two simultaneous member_change appointments | holders: ' || count(*) from public.position_assignments where position_id=9301"

# 2. two invitations for one seat accepted at the same moment
$Q >/dev/null -c "begin; $as_owner insert into public.staff_invites (name,email,position_id) values ('New1','new1@example.com',9302); insert into public.staff_invites (name,email,position_id) values ('New2','new2@example.com',9302); commit;"
T1=$($Q -c "select token from public.staff_invites where email='new1@example.com'"); T2=$($Q -c "select token from public.staff_invites where email='new2@example.com'")
$Q -c "begin; $(as_user 00000000-0000-0000-0000-0000000000e1) select public.accept_invite('$T1'); select pg_sleep(3); commit;" >/dev/null 2>&1 &
sleep 1
$Q -c "begin; $(as_user 00000000-0000-0000-0000-0000000000e2) select public.accept_invite('$T2'); commit;" >/dev/null 2>&1
wait
$Q -c "select case when count(*) <= 1 then 'PASS' else 'FAIL' end || ' | one-person seat, two invitations accepted at the same moment | holders: ' || count(*) from public.position_assignments where position_id=9302"

# 3. two position-chain edits at the same moment
$Q -c "begin; $as_owner update public.positions set reports_to_position_id=9312 where id=9311; select pg_sleep(3); commit;" >/dev/null 2>&1 &
sleep 1
$Q -c "begin; $as_owner update public.positions set reports_to_position_id=9311 where id=9312; commit;" >/dev/null 2>&1
wait
$Q -c "select case when count(*) = 2 then 'FAIL' else 'PASS' end || ' | two simultaneous position edits cannot form a loop | positions in a loop: ' || case when count(*)=2 then 2 else 0 end from public.positions where (id=9311 and reports_to_position_id=9312) or (id=9312 and reports_to_position_id=9311)"
