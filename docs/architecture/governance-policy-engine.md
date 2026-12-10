# Lytmoz Enterprise Governance and Policy Engine
## Implementation-ready architecture specification

**Status:** Draft for owner review; not production implementation  
**Branch:** `architecture/governance-policy-engine`  
**Build scope:** Shared governance foundation for the 78-application programme  
**Relationship:** Extends the LIEMA foundation proposal; does not replace existing authorization functions.

## 1. Decision and objective

Lytmoz will use one centrally governed authorization and policy model across its applications. Applications must call shared authorization capabilities rather than inventing independent role checks.

This does not mean every employee sees every application, or that every business must share one unrestricted database. A single governance model can enforce different application, department, business, record and action scopes.

## 2. Existing foundation verified in the repository

The current main-branch source already contains these building blocks:

- `public.org_permissions`: permission catalogue.
- `public.permission_grants`: grants scoped to a person, position or department, including an explicit deny and expiry.
- `public.my_position_ids(uid)`: active position assignments plus department-head and team-lead positions.
- `public.has_permission(k)`: database-side permission evaluation, including owner/admin handling and individual denies.
- `public.my_workspace()`: returns the signed-in staff member's positions and effective permission keys.
- `public.authority_settings`: configurable authority rules used by existing organization workflows.
- `public.activity_logs` and `log_activity()`: existing activity-history mechanism.

Primary source inspected: `supabase/positions_milestone1.sql`, `supabase/org_settings.sql`, `supabase/owner_app_phase1.sql`, and `supabase/README.md`.

These are evidence of an existing foundation, not proof that all 78 apps already use it consistently. That requires a per-application verification pass.

## 3. Target policy model

Every authorization decision should evaluate the following context:

1. **Actor:** authenticated user and active session.
2. **Organization:** Lytmoz organization or explicitly connected organization.
3. **Business scope:** business/entity the actor is working within.
4. **Organizational scope:** department, team and active position assignments.
5. **Resource:** application, module, record and data classification.
6. **Action:** view, create, edit, approve, export, administer or another explicit action.
7. **Conditions:** grant expiry, employment/assignment dates, approval state, step-up authentication and other policy constraints.

Conceptual decision:

`allow = authenticated AND in_scope AND grant_exists AND no_applicable_deny AND conditions_satisfied`

Default is deny. A UI menu being hidden is never an authorization control.

## 4. Policy inheritance

Proposed policy cascade:

`Organization → Business → Department → Team → Position → Individual`

- Higher levels define secure defaults.
- Lower levels may narrow access.
- Lower levels may only broaden access where the parent policy explicitly delegates that authority.
- Individual denies override inherited allows.
- Expired grants and inactive assignments do not confer access.
- Emergency access must be time-limited, justified and audited.

This is a target rule model. The current `has_permission(k)` implementation should not be assumed to support every inheritance layer until verified and tested.

## 5. Delegated administration

Administrative permissions must be task-specific. Initial capability families:

| Capability | Boundary |
|---|---|
| Identity administration | Invite, suspend and manage accounts; no automatic finance access |
| People administration | Staff records and HR workflows within authorised scope |
| Finance administration | Finance records and permitted finance actions |
| Security administration | Security configuration and access review; no automatic business transaction authority |
| Application administration | Module configuration within assigned applications |
| Audit and compliance | Read audit evidence; no ability to rewrite historical events |
| Department administration | People and workflows in the assigned department only |

Owner authority remains explicit. No delegated administrator receives unrestricted Owner authority by virtue of a generic admin label.

## 6. Application integration contract

Each application must:

- Declare its permission keys and protected actions.
- Resolve access through the shared authorization contract.
- Enforce access in database policies, server functions or trusted APIs.
- Scope every query and mutation to the relevant business and resource.
- Record sensitive grants, denials, approvals and administrative changes.
- Avoid client-side-only checks.
- Fail closed when the policy service or required scope cannot be resolved.
- Provide tests for allowed, denied, expired, cross-business and privilege-escalation cases.

The shared interface may expose helpers such as `has_permission(permission_key)` and scoped equivalents, but exact APIs must be chosen only after schema and RLS validation. Do not add speculative wrappers that duplicate existing functions.

## 7. Audit requirements

For each material access-policy change, preserve:

- Actor and effective role/position.
- Business, department and resource scope.
- Permission or policy changed.
- Before and after values.
- Reason / ticket / approval reference where applicable.
- Timestamp and request/session correlation identifier.
- Outcome and any step-up authentication evidence.

Audit records should be append-only to the extent supported by the database design. Auditors may read evidence but must not rewrite it through ordinary application paths.

## 8. Security and data boundaries

- Authentication identifies the person; authorization determines each permitted action.
- A role name is not sufficient evidence of access.
- Cross-business membership is explicit and independently scoped.
- No unrestricted shared-database assumption.
- Business applications remain responsible for their operational records.
- HQ receives only authorised summaries and references needed for oversight.
- Secrets and credentials never enter policy or audit payloads.
- Policy evaluation must not leak the existence of inaccessible records.
- Owner and emergency privileges require especially careful audit coverage.

## 9. Delivery sequence for the 78-app programme

1. Inventory each app's current authentication, roles, permission checks, database policies and audit trail.
2. Map existing permission keys to a shared capability catalogue; identify duplicates and conflicting meanings.
3. Validate policy inheritance and business-scope requirements against real schemas.
4. Implement the smallest compatible shared authorization extension on an isolated development branch.
5. Add positive and negative tests, including cross-business isolation and privilege escalation.
6. Migrate applications in catalogue order, one app at a time.
7. Record evidence per app: files, policies, tests, outcomes and unresolved risks.
8. Only after independent verification, prepare integration and release work under the existing approval gates.

## 10. Non-goals and safety gates

This specification does not authorize:

- Production database migrations or data changes.
- Deployment or publishing.
- Paid infrastructure or service activation.
- Changes to the separate MOZLYT AI Studio database or other separate business databases.
- Replacing Google Workspace or copying its identity/security controls without a reviewed integration design.
- Rewriting existing session/sign-in/sign-out code as part of this work.

No production action is included in this documentation change. Any implementation must be separately reviewed and tested before release.

## 11. Acceptance criteria

- [ ] One documented permission vocabulary with no ambiguous duplicate keys.
- [ ] Explicit organization, business, department, team, position and individual scopes.
- [ ] Deterministic deny-overrides behavior and default-deny semantics.
- [ ] Delegated admin roles have bounded capabilities.
- [ ] Server/database enforcement for every protected operation.
- [ ] Cross-business isolation tests.
- [ ] Append-only audit evidence for sensitive policy changes.
- [ ] Each app has a verified adoption record; no app is marked complete on UI evidence alone.
- [ ] Existing working authorization behavior is preserved unless a reviewed migration explicitly changes it.
