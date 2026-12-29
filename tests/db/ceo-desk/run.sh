#!/bin/sh
# CEO desk (29 Dec 2026): acting owner + board room + CEO desk migrations on a throw-away local database, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/ceo-desk/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists ceo_hq" -c "create database ceo_hq"
$P -d ceo_hq -f "$R/tests/db/acting-owner/stubs.sql" -f "$R/supabase/migrations/20261228220000_acting_owner.sql" -f "$R/tests/db/board-room/stubs.sql" \
  -f "$R/supabase/migrations/20261228230000_board_room.sql" -f "$D/stubs.sql" -f "$R/supabase/migrations/20261229190000_ceo_desk.sql"
psql -q -At -d ceo_hq -f "$D/test.sql"
