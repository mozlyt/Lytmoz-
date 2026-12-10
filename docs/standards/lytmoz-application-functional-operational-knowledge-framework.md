# Lytmoz Application Functional & Operational Knowledge Framework (LAFOK)

**Status:** Working standard — documentation branch  
**Applies to:** Lytmoz HQ and its independent specialist applications  
**Purpose:** Define what every application must accomplish, how people use it, how it behaves, and how its implementation is verified.

## 1. Foundational standard

An application is not complete merely because it appears in navigation, has a route, or displays an interface. It is complete only when its approved responsibilities are implemented, its workflows work end to end, its permissions and data rules are enforced, its outputs are reliable, and it passes documented acceptance tests.

Every specification must distinguish:
- **Observed:** verified in the current code or running system.
- **Specified:** documented as a requirement but not yet implemented.
- **Implemented:** present in code, but not necessarily tested.
- **Verified:** tested against an explicit acceptance criterion.
- **Released:** approved for its intended environment.

Never describe a proposed or specified capability as already working.

## 2. Application definition questionnaire

Each application is assessed against the following questions. The detailed question set may expand to 50–100 or more when the app's complexity warrants it.

### A. Identity and purpose
1. What is the exact approved application name?
2. Which department owns it?
3. What business purpose does it serve?
4. Which business problem does it solve?
5. Who receives value from its operation?
6. What measurable outcome should it produce?

### B. Scope and responsibility
7. What work is exclusively owned by this application?
8. Where does its responsibility begin and end?
9. What is explicitly outside its scope?
10. Which neighbouring apps have related but distinct responsibilities?
11. Which records are authoritative here, and which are only referenced?
12. What must never be duplicated in this app?

### C. Users and accountability
13. Who are its user groups and stakeholders?
14. Who is operationally accountable?
15. Who configures and administers it?
16. Who reviews or approves its work?
17. Who consumes its outputs?
18. What training does each role require?

### D. Roles and permissions
19. Which roles may view, create, edit, assign, approve, reject, archive and export?
20. Which records are restricted by business, team, ownership or sensitivity?
21. Which actions require elevated approval?
22. How are access grants, changes and revocations audited?

### E. Workflow and lifecycle
23. What event starts each workflow?
24. What information is required to begin?
25. What are the steps and decision points?
26. Who is responsible at each step?
27. What statuses exist and which transitions are allowed?
28. What constitutes successful completion?
29. How are rejection, correction, cancellation, blocking and reopening handled?
30. What happens when a workflow is overdue or abandoned?

### F. Features and interface
31. What are the essential capabilities?
32. What are optional or later-phase capabilities?
33. What screens, views, forms, lists, boards, calendars or dashboards are required?
34. What actions can users perform from each screen?
35. What search, filter, sort, grouping and bulk actions are needed?
36. What empty, loading, success, warning and error states are required?

### G. Data and validation
37. What entities and records does the app create or manage?
38. What fields are required, optional, calculated or system-generated?
39. What are the data types, formats, constraints and validation rules?
40. Where does each input originate?
41. How are duplicates, incomplete records and invalid values handled?
42. What retention, archival and deletion rules apply?

### H. Outputs and deliverables
43. What records, documents, reports, notifications or actions does the app produce?
44. Who receives each output and when?
45. What format and level of detail are required?
46. Can outputs be traced back to their source records?
47. Which outputs are authoritative and which are informational?

### I. Integrations and dependencies
48. Which internal apps does it depend on?
49. Which apps depend on its outputs?
50. What events or data are exchanged?
51. Which system owns each exchanged record?
52. How are failed, delayed or duplicated messages detected and recovered?
53. Can the app continue operating if an optional integration is unavailable?

### J. Rules and automation
54. What business rules govern the work?
55. What calculations and formulas are required?
56. What conditions trigger automation?
57. Which actions must always require human approval?
58. How are automation runs logged, retried and stopped safely?

### K. Security, audit and resilience
59. What sensitive information does it process?
60. What data boundaries must be enforced?
61. Which actions require an audit record?
62. How are mistakes corrected without destroying history?
63. What backup, recovery and continuity expectations apply?
64. What security threats or misuse cases must be tested?

### L. Performance and reporting
65. Which operational and management KPIs matter?
66. How are those KPIs calculated and from which source records?
67. What dashboards and scheduled reports are required?
68. What response time, availability and volume expectations apply?
69. How are stale, incomplete or inconsistent metrics identified?

### M. Exceptions and support
70. What can fail during normal operation?
71. What should the user see when something fails?
72. What can the user safely retry?
73. When must an issue be escalated?
74. What support information should be captured?

### N. Implementation and verification
75. What existing code, tables, APIs and components can be reused?
76. What new interface, backend, schema or integration work is required?
77. What migration and rollback plan is needed, if data changes are approved?
78. What unit, integration, permission, accessibility and end-to-end tests are required?
79. What evidence proves each acceptance criterion?
80. What must remain unchanged during implementation?

### O. Learning and continuous improvement
81. What must a new user learn first?
82. What routine tasks need step-by-step instructions?
83. What examples and practice scenarios demonstrate competence?
84. What common mistakes should training prevent?
85. How are user feedback and improvement requests captured?
86. Who owns the application manual and keeps it current?

The assessor must add further questions where the app requires them; the questionnaire is a minimum baseline, not a limit.

## 3. Required specification package for every app

Each app receives:
1. One-page purpose and responsibility statement.
2. Detailed functional specification.
3. Role and permission matrix.
4. Workflow diagrams and status-transition rules.
5. Screen and interaction specification.
6. Data dictionary and validation rules.
7. Integration and dependency contract.
8. Business rules and automation catalogue.
9. Reporting and KPI definitions.
10. Exception, security and audit requirements.
11. User guide and practical learning scenarios.
12. Developer implementation plan.
13. Test plan and acceptance evidence.
14. Release, support and maintenance plan.

## 4. Interface and product-quality standard

Lytmoz applications should feel like carefully designed, mature business software—not a collection of generic forms or unfinished dashboard cards.

Each app must have a coherent visual and interaction system:
- A clear app identity, concise description and recognisable icon.
- A consistent page hierarchy: app header, primary actions, navigation or tabs, working area and contextual details.
- Task-focused screens designed around real user work.
- Consistent typography, spacing, alignment, colour, iconography and component behaviour.
- Clear tables and lists with useful search, filters, sorting, grouping and pagination where appropriate.
- Well-designed forms with logical sections, helpful labels, validation and save/cancel behaviour.
- Useful empty states that explain what the user can do next.
- Clear loading, saved, success, warning, error and offline states.
- Responsive layouts for desktop, tablet and mobile.
- Accessible keyboard operation, focus states, contrast and readable labels.
- Consistent confirmation for destructive or consequential actions.
- No decorative controls that do nothing, fake metrics, placeholder records presented as real data, or buttons without implemented behaviour.

The Odoo experience is a quality reference for coherent navigation, connected workflows, consistent components and mature application behaviour. Lytmoz must implement its own approved business requirements and identity; it must not copy Odoo branding or assume every Odoo feature is appropriate.

## 5. Functional completion gates

An app progresses through these explicit states:
1. **Proposed** — idea recorded; not yet approved.
2. **Approved for definition** — authorised for detailed specification.
3. **Specified** — responsibilities, workflows and acceptance criteria documented.
4. **Ready for implementation** — dependencies, design and technical approach reviewed.
5. **In development** — implementation underway.
6. **Interface implemented** — screens exist; workflows may still be incomplete.
7. **Functionally implemented** — required workflows are built.
8. **In verification** — tests and user acceptance are underway.
9. **Accepted** — all required acceptance criteria pass with evidence.
10. **Released** — separately authorised for its intended operating environment.
11. **Maintained** — monitored, supported and updated.

A status may not be skipped merely to make progress appear faster.

## 6. Acceptance standard

Every requirement must have a testable acceptance criterion. A feature is not accepted because a developer says it is done or because a screen renders.

Evidence may include:
- Test results and reproducible test steps.
- Screenshots or recordings of actual behaviour.
- Verified database and API outcomes in an approved test environment.
- Permission tests for allowed and denied actions.
- Integration success and failure tests.
- Accessibility and responsive-layout checks.
- User acceptance sign-off.

## 7. Governance and safety rules

- Preserve approved application names and department ownership unless the owner approves a change.
- Do not silently merge two applications because their names sound similar.
- Define the authoritative owner of every shared record.
- Keep specialist applications operationally independent.
- Share only the minimum authorised data across application boundaries.
- Do not copy credentials between applications; use approved, scoped integration mechanisms.
- Do not change production data, authentication, permissions, paid services or deploy without separate explicit approval.
- Keep existing working screens and workflows protected unless a change is specifically approved.
- Record assumptions, unresolved decisions and evidence gaps openly.

## 8. First application sequence

Begin with Department 01 — Governance & Human Resources, starting with the Owner / Founder application.

Before writing its specification, inspect the current repository implementation and the relevant approved proposals. Separate what is already implemented from what is merely proposed. Preserve the current Owner App screens and its approved Phase Two scope:
- Vision & Direction
- Objectives
- Decisions Register

App 02 — Board of Directors remains on hold unless separately approved.

## 9. Definition of done

An application is considered complete only when:
- Its users understand its purpose and responsibilities.
- Its approved workflows work end to end.
- Its data, rules, permissions and integrations behave correctly.
- Its interface is coherent, responsive and accessible.
- Its reports and outputs are traceable and reliable.
- Its failure and recovery paths are documented and tested.
- Its users have adequate learning material.
- Its acceptance evidence is recorded.
- Its release has been separately authorised.
