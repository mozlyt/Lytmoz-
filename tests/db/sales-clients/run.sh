#!/bin/sh
# Sales & Clients first three fixes (1 Jan 2027): the stand-in, the migration, then its checks. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/sales-clients/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists sc_hq" -c "create database sc_hq"
psql -q -v ON_ERROR_STOP=1 -d sc_hq -f "$D/stubs.sql" -f "$R/supabase/migrations/20270101150000_sales_clients_first_three.sql"
psql -q -At -d sc_hq -f "$D/test.sql"
