#!/bin/sh
# Custom catalogues (1 Jan 2027) on a throw-away local database, on top of the built-shops stand-ins. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/custom-catalogue/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; C="$D/../client-database"; B="$D/../built-shops"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists cc_hq" -c "create database cc_hq"
$P -d cc_hq -f "$C/stubs.sql" -f "$R/supabase/migrations/20261231210000_client_database.sql" -f "$B/stubs.sql" \
  -f "$R/supabase/migrations/20261231230000_built_by_lytmoz_shops.sql" -f "$D/stubs.sql" -f "$R/supabase/migrations/20270101100000_custom_catalogue.sql"
echo "-- custom catalogue checks"
psql -q -At -d cc_hq -f "$D/test.sql"
