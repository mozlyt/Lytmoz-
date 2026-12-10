# App 01 Phase 2 — Verified Data and Security Assessment

**Status:** Read-only production inspection; implementation design only  
**Project inspected:** Supabase project `lytmoz` (`rfcyjjtujrgzneokjfmd`)  
**Repository:** `mozlyt/Lytmoz-`  
**Inspection date:** 2026-12-10

## 1. Existing owner entry points

The current HQ is a static HTML/JavaScript application. `admin.html` already has an owner-mode rendering path and starts `LZOwner` when the signed-in profile is an admin. The existing owner app is therefore an extension point; Phase 2 should not create a second dashboard or replace existing navigation.

The current sign-in path uses Supabase Auth and loads the user's `profiles` row. The database's `public.is_admin()` function checks the authenticated user's profile role equals `admin`. This database function—not a client-side flag—must remain the authorization source for owner-only records.

## 2. Verified relevant database structures

All inspected public tables have RLS enabled.

| Existing structure | Verified purpose / fields | Phase 2 suitability |
|---|---|---|
| `profiles` | User identity and role; role values include admin, client, staff | Authoritative existing identity/role source; do not add owner-specific role metadata |
| `authority_settings` | Current authority rules in JSONB | Not a substitute for a historical decision register |
| `owner_security` | Owner security preference and updater | Not a general owner settings or strategy store |
| `activity_logs` | Actor, action, table name, record id, JSON details, timestamp | Existing append-only operational log; can support audit references only after its insert path is verified |
| `member_changes` | Membership/position history | Not a general decision history |
| `positions`, `position_assignments`, `permission_grants` | Org roles, assignments and delegated permissions | Reuse for accountable-person references only after validating their semantics; do not change permission model in this phase |

No dedicated vision, objective, objective-progress, or decision-register tables were found in the public schema.

## 3. Verified access-control facts

- `public.is_admin()` is a stable SECURITY DEFINER SQL function with an empty search_path and checks `profiles.role = 'admin'` for `auth.uid()`.
- The `activity_logs` SELECT policy permits admins to read activity logs.
- `activity_logs` has database triggers that reject UPDATE, DELETE and TRUNCATE, making existing log rows append-only.
- The inspected `activity_logs` policies did not show an authenticated INSERT policy. No automatic audit trigger was found on the table. The trusted insert path must be located and tested before relying on it.
- `owner_security` has an admin-only SELECT policy. Its current policies are not evidence of a reusable CRUD pattern for new governance records.
- `permission_grants` has admin-controlled write policies. Phase 2 must not grant new staff permissions or broaden existing access.

## 4. Data model gap and proposed isolated design

The existing tables do not safely represent the required history and relationships. The following is a proposed design for review—not an applied migration:

1. `owner_vision_versions`: immutable version records for vision, mission, purpose, principles, priorities, value proposition and operating boundaries. Draft/active/superseded state; explicit activation metadata; at most one active version enforced transactionally.
2. `owner_objectives`: objective title, outcome, scope, strategic-priority reference, accountable profile, measurement method, optional baseline/target, target date and current status.
3. `owner_objective_updates`: append-only progress updates with author, timestamp, explanation and evidence reference. Do not derive progress from task counts.
4. `owner_decisions`: decision statement, context, options, rationale, decision-maker profile, authority basis, decision/effective dates, status, review date and related references.
5. `owner_decision_events`: append-only correction, reversal, status and follow-up events linked to the original decision. A recorded decision must never be silently overwritten.

Use UUID primary keys and foreign keys to existing `profiles` rows where a person is referenced. Keep optional numeric measures nullable; NULL means unknown, never zero. Keep evidence as references/URLs or short descriptions, not uploaded secrets.

## 5. Required security design before any migration

- Enable RLS on every new table.
- Grant only the minimum required SQL privileges to `authenticated`; RLS must still enforce access.
- Use policies targeted to `authenticated` with `public.is_admin()` in both USING and WITH CHECK as appropriate. Never rely on hidden UI controls.
- Staff and client roles must receive no access to these records, including through views, RPCs, storage or indirect joins.
- Avoid SECURITY DEFINER functions unless essential. If required, place them in a non-exposed schema, set an empty/fixed search_path, verify `auth.uid()` and admin authority inside the function, and restrict EXECUTE explicitly.
- Use SECURITY INVOKER for views/functions where possible. Do not expose a view that bypasses RLS.
- Enforce immutable history at the database layer; prevent UPDATE/DELETE of version, progress-event and decision-event rows.
- Audit every create, edit, activation, status change, reversal and follow-up mutation. First verify a trusted append path for `activity_logs`; if none is appropriate, introduce a narrowly scoped owner governance event log with its own append-only controls.
- Do not accept a client-supplied actor identity. Derive actor from `auth.uid()` in the trusted database boundary.
- Do not store secrets, authenticator data, sensitive personal data, or unrestricted file payloads in governance records.

## 6. Implementation order and release gates

1. Review this assessment and confirm the proposed schema.
2. Create a migration file in the repository and test it against an isolated database or disposable test environment.
3. Add database tests for owner access, staff/client denial, history immutability, active-version uniqueness and decision reversal linkage.
4. Add the three owner-only UI sections in the existing `LZOwner` module, preserving existing dashboard, approvals, leadership and continuity pages.
5. Run automated tests and manual owner/staff/client acceptance tests.
6. Present the exact production migration, rollback plan, RLS policy diff and deployment steps for separate approval.

**No production database objects, data, policies, users, sessions or settings were changed during this inspection. No application code or live deployment was changed. App 02 and the separate mózlyt AI Video Studio/database remain out of scope.**
