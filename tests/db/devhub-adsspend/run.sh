#!/bin/sh
# Developer Hub and Ads Spend (31 Dec 2026): stubs, the migration and its checks on a throw-away local database.
# Never point this at Supabase. Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/devhub-adsspend/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists dhas_hq" -c "create database dhas_hq"
$P -d dhas_hq -f "$D/stubs.sql" -f "$R/supabase/migrations/20261231220000_devhub_adsspend.sql"
psql -q -At -d dhas_hq -f "$D/test.sql"
