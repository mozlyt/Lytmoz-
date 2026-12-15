# App 74 — Security & Access Control

## Existing implementation

App 74 is delivered through the Owner / Founder → Governance workspace. It is not a second sign-in system. The existing Governance page is the central administration surface for:

- Security overview and pending governance decisions.
- Time-limited, scoped administrator capabilities.
- Application enable/disable controls.
- Active session and device visibility, including sign-out-all-devices actions.
- Searchable security events with outcomes, severity and reasons.

The database proposal in `supabase/proposals/governance-engine.sql` is the authority for policy evaluation and privileged actions. The browser calls `gov_*` functions and does not make access decisions.

## Security boundaries

- Owner-only administrative capability grants require an authenticator-code session.
- Delegated capabilities have explicit scope and an end date; the database checks hierarchy and administrative reach.
- Application disable actions require a reason and are enforced centrally through permission evaluation.
- Session revocation is a database operation against the session store, with hierarchy checks and a recorded reason.
- Security events reject updates and deletes. Denied attempts are retained.
- Owner MFA enrolment and verification remain in the existing Continuity flow; App 74 does not replace sign-in or MFA code.

## Verification added

`tests/app74-security-access-control-contract.test.mjs` checks the owner workspace wiring, database-backed overview, step-up authentication, scoped delegation, application kill switch, session revocation, append-only event log and production-migration boundary.

## Acceptance still required

1. Run the source-contract suite in CI.
2. Run `tests/db/governance_engine_test.sql` against a disposable database with the matching schema and auth-session fixtures.
3. Run the governance browser acceptance suite on desktop and phone, checking grant/revoke, application disable/enable, session revocation and denied-action feedback.
4. Confirm owner authenticator step-up is satisfied and then refused when the code session expires.
5. Review the proposal and separately approve any future production migration.

## Deployment status

This App 74 verification change adds tests and this acceptance record only. It does not apply the governance SQL proposal, alter live permissions, revoke sessions, or deploy anything.
