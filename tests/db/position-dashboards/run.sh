#!/bin/sh
# Position dashboards (30 Dec 2026): the home-blocks run, then this migration and its checks on a throw-away local
# database. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/position-dashboards/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; P1="$D/../position-routines"; P2="$D/../leadership-routines"; P3="$D/../one-work-list"; P4="$D/../position-kpis"; P5="$D/../home-blocks"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists pd_hq" -c "create database pd_hq"
$P -d pd_hq -f "$P1/stubs.sql" -f "$P2/stubs.sql" -f "$P3/stubs.sql" -f "$P4/stubs.sql" -f "$P5/stubs.sql"
$P -d pd_hq -f "$R/supabase/migrations/20261227180000_position_routines.sql" -f "$R/supabase/migrations/20261227193000_team_today_from_start.sql" \
  -f "$R/supabase/migrations/20261227210000_leadership_routines.sql" -f "$R/supabase/migrations/20261227213000_safety_check_people_only.sql" \
  -f "$R/supabase/migrations/20261228233000_one_work_list.sql" -f "$R/supabase/migrations/20261229213000_position_kpis.sql" \
  -f "$R/supabase/migrations/20261229233000_home_blocks_position_apps.sql"
$P -d pd_hq -f "$D/stubs.sql"
# a little data before the migration: Ama (CSR, 15) reports to the HR Manager position (9) held by Chy
$P -d pd_hq -c "update public.positions set reports_to_position_id = 9 where id = 15" \
  -c "insert into public.position_apps(position_id, app_no, level) values (27, 10, 'use'), (27, 12, 'use'), (14, 13, 'use') on conflict do nothing" \
  -c "insert into public.position_apps(position_id, app_no, level) values (16, 47, 'use') on conflict do nothing"
$P -d pd_hq -f "$R/supabase/migrations/20261230190000_position_dashboards.sql"
echo "-- position dashboard checks"
psql -q -At -d pd_hq -f "$D/test.sql"
