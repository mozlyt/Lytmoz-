# Owner / Founder — Repository and Database Verification Report

**Review date:** 10 December 2026  
**Scope:** Read-only inspection of GitHub default-branch files and connected Supabase production metadata/functions.  
**No production writes or deployments were performed.**

## Executive finding

The Owner / Founder Phase Two work is no longer merely planned. The current repository contains the Vision, Objectives and Decisions screens; the connected Supabase project contains the governance tables and migrations; and the monthly report function exists in the database. The work is recorded as merged in GitHub PRs #17, #19, #20 and #23.

This confirms presence in the repository and database. It does not by itself prove that the deployed website is serving the latest assets or that all end-to-end behaviours have been independently exercised in production.

## 1. GitHub evidence

| Area | Evidence | Finding |
|---|---|---|
| Owner Phase Two schema | PR #17 merged | Governance schema proposal merged |
| Monthly report RPC | PR #19 merged | Report function implementation merged |
| Monthly report tab | PR #20 merged | Owner UI calls the RPC |
| Vision / Objectives / Decisions UI | PR #23 merged | `assets/owner-gov.js` exists on main |
| Seven-department navigation | PR #24 merged | 53-app menu merged |

Current main-branch files inspected:
- `admin.html`
- `assets/owner.js`
- `assets/owner-gov.js`
- `assets/app.css`

The Owner shell has an extension registry. The governance file registers the three pages through `LZOwner.addPage(...)`. The monthly report screen calls `owner_monthly_report` with the first day of the selected month.

## 2. Supabase evidence

Connected project: Lytmoz production project (project reference `rfcyjjtujrgzneokjfmd`).

Read-only inspection found these governance tables:
- `owner_vision_versions`
- `owner_vision_events`
- `owner_objectives`
- `owner_objective_events`
- `owner_decisions`
- `owner_decision_events`

The tables have RLS enabled in the table listing. The migration history includes:
- `20261210085706_owner_app_phase1`
- `20261210111128_owner_app_phase2_governance`
- `20261210111132_owner_app_phase2_grants`
- `20261210111150_owner_app_phase2_monthly_report`

The following functions were found in the database:
- `owner_health()`
- `owner_inbox()`
- `owner_security_status()`
- `owner_security_set(require_)`
- `owner_monthly_report(month_)`

Function definitions inspected show owner checks through `public.is_admin()` for the health, inbox, security and report paths. `owner_security_set` additionally checks `public.owner_mfa_ok()` and requires two verified authenticators before enabling the sensitive-action code requirement.

## 3. Functional observations from current code

### Vision
- Creates versioned vision records.
- Supports title, vision, mission, optional purpose, principles, strategic priorities and operating boundaries.
- Supports saved-but-inactive drafts and activation.
- Activation records events; replacing an active version records supersession.
- Supports withdrawing the active vision with a reason.
- Displays previous versions and allows a previous version to be made active again.

### Objectives
- Creates objectives with desired outcome, optional strategic priority, accountable person, measurement method, unit, baseline, initial target and target date.
- Displays status, progress, accountable person and target date.
- Adds append-only progress, status and target events with notes and optional evidence reference.
- Preserves unknown numeric values as unset rather than silently treating them as zero.
- Current UI does not expose a way to change the accountable person after creation, despite an event type named `accountability_changed` in the database. This is a documented gap, not an assumed feature.

### Decisions
- Creates a decision with title, decision text, context, options considered, rationale, authority basis, decision maker, decision date and optional review date.
- Adds follow-up, reviewed, amended, reversed, completed and superseded history events.
- Follow-ups can include an owner and due date.
- Reversal and supersession preserve the original decision record.

### Monthly report
- Uses the existing `owner_monthly_report` RPC.
- UI selects a month and passes its first day.
- Displays server-returned vision, objective, decision and applicable current operations data.
- Supports downloading a standalone HTML report.

## 4. Outstanding verification — do not mark as passed yet

1. Confirm the live website deployment is serving the current main commit and current cache-busting asset references.
2. Run the documented browser tests against the current commit on desktop and mobile.
3. Run the database acceptance tests against a disposable local/private database, not production.
4. Verify allowed and denied access for owner, staff, client and signed-out contexts.
5. Verify MFA-required writes and append-only event history.
6. Verify the monthly report for current and historical months against known fixture data.
7. Decide whether changing an objective's accountable person is required. If required, specify a safe additive event schema and UI flow before implementing.
8. Verify accessibility, keyboard navigation, loading, empty, error and success states.
9. Verify that the public deployment is not stale and that no browser cache masks older code.

## 5. Next recommended work

Do not rebuild Phase Two. It is already represented in main and the database.

Recommended next work:
1. Treat the current Owner app as an implemented baseline, pending release verification.
2. Produce a focused verification run and evidence report.
3. Resolve the accountable-person change gap only if the owner confirms it is required.
4. Begin the next application definition using the LAFOK standard, preserving the seven-department / 53-app catalogue.
5. Continue to separate interface presence, code implementation, database presence, test verification and release status.

## 6. Safety record

This review used read-only GitHub fetches, Supabase table/migration listings and a read-only SQL query of function definitions. No SQL DDL/DML, migrations, data edits, code changes to main, deployment, credential changes or paid resources were invoked during this verification.
