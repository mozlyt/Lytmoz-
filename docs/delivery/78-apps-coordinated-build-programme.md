# Lytmoz HQ — Coordinated 79-App Build Programme

**Programme scope:** 79 approved applications (53 original + 25 additions + App 79).
**Source authority:** Issue #37, docs/delivery/79-app-delivery-ledger.md, and docs/enterprise-app-catalog-gap-analysis.md.
**Execution branch:** delivery/79-apps-coordinated-build.
**Baseline:** main at 77ef20d9ba5445b2bede7454824647b02c26ce51 (2026-12-14).
**Phase:** A — inventory, foundations and app implementation. No production changes are authorised by this document.

## Catalogue reconciliation exception

The approved catalogue remains 79 apps (53 original + 25 additions). A read of current `main/admin.html` found a separate planned launcher entry **App 79 — Partners & Franchises** under Sales, Marketing & Web. Its route list is empty, and the approved 79-app gap analysis does not include it. This programme does not silently add it to the 78. Owner confirmation is required before expanding scope; if confirmed, update the catalogue, counts and programme consistently. No evidence of an App 80 was found in the inspected launcher section.

## Owner's delivery order

1. Inventory and build the full 79-app catalogue, preserving the original 53 and including all 25 additions plus App 79.
2. Complete outstanding repairs only after the build gate.
3. Integrate applications and shared enterprise services after build and repairs.
4. Run one comprehensive cross-system audit and correction pass after integration.

No merging, production migrations, deployment, release, paid-service activation, secrets handling or production writes are part of this build phase. Database changes remain proposals until tested in a disposable environment and separately approved.

## Evidence rules

A launcher entry, static screen, mock-data view, specification, screenshot or successful compile alone is not a working app. Existing verified requires reviewable real workflows and persistence. Partial means real implementation exists but meaningful workflow or evidence is missing. In progress means a current feature branch/PR is actively implementing the app. Implemented requires real workflows and persistence in a reviewable branch/PR. Tested requires named automated tests and recorded results; browser QA is separately recorded. Accepted requires evidence review and explicit owner acceptance. Unknown is not equivalent to absent.

## Coordinated workstreams

The authoritative 78-row list remains in the delivery ledger. The workstreams below group implementation around shared contracts while each specialist app retains its own record ownership.

### A — enterprise foundations and governance (01–09, 54–56, 73–78)
Identity, organisation/tenant scope, people, roles, authority, approvals, evidence, audit, integration oversight, security, backup, monitoring, import/export and workflow automation. Build app-specific interfaces without creating duplicate foundational services.

### B — project and service delivery (10–17, 57)
Projects & Tasks owns projects, tasks, assignment, due dates, task state and review. Service requests remain intake records until an authorised HQ action converts or links them to a project. Native projects are distinct from client projects. Internal task history is private; only deliberately published client-safe updates appear in the Client Portal. Timesheets own actual hours; Planning owns intended allocations; Appointments owns meetings; Calendar is a view; Field Service owns on-site jobs; Helpdesk owns support tickets; To-do owns personal execution; Approvals owns decisions.

### C — acquisition, sales and public channels (18–25, 58–63)
CRM owns prospects and client acquisition. Sales owns commercial opportunities/orders; POS owns counter transactions; Subscriptions owns recurring entitlements; Website Builder owns client website build/connect workflows; eCommerce owns the privileged HQ catalogue/commerce operation; Blog and Forum own distinct publishing/community workflows. Marketing apps own campaigns, publishing, events, feedback and loyalty.
- mozlyt.com: franchise acquisition and sales channel.
- lytmoz.com: public Lytmoz business/service channel.
Do not collapse these channels or confuse client requests with native Registry work. Project intake covers both native and public client-service work.

### D — supply chain and delivery (26–33, 64–66)
Inventory owns stock quantities and movements; Purchase owns supplier commitments; Manufacturing/Shop Floor own production planning and execution; Barcode supports identification/scanning; Maintenance owns equipment upkeep; Quality owns inspection and nonconformance; Kitchen Display owns kitchen execution. PLM owns product versions/engineering changes. Repairs & Returns owns returns and repair authorisations. Shipping & Delivery owns dispatch, tracking and proof of delivery. Do not duplicate stock, supplier or product master records.

### E — finance, legal and assets (34–39, 67–68)
Accounting owns financial journals/ledger; Invoicing owns invoices/receivables; Expenses owns expense claims; Sign owns signature workflows; Equity owns capital/share records; ESG owns sustainability/compliance metrics; Budgets & Forecasting owns plans/scenarios and planned-versus-actual views; Fixed Assets owns asset register/depreciation/custody. Never infer accounting facts from cash-only or operational records.

### F — communication and knowledge (40–46, 69–71)
Discuss & Channels owns internal conversation spaces; WhatsApp owns its channel integration and message workflow; Live Chat owns real-time web chat; Documents owns files/versions; Knowledge owns curated internal guidance; Contacts owns contact directory; Calendar owns shared schedule views. Email & Inbox owns mailboxes/thread assignment; Meetings & Video owns meeting sessions and notes; Notifications Center owns preferences, delivery state and escalation.

### G — intelligence and system control (47–53, plus shared platform services)
AI Studio owns specialist creative/provider integrations. Reports & Analytics owns governed reporting. Data Cleaning owns quality/normalisation operations. Databases owns data administration interfaces. Organization Settings owns business-wide configuration. Studio owns internal build/extension workspace. General Settings owns user-level/system preferences. Workflow Automation and Integration Registry remain governed platform capabilities, not a second credential vault.

### App 79 — Partners & Franchises

Owns the operational workflow for partner/franchise relationships, including marketer and distributor relationships. It must support scoped records, relationship status, onboarding handoffs and authorised coordination with CRM, Sales, Subscriptions, Invoicing and franchise workspace provisioning. The exact lifecycle, data ownership and permissions must be reconciled against existing CRM/Franchise capabilities before implementation; do not duplicate prospect, order, invoice or tenant records.

## Critical cross-app contracts to implement during app build

1. Identity and scope: actor, role, organisation, business/tenant, client, staff membership and permissions are explicit.
2. Work identity: stable record ID, owning app, source app, source record ID, project ID, client ID when applicable, tenant scope and provenance.
3. Work lifecycle: Draft → Ready → Assigned → In progress → Submitted → In review → Approved, with Blocked, Correction and Cancelled paths.
4. Assignments: accountable owner, assignees, department/team, due date, priority and handoff acknowledgement.
5. Evidence: files/deliverables, version, author, timestamps, approval decisions and append-only history.
6. Client visibility: internal notes/events are private by default. A separate explicit publish action creates client-safe progress updates. Portal visibility remains RLS-scoped to the client.
7. Notifications: event, recipient, preference, delivery attempt, retry and escalation are traceable.
8. Integration interface: source app, destination app, source record, allowed fields/action, permission, idempotency key, timestamp, retry and failure state.
9. Financial truth: separate quote, order, invoice, payment, expense, cost, contribution and accounting records; no synthetic revenue/profit.
10. Recovery: backup status, restore evidence, health state and incident records.

## First coordinated vertical slices

### Slice 1 — public client request to delivery tracking
Client Portal → CRM/intake → Projects & Tasks → assignment to relevant specialist app(s) → internal task execution → approved client update → Client Portal tracking. Request conversion must be atomic and idempotent. Existing project links must be reused, not duplicated.

### Slice 2 — franchise acquisition to onboarding
mozlyt.com enquiry/application → CRM → franchise review/approval → Sales/Subscriptions/Invoicing as appropriate → franchise account and scoped workspace provisioning. The public franchise channel remains distinct from Lytmoz public service intake.

### Slice 3 — Lytmoz public service and commerce
lytmoz.com enquiry/order → CRM/Sales → Projects or fulfilment → owning service/operations app → invoice/payment records → client-safe completion and feedback.

### Slice 4 — internal native work
Authorised HQ manager creates a native project without a client record → assigns owner/tasks → specialist apps execute → internal review and evidence → close. No client portal exposure unless a client relationship is deliberately created and authorised.

### Slice 5 — plan, schedule, execute and account
Budgets/Forecasting proposes plan → authorised acceptance → Projects tasks → Planning allocation → Appointments/Calendar constraints → Timesheets actuals → Sales/Inventory/Finance actuals → variance reporting.

## Dependency-aware build sequence

Build in coordinated batches where code and schema ownership are independent; do not wait for one app to be perfect before preparing unrelated apps. Shared contracts are documented and tested using fixtures first. App-level database proposals are kept isolated. Do not create a shared migration that silently changes live production.

1. Foundations: 01–05, 10, 18, 40, 43–46, 51, 53, 74–76.
2. Core execution: 06–17, 19–23, 26, 29, 34–36, 48, 71.
3. Operations expansion: 24–33, 37–39, 41–42, 47, 49–50, 52.
4. Approved additions: 54–70, 72–73, 77–79.
5. Verify every app against LAFOK and the 79-row ledger; document overlaps/blockers and preserve separate ownership.

This is a dependency guide, not a change to approved catalogue order or department ownership. Issue #37's phase gate remains authoritative.

## Current source evidence at programme start (2026-12-14)

Open draft PRs observed:
- PR #75 — Projects & Tasks end-to-end client/native workflow; branch project-workflow/end-to-end-foundation.
- PR #74 — Budgets & Forecasting; branch app67/budgets-forecasting-workflow.
- PR #72 — Appointments verification/integration boundaries; branch app13/appointments-verification-and-integrations.
- PR #71 — Planning verification; branch app12/planning-verification.
- PR #68 — Timesheets release package; branch app11/timesheets-release-package.
- PR #65 — Staff Workspace task experience (preview).
- PR #64 — Position Catalogue standard.
- PR #59 — Service pricing foundation.
- PR #58 — Profit Planner foundation.
- PR #22 — Seven-department navigation.
- PR #30 — LAFOK definition.

These are work candidates, not accepted/released apps. Their actual files, tests, schema and overlap with other branches must be inspected and reconciled before the ledger changes status.

## Required per-app record

For each app, record exact ID/name/department; source-of-truth responsibility; roles and permissions; workflows and state transitions; tables/migrations/RPCs/RLS; input/output contracts; UI and responsive states; audit/evidence; tests and exact results; browser QA; branch/PR; dependencies/overlap; unresolved decisions; acceptance status.

## Release gates

- Gate A: all 79 inventoried and implemented or explicitly blocked with evidence.
- Gate B: outstanding repairs completed and verified.
- Gate C: cross-app integration and end-to-end contracts tested.
- Gate D: complete regression, permissions, data integrity, browser/mobile, accessibility, failure/recovery and performance audit.
- Production merge/deploy/migrations require explicit owner approval and verified rollback/recovery plans.
