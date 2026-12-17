# Stage 1 report: schema and architecture verification

**Build:** Governance, organizational structure, position management and recruitment
**Specification:** PR #122, `docs/architecture/governance-structure-recruitment.md`
**Branch:** `feature/governance-structure-recruitment`
**Date:** 17 Dec 2026
**Readiness of Stage 1:** Passed. This stage was read-only: no code, schema or live data was changed.

Evidence was gathered read-only from three sources: the live database (project `rfcyjjtujrgzneokjfmd`, catalogue and row counts only), the repository at main `f7d5003`, and the app registry (`gov_applications`).

## 1. Sequence: what exists and in what order it runs

### 1.1 Live organization data

| Table | Rows | Notes |
|---|---:|---|
| `departments` | 4 | Business Development, Technology, Legal & Compliance, Finance & Administration. None has a head yet. Has `parent_id` and `is_active`. |
| `teams` | 0 | Belong to a department, with a leader. |
| `positions` | 30 | Already has `department_id`, `team_id`, `level`, `reports_to_position_id`, `responsibilities`, `authority`, `summary`, `deliverables`, `code`, `max_holders`, `is_active` and `blocks`. |
| `position_assignments` | 2 | Holder history. Acting flag, start and end dates. |
| `member_changes` | n/a | Append-style history of joins, moves, promotions and leaving. |
| `staff` | 2 | The personnel record (title, status, mentor, reports-to, responsibilities). |
| `profiles` | 5 | Every account: owner, staff, client. |
| `org_levels` | 5 | 1 Organization Governance, 2 Executive Management, 3 Department Management, 4 Team Management, 5 Employees. |
| `permission_grants` / `org_permissions` | 38 keys | Grants by position, department, team, person or organization-wide; deny, expiry and delegation supported. |
| `staff_invites` / `invite_requests` | n/a | The joining gateway. Accepting an invite with a `position_id` assigns that position automatically (`invite_position_assign`). |

### 1.2 Execution order (triggers and guards that already run)

1. **Position created or edited:** `position_guard` stops reporting loops, then `log_positions` writes the activity log.
2. **Position assigned:** four triggers run in turn.
   - `require_staff_profile`: only staff can hold a position.
   - `position_assignment_guard`: seat limits (`seat_full`) and authority checks.
   - `position_assignment_keep_history`: history is never deleted.
   - `log_position_assignments`: writes the activity log.
3. **Department changed:** `department_guard`, `department_parent_guard` (no loops) and `department_head_member` (the head becomes a member), then the activity log.
4. **Team changed:** `team_leader_member`, `require_staff_profile`, then the activity log.
5. **Invite accepted:** `staff_invite_check` and `staff_invite_guard` run, then `invite_position_assign` creates the position assignment.
6. **Permissions:** `has_permission` and `gov_effective` read grants through `my_position_ids`, and policies and functions check them server-side.
7. **HR scope:** `can_edit_member`, `member_change` and `member_profile` give `people.records` holders HR powers below department-head level. This comes from `supabase/hr_records.sql`, which defines functions, not a table.

### 1.3 Current screens

The Organization area of `admin.html` already has tabs for Owner, Board, CEO, Executive, Departments, Teams, Positions (the Position Catalogue), People, Chart, Reports and Rooms. Owner screens add Vision & decisions, Powers & continuity and Sign-in security. The security "Governance" screen (`assets/governance.js`) is the permission engine's console, and it stays separate (spec section 4).

### 1.4 Connected applications in the registry

| Directive name | Registry app | Code today |
|---|---|---|
| Governance sections | 1 Owner / Founder, 2 Board, 3 CEO & Executive, 4 Departments & Teams | Built, inside the Organization area |
| Recruitment | 5 Recruitment | **Not built.** Registry entry only |
| HR / Personnel | 54 Employees & Contracts | **Not built.** HR today is `staff`, `member_changes` and the `people.records` functions |
| Appointments (formal office) | none (see Audit A3) | Served by `position_assignments` and `member_changes` |
| Identity & Access | 74 Security & Access Control | The permission engine exists (`gov_*`, `permission_grants`); the app screen is not built |
| Training | 56 Learning & Skills | **Not built** |
| Payroll | 8 Payroll | **Not built** |
| Performance | 7 Appraisals | **Not built** |
| Document Management | 43 Documents | Partial (client files) |
| Audit & Compliance | 75 Audit & Compliance | Activity log and append-only histories exist; the app screen is not built |

## 2. Draft: implementation plan (summary)

- **New tables** (additive):
  - `governance_sections`: the nine keys from spec section 2.
  - Recruitment, all separate from `profiles` and `staff`: `vacancies`, `recruitment_campaigns`, `candidates`, `applications`, `application_events` (append-only), `interviews`, `assessments`, `coi_declarations`, `recommendations`, `offers`.
  - `onboarding_items`.
  - Optional later: `governance_rules` and `section_records` for each section's rules and resolutions.
- **New columns** (nullable, additive):
  - `departments.section_key`.
  - `positions.section_key`, `positions.status` (proposed, established, closed, abolished), `positions.qualifications`, `positions.engagement_type`, `positions.appointing_authority`, `positions.recruitment_open`.
- **New guarded functions:**
  - Section dashboard data: `gs_dashboard(section)`.
  - Structure builder writes, gated by `structure.manage`: departments, teams, positions.
  - Position establishment approval: the proposer can never approve their own proposal.
  - Recruitment workflow.
  - Hire conversion, which issues a normal `staff_invites` row carrying `position_id`, so the existing gateway creates the person and the assignment.
- **Screens:**
  - The Organization area grows into nine section tabs. Founder reuses the Owner screens, Board reuses Board, Executives reuses CEO and Executive.
  - A Structure Builder.
  - A Recruitment workspace (app 5).
- **Acceptance:** the criteria in spec section 12, plus this report's repairs.

## 3. Audit: findings against code, schema, security and behaviour

| # | Finding | Evidence | Severity |
|---|---|---|---|
| A1 | `positions.team_id` already exists. The spec's "add a team reference" is already done. | `information_schema.columns` | Low (spec correction) |
| A2 | `org_levels` (1 to 5) is an existing classification that HR rules depend on. "Level 3 or above" bounds `people.records`, and `gov_authority_tier` uses it too. Replacing levels with sections would silently change who HR can edit. | `hr_records.sql` header, `can_edit_member` | **High** |
| A3 | The registry's "Appointments" (app 13) is meetings and calendar bookings, not appointment to office. Building "formal appointments" there, or naming a new table `appointments`, would collide with live App 13 data. | `appointments` table is App 13; migration `app13_appointments` | **High** |
| A4 | Seven connected apps have no code (Recruitment, Employees & Contracts, Appraisals, Payroll, Learning & Skills, Security & Access screen, Audit & Compliance screen). Stage 10 "connections" cannot connect to apps that don't exist. | `grep` of `admin.html` and `assets/` | **High** (scope) |
| A5 | **Corrected in Stage 2.** Policies already let `structure.manage` holders add and edit positions directly, and department heads edit their own department when the `head_edit_department` authority is on. The spec's builder still needs guarded functions, and any new structure column needs a column guard, or it is writable through those existing paths. | policies `owner adds positions` and `owner edits positions` (admin or `structure.manage`), `owner or head edits department` | **High** (found by the Stage 2 tests) |
| A6 | `structure.manage` and `people.records` permissions already exist. There is no `recruitment.*`, `positions.establish` or appointing-authority permission yet. | `org_permissions` | Medium |
| A7 | Founder and Ownership have no position rows: the owner is a profile with `role = admin`, and ownership records (Equity, app 38) are not built. | `positions` list, registry | Medium |
| A8 | 6 of 30 positions have no `code` (ids 20, 31, 32, 33, 34, 35). Stable codes are needed for integrations. | `positions` | Low |
| A9 | "HQsequence examination" and the "37 principles" (spec stage 8) are not defined anywhere in the repository. Issue #37 is the delivery programme and contains no numbered principle list. | `grep`, issue #37 | Medium (cannot be verified as written) |
| A10 | My isolated test copies are 5 days behind live. Live has since gained `hq_calendar_events`, `app12_app13_calendar_planning_integration` and `public_service_checkout`. | `schema_migrations` | Medium (test validity) |
| A11 | `invite_requests` and `staff_invites` are for people already chosen. They are not a candidate pipeline, which matches spec section 4. | schema | Confirms the spec |

## 4. Repair: corrections to the plan

| # | Repair |
|---|---|
| R1 (A1) | Add only `section_key` to positions, not a second team reference. |
| R2 (A2) | Keep `org_levels` exactly as it is, as the rank used by HR and authority rules. Sections are a separate classification and never replace levels. A check is added so a section and a level cannot contradict each other in ways that would widen HR powers: positions in board, directors or executives must be level 1 or 2. |
| R3 (A3) | The formal appointment record stays `position_assignments` plus `member_changes`, extended with an appointment reference (recommendation and approval ids). The UI calls it "Office appointments". No table named `appointments` is created, and App 13 is untouched. |
| R4 (A4) | Stages 8 to 10 deliver **integration contracts**: stable ids, read functions and hand-off records that Payroll, Training, Performance and Employees & Contracts will consume when they are built. They do not deliver those apps. Building them is separate work for your approval. Identity & Access integration uses the existing permission engine now. |
| R5 (A5) | All builder writes go through `SECURITY DEFINER` functions that check `structure.manage` (scope: own department or team) and log every change. Table policies stay owner-only. Establishing or abolishing a position needs an approver who is not the proposer. Initially that is the owner; it is configurable later. |
| R6 (A6) | Add the minimum new permission keys: `recruitment.manage`, `recruitment.panel`, `positions.establish`, `appointments.approve`. None is granted to anyone automatically. |
| R7 (A7) | The Founder and Ownership dashboards read the existing owner records (vision, decisions, delegations, continuity). Ownership shows "no ownership register yet" until Equity (app 38) exists. Nothing new is invented for shareholdings. |
| R8 (A8) | Suggest codes for the 6 positions in the mapping review. Apply them only with your approval. |
| R9 (A9) | Stage 12 uses the evidence standard already in use (F4.1 release path, fingerprint, regression suites) plus the spec's section 12 criteria. If "37 principles" means a document I don't have, please share it. |
| R10 (A10) | Before Stage 2 SQL runs, build a new isolated copy and bring it level with live by applying the three newer migrations from the repository. Then fingerprint it against live, so tests run on what live actually is. |

## 5. Recommendation

### 5.1 Approved next actions

These are authorized by the directive: branch only, isolated database, no merge or deploy.

**Stage 2, nine-section foundation:**
- Build the refreshed isolated copy (R10).
- Add `governance_sections` with the nine keys.
- Add nullable `section_key` to `departments` and `positions`, with the consistency rules in R2.
- Add the read function for section membership.
- Write tests.
- Leave every existing department and position **unclassified** until you approve the mapping below. Nothing is inferred.

### 5.2 Blocked until you decide

1. **The section mapping** (table below). The spec requires a reviewed mapping, and only you can approve how your offices are classified.
2. **"37 principles"** (A9): share the document, or confirm that the spec's section 12 criteria are the bar.
3. **Merging, migrating live or deploying** any stage: separate explicit authorization, per the directive.

### 5.3 Risks

- **Two overlapping classifications** (sections and levels). Mitigated by R2 and tests.
- **Scope:** the directive implies seven apps that don't exist yet (R4).
- **Candidate privacy:** candidates' personal data is new to HQ, so it needs its own retention rule (Governance Code G3.4).

### 5.4 Proposed section mapping (for your review; not applied)

Levels are a hint only. Founder, Ownership and Directors start with no positions.

| Section | Proposed departments | Proposed positions (id) |
|---|---|---|
| Founder | none | none: the owner account, plus vision, decisions and continuity records |
| Ownership | none | none until an ownership register exists |
| Board | none | Board Chair (19), Board Member (20), Board Secretary (22) |
| Directors | none | none. Decide whether Board Members are also individual directors. |
| Executives | none | CEO (1), COO (7) |
| Management | Business Development (4), Technology (5), Legal & Compliance (6), Finance & Administration (7) | Head of Business Development (2), Head of Technology (3), Head of Legal & Compliance (4), Head of Finance & Administration (5), HR Manager (9), Department Head (10), Helpdesk Manager (34), CRM Officer (35)\* |
| Administration | (or Finance & Administration (7) here instead of Management) | Administrative Assistant (23), Office Assistant (24), Receptionist (14) |
| Supervision | none | Team Leader (11), Project Manager (27) |
| Workforce | none | Accountant (12), HR Officer (13), Customer Service Representative (15), Software Developer (16), Sales Representative (17), General Staff (18), Security Officer (25), Marketing Officer (26), Operations Officer (28), Helpdesk Agents (31), Customer Support Officer (32), Messaging Agent (33) |

\* CRM Officer is level 3 (department management) but titled like an officer. Confirm whether it belongs in Management or Workforce.

## 6. Execution

None in Stage 1. The only commit adds this report.

## 7. Verification

- Catalogue queries were run read-only on live: tables, columns, row counts, triggers, policies, functions that reference positions, permission keys and the app registry. The results are summarized above.
- Repository inspection: `admin.html` Organization tabs, `assets/`, `supabase/hr_records.sql`, `supabase/positions_milestone1.sql`.
- No tests apply yet: nothing was built.

**Readiness:** Stage 1 Passed. Stage 2 is ready to execute on an isolated copy. Classifying existing records is blocked on your mapping review.
