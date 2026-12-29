#!/bin/sh
# HQ home blocks and position apps (29 Dec 2026): the routine, work list and KPI migrations on a throw-away local database,
# then this one and its checks. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/home-blocks/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; P1="$D/../position-routines"; P2="$D/../leadership-routines"; P3="$D/../one-work-list"; P4="$D/../position-kpis"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists hb_hq" -c "create database hb_hq"
$P -d hb_hq -f "$P1/stubs.sql" -f "$P2/stubs.sql" -f "$P3/stubs.sql" -f "$P4/stubs.sql" -f "$D/stubs.sql"
$P -d hb_hq -f "$R/supabase/migrations/20261227180000_position_routines.sql" -f "$R/supabase/migrations/20261227193000_team_today_from_start.sql" \
  -f "$R/supabase/migrations/20261227210000_leadership_routines.sql" -f "$R/supabase/migrations/20261227213000_safety_check_people_only.sql" \
  -f "$R/supabase/migrations/20261228233000_one_work_list.sql" -f "$R/supabase/migrations/20261229213000_position_kpis.sql"
$P -d hb_hq -f "$R/supabase/migrations/20261229233000_home_blocks_position_apps.sql"
echo "-- home blocks checks"
psql -q -At -d hb_hq -f "$D/test.sql"
