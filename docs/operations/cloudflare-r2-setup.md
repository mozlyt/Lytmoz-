# Cloudflare R2 setup for Lytmoz backups

This runbook completes the owner-side configuration required by App 76. It does not enable R2, create buckets, or store credentials in this repository.

## Intended layout

Create one **private** R2 bucket:

- Bucket: `lytmoz-backups`
- Region: `auto`
- Prefix for Lytmoz HQ: `lytmoz/YYYY-MM-DD/`
- Prefix for the separate mózlyt business project: `mozlyt/YYYY-MM-DD/`

The daily GitHub Actions workflow writes encrypted database and Supabase Storage archives plus SHA-256 checksum files under those prefixes. It verifies uploaded archive objects with S3 `HeadObject` requests.

Do not make this bucket public. Do not use it as a database, a Supabase Storage replacement, or a Pub/Sub/event queue. PostgreSQL remains the structured-data source of truth; Supabase Storage remains the live application-file service. R2 is the independent encrypted archive destination.

## Cloudflare setup

1. In the correct Cloudflare account, open **R2 Object Storage** and enable R2. Review the current pricing and billing terms shown by Cloudflare before confirming.
2. Create the private bucket named `lytmoz-backups`. Do not enable public access.
3. Open **R2 → Manage R2 API Tokens** and create a dedicated token for this backup workflow.
4. Grant only **Object Read & Write** access, scoped to the `lytmoz-backups` bucket. Do not use an account-wide administrator token.
5. Copy the S3-compatible endpoint shown by Cloudflare. Its usual form is:

   `https://<ACCOUNT_ID>.r2.cloudflarestorage.com`

6. Keep the Access Key ID and Secret Access Key private. Save them directly as GitHub Actions secrets; do not paste them into ChatGPT, issues, commits, or workflow logs.

## GitHub repository configuration

In **mozlyt/Lytmoz- → Settings → Secrets and variables → Actions**, add these repository secrets:

| Secret | Value |
|---|---|
| `ARCHIVE_S3_ENDPOINT` | The account's R2 S3 endpoint |
| `ARCHIVE_S3_BUCKET` | `lytmoz-backups` |
| `ARCHIVE_S3_REGION` | `auto` |
| `ARCHIVE_S3_ACCESS_KEY_ID` | Dedicated bucket-scoped R2 Access Key ID |
| `ARCHIVE_S3_SECRET_ACCESS_KEY` | Matching R2 Secret Access Key |

App 76 also requires the following existing backup secrets:

| Secret | Purpose |
|---|---|
| `LYTMOZ_DB_URL` | Lytmoz HQ Session Pooler PostgreSQL URL |
| `MOZLYT_DB_URL` | mózlyt Session Pooler PostgreSQL URL |
| `LYTMOZ_SUPABASE_URL` | Lytmoz HQ Supabase project URL |
| `MOZLYT_SUPABASE_URL` | mózlyt Supabase project URL |
| `LYTMOZ_STORAGE_SERVICE_ROLE_KEY` | Lytmoz HQ service-role key |
| `MOZLYT_STORAGE_SERVICE_ROLE_KEY` | mózlyt service-role key |
| `BACKUP_PASSPHRASE` | Owner-held passphrase, at least 20 characters |

Service-role keys and the passphrase must remain in GitHub's encrypted secret store and the owner's secure offline records. Never expose service-role keys to browser code, staff accounts, or the repository.

## First-run acceptance checks

After R2 and all required secrets are configured:

1. Open **Actions → Daily database and Storage backup** and run the workflow manually.
2. Confirm both matrix jobs (`lytmoz` and `mozlyt`) complete successfully.
3. Confirm the run summary reports database restore-test success and independent archive upload verification.
4. Confirm each project prefix contains encrypted database and Storage packages and their checksum files.
5. Download one encrypted package through a controlled recovery environment, verify its checksum, and perform a restore into a **new, disposable Supabase project**. Never rehearse a restore over either live project.
6. Record the restore result before declaring disaster recovery operational.

A green upload run is not, by itself, proof that a full Storage restore works. App 76's runbook documents the restore commands and the remaining recovery boundaries.

## Retention and cost controls

- The workflow keeps a secondary encrypted GitHub Actions artifact copy for 30 days.
- R2 retention/lifecycle rules are not automatically created by App 76. Set and document the retention period after reviewing expected archive size, retention needs, and Cloudflare's current pricing.
- Do not enable object versioning or Object Lock without deciding the retention and deletion policy first.
- Monitor R2 storage and operation usage after the first successful backup. The first run may upload all current Storage objects, so estimate the data volume before running it if the projects contain large media libraries.
