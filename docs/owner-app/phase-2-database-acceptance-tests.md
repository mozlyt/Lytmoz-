# App 01 Phase 2 — Database acceptance tests

These are required before production migration. They must run against an isolated Supabase project or disposable PostgreSQL database, never the live Lytmoz project.

## Identity and RLS matrix

Create three fixture users: one profile with role `admin`, one `staff`, and one `client`. Authenticate each as the `authenticated` role with a matching JWT subject.

| Operation | Admin | Staff | Client |
|---|---:|---:|---:|
| Select each of the six governance tables | Allowed | Denied / zero rows | Denied / zero rows |
| Insert a vision version | Allowed | Denied | Denied |
| Insert a vision event | Allowed | Denied | Denied |
| Insert an objective / objective event | Allowed | Denied | Denied |
| Insert a decision / decision event | Allowed | Denied | Denied |
| Insert with a forged created_by / actor_id | Denied | Denied | Denied |
| Update or delete any governance row | Denied | Denied | Denied |

Do not treat a client-side hidden menu as an access-control test. Test the database using each actual JWT identity.

## Integrity and history tests

1. Insert a vision version, append an `activated` event, and confirm it is readable to admin.
2. Attempt to activate a second version before superseding/withdrawing the first; it must fail.
3. Append `superseded` to the active version, activate the next version, and confirm the transition succeeds.
4. Attempt concurrent activation from two admin sessions; only one may succeed.
5. Attempt UPDATE and DELETE on each of the six tables; every attempt must fail.
6. Add progress updates to an objective; verify older events remain unchanged and ordered.
7. Add a decision reversal event; verify the original decision and rationale remain unchanged.
8. Attempt to set actor/creator IDs to another profile; the session identity check must reject it.
9. Attempt oversized text and invalid JSON shapes; constraints must reject them.
10. Confirm no write or read policy exists for `anon`, `staff`, or `client` roles and no SECURITY DEFINER object has been introduced by this proposal.

## Required review before production

- Run SQL lint/parser and migration apply/rollback on an isolated database.
- Verify all foreign keys, grants, RLS policies, trigger definitions and function privileges.
- Verify the active-vision guard under concurrency. If the test harness cannot reliably test advisory-lock races, add a dedicated two-session integration test.
- Confirm the existing `activity_logs` trusted insert path separately. Do not claim that the existing operational log records governance writes until that path is proven.
- Produce a rollback script. Because history is append-only, rollback should be a deliberate owner-approved archival/export and drop procedure, not an automatic destructive rollback.
