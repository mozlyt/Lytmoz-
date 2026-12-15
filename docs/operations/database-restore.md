# Backup, archive and recovery runbook

Applies to Lytmoz HQ and the separate mózlyt business Supabase project.

## What the system protects

App 76 protects two different data classes:

1. **Postgres database:** roles, schema and records, encrypted with AES-256 and restore-tested in a disposable Supabase database.
2. **Supabase Storage:** every bucket and current object byte, including a manifest with bucket settings, object paths, sizes, content types and SHA-256 checksums. The package is encrypted with the same owner-held passphrase.

Pub/Sub is not the archive destination. The scheduled GitHub Actions workflow is the current coordinator. It can later publish job events to a queue, but the actual encrypted packages live in an independent S3-compatible object store (for example Cloudflare R2), outside both Supabase projects.

## Daily operation

The workflow runs at 02:41 UTC daily and can also be run manually from Actions → Daily database and Storage backup → Run workflow. It runs one job per project and:

- validates all required secrets without printing them;
- dumps the database and tests the encrypted database archive in a disposable local Supabase database;
- lists every Storage bucket, recursively enumerates folders and objects, downloads each object, and records a SHA-256 digest;
- encrypts the Storage package client-side with AES-256;
- uploads the database package, Storage package and checksums to the independent S3-compatible archive bucket;
- verifies both encrypted packages exist in the destination with head-object;
- retains a secondary GitHub Actions artifact copy for 30 days.

A green workflow means the database restore test passed and both encrypted archives were uploaded and verified. It does not mean a full Storage restore has been rehearsed; that remains a release acceptance step.

## Required GitHub Actions secrets

Configure these under Repository → Settings → Secrets and variables → Actions. Never paste credentials into chat or commit them.

| Secret | Purpose |
|---|---|
| LYTMOZ_DB_URL | Lytmoz HQ Session Pooler PostgreSQL URL |
| MOZLYT_DB_URL | mózlyt Session Pooler PostgreSQL URL |
| LYTMOZ_SUPABASE_URL | Lytmoz HQ project HTTPS URL |
| MOZLYT_SUPABASE_URL | mózlyt project HTTPS URL |
| LYTMOZ_STORAGE_SERVICE_ROLE_KEY | Lytmoz HQ service-role key, used only in the CI runner |
| MOZLYT_STORAGE_SERVICE_ROLE_KEY | mózlyt service-role key, used only in the CI runner |
| BACKUP_PASSPHRASE | At least 20 characters; retain an offline copy |
| ARCHIVE_S3_ENDPOINT | S3-compatible endpoint URL (Cloudflare R2 endpoint is supported) |
| ARCHIVE_S3_BUCKET | Existing private archive bucket name |
| ARCHIVE_S3_ACCESS_KEY_ID | Restricted archive-writer access key |
| ARCHIVE_S3_SECRET_ACCESS_KEY | Matching archive-writer secret |
| ARCHIVE_S3_REGION | Region, usually auto for R2 |

Create a private archive bucket outside Supabase. Use a dedicated key restricted to that bucket, enable provider-side retention/object lock where supported, and do not reuse Supabase credentials. The workflow does not create cloud buckets or credentials.

## Restoring Storage objects

Use a new replacement Supabase project, not a live project containing needed data. Download the matching encrypted *-storage-*.tar.gz.gpg object and checksum from the archive bucket. Verify the checksum first:

    sha256sum -c <storage-package>.sha256

Then set SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, and BACKUP_PASSPHRASE in a protected recovery environment and run:

    python3 scripts/backup/storage_archive.py restore --archive <storage-package>.tar.gz.gpg

The restore recreates missing buckets and uploads objects with upsert enabled after validating each object's checksum. Review bucket public/private settings and access policies in the replacement project before routing production traffic. The service-role key must never be exposed in a browser or shared with staff.

## Important boundaries

- This first archive captures current object versions, not historical versions or deleted objects.
- Supabase Storage versioning is a separate feature and should be enabled per bucket where available and appropriate; it is not a substitute for the independent archive.
- Vault secrets, Auth provider settings, Edge Functions and scheduled jobs still require separate recovery procedures.
- Keep the passphrase offline. If it is lost, encrypted archives cannot be opened.
- Do not claim disaster recovery is complete until a controlled database and Storage restore has been performed and verified.

## Database restore

Database recovery remains the existing App 76 procedure:

1. Create a new replacement Supabase project and obtain its Session Pooler URL.
2. Download the matching encrypted database package from the independent archive bucket.
3. Verify its SHA-256 checksum, then decrypt it with the offline BACKUP_PASSPHRASE.
4. Restore roles, run scripts/backup/restore-prep.sql before schema.sql, then restore data.sql.
5. Compare row counts and the structural fingerprint with the backup run report.
6. Reconfigure Vault secrets, Edge Functions, scheduled jobs and Auth provider settings separately.
7. Restore Storage objects using the Storage procedure above. Do not repoint production until both database and Storage checks pass.

The existing database restore preparation is security-sensitive: it closes default grants before restoring functions. Never skip it, and never restore over a live project that still contains required data.
