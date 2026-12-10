# Lytmoz HQ — Enterprise App Catalog Gap Analysis

Status: Approved direction for staged implementation; module details remain subject to per-module acceptance criteria  
Architecture: Lytmoz Integrated Enterprise Management Architecture (LIEMA) — working name  
Portfolio names: MOZLYT and **Agu Community Farm**

## Purpose

Preserve the approved 53-app catalog exactly and add the missing capabilities below as distinct app-level workflows. The goal is a coordinated enterprise suite, not disconnected shortcuts or duplicate launchers.

The additions below are the approved direction for planning and staged implementation. Related capabilities may share screens, services or data with existing apps; they should only appear as separate launcher entries when they provide a distinct user workflow.

## Existing approved catalog — preserve all 53 names

1. Governance & Human Resources (9): Owner / Founder; Board of Directors; CEO & Executive Management; Departments & Teams; Recruitment; Time Off; Appraisals; Payroll; Fleet Management.
2. Projects & Services (8): Projects & Tasks; Timesheets; Planning; Appointments; Field Service; Helpdesk; To-do; Approvals.
3. Sales, Marketing & Web (8): CRM — Customer Relationship Management; Sales; Point of Sale (POS); Subscriptions; Website Builder; eCommerce; Blog; Forum.
4. Supply Chain & Operations (8): Inventory; Manufacturing; Shop Floor; Purchase; Barcode; Maintenance; Quality; Kitchen Display.
5. Finance, Legal & ESG (6): Accounting; Invoicing; Expenses; Sign; Equity; ESG — Environmental, Social & Governance.
6. Communication & Knowledge (7): Discuss & Channels; WhatsApp; Live Chat; Documents; Knowledge; Contacts; Calendar.
7. Intelligence & System Control (7): AI Studio; Reports & Analytics; Data Cleaning; Databases; Organization Settings; Studio; General Settings.

## Recommended additions — 25

### 01 Governance & Human Resources (+3)
- Employees & Contracts — employee records, employment terms, role history and documents.
- Attendance & Shifts — clock-in/out, attendance exceptions, shift rosters and working hours; coordinate with Time Off and Timesheets without duplicating their workflows.
- Learning & Skills — onboarding, internal training, skill records and competency development.

### 02 Projects & Services (+1)
- Service Contracts & SLAs — service agreements, deliverables, renewal dates, response targets and service-level tracking.

### 03 Sales, Marketing & Web (+6)
- Email Marketing — permission-aware campaigns, templates, lists and delivery reporting.
- Social Media — connected social accounts, publishing calendar, approvals and post performance; distinguish enterprise social-account governance from MOZLYT Studio's own publishing workflow.
- Marketing Automation — trigger-based customer journeys, segmentation and campaign workflows.
- Events — event pages, registrations, attendance and follow-up.
- Surveys & Feedback — customer/staff surveys, satisfaction feedback and structured responses.
- Loyalty & Gift Cards — points, rewards, coupons, gift cards and redemption controls.

### 04 Supply Chain & Operations (+3)
- Product Lifecycle Management (PLM) — product versions, engineering changes, bills-of-material changes and approvals.
- Repairs & Returns — return authorisations, repair jobs, warranty status and disposition.
- Shipping & Delivery — dispatch, delivery jobs, tracking references, proof of delivery and carrier integrations.

### 05 Finance, Legal & ESG (+2)
- Budgets & Forecasting — budget ownership, planned-versus-actual tracking, cash-flow forecasts and scenario review.
- Fixed Assets — asset register, custody, depreciation schedules, transfers, maintenance links and disposal records.

### 06 Communication & Knowledge (+3)
- Email & Inbox — shared business mailboxes, assignment, threading and links to customer/project records.
- Meetings & Video — meeting scheduling, invitations, notes, decisions and action follow-ups; video provider integration remains configurable.
- Notifications Center — in-app alerts, preferences, delivery status and escalation rules across connected channels.

### 07 Intelligence & System Control (+7)
- Workflow Automation — configurable triggers, conditions, approvals, scheduled jobs and cross-app workflows.
- Integration Registry & Oversight — enterprise directory of specialist-app integrations, ownership, authorised connection status, health summaries, failures and important access changes. This is an HQ oversight surface, not a second credential vault or universal connector manager.
- Security & Access Control — roles, permissions, access reviews, session/device controls and least-privilege administration.
- Audit & Compliance — searchable audit events, retention controls, evidence trails and compliance registers.
- Backup & Recovery — backup status, restore procedures, recovery objectives and restore testing records.
- System Monitoring — service health, error visibility, performance indicators and incident tracking.
- Data Import & Export — controlled bulk imports/exports, mapping, validation, error reports and data portability.

## Integration ownership model

- MOZLYT AI Studio owns and manages its own integrations for AI engines/providers, creative services, media storage and social publishing accounts.
- Other specialist applications own the integrations required for their own operational workflows.
- Lytmoz HQ provides an enterprise-level registry and oversight view: which specialist application owns a connection, its authorised status, health, last reported sync/health time, visible failures and relevant governance events.
- HQ must not require MOZLYT Studio to be online for other businesses' integrations to operate.
- HQ must not copy or expose specialist-app secrets. Credentials remain in the owning application or its approved secret-management boundary.
- Cross-application status is exchanged through documented, permission-scoped interfaces. A status summary does not grant access to the underlying app or its private data.

## Catalog size

- Existing approved applications: 53
- Proposed additional applications: 25
- Proposed complete catalog: 78

The 78 count is a catalog count, not a claim that all 78 modules are already implemented. Each proposed addition must pass a workflow-overlap check before becoming a separate launcher entry.

## Cross-app foundations required for a coherent suite

These are platform capabilities and should not become duplicate business apps:

1. Identity and authentication: one sign-in experience, secure sessions, account recovery and MFA where required.
2. Organisation and portfolio context: every task, record and report is scoped to its business, project and authorised team.
3. People, roles and permissions: least-privilege access enforced on the server, not only hidden in the interface.
4. Shared work lifecycle: Draft → Ready → Assigned → In progress → Submitted → In review → Approved, with correction, blocked and cancelled paths.
5. Evidence and records: attachments, deliverables, decision history, timestamps and audit trail.
6. Notifications and escalation: user preferences, delivery outcomes, retries and escalation rules.
7. Search and navigation: global search, consistent app launcher, breadcrumbs and deep links.
8. Integration contracts: documented APIs/events, idempotency, retries, sync status and visible failures.
9. Reporting: consistent definitions, date ranges, access-scoped dashboards and export.
10. Responsive accessibility: desktop, laptop, tablet and phone layouts; keyboard support and clear status feedback.
11. Data lifecycle: validation, import/export, retention, archival and controlled deletion.
12. Operational resilience: backups, restore tests, monitoring, incident records and recovery procedures.

## Portfolio and data boundaries

- Lytmoz HQ is the governance and coordination layer.
- Specialist applications own their operational workflows and records.
- HQ receives only the authorised summaries, work status, approvals and evidence needed for oversight.
- MOZLYT Marketplace and MOZLYT AI Studio remain distinct specialist applications.
- **Agu Community Farm** is the correct farm name for all new registry entries, labels, architecture references and integrations.
- A shared task may link to a specialist app, but this does not grant HQ users unrestricted access to that app's private data.
- Each business must have an explicit owner, operating team, permissions and data boundary.

## Delivery order

1. Stabilise and verify the approved seven-department navigation and existing 53 app entries.
2. Complete platform foundations: organisation/business registry, people and permissions, shared tasks, approvals, evidence, notifications and audit history.
3. Complete the owner/governance layer and reporting.
4. Deliver missing operational modules in department order, beginning with dependencies that unlock multiple workflows.
5. Integrate MOZLYT Marketplace, MOZLYT AI Studio and Agu Community Farm through documented, permission-scoped interfaces.
6. Complete end-to-end desktop and mobile testing, access-control testing, failure/recovery testing and operational handover.

## Scope and release controls

- Preserve all existing 53 names and their approved department placement unless the owner explicitly approves a catalog change.
- Do not create duplicate launcher entries for capabilities already fully covered by an existing app.
- Do not make production database changes, merge code, deploy, connect paid services or incur spend without the relevant explicit approval.
- Each module must have a defined owner, user roles, core workflows, data model, integrations, acceptance criteria and tests before it is marked complete.
- Build and validate in isolated branches/PRs. Keep production and existing authentication/session flows protected.
