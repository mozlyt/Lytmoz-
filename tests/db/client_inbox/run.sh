#!/bin/sh
# Client HQ email (27 Dec 2026): the migration on a throw-away local database built from stand-ins, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/client_inbox/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists ci_hq" -c "create database ci_hq"
$P -d ci_hq -f "$D/stub.sql"; $P -d ci_hq -f "$R/supabase/migrations/20261227070000_client_inbox_email.sql"
psql -q -d ci_hq -f "$D/test.sql"
