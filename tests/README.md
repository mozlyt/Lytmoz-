# Lytmoz checks

Run the dependency-free source checks with Node.js 20 or newer:

```sh
npm test
```

These checks protect a few source-level contracts:
- no duplicate named function declarations in `admin.html`;
- separate HQ client-operations and staff-task loaders;
- separate notification and owner-dashboard read markers;
- client-only access guard in the group-candidate SQL function;
- key Paystack identity, invoice, currency and amount checks;
- invoice-row locking and updated-payment exclusion in the overpayment trigger.

The same command runs in GitHub Actions for pull requests and pushes to the working branch.

## Important limitation

These are static source checks. They do **not** start PostgreSQL or Supabase, apply migrations, simulate authenticated client/staff/HQ sessions, call Paystack, or prove that browser workflows work end to end. They are a cheap first safety net, not a production-readiness test.

A true local Supabase integration suite still needs a complete, ordered migration set and a local Supabase CLI/Docker environment. Do not point local tests at the live Lytmoz project, and do not add real credentials or service-role keys to this repository.

## App 10 Projects & Tasks (proposal, not applied to production)

On a private, disposable copy of the structure only:

```sh
createdb app10_dev --template lytmoz_final
psql -d app10_dev -v ON_ERROR_STOP=1 -f supabase/proposals/app10-projects-tasks.sql
psql -d app10_dev -f tests/db/app10_projects_tasks_test.sql   # rolled back; PASS/FAIL per check
```

Browser checks (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/projects_ui.py`. Screenshots land in `docs/evidence/app10/`.
