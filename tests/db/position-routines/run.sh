#!/bin/sh
# Position routines (27 Dec 2026): runs the migration on a throw-away local database built from stand-ins, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/position-routines/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists pr_hq" -c "create database pr_hq"
$P -d pr_hq -f "$D/stubs.sql"; $P -d pr_hq -f "$R/supabase/migrations/20261227180000_position_routines.sql" -f "$R/supabase/migrations/20261227193000_team_today_from_start.sql"
psql -q -At -d pr_hq -f "$D/test.sql"
