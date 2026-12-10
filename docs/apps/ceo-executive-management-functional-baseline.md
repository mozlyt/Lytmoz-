# App 03 — CEO & Executive Management
## LAFOK functional definition baseline

**Catalogue identity:** App 03 of the approved 53-app catalogue  
**Department:** Governance & Human Resources  
**Working route keys observed:** `co:ceo`, `co:exec`  
**Definition status:** Specified baseline — owner review required before implementation changes  
**Implementation status:** Existing organization-structure screens observed; standalone app completeness not verified  
**Release status:** Not verified

## 1. Purpose

CEO & Executive Management defines and supports the executive operating structure of Lytmoz. It identifies the Chief Executive Officer, establishes the executive positions that report to the CEO, records who is appointed to each position, describes each executive's responsibilities, and makes the reporting relationship visible.

The app should help the Owner delegate day-to-day execution without surrendering reserved ownership authority. It should make leadership accountability explicit: who leads, which executive owns each management area, what they are responsible for, and where an issue should be escalated.

## 2. Boundary and ownership

### This app owns
- The CEO position and appointment record.
- Executive management positions and appointments.
- Reporting relationships between CEO and executive positions.
- Position responsibilities and acting appointments.
- Executive vacancy and appointment visibility.
- Executive leadership structure and its history, if the underlying data model supports it.

### This app does not own
- Ownership rights, founder vision, strategic objectives or reserved owner decisions (Owner / Founder).
- Board composition, board meetings, resolutions or oversight (Board of Directors; currently held on hold).
- Department creation, team membership, general staff directory or broad permission administration (Departments & Teams).
- Recruitment pipeline, employment contracts, payroll or appraisals (separate catalogue apps).
- Daily project/task execution (Projects & Tasks).
- Financial ledger, invoices or payments (Finance apps).

### System of record boundaries
The current source uses `positions` and `position_assignments` for leadership positions and appointments. This specification does not introduce a second executive directory. The existing position and assignment records remain authoritative unless a future approved architecture explicitly changes that decision.

## 3. Current implementation evidence

Source inspected on the repository default branch:
- `admin.html` — organization-structure rendering and interaction logic.
- `assets/owner.js` — Owner / Founder application shell (not the executive app's data owner).

Observed current behaviour:
1. The CEO screen checks for a position matching a title beginning with “CEO” or “Chief Executive”.
2. If no CEO position exists, an owner can create the CEO position.
3. The CEO position can be assigned to a staff member; an acting assignment is supported by the shared position card.
4. The CEO screen displays positions whose `reports_to_position_id` points to the CEO position.
5. Executive Management shows executive positions at level 2, excluding the CEO.
6. Existing executive presets are COO, CFO, CTO, CHRO and CMO.
7. Executive positions are created with a reporting relationship to the CEO when a CEO position already exists.
8. Position cards display the holder, acting status, start date, reporting line and duties.
9. The owner can assign a person, edit responsibilities, remove a position, and remove an assignment. Staff options exclude the owner.
10. Current code does not establish that a complete executive operating system exists: no executive meeting agenda/minutes, KPI scorecards, delegated authority register, succession workflow or executive decision log was evidenced in the inspected screen.

**Important technical observation:** the current CEO creation handler inserts a CEO position at level 2. Executive creation links to the CEO only when the CEO already exists. If executives are created first, the inspected code does not show an automatic later backfill of their reporting links when a CEO is created. This should be tested and addressed only through a reviewed change.

## 4. Intended users and authority

| User | Intended access |
|---|---|
| Owner / Founder | Full control: create/remove CEO and executive positions, appoint or end appointments, edit responsibilities, approve delegated authority |
| CEO | View own appointment, executive team, reporting relationships and delegated responsibilities; manage only explicitly delegated operations |
| Executive | View own role, duties, reporting line and authorised leadership information; submit reports and requests within delegated scope |
| Department head | View relevant executive contact/reporting information; no authority to appoint executives |
| Staff | View only approved public-to-staff leadership directory details |
| External client / signed-out visitor | No access |

The exact permission keys and server-side enforcement must be inspected before implementation. UI visibility is not sufficient proof of authorisation.

## 5. Core workflows

### A. Establish CEO
1. Owner opens CEO & Executive Management.
2. System displays whether a CEO position exists and whether it is vacant or appointed.
3. Owner creates the CEO position if absent.
4. Owner reviews the title and responsibilities.
5. Owner appoints an eligible staff member, optionally as acting.
6. System records the appointment and displays the reporting structure.
7. Any failure is shown without implying the appointment succeeded.

### B. Establish executive management
1. Owner opens Executive Management.
2. System displays the existing executive roles and vacancy/appointment status.
3. Owner chooses a standard executive role or adds a clearly defined additional role.
4. System links the executive role to the CEO where appropriate.
5. Owner records the responsibilities and appoints a person.
6. CEO and Owner can see the executive structure according to their permissions.

### C. Change an appointment
1. Owner selects the position and current holder.
2. Owner chooses to end or replace the appointment.
3. System requires an effective date and reason.
4. Existing appointment history is retained.
5. New appointment is recorded separately.
6. Current holder and effective reporting line update only after successful server confirmation.

### D. Change duties
1. Owner opens a position.
2. Owner edits one responsibility per line.
3. System validates length and prevents blank-only updates.
4. System records who changed the duties and when.
5. Previous responsibilities remain recoverable through an audit/history mechanism.

### E. Escalate an executive matter
1. Executive records an issue, decision request or exception.
2. The request identifies its business area, urgency, impact and requested decision.
3. The system routes it to the CEO or Owner according to the approved authority matrix.
4. A decision is recorded in the appropriate authoritative app; this app stores a reference, not a duplicate decision record.

## 6. Functional requirements

### Leadership overview
- Show CEO appointment state: not created, vacant, appointed, acting, or appointment ending.
- Show executive positions grouped by functional area.
- Show current holder, acting status, start date, reporting line and vacancy.
- Clearly distinguish position count from filled-position count.
- Never fabricate an executive or show a placeholder person as appointed.

### Position management
- Create CEO position once; prevent duplicate active CEO positions.
- Create standard executive positions: COO, CFO, CTO, CHRO, CMO.
- Allow an additional executive role only with title, purpose, responsibilities and reporting line.
- Prevent duplicate active appointments to the same position unless an explicitly approved shared/dual appointment rule exists.
- Prevent invalid reporting cycles.
- Require a CEO relationship for CEO-reporting executive positions, with a clear exception process when no CEO has been appointed.
- Keep owner authority distinct from executive authority.

### Appointment management
- Assign an eligible person.
- Support acting appointments.
- Record start date, effective end date and reason for changes.
- Preserve former appointments as history.
- Avoid deleting a position if it has historical assignments; use an inactive/retired state if required by the data model.
- Show vacancy without treating vacancy as an error.

### Responsibilities
- Maintain concise role purpose and measurable accountabilities.
- Distinguish responsibilities from permissions.
- Distinguish an executive's delegated authority from the Owner's reserved authority.
- Provide a review date for responsibilities.
- Retain historical changes.

### Executive reporting
- Provide a structured reporting submission: period, area, objectives, progress, KPI values, risks, decisions needed, resource requests and next period priorities.
- Do not calculate or invent KPIs without a defined data source and formula.
- Link reports to the authoritative Projects, Finance, Sales or Operations records where available.
- Allow the CEO to review submissions and request clarification.
- Owner visibility and escalation rules must be explicit.

## 7. Proposed interface

1. **Overview:** CEO status, executive team coverage, vacancies, upcoming reviews and items awaiting the Owner.
2. **CEO:** appointment details, duties, reporting line, acting status and history.
3. **Executive team:** executive role cards grouped by functional area; search/filter by role, holder and status.
4. **Position detail:** purpose, duties, authority boundary, reports-to, holder, effective dates and history.
5. **Appointments:** current and past appointments, acting assignments and upcoming end dates.
6. **Executive reports:** reporting periods, submissions, review status and linked evidence.
7. **Authority & escalation:** read-only view of the approved delegation matrix, with changes made only through the authoritative authority-governance process.

Desktop: use a clear executive hierarchy and compact role cards, with detail panels for history.  
Mobile: stack the CEO card and executive cards; keep appointment and review actions reachable without horizontal scrolling.

## 8. Data and validation model

The current `positions` and `position_assignments` tables are the observed source of truth for position/holder data. Before adding anything, inspect their full columns, constraints, indexes, RLS and triggers.

Potential additive data, only if approved after inspection:
- Executive role profile: purpose, functional area, authority boundary, review cadence.
- Appointment lifecycle events: appointed, acting-started, acting-ended, resigned, removed, reassigned.
- Executive reporting periods and submissions.
- Executive issue/escalation references.

Validation rules:
- CEO role must be unique among active CEO positions.
- A position cannot report to itself or create a cycle.
- Appointment dates must be coherent.
- Only eligible active staff can be appointed.
- Acting appointment must be visibly marked.
- Empty duties cannot silently replace existing duties.
- Changes must be authorised server-side.
- Sensitive changes must follow the existing Owner MFA gate where required.

## 9. Integrations and dependencies

- Owner / Founder: reserved decisions, delegation boundaries and escalation.
- Board of Directors: oversight relationship only; no implementation dependency while App 02 remains on hold.
- Departments & Teams: department heads, teams and staff directory.
- Projects & Tasks: executive initiatives and delivery follow-up.
- Finance, Sales, Supply Chain and other specialist apps: authoritative business metrics and operational reports.
- Communication & Knowledge: official announcements and meeting/document references.
- Audit: actor, timestamp, old/new state and reason for leadership changes.

Do not create duplicate employee, department, financial or project records in this app.

## 10. Security, audit and resilience

- Deny access by default.
- Owner-only authority for appointment and structure changes unless a separately approved delegation exists.
- CEO access must be scoped to explicitly delegated actions.
- Executives see only authorised information.
- Enforce every rule through RLS/server-side functions, not just hidden buttons.
- Preserve an append-only history of appointments and authority changes.
- Record actor, timestamp, effective date, reason and affected record.
- Prevent silent partial success when multiple related writes are needed; use a transaction/RPC where atomicity is required.
- Provide clear network, permission, validation and conflict errors.
- Do not weaken authentication, MFA or session controls.

## 11. Reporting and performance measures

Potential metrics, only when backed by defined data:
- CEO appointment status.
- Executive positions filled / total approved.
- Vacancies by functional area.
- Acting appointments and duration.
- Executive reports submitted on time.
- Open executive escalations by age and severity.
- Decisions awaiting CEO or Owner.
- Executive initiatives on track / at risk / blocked, sourced from Projects & Tasks.

No performance rating should be inferred from title, tenure or activity volume alone.

## 12. Exceptions and edge cases

- No CEO appointed yet.
- CEO position exists but is vacant.
- Acting CEO appointment.
- CEO leaves while executives remain.
- Executive role is created before CEO exists.
- Multiple people accidentally assigned to one exclusive position.
- Executive is also a department head.
- Executive is suspended or leaves Lytmoz.
- Reporting-line change creates a cycle.
- Duplicate position titles.
- Historic appointment is edited or removed.
- Owner is unavailable and an urgent escalation arises.
- A connected operational app is unavailable.
- Executive submits incomplete or conflicting data.

## 13. Acceptance criteria

The app is not accepted until:
1. CEO state is correct for absent, vacant, appointed and acting cases.
2. Duplicate CEO positions are prevented server-side.
3. Standard executive positions are created and linked to the CEO correctly.
4. Executive-first / CEO-later ordering is handled correctly.
5. Appointment changes preserve history and effective dates.
6. Invalid reporting cycles are rejected.
7. Owner, CEO, executive, department head, staff, client and signed-out access tests pass.
8. MFA and sensitive-action checks are verified.
9. Duties and authority boundaries are understandable and distinct.
10. Reporting screens use sourced values and show unknown values honestly.
11. Desktop and mobile layouts pass keyboard, screen-reader and responsive checks.
12. Empty, loading, success, validation, permission, conflict and offline states are tested.
13. No existing Owner, Board, Departments & Teams or staff-workspace behaviour regresses.
14. Database changes, if any, are additive, reviewed and tested outside production first.

## 14. LAFOK discovery questions for this app

These questions must be answered before implementation scope is final. They are deliberately specific to App 03 and supplement the 86-question LAFOK baseline.

1. Is the CEO an employee, an appointed office-holder, or either?
2. Can the founder remain the operational CEO while also holding the Owner role?
3. Is there exactly one CEO at a time?
4. Can an acting CEO coexist with a substantive CEO?
5. Who appoints the CEO?
6. Who can remove or suspend the CEO?
7. What matters are permanently reserved to the Owner?
8. What matters may the CEO decide independently?
9. Can the CEO delegate authority to executives?
10. Must every delegation have an expiry or review date?
11. Can the CEO appoint or remove executives?
12. Does the Owner approve all executive appointments?
13. Are COO, CFO, CTO, CHRO and CMO the standard executive roles?
14. Are additional executive roles allowed?
15. Which executive roles are mandatory at Lytmoz's current stage?
16. Can one person hold multiple executive positions?
17. Can one executive role have joint holders?
18. Can an executive also lead a department?
19. Who does the CEO report to for routine reporting?
20. What is the relationship between CEO and Board if App 02 is later activated?
21. What is the formal reporting cadence?
22. What must a weekly CEO report contain?
23. What must a monthly executive report contain?
24. Which KPIs are mandatory for each executive?
25. Which source system owns each KPI?
26. Who validates reported figures?
27. How are targets approved?
28. How are underperformance and recovery plans recorded?
29. How are urgent risks escalated?
30. Which decisions must go directly to the Owner?
31. Does the CEO chair an executive meeting?
32. How often are executive meetings held?
33. Are agendas, minutes and action items required in this app or another app?
34. Who records and approves executive meeting minutes?
35. Should executive reports be visible to all executives or only the CEO and Owner?
36. Can department heads submit reports directly to the CEO?
37. How should executives request additional staff or budget?
38. Which app records budget approval?
39. How should conflicts between two executive areas be resolved?
40. What happens when the CEO is unavailable?
41. Who is the designated acting successor?
42. How are temporary acting appointments authorised?
43. How are appointment start and end dates managed?
44. Should the system send reminders before an acting appointment expires?
45. What happens to open approvals when an executive leaves?
46. How are executive access rights revoked?
47. What leadership information may ordinary staff see?
48. What leadership information is confidential?
49. Should executive role descriptions be visible to candidates during recruitment?
50. Should each executive have a private workspace?
51. What dashboard does the CEO see immediately after login?
52. What must an executive see immediately after login?
53. Should the CEO dashboard show work by department, project or strategic objective?
54. Should the CEO see overdue tasks and approvals from all departments?
55. How are executive objectives linked to Owner objectives?
56. Can executives propose objectives?
57. Who approves changes to executive responsibilities?
58. Must old role descriptions remain accessible?
59. What is the official record of an appointment?
60. Are signed appointment letters stored in Documents?
61. Are employment contracts owned by Employees & Contracts?
62. Should the app track executive compensation, or should that remain exclusively in Payroll?
63. What conflicts of interest must be declared?
64. Is a declaration register needed here or under Legal & Compliance?
65. What audit events are mandatory?
66. How long must executive records be retained?
67. What happens if an executive report cannot be submitted because an integration is down?
68. Can reports be saved as drafts?
69. Can a report be returned for correction?
70. Can an executive amend a submitted report, or must they submit a new version?
71. Who can mark an executive report accepted?
72. What counts as a completed executive action?
73. Should the system support performance reviews, or leave them to Appraisals?
74. How should acting and permanent service be distinguished in reporting?
75. What accessibility requirements apply?
76. Which desktop and mobile devices must be supported?
77. What should the app show when there are no executives appointed?
78. What should the app show when all executive roles are filled?
79. What is the expected response time for its main screens?
80. What audit and security evidence must be available to the Owner?
81. Which current screens must remain unchanged?
82. Which existing database records must remain authoritative?
83. Which actions require an MFA challenge?
84. Which changes require a second-person review?
85. What test fixtures are needed to prove all appointment and reporting cases?
86. Who gives final acceptance before the app can be released?

## 15. Immediate implementation audit checklist

- [ ] Inspect full schema, constraints, indexes, RLS and triggers for `positions` and `position_assignments`.
- [ ] Inspect `org_permissions`, `permission_grants` and the server-side functions that enforce them.
- [ ] Verify whether appointment history is append-only or can be overwritten/deleted.
- [ ] Test CEO created before executives.
- [ ] Test executives created before CEO; verify reporting links are not left null.
- [ ] Test duplicate CEO and multiple holders.
- [ ] Test role removal with historical assignments.
- [ ] Test active/acting appointment transitions.
- [ ] Test owner and non-owner permissions.
- [ ] Inspect existing browser tests and add acceptance coverage without weakening current tests.
- [ ] Perform desktop/mobile QA against a test environment.
- [ ] Report gaps before proposing code or schema changes.

## 16. Governance

This document defines the functional baseline; it does not authorise code changes, schema changes, production writes, deployment, paid services or integrations. Preserve the current Owner App. Board of Directors remains on hold. Any change to the current shared organization-structure implementation must be reviewed for impact on Departments & Teams, staff permissions and existing workspaces.
