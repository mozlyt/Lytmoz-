#!/bin/sh
# Board room (28 Dec 2026): acting owner + board room migrations on a throw-away local database, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/board-room/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists br_hq" -c "create database br_hq"
$P -d br_hq -f "$R/tests/db/acting-owner/stubs.sql" -f "$R/supabase/migrations/20261228220000_acting_owner.sql" -f "$D/stubs.sql" -f "$R/supabase/migrations/20261228230000_board_room.sql"
psql -q -At -d br_hq -f "$D/test.sql"
