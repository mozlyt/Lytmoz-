#!/bin/sh
# Lytmoz service routing (27 Dec 2026): all earlier routine and inbox migrations, then this one, on a throw-away local database.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/service-routing/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; M="$R/supabase/migrations"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists sr_hq" -c "create database sr_hq"
$P -d sr_hq -f "$D/../position-routines/stubs.sql" -f "$D/../leadership-routines/stubs.sql" -f "$D/../inboxes-follow-position/stubs.sql" -f "$D/stubs.sql"
$P -d sr_hq -f "$M/20261227180000_position_routines.sql" -f "$M/20261227193000_team_today_from_start.sql" -f "$M/20261227210000_leadership_routines.sql" \
  -f "$M/20261227213000_safety_check_people_only.sql" -f "$M/20261227220000_inboxes_follow_position.sql" -f "$M/20261227230000_lytmoz_service_routing.sql" >/dev/null
psql -q -At -d sr_hq -f "$D/test.sql"
