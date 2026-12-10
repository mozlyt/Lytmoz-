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

## Position & authority audit (10 Dec 2026)

- `tests/position-authority-ui.test.mjs` (runs with `npm test`): how HQ screens reach the database. Open audit findings are marked `todo`: they run and report `not ok # TODO` without failing the suite. Remove the `todo` mark in the same change that fixes the finding.
- `tests/db/position_authority_audit_test.sql`: the 10 business rules (86 checks) as owner, HR, staff, department head, invitee and client, inside one rolled-back transaction. PASS = the rule holds; FAIL = an audit finding.
- `tests/db/position_authority_race.sh <scratch-db>`: simultaneous appointments, invitation acceptances and position edits. It commits data, so give it a throw-away database.

Both database files need PostgreSQL with the Lytmoz structure restored from a private copy (live default rights included). Never run them against the live project.
