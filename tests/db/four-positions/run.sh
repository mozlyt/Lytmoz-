#!/bin/sh
# Four new positions (1 Jan 2027): stubs, the migration (twice) and its checks on a throw-away local database.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/four-positions/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists fourpos_hq" -c "create database fourpos_hq"
$P -d fourpos_hq -f "$D/stubs.sql" -f "$R/supabase/migrations/20270101020000_four_positions.sql" \
  -f "$R/supabase/migrations/20270101020000_four_positions.sql"
psql -q -At -d fourpos_hq -f "$D/test.sql"
