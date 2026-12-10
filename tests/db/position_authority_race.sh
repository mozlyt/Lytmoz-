#!/bin/sh
# Position & authority: simultaneous writes (issue #34). DISPOSABLE NON-PRODUCTION DATABASE ONLY.
# Usage: PGHOST=... PGPORT=... DISPOSABLE=yes sh tests/db/position_authority_race.sh <scratch-db> [repeats]
# It commits test rows, so the database must be a throw-away copy of the structure.
#
# Each scenario starts two sessions that overlap: session 1 writes, then holds its transaction ~2 s;
# session 2 writes 0.5 s later. Both exit codes and error texts are captured. A run PASSES only when
# exactly one session succeeds, the other fails with the expected message, AND the final invariant
# (holders <= limit, or no cycle) is verified by a separate query.
set -u
DB=${1:?scratch database name}; N=${2:-5}
case "${PGHOST:-}${DB}" in *supabase*|*rfcyjjtujrgzneokjfmd*) echo "ABORT: this looks like a Supabase/live target"; exit 2;; esac
[ "${DISPOSABLE:-}" = "yes" ] || { echo "ABORT: set DISPOSABLE=yes to confirm $DB is a throw-away database"; exit 2; }
Q="psql -X -U postgres -d $DB -qtA -v ON_ERROR_STOP=1"
echo "target: $($Q -c "select current_database()||' on '||coalesce(inet_server_addr()::text,'local socket')||' port '||current_setting('port')")"
$Q -c "select 1 from pg_proc where proname='position_assignment_guard'" | grep -q 1 && echo "fix migration: present" || echo "fix migration: NOT present (expect failures)"
OWNER=00000000-0000-0000-0000-0000000000a1
claims() { echo "select set_config('request.jwt.claims', '{\"sub\":\"$1\",\"role\":\"authenticated\",\"aal\":\"aal2\"}', true); set local role authenticated;"; }
$Q >/dev/null <<SQL
insert into auth.users (id,email) values ('$OWNER','owner@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('$OWNER','Owner','owner@example.com','admin') on conflict (id) do update set role='admin';
insert into public.org_levels (level,name) values (2,'Executive'),(5,'Staff') on conflict do nothing;
SQL
TMP=$(mktemp -d); PASS=0; FAIL=0

# race NAME EXPECTED_ERROR SQL1 SQL2 INVARIANT_SQL (returns 'ok' when the invariant holds)
race() {
  name=$1; expect=$2
  $Q -c "begin; $3; select pg_sleep(2); commit;" >"$TMP/o1" 2>"$TMP/e1" & p1=$!
  sleep 0.5
  $Q -c "begin; $4; commit;" >"$TMP/o2" 2>"$TMP/e2"; c2=$?
  wait $p1; c1=$?
  inv=$($Q -c "$5" 2>&1)
  ok=0; [ "$inv" = "ok" ] && ok=1
  oneok=0; if [ $c1 -eq 0 ] && [ $c2 -ne 0 ] && grep -q "$expect" "$TMP/e2"; then oneok=1; fi
  if [ $c2 -eq 0 ] && [ $c1 -ne 0 ] && grep -q "$expect" "$TMP/e1"; then oneok=1; fi
  if [ $ok -eq 1 ] && [ $oneok -eq 1 ]; then r=PASS; PASS=$((PASS+1)); else r=FAIL; FAIL=$((FAIL+1)); fi
  err=$(cat "$TMP/e1" "$TMP/e2" | grep -m1 ERROR | cut -c1-90)
  echo "$r | $name | exit codes s1=$c1 s2=$c2 | invariant: $inv | ${err:-no error}"
}

i=1
while [ $i -le "$N" ]; do
  base=$((20000 + i * 10))
  u() { printf '00000000-0000-0000-%04d-%012d' "$i" "$1"; }
  A=$(u 1); B=$(u 2); C=$(u 3); D=$(u 4); E=$(u 5); F=$(u 6)
  $Q >/dev/null <<SQL || { echo "setup failed in run $i"; exit 2; }
insert into auth.users (id,email) select x::uuid, 'r$i-'||n||'@example.com' from (values ('$A',1),('$B',2),('$C',3),('$D',4),('$E',5),('$F',6)) v(x,n) on conflict do nothing;
insert into public.profiles (id,name,email,role) select x::uuid, 'R$i-'||n, 'r$i-'||n||'@example.com', case when n in (5,6) then 'client' else 'staff' end from (values ('$A',1),('$B',2),('$C',3),('$D',4),('$E',5),('$F',6)) v(x,n)
  on conflict (id) do update set role=excluded.role, email=excluded.email;
insert into public.staff (profile_id) values ('$A'),('$B'),('$C'),('$D') on conflict do nothing;
insert into public.positions (id,title,level,max_holders) overriding system value values ($base+1,'Seat A $i',2,1),($base+2,'Seat B $i',2,1),($base+3,'Seat C $i',2,1),($base+4,'Chain X $i',2,null),($base+5,'Chain Y $i',2,null);
SQL
  # 1 two member_change appointments to one seat
  race "run $i: one-holder seat, two simultaneous member_change appointments" "already filled" \
    "$(claims $OWNER) select public.member_change('$A','add',$base+1)" "$(claims $OWNER) select public.member_change('$B','add',$base+1)" \
    "select case when count(*) <= 1 then 'ok' else count(*)||' holders' end from public.position_assignments where position_id=$base+1 and (ends_on is null or ends_on >= current_date)"
  # 2 two direct table writes to one seat (the old Position Catalogue path)
  race "run $i: one-holder seat, two simultaneous direct inserts" "already filled" \
    "$(claims $OWNER) insert into public.position_assignments (position_id,profile_id) values ($base+2,'$C')" "$(claims $OWNER) insert into public.position_assignments (position_id,profile_id) values ($base+2,'$D')" \
    "select case when count(*) <= 1 then 'ok' else count(*)||' holders' end from public.position_assignments where position_id=$base+2 and (ends_on is null or ends_on >= current_date)"
  # 3 two invitations for one seat accepted at once (second invite created with the invite check off, as an invite sent before the fix would be)
  $Q >/dev/null -c "begin; $(claims $OWNER) insert into public.staff_invites (name,email,position_id) values ('E','r$i-5@example.com',$base+3); commit;"
  $Q >/dev/null -c "alter table public.staff_invites disable trigger staff_invite_check; insert into public.staff_invites (name,email,position_id,invited_by) values ('F','r$i-6@example.com',$base+3,'$OWNER'); alter table public.staff_invites enable trigger staff_invite_check;"
  T1=$($Q -c "select token from public.staff_invites where email='r$i-5@example.com'"); T2=$($Q -c "select token from public.staff_invites where email='r$i-6@example.com'")
  race "run $i: one-holder seat, two invitations accepted at once" "already been filled\|already filled" \
    "$(claims $E) select public.accept_invite('$T1')" "$(claims $F) select public.accept_invite('$T2')" \
    "select case when count(*) <= 1 then 'ok' else count(*)||' holders' end from public.position_assignments where position_id=$base+3 and (ends_on is null or ends_on >= current_date)"
  # 4 position chain: X under Y and Y under X at once
  race "run $i: two simultaneous position edits that together make a loop" "cannot report to itself" \
    "$(claims $OWNER) update public.positions set reports_to_position_id=$base+5 where id=$base+4" "$(claims $OWNER) update public.positions set reports_to_position_id=$base+4 where id=$base+5" \
    "select case when count(*) = 2 then 'loop' else 'ok' end from public.positions where (id=$base+4 and reports_to_position_id=$base+5) or (id=$base+5 and reports_to_position_id=$base+4)"
  # 5 direct reporting lines: A reports to B and B reports to A at once
  race "run $i: two simultaneous reporting-line edits that together make a loop" "would create a loop" \
    "$(claims $OWNER) insert into public.reporting_lines (profile_id,manager_id,kind) values ('$A','$B','direct')" "$(claims $OWNER) insert into public.reporting_lines (profile_id,manager_id,kind) values ('$B','$A','direct')" \
    "select case when count(*) = 2 then 'loop' else 'ok' end from public.reporting_lines where kind='direct' and ends_on is null and ((profile_id='$A' and manager_id='$B') or (profile_id='$B' and manager_id='$A'))"
  # 6 supervisor links (staff.reports_to via member_set_links)
  race "run $i: two simultaneous supervisor changes that together make a loop" "reporting loop" \
    "$(claims $OWNER) select public.member_set_links('$C', null, '$D', '{}')" "$(claims $OWNER) select public.member_set_links('$D', null, '$C', '{}')" \
    "select case when count(*) = 2 then 'loop' else 'ok' end from public.staff where (profile_id='$C' and reports_to='$D') or (profile_id='$D' and reports_to='$C')"
  i=$((i+1))
done
rm -rf "$TMP"
echo "TOTAL: $PASS passed, $FAIL failed ($N runs x 6 scenarios)"
[ $FAIL -eq 0 ]
