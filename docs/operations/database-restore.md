# Database backups and restore runbook

Governance Code F5.2–F5.4 and G6 (backlog B-10, B-11, B-13). Applies to both Supabase projects: Lytmoz HQ (`rfcyjjtujrgzneokjfmd`) and MOZLYT (`ziaoopnwhmmrtnmeotia`).

## What runs every day
`.github/workflows/database-backup.yml` runs every day at 02:41 Accra time. You can also run it any time from **Actions › Daily database backup › Run workflow**. For each database it does five things:

1. Counts every row and takes the structure fingerprint of live.
2. Dumps roles, schema and data with the Supabase CLI. This is Supabase's documented method.
3. Encrypts the three files with AES-256 using `BACKUP_PASSPHRASE`. The repository is public, so unencrypted files are never uploaded or committed.
4. Decrypts that same encrypted file into a fresh throwaway Supabase database. It checks every table's row count, plus the columns, triggers, policies, functions, permissions and row-level security, against live.
5. Reports the database size against the free plan's 500 MB.

The run's **Summary** says "backup good" or names the problem. A failed run shows red in the Actions tab, and GitHub emails the repository owner.

The encrypted file (`<db>-<date>.tar.gz.gpg`) and its checksum are kept as run artifacts for **90 days**. Once a month, download one and keep it somewhere you control, off GitHub (G6.3).

## One-time setup (owner, from the phone)
1. **Supabase › Lytmoz project › Connect.**
   - Copy the **Session pooler** connection string. Supabase says the direct string is IPv6-only, which GitHub runners can't reach.
   - Put the database password in place of `[YOUR-PASSWORD]`. If you don't know it, reset it under Project Settings › Database. Nothing in HQ uses it, because HQ signs in with keys, not this password.
2. **GitHub › mozlyt/Lytmoz- › Settings › Secrets and variables › Actions › New repository secret.** Add three secrets:
   - `LYTMOZ_DB_URL`: the Lytmoz string from step 1.
   - `MOZLYT_DB_URL`: the same steps for the MOZLYT project.
   - `BACKUP_PASSPHRASE`: six or more random words (at least 20 characters). Write it on paper and keep it somewhere safe that isn't your phone. **Without it the backups cannot be opened; nobody can recover it.**
3. **Actions › Daily database backup › Run workflow.** Both jobs should turn green, and the Summary should say "backup good".

## Opening a backup
On any computer with `gpg` (or in a GitHub Codespace, which you can open from a phone browser):
```
unzip lytmoz-backup-<n>.zip
sha256sum -c lytmoz-<date>.sha256
gpg -d lytmoz-<date>.tar.gz.gpg | tar -xzf -        # asks for BACKUP_PASSPHRASE
# gives roles.sql, schema.sql, data.sql
```

## Restoring (disaster recovery)
Restore into a **new** Supabase project. Never restore over a live project that still holds data, and record the decision in the HQ decision register first (G4.3).

1. Create the new project, then copy its Session pooler connection string as `NEW_DB_URL`.
2. Run the restore. `restore-prep.sql` must run before `schema.sql`:
   ```
   psql "$NEW_DB_URL" --single-transaction -v ON_ERROR_STOP=1 \
     -f roles.sql -f scripts/backup/restore-prep.sql -f schema.sql \
     -c 'SET session_replication_role = replica' -f data.sql
   ```
   **Why the prep step:** a fresh Supabase project grants every new function to anonymous visitors automatically. The dump doesn't undo that, so without the prep step 355 functions that live keeps closed would be open to anyone. The restore test proved this on 12 Dec 2026, and now runs the prep step every day.
3. Check the new project the way the daily test does:
   ```
   psql "$NEW_DB_URL" -At -f scripts/backup/counts.sql
   psql "$NEW_DB_URL" -At -f tests/db/fingerprint.sql
   ```
   Compare both against the numbers in the backup run's Summary or, if it can still be reached, the old project.
4. Things the database dump does not carry:
   - **Vault secrets:** the market sync token and connection keys are encrypted with a key that belongs to each project. Set them again in the new project.
   - **Edge functions:** redeploy them from `supabase/functions/`.
   - **Scheduled jobs:** the daily sync is created by `supabase/proposals/app23-market-schedule.sql`; run it again.
   - **Storage files:** uploaded files are not in the dump.
   - **Auth settings:** sign-in settings such as redirect URLs.
5. Point the site at the new project. Update the project URL and publishable key in `assets/api.js` through the normal release path (F4.1), with the owner's approval.

## Recovery targets (F5.1)
The job runs daily, so at most about 24 hours of data could be lost, which meets the target. Recovery time is a few hours: create a project, restore, check, re-set secrets and repoint the site. Encrypted backups are kept for 90 days.
