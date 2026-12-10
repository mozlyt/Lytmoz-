#!/bin/sh
# App 03: two people editing the position chain at the same moment. Private test database only (never production).
# Usage: PGHOST=... PGPORT=... sh tests/db/app03_cycle_race.sh <scratch-db-made-from-a-private-copy>
# Expected today: both edits commit and positions 1 and 2 report to each other (the loop guard does not lock).
DB=${1:?scratch database name}
psql -U postgres -d "$DB" -qc "insert into public.org_levels (level,name) values (2,'Executive') on conflict do nothing; insert into public.positions (id,title,level) overriding system value values (1,'A',2),(2,'B',2) on conflict do nothing; update public.positions set reports_to_position_id=null where id in (1,2);"
psql -U postgres -d "$DB" -qc "begin; update public.positions set reports_to_position_id=2 where id=1; select pg_sleep(3); commit;" >/dev/null 2>&1 &
sleep 1
psql -U postgres -d "$DB" -qc "update public.positions set reports_to_position_id=1 where id=2;"
wait
psql -U postgres -d "$DB" -tAc "select case when count(*)=2 then 'FAIL: loop created (1<->2)' else 'PASS: no loop' end from public.positions where (id=1 and reports_to_position_id=2) or (id=2 and reports_to_position_id=1)"
