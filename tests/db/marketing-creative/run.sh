#!/bin/sh
# Marketing & Creative fixes (1 Jan 2027), on a throw-away local database. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/marketing-creative/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists mc_hq" -c "create database mc_hq"
$P -d mc_hq -f "$D/stubs.sql" -f "$R/supabase/migrations/20270101120000_marketing_creative_fixes.sql"
psql -q -At -v ON_ERROR_STOP=1 -d mc_hq -f "$D/test.sql"
