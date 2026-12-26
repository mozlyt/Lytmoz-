#!/bin/sh
# Brand kits and order updates (27 Dec 2026): runs the HQ migration and the MOZLYT bridge on two throw-away local
# databases built from small stand-ins (stubs), then the checks. Never point this at Supabase.
# Usage: PGHOST=/tmp/pgt PGPORT=5499 PGUSER=postgres sh tests/db/brand-kits-order-updates/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); R="$D/../../.."
case "${PGHOST:-}" in *supabase*) echo "Refusing a Supabase host"; exit 1;; esac
P="psql -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists bk_hq" -c "create database bk_hq" -c "drop database if exists bk_mz" -c "create database bk_mz"
$P -d bk_hq -f "$D/hq-stubs.sql"; $P -d bk_hq -f "$R/supabase/migrations/20261227030000_brand_kits_order_updates.sql" 2>&1 | grep -v NOTICE || true
psql -q -d bk_hq -f "$D/hq-test.sql"
$P -d bk_mz -f "$D/mozlyt-stubs.sql"; $P -d bk_mz -f "$R/supabase/bridges/mozlyt/order-tracking.sql" 2>&1 | grep -v NOTICE || true
psql -q -d bk_mz -f "$D/mozlyt-test.sql"
