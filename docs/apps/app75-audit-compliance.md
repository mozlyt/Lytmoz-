# App 75 — Audit & Compliance

## Existing foundation

The central governance engine already writes security and privileged-action events to `public.gov_security_events`. The ledger includes event time, actor and authority tier, event name, outcome, severity, target, scope, reason and request correlation. Database triggers reject updates and deletes. The Owner / Founder → Governance → Security log is the existing low-level viewer.

App 75 adds a dedicated read-only audit workspace over that same ledger. It does not create a second audit source.

## Delivered in this branch

- Dedicated Owner workspace page: Audit & Compliance.
- Read-only query of the latest 500 governance events.
- Text search over event metadata, reasons, identifiers and scope.
- Filters for outcome, severity and date range.
- CSV export of the currently filtered result set.
- Export deliberately excludes before/after payloads and credentials.
- Clear messaging that records are immutable and the audit view cannot modify the source ledger.

## Access and data boundary

The page relies on the existing authenticated database read policy for `gov_security_events`. It performs no insert, update, delete or RPC action. It does not change roles, grants, sessions, app state or the audit ledger. The source table's append-only trigger remains the enforcement boundary.

## Acceptance still required

1. Run source-contract tests in CI.
2. Verify audit permission behavior using an authorised audit user and a user without audit visibility.
3. Confirm filtering and CSV export on desktop and mobile browsers.
4. Confirm the 500-row window is adequate for this first release; deeper historical pagination or archival retrieval is a separate enhancement.
5. Run the governance database test suite against a disposable database.

## Deployment status

No SQL migration was added or applied. No production data or access policy was changed. This branch is a draft pull request and is not merged or deployed.
