# App 78 — Data Import & Export

## Delivered

A dedicated Owner / Founder workspace provides:

- CSV export of the governance audit event ledger.
- CSV export of the HQ activity log.
- A 5,000-row export cap per request.
- CSV upload for import preparation, with a 5 MB file-size limit.
- Quoted-field parsing, header validation, duplicate-header detection and row-width checks.
- A five-row preview and a downloadable validated CSV copy.

## Why import is preparation-only

The repository does not yet provide a reviewed destination-field contract for general-purpose imports across HQ and connected business applications. Writing arbitrary uploaded rows directly into live tables could bypass business rules, create duplicate records, expose sensitive fields or corrupt linked data.

For that reason, this app does not write imported data into the database. Enabling actual imports requires a separately reviewed mapping for each destination, required-field and relationship validation, duplicate handling, permission enforcement, transaction boundaries, rollback and an auditable dry run.

## Boundaries

- Exports use the current authenticated session and existing row-level security.
- Only two explicit read-only datasets are exposed; no arbitrary table-name query.
- CSV values are quoted and escaped.
- Import preparation is local to the browser; no file is uploaded to a server.
- This is not a replacement for App 76 database backup and recovery.
- No production schema, database records, backup settings or connected business systems were changed.

## Acceptance outstanding

- Run contract tests in CI.
- Verify exports with owner and restricted-role accounts.
- Test CSV files containing commas, quotes, line breaks, UTF-8 and malformed rows.
- Verify the actual columns and row-level access for both export datasets in the target Supabase environment.
- Design and approve destination-specific import contracts before enabling writes.
