# Governance, Organizational Structure and Recruitment

**Status:** Implementation specification — first delivery slice  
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
- `public.positions`, `public.position_assignments`.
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

## 5. Target data model — additive and migration-safe

The following is the target model, subject to a schema-level verification and migration review before SQL is written.

### 5.1 Governance sections

Add a stable `governance_sections` catalogue with:
- Stable key, display name, description and display order.
- Active/configuration state.
- Dashboard configuration where genuinely needed.
- Created/updated metadata and audit linkage.

Seed the nine keys in section 2. Section identity is controlled by the platform; authorized organization administrators may configure descriptions and visibility but must not accidentally delete a section with historical records.

### 5.2 Reuse existing organization tables

Extend existing tables additively:

- Add a governance-section reference to `departments`.
- Add a team reference to `positions` where a position is team-specific.
- Add a governance-section reference to `positions` for section-level offices that do not belong to a department.
- Preserve existing department and position identifiers, assignment history, codes, reports-to relationships and permission grants.
- Ensure a position's department, team and governance section are consistent.
- Allow a position to be section-level, department-level or team-level.
- Keep vacancy separate from the existence of the position: a position can remain established and vacant after its holder leaves.
- Model position status and recruitment availability explicitly; never delete a position merely because it becomes vacant.

Before migration, inventory all existing departments and positions and prepare an explicit, reviewed mapping into the nine sections. Do not infer or silently backfill legal/governance classification from a numeric level alone.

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

Permissions should be capability-based and scoped. Examples:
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

## 11. Implementation sequence

| Stage | Work | Exit evidence |
|---:|---|---|
| 0 | Baseline and schema inventory | Verified table/function/UI map and no duplicate-system plan |
| 1 | Governance-section catalogue and mapping | Nine sections seeded in isolated test DB; existing positions mapped with review |
| 2 | Shared section dashboards | All nine sections render their own data and permissions |
| 3 | Dynamic department/team/position builder | Create/edit/deactivate and hierarchy tests pass |
| 4 | Authority and appointment integration | Permission boundaries, delegation and appointment tests pass |
| 5 | Recruitment data model and HR workspace | Campaign/application/interview/recommendation workflow tests pass |
| 6 | Appointment and onboarding integration | Accepted hire becomes a personnel record and approved position assignment |
| 7 | Identity/access, training, payroll and performance integrations | End-to-end reference and least-privilege tests pass |
| 8 | HQsequence examination and release review | Evidence-based review against all 37 principles and production acceptance gates |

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
- [ ] HQsequence report records evidence and unresolved gaps; no readiness claim is made without test evidence.

## 13. Explicit non-goals for this first slice

This specification does not authorize:
- Production database migrations or live data writes.
- Deployment or publishing.
- Replacing existing Owner/Founder, Position Catalogue, HR or staff-invitation workflows.
- Granting new permissions to existing users automatically.
- Automatically classifying existing departments/positions without reviewed mapping.
- Treating the nine sections as a universal legal hierarchy.
- Giving HR blanket access to all employee, governance, financial or security data.
