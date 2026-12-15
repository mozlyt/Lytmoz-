#!/usr/bin/env bash
# One backup run (Governance Code F5.2, F5.3, F5.6). Used by .github/workflows/database-backup.yml and by the local rehearsal.
#   NAME        lytmoz or mozlyt (used in file names)
#   DB_URL      the live database (Supabase > Connect > Session pooler); "local" rehearses against the local stack
#   BACKUP_PASSPHRASE   encrypts the backup; only the owner holds it
#   WORK        a folder containing supabase/ for the throwaway restore database (created by `supabase init`)
# Output: $OUT/<name>-<date>.tar.gz.gpg (encrypted roles.sql, schema.sql, data.sql) and $OUT/report.md
set -euo pipefail
: "${NAME:?}" "${DB_URL:?}" "${BACKUP_PASSPHRASE:?}" "${WORK:?}" "${OUT:?}"
HERE="$(cd "$(dirname "$0")" && pwd)"; FP="$HERE/../../tests/db/fingerprint.sql"
SB="${SUPABASE:-supabase}"; STAMP="$(date -u +%Y-%m-%d)"; TMP="$(mktemp -d)"; mkdir -p "$OUT"
trap 'rm -rf "$TMP"' EXIT
CONTAINER="supabase_db_$(basename "$WORK")"
q() { docker exec -i "$CONTAINER" psql "$1" -X -At -F ' ' -v ON_ERROR_STOP=1 -q; }   # psql 17 from the throwaway database image
LOCAL="postgresql://postgres:postgres@127.0.0.1:5432/postgres"                          # inside the container
if [ "$DB_URL" = local ]; then SRC="$LOCAL"; REMOTE=(); else SRC="$DB_URL"; REMOTE=(--remote="$DB_URL"); fi

echo "1. Counting rows and fingerprinting live"
q "$SRC" < "$HERE/counts.sql" > "$TMP/before.txt"
q "$SRC" < "$FP" > "$TMP/live_fp.txt"
q "$SRC" < "$HERE/size.sql" > "$TMP/bytes.txt"

echo "2. Dumping roles, schema and data (Supabase's documented method)"
(cd "$WORK" && "$SB" db dump "${REMOTE[@]}" -f "$TMP/roles.sql" --role-only)
(cd "$WORK" && "$SB" db dump "${REMOTE[@]}" -f "$TMP/schema.sql")
(cd "$WORK" && "$SB" db dump "${REMOTE[@]}" -f "$TMP/data.sql" --data-only --use-copy -x "storage.buckets_vectors" -x "storage.vector_indexes")

echo "3. Encrypting (AES-256, passphrase only the owner holds)"
tar -C "$TMP" -czf "$TMP/backup.tar.gz" roles.sql schema.sql data.sql
gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 --symmetric --cipher-algo AES256 \
  -o "$OUT/$NAME-$STAMP.tar.gz.gpg" "$TMP/backup.tar.gz" 3<<<"$BACKUP_PASSPHRASE"
(cd "$OUT" && sha256sum "$NAME-$STAMP.tar.gz.gpg" > "$NAME-$STAMP.sha256")

echo "3b. Uploading encrypted archive and checksum to private Cloudflare R2"
command -v aws >/dev/null || { echo "::error::AWS CLI is required for the R2 upload."; exit 1; }
PREFIX="$NAME/$STAMP"
aws --endpoint-url "$ARCHIVE_S3_ENDPOINT" s3 cp "$OUT/$NAME-$STAMP.tar.gz.gpg" "s3://$ARCHIVE_S3_BUCKET/$PREFIX/$NAME-$STAMP.tar.gz.gpg" --region "$ARCHIVE_S3_REGION" --no-progress
aws --endpoint-url "$ARCHIVE_S3_ENDPOINT" s3 cp "$OUT/$NAME-$STAMP.sha256" "s3://$ARCHIVE_S3_BUCKET/$PREFIX/$NAME-$STAMP.sha256" --region "$ARCHIVE_S3_REGION" --no-progress
aws --endpoint-url "$ARCHIVE_S3_ENDPOINT" s3api head-object --bucket "$ARCHIVE_S3_BUCKET" --key "$PREFIX/$NAME-$STAMP.tar.gz.gpg" --region "$ARCHIVE_S3_REGION" >/dev/null
aws --endpoint-url "$ARCHIVE_S3_ENDPOINT" s3api head-object --bucket "$ARCHIVE_S3_BUCKET" --key "$PREFIX/$NAME-$STAMP.sha256" --region "$ARCHIVE_S3_REGION" >/dev/null
echo "R2 upload and object existence verification passed."

echo "4. Restore test: decrypting the encrypted file into a fresh throwaway Supabase database"
if [ "${FRESH:-1}" = 1 ]; then (cd "$WORK" && "$SB" stop --no-backup >/dev/null 2>&1 || true; "$SB" db start >/dev/null); fi
mkdir "$TMP/r"
gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 -d "$OUT/$NAME-$STAMP.tar.gz.gpg" 3<<<"$BACKUP_PASSPHRASE" | tar -C "$TMP/r" -xzf -
cp "$HERE/restore-prep.sql" "$TMP/r/"
docker cp "$TMP/r/." "$CONTAINER:/tmp/restore"
docker exec "$CONTAINER" psql "$LOCAL" -X -q --single-transaction -v ON_ERROR_STOP=1 \
  -f /tmp/restore/roles.sql -f /tmp/restore/restore-prep.sql -f /tmp/restore/schema.sql -c 'SET session_replication_role = replica' -f /tmp/restore/data.sql > "$TMP/restore.log" 2>&1 \
  || { tail -20 "$TMP/restore.log"; echo "::error::The backup could not be restored."; exit 1; }
docker exec "$CONTAINER" rm -rf /tmp/restore

echo "5. Comparing the restored copy with live"
q "$LOCAL" < "$HERE/counts.sql" > "$TMP/after.txt"
q "$LOCAL" < "$FP" > "$TMP/rest_fp.txt"
python3 "$HERE/compare.py" "$NAME" "$TMP/before.txt" "$TMP/after.txt" "$TMP/live_fp.txt" "$TMP/rest_fp.txt" "$TMP/bytes.txt" "$OUT/report.md"
