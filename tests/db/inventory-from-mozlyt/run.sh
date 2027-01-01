#!/bin/sh
# Usage: tests/db/inventory-from-mozlyt/run.sh <throwaway database name>   (uses psql's usual connection settings)
# Loads the stand-in tables, then parts 1 and 2 of the migration, then the rolled-back checks. Never point it at the live project.
set -e
DB="$1"; [ -n "$DB" ] || { echo "Give a throwaway database name"; exit 1; }
HERE=$(dirname "$0"); MIG="$HERE/../../../supabase/migrations/20270101110000_inventory_from_mozlyt.sql"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/stand-in.sql"
sed -n '/^-- ---------- links and once-only moves/,/^-- ---------- 3. Inventory shows/p' "$MIG" | sed '$d' | psql -q -v ON_ERROR_STOP=1 -d "$DB"
psql -q -At -d "$DB" -f "$HERE/test.sql"
