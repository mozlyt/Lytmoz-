#!/bin/sh
# Bundles the function with a stand-in for supabase-js, then runs the checks.
set -e
D=$(cd "$(dirname "$0")" && pwd); OUT=$(mktemp -d)/ms.mjs
npx -y esbuild@0.24.0 "$D/../../../supabase/functions/market-sync/index.ts" --bundle --platform=neutral --format=esm \
  --alias:jsr:@supabase/supabase-js@2="$D/mock-supabase.mjs" --log-level=warning --outfile="$OUT"
node "$D/run.mjs" "$OUT"
