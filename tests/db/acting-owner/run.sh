#!/bin/sh
# Acting owner (28 Dec 2026): the migration on a throw-away local database, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/acting-owner/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists ao_hq" -c "create database ao_hq"
$P -d ao_hq -f "$D/stubs.sql" -f "$R/supabase/migrations/20261228220000_acting_owner.sql"
psql -q -At -d ao_hq -f "$D/test.sql"
