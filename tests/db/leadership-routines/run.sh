#!/bin/sh
# Leadership routines (27 Dec 2026): round 1's stand-in and checks, then this migration and its checks, on a throw-away local database.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/leadership-routines/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; P1="$D/../position-routines"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists lr_hq" -c "create database lr_hq"
$P -d lr_hq -f "$P1/stubs.sql" -f "$D/stubs.sql"
$P -d lr_hq -f "$R/supabase/migrations/20261227180000_position_routines.sql" -f "$R/supabase/migrations/20261227193000_team_today_from_start.sql"
echo "-- round 1 checks, before this migration"
psql -q -At -d lr_hq -f "$P1/test.sql"
$P -d lr_hq -f "$R/supabase/migrations/20261227210000_leadership_routines.sql" -f "$R/supabase/migrations/20261227213000_safety_check_people_only.sql"
echo "-- leadership routines checks"
psql -q -At -d lr_hq -f "$D/test.sql"
