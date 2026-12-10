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

## Position & authority integrity (issue #34)

- `tests/position-authority-ui.test.mjs` (in `npm test`): HQ screens use the validated database paths (Appoint and Remove through `member_change`, Security summary through `owner_access_summary`).
- `tests/db/position_authority_fix_test.sql`: 112 checks as owner, HR, staff, department head, invitee and client, in one rolled-back transaction. Fixtures are written as the database admin; every check runs as the stated signed-in user.
- `tests/db/position_authority_race.sh <scratch-db> [repeats]`: six simultaneous-write scenarios. Needs `DISPOSABLE=yes`, refuses Supabase/live hosts, records both sessions' exit codes and errors, and checks the final state separately. It commits rows: use a throw-away database.

Apply `supabase/proposals/position-authority-integrity-fixes.sql` to a disposable copy first; never run these against the live project.
