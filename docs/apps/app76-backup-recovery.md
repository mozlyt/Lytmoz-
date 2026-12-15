# App 76 — Backup & Recovery

## Existing foundation inspected

This application already has a substantial operational foundation:

- `.github/workflows/database-backup.yml` runs the daily backup and supports manual dispatch.
- Both independent Supabase projects (`lytmoz` and `mozlyt`) are included.
- `scripts/backup/run.sh` dumps roles, schema and data, encrypts the archive with AES-256, generates a checksum, restores into a disposable Supabase database and compares row counts and structural fingerprints.
- `scripts/backup/restore-prep.sql` closes unsafe default grants before schema restore.
- Encrypted GitHub artifacts are retained for 90 days.
- `docs/operations/database-restore.md` documents setup, restore steps, recovery targets and items outside a database dump.

This work preserves that existing system rather than creating a second backup mechanism or exposing credentials in HQ.

## Delivered in this branch

Added `scripts/backup/preflight.sh` and wired it into the backup runner before any database operation. It fails closed unless:

- The database label is exactly `lytmoz` or `mozlyt`.
- The backup passphrase is at least 20 characters.
- A remote database URL is a PostgreSQL URL targeting a Supabase Session Pooler host; `local` remains available for local rehearsal.
- Required tools are installed, the disposable work directory exists and Docker is available.

The preflight does not print the database URL or passphrase. Added six source-contract tests for workflow coverage, encryption, restore ordering, and the preflight safety boundary.

## Important operational boundaries

- The daily GitHub workflow is not proof that backups are currently succeeding. Check the latest Actions run and its summary.
- Repository secrets must be configured by the owner: `LYTMOZ_DB_URL`, `MOZLYT_DB_URL`, and `BACKUP_PASSPHRASE`.
- Keep a separate offline copy of the passphrase. Without it, encrypted backups cannot be opened.
- The database dump does not include Storage objects, Vault secrets, Edge Functions, scheduled jobs or Auth project settings. The runbook lists recovery steps for these.
- Restore only into a new replacement Supabase project, never over a live project containing needed data.
- No live backup was started by this PR; no credentials or secrets were requested or changed.

## Acceptance still required

1. Run shell syntax validation and the App 76 source-contract tests in CI.
2. Verify the owner has configured all three repository secrets without sharing them in chat.
3. Confirm both database jobs complete and their restore comparisons pass.
4. Conduct a controlled recovery rehearsal into a new disposable project, including the non-database components listed above.
5. Confirm an offline passphrase copy and monthly off-GitHub backup retention.

## Deployment status

No production database, GitHub secret, workflow schedule or backup artifact was changed or triggered by this PR. This is a draft code change; merge and operational activation remain separate owner-approved steps.
