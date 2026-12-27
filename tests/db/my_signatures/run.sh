#!/bin/sh
# Saved signatures (27 Dec 2026): the migration on a throw-away local database built from stand-ins, then the checks.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/my_signatures/run.sh [extra.sql]
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists sig_hq" -c "create database sig_hq"
$P -d sig_hq -f "$D/stub.sql"; $P -d sig_hq -f "$R/supabase/migrations/20261227080000_my_signatures.sql"
psql -q -d sig_hq -f "$D/test.sql"
