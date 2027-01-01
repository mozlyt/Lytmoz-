#!/bin/sh
# Quotes with a client link (1 Jan 2027): the Sales & Clients stand-in and both migrations, then the checks. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/sales-quotes/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists sq_hq" -c "create database sq_hq"
psql -q -v ON_ERROR_STOP=1 -d sq_hq -f "$D/../sales-clients/stubs.sql" -f "$D/stubs.sql" \
  -f "$R/supabase/migrations/20270101150000_sales_clients_first_three.sql" -f "$R/supabase/migrations/20270101180000_sales_quotes.sql"
psql -q -At -d sq_hq -c "grant temp on database sq_hq to anon, authenticated; grant usage on schema public, auth to anon, authenticated; grant select on auth.cur to anon, authenticated;" -f "$D/test.sql"
