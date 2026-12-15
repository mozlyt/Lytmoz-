#!/usr/bin/env bash
# Fail-closed preflight for App 76. Never prints database URLs or passphrases.
set -euo pipefail
: "${NAME:?Set NAME to lytmoz or mozlyt}"
: "${DB_URL:?Set DB_URL to a Supabase Session pooler URL (or local for rehearsal)}"
: "${BACKUP_PASSPHRASE:?Set BACKUP_PASSPHRASE}"
: "${WORK:?Set WORK to an initialized throwaway Supabase project folder}"
: "${OUT:?Set OUT to the backup output folder}"
case "$NAME" in lytmoz|mozlyt) ;; *) echo "ERROR: NAME must be lytmoz or mozlyt." >&2; exit 1;; esac
if [ "${#BACKUP_PASSPHRASE}" -lt 20 ]; then
  echo "ERROR: BACKUP_PASSPHRASE must be at least 20 characters." >&2; exit 1
fi
if [ "$DB_URL" != local ]; then
  python3 - "$DB_URL" <<'PY'
import sys
from urllib.parse import urlsplit
u = urlsplit(sys.argv[1])
if u.scheme not in ("postgres", "postgresql") or not u.hostname or not u.path.strip("/"):
    raise SystemExit("ERROR: DB_URL must be a PostgreSQL connection URL.")
if not (u.hostname.endswith(".pooler.supabase.com") or u.hostname.endswith(".supabase.com")):
    raise SystemExit("ERROR: use the intended Supabase database host; arbitrary database targets are blocked.")
PY
fi
for cmd in docker gpg tar python3 "${SUPABASE:-supabase}"; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: required command is missing: $cmd" >&2; exit 1; }
done
[ -d "$WORK" ] || { echo "ERROR: WORK directory does not exist: $WORK" >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "ERROR: Docker is not available." >&2; exit 1; }
mkdir -p "$OUT"
echo "Preflight passed for $NAME. Credentials were not displayed."
