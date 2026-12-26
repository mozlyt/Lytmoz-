#!/bin/sh
# Owner's desk (27 Dec 2026): runs the migration on a throw-away local database built from stand-ins, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/owner-desk/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists od_hq" -c "create database od_hq"
$P -d od_hq -f "$D/stubs.sql"; $P -d od_hq -f "$R/supabase/migrations/20261227040000_owner_desk.sql"
psql -q -d od_hq -f "$D/test.sql"
