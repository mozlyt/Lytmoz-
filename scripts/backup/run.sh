#!/usr/bin/env bash
set -euo pipefail
: "${NAME:?}" "${DB_URL:?}" "${BACKUP_PASSPHRASE:?}" "${WORK:?}" "${OUT:?}"
HERE="$(cd "$(dirname "$0")" && pwd)"
bash "$HERE/preflight.sh"
FP="$HERE/../../tests/db/fingerprint.sql"
SB="${SUPABASE:-supabase}"; STAMP="$(date -u +%Y-%m-%d)"; TMP="$(mktemp -d)"; mkdir -p "$OUT"
trap 'rm -rf "$TMP"' EXIT
CONTAINER="supabase_db_$(basename "$WORK")"
q() { docker exec -i "$CONTAINER" psql "$1" -X -At -F ' ' -v ON_ERROR_STOP=1 -q; }
LOCAL="postgresql://postgres:postgres@127.0.0.1:5432/postgres"
if [ "$DB_URL" = local ]; then SRC="$LOCAL"; REMOTE=(); else SRC="$DB_URL"; REMOTE=(--remote="$DB_URL"); fi
echo "1. Counting rows and fingerprinting live database"
q "$SRC" < "$HERE/counts.sql" > "$TMP/before.txt"
q "$SRC" < "$FP" > "$TMP/live_fp.txt"
q "$SRC" < "$HERE/size.sql" > "$TMP/bytes.txt"
echo "2. Dumping database roles, schema and data"
(cd "$WORK" && "$SB" db dump "${REMOTE[@]}" -f "$TMP/roles.sql" --role-only)
(cd "$WORK" && "$SB" db dump "${REMOTE[@]}" -f "$TMP/schema.sql")
(cd "$WORK" && "$SB" db dump "${REMOTE[@]}" -f "$TMP/data.sql" --data-only --use-copy -x "storage.buckets_vectors" -x "storage.vector_indexes")
echo "3. Encrypting database archive"
tar -C "$TMP" -czf "$TMP/backup.tar.gz" roles.sql schema.sql data.sql
gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 --symmetric --cipher-algo AES256 \
  -o "$OUT/$NAME-$STAMP.tar.gz.gpg" "$TMP/backup.tar.gz" 3<<<"$BACKUP_PASSPHRASE"
(cd "$OUT" && sha256sum "$NAME-$STAMP.tar.gz.gpg" > "$NAME-$STAMP.sha256")
echo "4. Archiving every Supabase Storage bucket and object"
python3 "$HERE/storage_archive.py" archive --name "$NAME" --out "$OUT"
echo "5. Restoring database archive into disposable database"
if [ "${FRESH:-1}" = 1 ]; then (cd "$WORK" && "$SB" stop --no-backup >/dev/null 2>&1 || true; "$SB" db start >/dev/null); fi
mkdir "$TMP/r"
gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 -d "$OUT/$NAME-$STAMP.tar.gz.gpg" 3<<<"$BACKUP_PASSPHRASE" | tar -C "$TMP/r" -xzf -
cp "$HERE/restore-prep.sql" "$TMP/r/"
docker cp "$TMP/r/." "$CONTAINER:/tmp/restore"
docker exec "$CONTAINER" psql "$LOCAL" -X -q --single-transaction -v ON_ERROR_STOP=1 \
  -f /tmp/restore/roles.sql -f /tmp/restore/restore-prep.sql -f /tmp/restore/schema.sql -c 'SET session_replication_role = replica' -f /tmp/restore/data.sql > "$TMP/restore.log" 2>&1 \
  || { tail -20 "$TMP/restore.log"; echo "::error::The database backup could not be restored."; exit 1; }
docker exec "$CONTAINER" rm -rf /tmp/restore
echo "6. Comparing restored database with live"
q "$LOCAL" < "$HERE/counts.sql" > "$TMP/after.txt"
q "$LOCAL" < "$FP" > "$TMP/rest_fp.txt"
python3 "$HERE/compare.py" "$NAME" "$TMP/before.txt" "$TMP/after.txt" "$TMP/live_fp.txt" "$TMP/rest_fp.txt" "$TMP/bytes.txt" "$OUT/report.md"
echo "7. Uploading encrypted archives to independent object storage"
DAY="$(date -u +%Y-%m-%d)"
STORAGE_FILE="$(find "$OUT" -maxdepth 1 -type f -name "$NAME-storage-*.tar.gz.gpg" -print -quit)"
[ -n "$STORAGE_FILE" ] || { echo "::error::Storage archive was not produced."; exit 1; }
DEST="s3://$ARCHIVE_S3_BUCKET/$NAME/$DAY/"
aws s3 sync "$OUT/" "$DEST" --endpoint-url "$ARCHIVE_S3_ENDPOINT" --region "${ARCHIVE_S3_REGION:-auto}" --exclude "report.md" --only-show-errors
aws s3api head-object --bucket "$ARCHIVE_S3_BUCKET" --key "$NAME/$DAY/$NAME-$STAMP.tar.gz.gpg" --endpoint-url "$ARCHIVE_S3_ENDPOINT" --region "${ARCHIVE_S3_REGION:-auto}" >/dev/null
STORAGE_NAME="$(basename "$STORAGE_FILE")"
aws s3api head-object --bucket "$ARCHIVE_S3_BUCKET" --key "$NAME/$DAY/$STORAGE_NAME" --endpoint-url "$ARCHIVE_S3_ENDPOINT" --region "${ARCHIVE_S3_REGION:-auto}" >/dev/null
echo "Independent encrypted archive upload verified for $NAME/$DAY."
