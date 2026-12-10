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

## Governance & Policy Engine (proposal, not applied to production)

`supabase/proposals/governance-engine.sql` extends the existing `has_permission(k)` decision point; it does not add a second permission engine.
Run its checks only on a private, disposable copy of the database structure (never the live project):

```sh
createdb gov_dev --template lytmoz_final            # structure-only copy, no live rows
# local stand-in for Supabase's auth.sessions (exists on Supabase already)
psql -d gov_dev -c "create table if not exists auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null, created_at timestamptz default now(), updated_at timestamptz default now(), factor_id uuid, aal text, not_after timestamptz, refreshed_at timestamp, user_agent text, ip inet, tag text)"
psql -d gov_dev -v ON_ERROR_STOP=1 -f supabase/proposals/governance-engine.sql
psql -d gov_dev -f tests/db/governance_engine_test.sql   # rolled back; prints PASS/FAIL per check
```

Browser checks for the owner Governance panel (stubbed data, no network): serve the repo on port 8765, then `python3 tests/ui/governance_ui.py`.
Screenshots land in `docs/evidence/governance/`.
