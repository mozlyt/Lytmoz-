#!/usr/bin/env bash
# Fail-closed preflight. Never prints database URLs, service keys or passphrases.
set -euo pipefail
: "${NAME:?Set NAME to lytmoz or mozlyt}"
: "${DB_URL:?Set DB_URL to a Supabase Session pooler URL}"
: "${BACKUP_PASSPHRASE:?Set BACKUP_PASSPHRASE}"
: "${WORK:?Set WORK to an initialized throwaway Supabase project folder}"
: "${OUT:?Set OUT to the backup output folder}"
: "${SUPABASE_URL:?Set SUPABASE_URL for the selected project}"
: "${SUPABASE_SERVICE_ROLE_KEY:?Set the selected project's service role key}"
: "${ARCHIVE_S3_ENDPOINT:?Set the independent S3-compatible archive endpoint}"
: "${ARCHIVE_S3_BUCKET:?Set the independent archive bucket}"
: "${AWS_ACCESS_KEY_ID:?Set archive access key}"
: "${AWS_SECRET_ACCESS_KEY:?Set archive secret key}"
case "$NAME" in lytmoz|mozlyt) ;; *) echo "ERROR: NAME must be lytmoz or mozlyt." >&2; exit 1;; esac
if [ "${#BACKUP_PASSPHRASE}" -lt 20 ]; then echo "ERROR: BACKUP_PASSPHRASE must be at least 20 characters." >&2; exit 1; fi
if [ "${#SUPABASE_SERVICE_ROLE_KEY}" -lt 20 ]; then echo "ERROR: Storage service key is missing or invalid." >&2; exit 1; fi
python3 - "$DB_URL" "$SUPABASE_URL" <<'PY'
import sys
from urllib.parse import urlsplit
db, api = map(urlsplit, sys.argv[1:])
if db.scheme not in ("postgres", "postgresql") or not db.hostname or not db.path.strip("/"):
    raise SystemExit("ERROR: DB_URL must be a PostgreSQL connection URL.")
if not db.hostname.endswith(".pooler.supabase.com"):
    raise SystemExit("ERROR: DB_URL must use the intended Supabase Session Pooler.")
if api.scheme != "https" or not api.hostname or not api.hostname.endswith(".supabase.co"):
    raise SystemExit("ERROR: SUPABASE_URL must be the HTTPS URL for the selected Supabase project.")
PY
for cmd in docker gpg tar python3 "${SUPABASE:-supabase}" aws; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERROR: required command is missing: $cmd" >&2; exit 1; }
done
[ -d "$WORK" ] || { echo "ERROR: WORK directory does not exist." >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "ERROR: Docker is not available." >&2; exit 1; }
mkdir -p "$OUT"
echo "Preflight passed for $NAME. Credentials were not displayed."
