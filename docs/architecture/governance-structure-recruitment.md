# Governance, Organizational Structure and Recruitment

**Status:** Implementation specification, revision 2 (17 Dec 2026). Corrected against the live schema and code by the Stage 1 and Stage 2 audits. See the change log at the end.  
**Branch:** `feature/governance-structure-recruitment`  
**Scope:** Lytmoz HQ institutional governance, organization design, position management and recruitment  
**Safety:** This change documents the target architecture only. It does not alter production code, database schema, live data, permissions or deployments.

## 1. Objective

Provide one configurable institutional structure that connects:

1. Nine governance sections and their individual dashboards.
2. Departments belonging to those sections.
3. Teams belonging to departments.
4. Positions belonging to a section, department or team.
5. People appointed to positions.
6. Recruitment campaigns that fill approved vacancies.
7. HR records, onboarding, appointments and access provisioning.
8. Central oversight and an auditable history of organizational changes.

The system must be extensible by authorized users. Adding a department, team or position must not require a code release. Organizational configuration is data, not hardcoded page content.

## 2. Nine governance sections

Seed and maintain these nine stable section keys:

| Order | Key | Display name | Scope |
|---:|---|---|---|
| 1 | founder | Founder | Founding office, founding mandate, reserved powers and succession |
| 2 | ownership | Ownership | Owners, members/shareholders where applicable, interests and rights |
| 3 | board | Board | Board membership, chair, committees, resolutions and oversight |
| 4 | directors | Directors | Director appointments, portfolios, duties and accountability |
| 5 | executives | Executives | CEO and executive officers, strategic leadership and departmental direction |
| 6 | management | Management | Department and operational managers, plans, targets and delivery |
| 7 | administration | Administration | Administrative offices, records, procedures and coordination |
| 8 | supervision | Supervision | Supervisors, team leaders, work allocation and monitoring |
| 9 | workforce | Workforce / Labor | Employees, workers, training, assignments and performance |

These are institutional categories, not a mandatory legal chain of command. Legal powers, reporting lines, appointment rights and oversight relationships must be configurable for each organization. For example, a board's oversight role must not be silently converted into day-to-day management authority.

The existing Founder and Owner functionality must be preserved. The new nine-section experience must not remove or weaken existing owner security, MFA, approval, continuity or audit controls.

## 3. Dashboard contract

Each section opens its own dashboard using a shared component and data contract. The dashboard contains:

- Overview and section-level metrics.
- Members and officeholders.
- Offices and positions, including vacancies.
- Departments and teams in that section.
- Authority register and permission boundaries.
- Responsibilities, deliverables and role descriptions.
- Rules, policies and procedures.
- Appointments, terms, acting appointments and vacancies.
- Reporting and oversight relationships.
- Decisions, approvals and meeting/resolution records where relevant.
- Performance and accountability summaries.
- Succession and continuity records.
- Append-only or otherwise protected audit history.

The dashboard is a section-specific view of shared institutional records, not nine independent copies of people, departments, positions or permissions.

## 4. Existing foundations to reuse

Repository inspection on the implementation branch identified existing foundations:

- `public.departments`, `public.department_members`.
- `public.teams`, `public.team_members`.
- `public.positions` (already has `department_id`, `team_id`, `level`, `reports_to_position_id`, `responsibilities`, `authority`, `summary`, `deliverables`, `code`, `max_holders`, `is_active`), `public.position_assignments` (holder history, acting flag, dates; history kept by `position_assignment_keep_history`).
- `public.member_changes` (append-style record of joins, moves, promotions and departures) and `public.reporting_lines`.
- `public.org_levels` (levels 1 to 5). HR and authority rules depend on these; for example, `people.records` holders may only edit staff below level 3.
- `public.permission_grants`, `public.org_permissions`, `public.has_permission(...)`.
- `public.my_position_ids(...)`, `public.my_workspace()`.
- `public.authority_settings`.
- Existing Position Catalogue and position assignment workflows in `admin.html`.
- Existing staff profiles, staff records, invitations and invitation requests.
- Existing HR record permission boundary documented in `supabase/hr_records.sql`.
- Existing governance/security/audit engine in `assets/governance.js` and `supabase/proposals/governance-engine.sql`.

These should be extended rather than duplicated. In particular:
- Do not create a second departments, teams, positions, profiles or staff table.
- Do not bypass the existing database-side permission and assignment functions.
- Do not use a client-side role check as the security boundary.
- Do not repurpose the existing security Governance screen as if it were already the nine-section institutional dashboard.
- Existing invite requests are not a complete external recruitment system; keep recruitment applications distinct from staff invitation links.
- Do not replace or reinterpret `org_levels`. Sections are a separate classification (see 5.1).
- The live `appointments` table belongs to App 13, Appointments (meetings and bookings). Formal appointment to office is a different thing. It is recorded in `position_assignments` and `member_changes`, shown in the UI as **Office appointments**, and no table named `appointments` is created for it.
- Existing write paths are wider than owner-only. `structure.manage` holders may insert and edit positions, and department heads may edit their own department when the `head_edit_department` authority is on. Any new structure column therefore needs a column guard, so it cannot be changed through those paths without the governed function (see 10).
- The final step of hiring reuses the existing gateway. A `staff_invites` row with `position_id`, once accepted, creates the staff profile and the position assignment through `invite_position_assign`. Recruitment ends by issuing that invitation; it does not write `profiles`, `staff` or assignments itself.

## 5. Target data model — additive and migration-safe

The following is the target model, subject to a schema-level verification and migration review before SQL is written.

### 5.1 Governance sections

Add a stable `governance_sections` catalogue with:
- Stable key, display name, description and display order.
- Active/configuration state.
- Dashboard configuration where genuinely needed.
- Created/updated metadata and audit linkage.
- The org level range its offices may sit in (`min_level`, `max_level`). A position's section must fit its level, so a section can never contradict the level rules that HR and authority depend on. Defaults: Founder, Ownership and Board 1; Directors 1 to 2; Executives 2; Management 3; Administration 3 to 5; Supervision 4; Workforce 5.

Seed the nine keys in section 2. Section identity is controlled by the platform; authorized organization administrators may configure descriptions and visibility but must not accidentally delete a section with historical records.

### 5.2 Reuse existing organization tables

Extend existing tables additively:

- Add a governance-section reference to `departments`.
- Add a governance-section reference to `positions` for section-level offices that do not belong to a department.
- Preserve existing department and position identifiers, assignment history, codes, reports-to relationships and permission grants.
- Ensure a position's department, team and governance section are consistent.
- Allow a position to be section-level, department-level or team-level.
- Keep vacancy separate from the existence of the position: a position can remain established and vacant after its holder leaves.
- Model position status and recruitment availability explicitly; never delete a position merely because it becomes vacant.

Before migration, inventory all existing departments and positions and prepare an explicit, reviewed mapping into the nine sections. Do not infer or silently backfill legal/governance classification from a numeric level alone. Every existing record starts unclassified. The owner approves the mapping, which is applied in one all-or-nothing step with a recorded reason.

Founder and Ownership have no position rows: the owner is an account, not a position. Their dashboards read the existing owner records (vision, decisions, delegations, continuity). Ownership shows that no ownership register exists until the Equity app (38) is built; shareholdings are not invented.

### 5.3 Membership and authority

Continue using profile/person records and position assignments as the source of truth for who holds an office. Authority must remain separately defined through permission grants and approved delegation.

For every position define:
- Title and stable code.
- Section and optional department/team scope.
- Description, responsibilities and expected deliverables.
- Reports-to relationship and oversight relationship where distinct.
- Appointment/term rules and maximum holders.
- Required qualifications and employment/engagement type.
- Authority and permission profile.
- Establishment approval and vacancy approval requirements.
- Status and effective dates.

Creating a position must not itself grant permissions. A person receives permissions only after an authorized appointment/assignment and the relevant access approval.

## 6. Dynamic organizational structure builder

Authorized users should be able to:

- Add, edit, deactivate and view departments.
- Add, edit, reorganize and deactivate teams.
- Add, edit, approve, open for recruitment, close or abolish positions.
- Assign department heads and team leaders through the established appointment workflow.
- Set and review reporting lines.
- View vacancies and current/former holders.
- Transfer a team or position while preserving historical relationships.
- Review the impact of a structural change before approving it.

Every action must be scoped to the actor's authority and recorded in the audit history. Destructive operations should be replaced with deactivation/closure where historical references exist.

A department may contain any number of teams. A team may contain any number of positions. The application must not assume a fixed number or fixed names of departments or teams.

## 7. Recruitment as the hiring gateway

Recruitment is the process for bringing a person into the organization. It is separate from Governance's responsibility for establishing offices and from HR's responsibility for maintaining the employment/worker lifecycle.

Recruitment must only publish an approved, funded or otherwise authorized vacancy (the funding gate is configurable by organization).

Proposed lifecycle:

1. Position is created and approved in Governance/Position Management.
2. Vacancy and recruitment authority are approved.
3. HR creates a recruitment campaign against that exact position.
4. Candidate submits an application.
5. HR screens applications against published criteria.
6. Interview panel records structured interview and assessment results.
7. HR records a recommendation and conflict-of-interest declarations.
8. The authorized appointing authority approves or rejects the recommendation.
9. HR issues an offer and records acceptance/decline.
10. Required checks and written terms are completed.
11. Onboarding is completed.
12. A formal appointment/engagement is recorded.
13. An authorized workflow assigns the person to the approved position.
14. Identity and Access Management provisions only the permissions approved for that position/person.
15. HR, Training, Payroll and Performance receive the relevant references needed for their own responsibilities.

Candidate application records must not be inserted directly into `profiles` or `staff` before the required approval and onboarding gates. A candidate is not an employee merely because they applied or were shortlisted.

### Recruitment workspace

HR's Recruitment dashboard should provide:
- Authorized vacancies and position descriptions.
- Campaign creation, publication status and closing dates.
- Candidate applications and application status.
- Screening criteria and structured scorecards.
- Interview scheduling and panel records.
- Conflict-of-interest declarations.
- Recommendation and approval workflow.
- Offer status and acceptance.
- Onboarding checklist and outstanding requirements.
- Conversion to personnel/appointment records after the proper gates.
- Recruitment reports and full activity history.

Suggested stages are configurable, but the baseline is: Draft → Approved → Published → Applications → Screening → Interview → Recommended → Appointment approval → Offer → Accepted → Onboarding → Appointed / Closed. Rejected, withdrawn, declined and cancelled outcomes must also be supported.

## 8. HR roles and delegated access

HR may have configurable positions such as HR Director, Recruitment Manager, Recruitment Officer, Interview Coordinator, HR Administrator, Onboarding Officer, Employee Relations Officer and Training Officer.

These are suggested position templates, not mandatory hardcoded roles.

Permissions should be capability-based and scoped. The new keys are `recruitment.manage`, `recruitment.panel`, `positions.establish` and `appointments.approve`. They are added without being granted to anyone, and the existing `structure.manage` and `people.records` are reused. Examples:
- Recruitment read/manage: campaigns and candidate records.
- People records: approved personnel records within permitted scope.
- Appointment recommend: submit recommendations, not approve own recommendation.
- Appointment approve: reserved to the designated appointing authority.
- Position manage: create/edit position proposals within delegated scope.
- Position establish/approve: restricted to the authority specified by organizational rules.
- Access request: request access provisioning, not directly grant privileged access.

Separate candidate privacy from employee directory access. HR staff should not automatically receive unrestricted access to finance, security, owner records or all institutional applications.

## 9. Application boundaries and integrations

| Application / capability | Owns | Receives or sends |
|---|---|---|
| Governance | Nine institutional sections, policies and oversight records | Reads structure and appointment summaries |
| Position Management | Departments, teams, positions and vacancies | Supplies approved vacancies to Recruitment |
| Recruitment | Candidate applications and hiring workflow | Sends approved hire/offer references to HR |
| HR / Personnel | Employee/worker records and lifecycle | Maintains personnel record after onboarding gate |
| Appointments | Formal appointment, term and officeholder history | Confirms appointment and position assignment |
| Identity & Access | Accounts, sessions and permissions | Provisions access from approved authority profile |
| Training | Training plans and completion | Receives role requirements |
| Payroll | Compensation and payroll records | Receives verified engagement/compensation data |
| Performance | Objectives, reviews and performance history | Receives position responsibilities and reporting lines |
| Audit / Compliance | Evidence and audit review | Reads authorized change and decision history |

Each application remains the owner of its operational data. Integrations should use stable IDs, scoped APIs/database functions and minimal necessary data. Do not duplicate complete candidate or personnel records across apps.

**Readiness of the connected apps (17 Dec 2026).**

- **Exist and can be integrated now:**
  - the Organization screens (Owner, Board, CEO and Executive, Departments, Teams, Positions, People, Chart);
  - the permission engine (`gov_*`, `permission_grants`), which serves as Identity & Access;
  - the activity log and the append-only governance log, which serve as Audit evidence;
  - Time Off;
  - Approvals.
- **Registry entries only, with no code yet:**
  - Recruitment (5);
  - Appraisals / Performance (7);
  - Payroll (8);
  - Employees & Contracts / HR (54);
  - Learning & Skills / Training (56);
  - the Security & Access screen (74);
  - the Audit & Compliance screen (75).

For apps without code, this build delivers **integration contracts**: stable ids, read functions and hand-off records those apps will consume. It does not build the apps themselves, which is separate work for the owner's approval.

## 10. Security, privacy and audit controls

- Default deny; database/server-side authorization is mandatory.
- Every action checks actor, organization, section, department/team scope, resource, action and relevant conditions.
- No one can approve their own appointment or bypass required independent approval.
- Board oversight, director duties, executive authority and operational management are distinct and configurable.
- Candidate personal data is private, purpose-limited and retained according to an approved retention policy.
- Recruitment panel access is limited to the campaign and candidate records assigned to that panel.
- Sensitive documents are not exposed through public URLs or broad directory queries.
- Permission changes, position changes, appointment changes, hiring decisions and structural changes are audited.
- Preserve who made a change, what changed, reason/reference, time, approval and outcome.
- Historical assignments and decisions are retained; do not rewrite the past when the current structure changes.
- Existing owner MFA, approval, security, continuity and append-only controls remain intact.
- Structure classification and other governed fields change only through owner- or authority-checked functions. A column guard refuses changes made through ordinary table writes from the app (see 4). Every governed change takes a written reason and is recorded in the append-only governance log (`gov_security_events`).
- Read functions run as the caller (not `SECURITY DEFINER`), so existing read rules decide what each person sees and no data is newly exposed.

## 11. Implementation sequence (revised by value)

| Stage | Work | Exit evidence | State |
|---:|---|---|---|
| 1 | Baseline and schema inventory | Verified table, function and UI map; audit and repairs | Done (Stage 1 report) |
| 2 | Governance-section catalogue, guards and mapping functions | Tests on an isolated copy; existing suites unchanged | Done on copy (Stage 2 report); live needs authorization |
| 3 | Section dashboards inside the existing Organization area | Nine sections render their own data within each viewer's rights; owner can classify with a reason | Next |
| 4 | Structure builder and position establishment (proposer is never the approver) | Create, edit and deactivate tests; hierarchy, scope and separation-of-duties tests | Then |
| 5 | Authority and Office-appointment integration (reuse `position_assignments`, `member_changes`) | Permission-boundary, delegation and appointment tests | Then |
| 6 | Recruitment, sized to need: **lean** (vacancy, applications, one interview stage, recommendation, owner approval, offer, invitation) by default; **full** model (campaigns, scorecards, panels, conflict-of-interest declarations, onboarding checklist) if HQ is sold as a product | Workflow, privacy and panel-access tests | Waits for the owner's sizing decision |
| 7 | Hand-off contracts for Payroll, Training, Performance and HR records | Contract tests; no app duplicated | When those apps are scheduled |
| 8 | Release review | Section 12 checklist with evidence | Final |

Deliver in small, reviewable slices. Do not start by rewriting the whole `admin.html` file or replacing the current Position Catalogue.

## 12. Acceptance criteria

### Governance
- [ ] Nine section buttons exist and open nine separate dashboards.
- [ ] Founder and Owner features continue to work without regression.
- [ ] Each dashboard uses shared components but shows section-specific people, offices, departments, responsibilities, authority and records.
- [ ] Legal/reporting relationships are configurable rather than forced into one universal chain.

### Structure and positions
- [ ] Authorized users can add and manage departments, teams and positions without a code release.
- [ ] Departments belong to a governance section; teams belong to departments; positions can be section-, department- or team-scoped.
- [ ] Positions can be vacant, occupied, acting, closed or abolished without losing history.
- [ ] Position creation does not automatically grant access.
- [ ] Reorganization preserves historical membership, appointments and audit evidence.

### Recruitment and HR
- [ ] HR can create campaigns only for approved vacancies.
- [ ] Candidate records are separate from employee/personnel records until approval and onboarding gates are satisfied.
- [ ] Applications, screening, interviews, recommendations, approvals, offers and onboarding are auditable.
- [ ] Hiring authority is separate from HR recommendation where the organization's rules require it.
- [ ] Accepted hires can be assigned to the approved position without bypassing appointment and access controls.

### Security and quality
- [ ] Positive, negative, expired, out-of-scope and privilege-escalation tests pass.
- [ ] Candidate privacy and role-based panel access are tested.
- [ ] Existing owner, staff, client, Position Catalogue and HR flows pass regression tests.
- [ ] Database migrations are tested on a disposable database before any live migration.
- [ ] No production deployment or live data change occurs without separate explicit authorization.
- [ ] Each stage report records sequence, draft, audit, repair, recommendation, execution, verification and readiness, with evidence and unresolved gaps. No readiness claim is made without test evidence.

### Release standard (replaces the undefined "HQsequence / 37 principles" gate until the owner supplies that document)
- [ ] Governance Code F4.1 release path:
  - branch;
  - isolated copy built to match live;
  - pull request;
  - live migration only through the owner's approval prompt;
  - fingerprint match;
  - merge;
  - record on issue #37.
- [ ] Every new test is also shown failing without the change.
- [ ] All existing database suites give identical results before and after.
- [ ] `npm test` (source guards) passes. Phone and desktop browser tests pass for any screen change.
- [ ] Function access is checked: visitors can call nothing new, and guards cannot be called directly.
- [ ] Plain-word errors, and the Lytmoz dialog and dropdown standard, apply to every new screen.

## 13. Explicit non-goals for this first slice

This specification does not authorize:
- Production database migrations or live data writes.
- Deployment or publishing.
- Replacing existing Owner/Founder, Position Catalogue, HR or staff-invitation workflows.
- Granting new permissions to existing users automatically.
- Automatically classifying existing departments/positions without reviewed mapping.
- Treating the nine sections as a universal legal hierarchy.
- Giving HR blanket access to all employee, governance, financial or security data.
- Building Payroll, Training, Performance, HR records, Security & Access or Audit & Compliance apps (contracts only; see 9).

## Change log
**Revision 2, 17 Dec 2026, after the Stage 1 and Stage 2 audits**
- **Corrected:**
  - positions already have `team_id`;
  - write access is wider than owner-only, so the column guard requirement was added;
  - the `appointments` name is taken by App 13, so formal appointments are called Office appointments and reuse existing records.
- **Added:**
  - section level ranges, so sections cannot contradict `org_levels`;
  - the Founder and Ownership data sources;
  - the concrete new permission keys;
  - the readiness of the connected apps;
  - caller-scoped reads;
  - an owner-approved, all-or-nothing mapping;
  - the reuse of the staff invitation gateway for hiring.
- **Resized:** recruitment is lean by default, with the full model as an option. Connections to apps that don't exist yet are delivered as contracts.
- **Replaced:** the undefined "HQsequence / 37 principles" gate, with a concrete release standard until the owner supplies the original document.
