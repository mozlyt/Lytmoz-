#!/bin/sh
# Project Manager desk (31 Dec 2026): the team-desk run, then this migration and its checks on a throw-away local database.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/project-desk/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists pd_hq" -c "create database pd_hq"
$P -d pd_hq -f "$R/tests/db/acting-owner/stubs.sql" -f "$R/supabase/migrations/20261228220000_acting_owner.sql" -f "$R/tests/db/board-room/stubs.sql" \
  -f "$R/supabase/migrations/20261228230000_board_room.sql" -f "$R/tests/db/ceo-desk/stubs.sql" -f "$R/supabase/migrations/20261229190000_ceo_desk.sql" \
  -f "$R/tests/db/coo-desk/stubs.sql" -f "$R/supabase/migrations/20261230000000_coo_desk.sql" \
  -f "$R/tests/db/department-desk/stubs.sql" -f "$R/supabase/migrations/20261230220000_department_desk.sql" \
  -f "$R/tests/db/team-desk/stubs.sql" -f "$R/supabase/migrations/20261231180000_team_desk.sql" \
  -f "$D/stubs.sql" -f "$R/supabase/migrations/20261231190000_project_desk.sql"
psql -q -At -d pd_hq -f "$D/test.sql"
