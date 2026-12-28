#!/bin/sh
# One work list (28 Dec 2026): earlier routine migrations on a throw-away local database, then this one and its checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/one-work-list/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; P1="$D/../position-routines"; P2="$D/../leadership-routines"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists wl_hq" -c "create database wl_hq"
$P -d wl_hq -f "$P1/stubs.sql" -f "$P2/stubs.sql" -f "$D/stubs.sql"
$P -d wl_hq -f "$R/supabase/migrations/20261227180000_position_routines.sql" -f "$R/supabase/migrations/20261227193000_team_today_from_start.sql" \
  -f "$R/supabase/migrations/20261227210000_leadership_routines.sql" -f "$R/supabase/migrations/20261227213000_safety_check_people_only.sql"
$P -d wl_hq -f "$R/supabase/migrations/20261228230000_one_work_list.sql"
echo "-- one work list checks"
psql -q -At -d wl_hq -f "$D/test.sql"
