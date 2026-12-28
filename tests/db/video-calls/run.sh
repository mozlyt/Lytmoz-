#!/bin/sh
# Video calls in HQ (28 Dec 2026): App 70, weekly planning and this migration on a throw-away local database, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/video-calls/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; W="$D/../weekly-planning"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
export PGOPTIONS='-c check_function_bodies=off'
P="psql -q -v ON_ERROR_STOP=1"
A70=$(mktemp); awk '/^-- =+ App 72/{exit} {print}' "$R/supabase/migrations/20261218073011_app70_72_meetings_workflow.sql" > "$A70"; echo 'commit;' >> "$A70"
$P -d postgres -c "drop database if exists vc_hq" -c "create database vc_hq"
$P -d vc_hq -f "$W/stubs.sql" -f "$D/stubs.sql" -f "$A70" -f "$R/supabase/migrations/20261228000000_weekly_planning.sql" -f "$R/supabase/migrations/20261228190000_video_calls.sql"
rm -f "$A70"
psql -q -At -d vc_hq -f "$D/test.sql"
