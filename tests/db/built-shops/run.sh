#!/bin/sh
# Register shop fix and Built by Lytmoz shops (31 Dec 2026), on throw-away local databases. Never point this at Supabase.
# HQ side: the client database stand-in and migration, these stand-ins, then this migration and its checks.
# Client side: the Lytmoz shop kit on an empty stand-in project, opened with the door key HQ made in the HQ checks.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/built-shops/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."; C="$D/../client-database"
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists bs_hq" -c "create database bs_hq" -c "drop database if exists bs_client" -c "create database bs_client"
$P -d bs_hq -f "$C/stubs.sql" -f "$R/supabase/migrations/20261231210000_client_database.sql" -f "$D/stubs.sql" \
  -f "$R/supabase/migrations/20261231230000_built_by_lytmoz_shops.sql"
echo "-- HQ checks"
psql -q -At -d bs_hq -f "$D/test.sql"
KEY=$(psql -At -d bs_hq -c "select s.secret from public.connected_businesses b join vault.secrets s on s.id = b.secret_id where b.key like 'site_%' limit 1")
FP=$(psql -At -d bs_hq -c "select key_fingerprint from public.connected_businesses where key like 'site_%' limit 1")
# pg_net is a Supabase extension; the stand-in project has net.http_post instead
$P -d bs_client -f "$D/kit-stubs.sql"
sed 's/^create extension if not exists pg_net.*$//' "$R/supabase/bridges/client-shop/lytmoz-shop-kit.sql" | $P -d bs_client
echo "-- client project checks"
psql -q -At -d bs_client -v door_key="$KEY" -v door_fp="$FP" -f "$D/kit-test.sql"
