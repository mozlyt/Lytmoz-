# Lytmoz HQ — 79-Application Evidence Register

**Audit baseline:** `main` at `b86469e2d8a7d9bcb2408127f60253a623cf4c0d` (14 Dec 2026).  
**Scope:** 53 original applications + 25 approved additions + App 79 Partners & Franchises.  
**Purpose:** Reconcile the approved catalogue with source evidence without treating menu entries, specifications, shared infrastructure, or draft PRs as completed applications.

## Executive finding

The repository and prior approved programme establish a 79-application target, but do not establish 79 completed applications. The older delivery ledger covers only 78 entries and was last updated 10 Dec 2026. App 79 was added separately and must be appended as its own application rather than silently folded into the 78.

This register is a **first-pass source inventory**, not final acceptance. “Partial evidence” means identifiable application-specific code, a proposal, a workflow, or a foundation exists; it does not mean the app is production-ready. “Not verified” means this pass did not establish sufficient app-specific workflow and persistence evidence; it is not proof that no related code exists.

## Current consolidated source-evidence tally (14 December 2026)

After the Finance, Governance & HR, Supply Chain & Operations, Communication & Knowledge, Intelligence & System Control, and Sales/Marketing source passes, the 79 catalogue rows currently classify as:

| Evidence status | Applications |
|---|---:|
| Partial evidence | 30 |
| Not verified | 49 |
| Accepted as complete | 0 |

These are conservative repository-evidence classifications, not production readiness scores. “Not verified” does not mean no related code exists; it means the required app-specific workflow/persistence/authorization/test/acceptance evidence was not established. No app is promoted to accepted or released by this audit.

## Evidence rules

- **Complete** requires real user workflows, persistence, server-side authorization, tests, responsive browser verification, and explicit acceptance.
- **Partial evidence** requires identifiable app-specific code, database proposal, workflow or shared foundation, but one or more of the completion gates remain open.
- **Not verified** means the source inventory has not yet established those requirements.
- A draft PR is not merged, accepted or released.
- A SQL proposal is not a production migration. A successful source test is not a live database or browser acceptance test.
- Shared foundations (identity, Work Router, Integration Registry, permissions, audit) are counted as reusable platform capabilities, not as completion of every app that uses them.

## Catalogue reconciliation and first-pass status

| ID | Department | Application | First-pass evidence status | Evidence / outstanding boundary |
|---:|---|---|---|---|
| 01 | Governance & HR | Owner / Founder | Partial evidence | Owner app and governance screens exist; phase-specific schema, MFA, audit and production verification must be reconciled. |
| 02 | Governance & HR | Board of Directors | Not verified | No independently verified Board workflow in this pass. |
| 03 | Governance & HR | CEO & Executive Management | Not verified | Do not count Owner app or HQ home as a separate executive-management app without its own accepted workflows. |
| 04 | Governance & HR | Departments & Teams | Partial evidence | Existing organisation/people structures and screens; full app-specific lifecycle and acceptance not established. |
| 05 | Governance & HR | Recruitment | Not verified | No independently verified recruitment workflow. |
| 06 | Governance & HR | Time Off | Partial evidence | Dedicated UI, proposal SQL and DB regression suite exist; PR #38 merged 10 Dec 2026 and its source-check run succeeded (39 passed, 0 failed). The SQL proposal explicitly remains unapplied; disposable DB-suite execution and live browser acceptance remain unverified. |
| 07 | Governance & HR | Appraisals | Not verified | No independently verified appraisal workflow. |
| 08 | Governance & HR | Payroll | Not verified | No independently verified payroll workflow and financial controls. |
| 09 | Governance & HR | Fleet Management | Not verified | No independently verified fleet workflow. |
| 10 | Projects & Services | Projects & Tasks | Partial evidence | App code, SQL proposal and DB/UI tests exist; full end-to-end workflow acceptance remains outstanding. |
| 11 | Projects & Services | Timesheets | Partial evidence | App code, SQL proposal and tests exist; release migration and DB/browser acceptance remain outstanding. |
| 12 | Projects & Services | Planning | Partial evidence | Planning screen, proposal and tests exist; calendar integration exists; full integrated acceptance remains outstanding. |
| 13 | Projects & Services | Appointments | Partial evidence | App code, SQL proposal, tests and Calendar/Planning integration exist; final app-specific browser acceptance remains outstanding. |
| 14 | Projects & Services | Field Service | Partial evidence | App code, SQL proposal and tests exist; DB/browser acceptance and operational release remain outstanding. |
| 15 | Projects & Services | Helpdesk | Partial evidence | App code, SQL proposal and tests exist; full persistence, permission and workflow acceptance remains outstanding. |
| 16 | Projects & Services | To-do | Partial evidence | App code, SQL proposal and tests exist; full acceptance remains outstanding. |
| 17 | Projects & Services | Approvals | Partial evidence | App code and tests exist; confirm the complete app workflow and current permission/approval coverage. |
| 18 | Sales, Marketing & Web | CRM — Customer Relationship Management | Partial evidence | App 18 CRM foundation is in open draft PR #82: nine-stage lead pipeline, assignment/follow-up, qualification notes, activity history and permission-checked RPC proposal. Current Node source checks and deterministic phone/desktop browser checks pass on the draft PR head; SQL regression execution, migration application and authenticated live acceptance remain outstanding. |
| 19 | Sales, Marketing & Web | Sales | Partial evidence | Shared Connected Work/Sales surface and routed order work exist; full sales pipeline, quotations and commercial lifecycle need verification. |
| 20 | Sales, Marketing & Web | Point of Sale (POS) | Not verified | No independently verified POS workflow. |
| 21 | Sales, Marketing & Web | Subscriptions | Partial evidence | HQ has a client subscription register with plan, amount, currency, interval, renewal date and active/paused/cancelled status; recurring billing execution and app acceptance remain unverified. |
| 22 | Sales, Marketing & Web | Website Builder | Partial evidence | Existing website app and proposal; PR #78 project handoff/cloud-build work remains draft and unmerged. |
| 23 | Sales, Marketing & Web | eCommerce | Partial evidence | App code and database proposals exist; central connector, tenant entitlement and live commerce workflow require further verification. |
| 24 | Sales, Marketing & Web | Blog | Not verified | Public website content is not proof of a dedicated HQ blog-management app. |
| 25 | Sales, Marketing & Web | Forum | Not verified | No independently verified forum workflow. |
| 26 | Supply Chain & Operations | Inventory | Not verified | Inventory concepts/source data exist; authoritative stock ledger, movements and reconciliation are not established here. |
| 27 | Supply Chain & Operations | Manufacturing | Not verified | No independently verified manufacturing workflow. |
| 28 | Supply Chain & Operations | Shop Floor | Not verified | No independently verified shop-floor workflow. |
| 29 | Supply Chain & Operations | Purchase | Not verified | Procurement data exists in connected business context; a complete HQ purchasing app is not verified. |
| 30 | Supply Chain & Operations | Barcode | Not verified | No independently verified barcode workflow. |
| 31 | Supply Chain & Operations | Maintenance | Not verified | No independently verified maintenance workflow. |
| 32 | Supply Chain & Operations | Quality | Not verified | No independently verified quality workflow. |
| 33 | Supply Chain & Operations | Kitchen Display | Not verified | No independently verified kitchen display workflow. |
| 34 | Finance, Legal & ESG | Accounting | Not verified | Cash/payment functionality is not proof of a full accounting ledger and close process. |
| 35 | Finance, Legal & ESG | Invoicing | Partial evidence | Existing payment/invoice-related functions are present; full invoicing app lifecycle and acceptance need verification. |
| 36 | Finance, Legal & ESG | Expenses | Not verified | No independently verified expense-management workflow. |
| 37 | Finance, Legal & ESG | Sign | Not verified | No independently verified e-signature workflow. |
| 38 | Finance, Legal & ESG | Equity | Not verified | No independently verified equity/cap-table workflow. |
| 39 | Finance, Legal & ESG | ESG — Environmental, Social & Governance | Not verified | No independently verified ESG workflow. |
| 40 | Communication & Knowledge | Discuss & Channels | Partial evidence | Chat/channel-related code exists; distinct channel lifecycle, permissions and acceptance need verification. |
| 41 | Communication & Knowledge | WhatsApp | Not verified | No independently verified WhatsApp app workflow and connection lifecycle. |
| 42 | Communication & Knowledge | Live Chat | Partial evidence | Chat-related code exists; dedicated live-chat routing, transcript and service-level workflow need verification. |
| 43 | Communication & Knowledge | Documents | Not verified | File/document functionality alone is not proof of a complete document-management app. |
| 44 | Communication & Knowledge | Knowledge | Not verified | No independently verified knowledge-base lifecycle. |
| 45 | Communication & Knowledge | Contacts | Not verified | Contact records exist in the wider system; standalone Contacts app workflow and acceptance are not established. |
| 46 | Communication & Knowledge | Calendar | Partial evidence | Calendar app, HQ registration, event workflows and tests are merged; live migration/deployment and full integrated acceptance must be separately verified. |
| 47 | Intelligence & System Control | AI Studio | Partial evidence | AI Studio/prototype and provider-integration foundations exist; full production workflow, cost controls and acceptance need verification. |
| 48 | Intelligence & System Control | Reports & Analytics | Partial evidence | HQ has a six-month revenue/request/project/client reporting panel; broader report catalogue, analytics controls and acceptance remain unverified. |
| 49 | Intelligence & System Control | Data Cleaning | Not verified | No independently verified data-cleaning workflow. |
| 50 | Intelligence & System Control | Databases | Not verified | Database administration tools or project access are not proof of a safe, complete HQ database app. |
| 51 | Intelligence & System Control | Organization Settings | Partial evidence | Existing organization/settings functionality exists; full settings ownership and acceptance need verification. |
| 52 | Intelligence & System Control | Studio | Partial evidence | Studio-related code exists; distinguish this from AI Studio and verify its independent scope. |
| 53 | Intelligence & System Control | General Settings | Not verified | No independently verified complete settings workflow. |
| 54 | Governance & HR | Employees & Contracts | Not verified | Approved addition; distinct employee/contract lifecycle not verified. |
| 55 | Governance & HR | Attendance & Shifts | Not verified | Approved addition; distinct attendance and roster lifecycle not verified. |
| 56 | Governance & HR | Learning & Skills | Not verified | Approved addition; learning/competency lifecycle not verified. |
| 57 | Projects & Services | Service Contracts & SLAs | Not verified | Approved addition; contract/renewal/SLA lifecycle not verified. |
| 58 | Sales, Marketing & Web | Email Marketing | Not verified | Approved addition; campaign and delivery workflow not verified. |
| 59 | Sales, Marketing & Web | Social Media | Not verified | Approved addition; distinguish HQ governance from AI Studio publishing; dedicated workflow not verified. |
| 60 | Sales, Marketing & Web | Marketing Automation | Not verified | Approved addition; trigger/journey workflow not verified. |
| 61 | Sales, Marketing & Web | Events | Not verified | Approved addition; registration and attendance workflow not verified. |
| 62 | Sales, Marketing & Web | Surveys & Feedback | Not verified | Approved addition; survey lifecycle and response reporting not verified. |
| 63 | Sales, Marketing & Web | Loyalty & Gift Cards | Not verified | Approved addition; issuance, balance and redemption controls not verified. |
| 64 | Supply Chain & Operations | Product Lifecycle Management (PLM) | Not verified | Approved addition; version/change-control workflow not verified. |
| 65 | Supply Chain & Operations | Repairs & Returns | Not verified | Approved addition; returns authorisation and repair lifecycle not verified. |
| 66 | Supply Chain & Operations | Shipping & Delivery | Not verified | Approved addition; dispatch, tracking and proof-of-delivery workflow not verified. |
| 67 | Finance, Legal & ESG | Budgets & Forecasting | Partial evidence | PR #74 merged; planners and deterministic calculations exist. Revenue, costs, inventory and live source integrations remain gated. |
| 68 | Finance, Legal & ESG | Fixed Assets | Not verified | Approved addition; asset/depreciation lifecycle not verified. |
| 69 | Communication & Knowledge | Email & Inbox | Not verified | Approved addition; mailbox connection and assignment workflow not verified. |
| 70 | Communication & Knowledge | Meetings & Video | Not verified | Approved addition; meeting/video-provider workflow not verified. |
| 71 | Communication & Knowledge | Notifications Center | Not verified | Notifications exist in the platform; a dedicated preferences/delivery/escalation app is not verified. |
| 72 | Intelligence & System Control | Workflow Automation | Not verified | Shared work routing is not equivalent to a configurable workflow-automation app. |
| 73 | Intelligence & System Control | Integration Registry & Oversight | Partial evidence | PR #51 merged: registry, business parts map, Work Router and deployed bridge foundation. Complete health/oversight acceptance remains outstanding. |
| 74 | Intelligence & System Control | Security & Access Control | Partial evidence | Dedicated governance panel and database proposal/tests cover roles, delegated powers, sessions/devices and security overview; proposal remains unapplied and app acceptance is outstanding. |
| 75 | Intelligence & System Control | Audit & Compliance | Partial evidence | Governance panel and database proposal/tests include an append-only security event log and searchable recent security events; proposal remains unapplied and retention/compliance acceptance is outstanding. |
| 76 | Intelligence & System Control | Backup & Recovery | Partial evidence | Daily encrypted backup/restore workflow, comparison scripts and restore runbook exist; successful recent runs, artifact availability and restore acceptance were not verified in this pass. |
| 77 | Intelligence & System Control | System Monitoring | Not verified | No independently verified monitoring/incident workflow. |
| 78 | Intelligence & System Control | Data Import & Export | Not verified | No independently verified controlled import/export workflow. |
| 79 | Governance & HR / Partner Operations | Partners & Franchises | Partial evidence | App 79 registry/work kind/permission are included in merged PR #51; dedicated screen is draft PR #77. Full agreements, commissions, tenant provisioning and franchise subscription management are explicitly out of scope of that screen. |

## Confirmed shared foundations

### Connections / Work Router — merged PR #51

The merged PR record reports:
- App 79 registered, `partners` work kind and `partners.manage` permission.
- App 73 registry, business-part descriptions/maps, routing, Vault-key handling and Work Router queues/assignments/escalation/history.
- `biz-bridge` edge function deployed.
- Tests reported by the PR author: foundation 114/114, bridge 38/38, door 50/50, screens 80/80, menu 40/40, and npm 48/48.
- A live database fingerprint was reported at the time of that PR. This audit does not independently re-run or certify that live state.

This is a strong shared foundation. It does not establish 79 finished applications.

### Recent UI improvements

- PR #79 and PR #80 are merged presentation improvements to Timesheets, Approvals, Helpdesk, Appointments, Time Off and Projects.
- The source-check workflow and Appointments browser-check workflow for PR #80 completed successfully.
- These changes improve existing screens; they do not complete the underlying apps or the full 79-app programme.

### App 67 — Budgets & Forecasting

PR #74 is merged. The current implementation includes owner-entered assumptions, service cost estimates, deterministic product planning and strict PII-free projection validators. The quantity bridge SQL and HQ action descriptor remain drafts and have not been applied. The source audit found no paid customer-order sample, so live revenue, margin and net-profit forecasts must remain disabled until the authoritative source semantics and cost/stock data are established.

## Release and production boundary

This audit did not merge draft PRs, apply database migrations, write production records, change permissions, activate paid services, or deploy applications. The following remain explicitly unproven for the complete 79-app programme:

1. All 79 application workflows working independently.
2. All proposed schemas, RLS policies and RPCs installed and verified where applicable.
3. App-by-app desktop and mobile browser acceptance.
4. End-to-end cross-app flows across the full enterprise.
5. Data isolation between Lytmoz, connected businesses and franchise tenants.
6. Recovery, monitoring, audit and operational readiness.
7. A coordinated production release and post-deployment verification.

## Recommended next audit/build sequence

1. Reconcile the authoritative launcher/app registry and confirm all 79 IDs, names, department ownership and route destinations.
2. For every app, inspect its actual route, UI module, data model, server functions, permissions, tests and browser evidence. Replace provisional statuses only with direct evidence.
3. Close the app-level foundations already in progress (Time Off, Projects, Timesheets, Planning, Appointments, Website Builder and Partners & Franchises) without treating draft PRs as accepted.
4. Build the unverified applications in parallel workstreams while protecting the original 53 identities and the approved 25 additions.
5. Complete cross-app integration and general audit only after the agreed app-build gate, then run the coordinated enterprise release gate.

**Current conclusion:** the programme has meaningful shared infrastructure and a number of partially implemented applications, but the 79-app suite is not yet complete, accepted or released as one enterprise.


## Second-pass evidence inspection (14 December 2026)

This pass inspected the current `main` tree and the named source/test files. It strengthens the evidence notes for the following modules, but does not change any app to “complete” or “accepted”.

| Application | Source evidence now confirmed in repository | What this evidence does **not** establish |
|---|---|---|
| 10 Projects & Tasks | Dedicated `assets/projects-app.js`; SQL proposal; `tests/db/app10_projects_tasks_test.sql`; Playwright UI script and desktop/phone evidence images under `docs/evidence/app10/`. | The browser script uses stubbed data/network; no proof here of current production migration, authenticated live-data QA, or final acceptance. |
| 11 Timesheets | Dedicated `assets/timesheets-app.js`; SQL proposal; `tests/db/app11_timesheets_test.sql`; Playwright UI script and desktop/phone evidence under `docs/evidence/app11/`. | Stubbed UI evidence is not a live timesheet workflow or production migration verification. |
| 12 Planning | Dedicated `assets/planning-app.js`; SQL proposal and Calendar/Planning integration test assets; DB test; Playwright UI script and desktop/phone evidence under `docs/evidence/app12/`. | Calendar integration and stubbed browser evidence do not prove all real-user cross-app paths or production acceptance. |
| 13 Appointments | Dedicated `assets/appointments-app.js`; SQL proposal; DB test; source-contract test; Playwright UI script and desktop/phone evidence under `docs/evidence/app13/`. The source-contract test checks lifecycle RPCs, status values, conflict/leave checks, RLS and access helpers. | These repository tests are not equivalent to authenticated production browser QA; migration/live data status must be verified separately. |
| 14 Field Service | Dedicated `assets/fieldservice-app.js`; SQL proposal; DB test; Playwright UI script and desktop/phone evidence under `docs/evidence/app14/`. | Stubbed browser scenarios do not establish production job execution or live integration acceptance. |
| 15 Helpdesk | Dedicated `assets/helpdesk-app.js`; SQL proposal; DB test; Playwright UI script and desktop/phone evidence under `docs/evidence/app15/`. | The test harness uses stubbed Supabase responses; real ticket persistence, access and end-to-end customer channels still require live verification. |
| 16 To-do | Dedicated `assets/todo-app.js`; SQL proposal; DB test; Playwright UI script and desktop/phone evidence under `docs/evidence/app16/`. | Stubbed UI evidence does not prove live task persistence, notifications or full acceptance. |
| 17 Approvals | Dedicated `assets/approvals-app.js`; DB test; Playwright UI script and desktop/phone evidence under `docs/evidence/app17/`. The DB test includes negative policy cases (staff cannot change routing; invalid thresholds/steps rejected). | Current live policy configuration and complete production approval lifecycle are not established by repository tests alone. |
| 22 Website Builder | Main branch contains `assets/websites-app.js`, SQL proposal and DB test; desktop/phone/public evidence images exist under `docs/evidence/app22/`. Draft PR #78 adds a project-to-builder handoff and clearer website/shop registration boundaries. | PR #78 remains open/draft. Its own description says repository creation/push, Cloudflare Pages project creation/deployment, Supabase provisioning, dual-provider AI orchestration and independent App 23 commerce-source registration are not implemented in that PR. |
| 23 eCommerce | Main branch contains `assets/ecommerce-app.js`, SQL proposals and DB tests. | The App 22 website-verification dependency is explicitly identified as a coupling to remove; independent commerce-source registration, tenant entitlement and live commerce acceptance remain to be proven. |
| 46 Calendar | Dedicated `apps/calendar/calendar-app.js`, migration `supabase/migrations/202612140001_hq_calendar_events.sql`, core/browser/Postgres/migration tests and a dedicated workflow are present. | Repository presence and CI do not by themselves prove the migration is applied to the intended live HQ database or that all roles/businesses passed live acceptance. |
| 67 Budgets & Forecasting | Dedicated budgets UI and projection modules, unit tests, DB/source audit notes, and HQ↔MOZLYT bridge proposal files are present. | The source-data audit previously found missing fields/sample transactions; forecasts remain gated. Bridge proposal files are not proof that the full customer-order bridge is live. |
| 73 Integration Registry & Oversight | Shared integration/connection foundations and Work Router are recorded in merged PR #51; the repository includes the business bridge route. | A shared registry/router is not proof that every planned connector is implemented, healthy, or independently accepted. |
| 79 Partners & Franchises | Draft PR #77 adds an App 79 owner route/panel and staff navigation reusing the shared Work Router. | PR #77 is still open/draft. Its stated scope excludes partner agreements, commission calculation, franchise tenant provisioning and franchise subscription management. |

### Test-evidence interpretation

- The App 10–17 browser scripts explicitly use stubbed data/network responses. Their screenshots and scripts are useful UI/workflow evidence, not authenticated live-system acceptance.
- The corresponding database test files exercise database behavior under simulated authenticated roles in a test transaction. They are stronger than a static mock, but their presence does not prove the tests were run against the current production database.
- The dedicated Appointments source-contract test checks the expected RPC lifecycle and key conflict/access-control contracts. This is source-contract evidence, not a substitute for live end-to-end testing.
- Calendar has a more complete repository-level verification footprint (migration, Postgres, browser and CI workflow) than most other apps; the actual target database and production rollout still need confirmation.
- The latest repository tree contains only one dedicated `apps/` module directory (`apps/calendar/`); most of the other inspected app implementations are currently under `assets/`. This is a structural observation, not a quality verdict.

### PR state correction

- PR #77 (App 79) is open and draft.
- PR #78 (App 22 project-to-builder handoff) is open and draft.
- PR #81 (this evidence register) is open and draft.
- A non-null `merge_commit_sha` field in a GitHub PR payload is not, by itself, proof that a PR is merged; the authoritative `merged` flag and `merged_at` fields remain false/null for these three PRs.

### Immediate audit sequence

1. Finish checking the App 10–17 database tests and browser scripts against their SQL proposals and current shared permissions.
2. Reconcile App 22 and App 79 draft PR heads, checks and review feedback before either is considered for merge.
3. Audit the remaining modules in dependency groups: governance/people; commerce and supply chain; finance; communication; intelligence/system control.
4. For every module, record separately: implementation, database migration state, authorization, automated test result, stubbed browser result, authenticated live browser result, integration result, acceptance and release.


## Launcher/menu audit — direct HQ source finding

The current `admin.html` defines all 79 catalogue entries in a `DEPTS` array. Its adjacent source comment states: **“no screens yet = Planned (owner menu only; staff see only working apps).”** Parsing the 79 entries on the audited `main` commit gives:

- **47 applications have an empty screen-mapping array and are explicitly Planned by the HQ source comment.**
- **32 applications map to one or more existing screen identifiers.** This is evidence of an existing HQ screen being assigned to the app, not proof that the app has its own complete workflow.
- **0 applications are accepted as complete by this menu mapping alone.**

### The 47 explicitly Planned menu entries

Recruitment (05), Appraisals (07), Payroll (08), Fleet Management (09), Employees & Contracts (54), Attendance & Shifts (55), Learning & Skills (56), Service Contracts & SLAs (57), Point of Sale (20), Blog (24), Forum (25), Email Marketing (58), Social Media (59), Marketing Automation (60), Events (61), Surveys & Feedback (62), Loyalty & Gift Cards (63), Partners & Franchises (79), Inventory (26), Manufacturing (27), Shop Floor (28), Purchase (29), Barcode (30), Maintenance (31), Kitchen Display (33), Product Lifecycle (PLM) (64), Repairs & Returns (65), Shipping & Delivery (66), Expenses (36), Sign (37), Equity (38), ESG (39), Fixed Assets (68), WhatsApp (41), Documents (43), Email & Inbox (69), Meetings & Video (70), Notifications Center (71), Data Cleaning (49), Databases (50), Studio (52), Workflow Automation (72), Security & Access Control (74), Audit & Compliance (75), Backup & Recovery (76), System Monitoring (77), and Data Import & Export (78).

### Interpretation of the 32 mapped entries

The mapped entries include genuinely dedicated panels (for example Projects, Timesheets, Planning, Appointments, Field Service, Helpdesk, To-do, Approvals, Calendar, Budgets, eCommerce and Website Builder), but also reuse broader/shared screens. Examples include Board of Directors → `co:board`, CRM → `leads`, Sales → `sl`, Accounting → `billx:bal`/ `billx:adj`, Invoicing → `payments`, Contacts → `members`/ `orgs`, Reports & Analytics → existing dashboard/report panels, and Organization Settings → settings subpanels. Those mappings must not be interpreted as a separate, finished app without checking the mapped screen's own scope and workflow.

**App 79 is especially clear:** the current `main` catalogue still maps it to no screen (therefore Planned); draft PR #77 proposes the first dedicated owner/staff routed-work screen but is not merged. Its draft scope also expressly excludes partner agreements, commissions, franchise tenant provisioning and franchise subscription management.

This menu audit is a separate classification from the earlier “partial evidence / not verified” inventory. It is more direct evidence of which apps HQ itself currently labels Planned, while the app-by-app evidence tables still determine how much real implementation exists behind each mapped screen.


## Third-pass findings: platform launcher, builder/commerce and Calendar (14 December 2026)

### Current launcher wiring

The current `admin.html` references 23 local application JavaScript modules, including shared platform scripts. The dedicated app modules wired directly into the HQ page include Time Off, Projects, Timesheets, Planning, Budgets, Appointments, Calendar, Field Service, Helpdesk, eCommerce, To-do, Approvals and Website Builder, alongside shared owner/governance/connection modules.

The page contains 43 distinct `data-panel` identifiers. This is a useful route/panel inventory, but it must not be counted as 43 complete apps: several panels are navigation destinations, legacy areas, shared owner surfaces or generic functions. The 23 script references also include shared infrastructure rather than 23 independently complete business apps.

### Additional source-level evidence

| Application / foundation | Newly inspected evidence | Remaining verification |
|---|---|---|
| 01 Owner / Founder and governance foundation | `assets/owner.js`, `assets/owner-gov.js` and `assets/owner-ctl.js` contain owner inbox, security/MFA status, monthly report, staff, delegations and succession/recovery workflows using Supabase RPCs and table reads. | Need map each workflow to its deployed SQL function, current RLS/role policies, live owner-only browser verification and recovery/approval acceptance. |
| 22 Website Builder | `assets/websites-app.js` is wired into `admin.html`; `supabase/proposals/app22-website-builder.sql` defines platform creation, questions/specifications/checks/pages/events with RLS; `tests/db/app22_website_builder_test.sql` exercises builder/prototype approval scenarios. Existing desktop/phone/public evidence images are present. | Proposal file is not proof of migration application. PR #78 remains draft; its described project creation/push and Cloudflare/Supabase provisioning work is incomplete. |
| 23 eCommerce | `assets/ecommerce-app.js` is wired into HQ; `supabase/proposals/app23-ecommerce.sql` defines marketplace categories/sources/items and RPCs with RLS; `tests/db/app23_ecommerce_test.sql` exists. | Need verify proposal/migration status, independent commerce-source registration, entitlement/RLS behavior and end-to-end live product/order lifecycle. |
| 46 Calendar | Dedicated module reads/writes `public.hq_calendar_events`; migration `202612140001_hq_calendar_events.sql` creates the table, enables RLS and defines read/insert/update/delete policies. `.github/workflows/calendar-tests.yml` includes a PostgreSQL RLS verification step on PR and push. | Workflow definition is present; its current run result and successful application to the intended production database must be checked independently. |
| Shared HQ platform | `assets/api.js` initializes the Supabase client and shared API; `assets/connected-work.js` calls the `biz-bridge` edge function and shared Work Router RPCs. | Shared client/router infrastructure does not prove each business connector or each consuming app is fully integrated and accepted. |

### Documentation conflict requiring reconciliation

The older `docs/delivery/78-app-delivery-ledger.md` still describes a 78-app scope and an earlier phase gate that says to pause general audit/integration work until the build gate completes. The current approved programme and this register cover 79 apps, including App 79 as a separate application. The older ledger must be explicitly reconciled rather than silently treated as the current source of truth. Its statement that production migrations/data changes are prohibited in that earlier build phase also remains a safety boundary unless the owner separately authorizes a specific production change.

### Evidence classification remains conservative

No status was promoted to “Accepted as complete” in this pass. A source module, SQL proposal, database test, screenshot, route/panel or workflow definition proves that work exists; it does not alone prove the current production database is migrated, all roles are authorized correctly, real data flows through the complete workflow, or the owner has accepted the application.


## Fourth-pass findings: Finance, Legal & ESG (14 December 2026)

This pass inspected the main-branch launcher, finance-related UI/source modules, SQL files, database test assets and the App 67 calculation code. It did not run the SQL tests against a disposable PostgreSQL database or access the production database.

| Application | Newly confirmed repository evidence | Classification and remaining boundary |
|---|---|---|
| 34 Accounting | The HQ contains finance summaries and payment/invoice reads, but this pass found no dedicated Accounting module, general-ledger/journal workflow, chart of accounts, reconciliation or period-close evidence. | **Not verified.** Existing payment and billing features must not be counted as a full accounting system. |
| 35 Invoicing | The HQ source includes invoice listing/balance and adjustment surfaces, with reads from `invoices`, `projects`, `billing_adjustments` and client profiles. The repository has a billing-adjustments SQL note describing discounts, write-offs and refunds, and a separate payment overpayment guard SQL file. | **Partial evidence.** These are billing functions inside the existing HQ/admin surface, not evidence of a separately accepted Invoicing app. The billing-adjustments file is a descriptive SQL note, not a migration body; its comment says it was applied as migration `billing_adjustments` on 12 Nov 2026, but this pass did not independently verify the live migration history. The overpayment guard file explicitly says it is not auto-run and must be reviewed/applied in a controlled environment. |
| 36 Expenses | App 67 accepts manually entered monthly expense assumptions for planning, with labels and source notes. It explicitly says these are not synced accounting figures and that finance is not connected to the workflow. No dedicated expense capture/approval/reimbursement module or expense persistence was found in this pass. | **Not verified.** App 67's local planning inputs are not an Expenses app or an actual-expense ledger. |
| 37 Sign | No dedicated e-signature workflow, signing provider integration, document signature lifecycle or signature evidence was identified in the inspected tree. | **Not verified.** |
| 38 Equity | No dedicated cap-table, share issuance/transfer, shareholder register or equity-event workflow was identified in the inspected tree. | **Not verified.** |
| 39 ESG | No dedicated ESG data capture, metric register, reporting or evidence workflow was identified in the inspected tree. | **Not verified.** |
| 67 Budgets & Forecasting | `assets/budgets-app.js` provides an owner-controlled profit planner, manual expense assumptions, a service cost planner and source/control guidance. `assets/profit-planner.mjs` provides deterministic calculations using integer pesewas; `tests/budgets-app.test.mjs` covers contribution, unit targets, purchase quantities and staffing capacity. The UI explicitly withholds product forecasts until verified costs and source semantics are available. | **Partial evidence.** PR #74 is merged, but the workflow remains assumption-driven; it does not yet provide verified planned-versus-actual finance, cash-flow forecasts or connected revenue/cost feeds. The test file exists; this pass did not rerun it. |
| Payments control foundation (shared, not a separate catalogue app) | `supabase/proposals/payment-separation-of-duties.sql` proposes database-stamped reviewers and prevents staff from confirming/rejecting their own reported payments. `tests/db/payment_separation_test.sql` contains disposable-transaction scenarios for client reporting, staff separation of duties, owner authority and RLS. `tests/ui/payment_sod_ui.py` uses stubbed owner/payment data to check explanatory UI and reviewer labels. | **Foundation evidence only.** The SQL is under proposals, and the test assets do not prove they have been executed successfully or that the proposal is installed in the intended live database. The browser test is explicitly stubbed, not authenticated production QA. |

### Finance launcher and integration boundary

The current HQ page has a Payments navigation surface and a shared staff workspace area labelled “Payments & invoices”, guarded by `finance.view` / `finance.approve` permission checks in the client workflow. It also has an App 67 budget panel wired to `LZBudgets`. The page/module inspection did not identify separate dedicated launcher modules for Apps 34–39. A route, summary card, payment list or shared permission is not a substitute for an app-specific workflow.

### Finance group conclusion

- **Partial evidence:** App 35 Invoicing (billing functions only); App 67 Budgets & Forecasting.
- **Not verified:** Apps 34 Accounting, 36 Expenses, 37 Sign, 38 Equity and 39 ESG.
- **Not established:** successful execution of the payment separation-of-duties database test, current production migration state, live authenticated finance-role QA, or owner acceptance of any finance app.
- **Safety boundary:** no production migration, finance record write, permission change, merge or deployment was performed during this audit pass.


## Fifth-pass findings: Governance & Human Resources (14 December 2026)

This pass inspected the current people/position SQL, Time Off module and proposal, staff invitation Edge Function, recruitment guidance, owner-control source and position-authority test assets. It did not execute SQL against a disposable database or inspect live production migration history.

| Application | Newly confirmed repository evidence | Classification and remaining boundary |
|---|---|---|
| 01 Owner / Founder | `assets/owner.js`, `assets/owner-gov.js` and `assets/owner-ctl.js` contain owner inbox, security/MFA status, reports, staff/delegation/succession controls and continuity workflows using Supabase reads/RPCs. | **Partial evidence.** Strong owner/governance foundation, but the full app acceptance and live role/RLS/recovery verification remain outstanding. |
| 04 Departments & Teams | `supabase/people_centre.sql` and `supabase/positions_milestone1.sql` define staff status, reporting relationships, departments/teams, position catalogue and assignment history, workspace permissions and invitation requests. HQ contains related member/department/position management screens. | **Partial evidence.** This is meaningful shared people/organisation infrastructure; separate complete department/team lifecycle acceptance and verified deployment of the SQL changes remain outstanding. |
| 05 Recruitment | `docs/operations/roles-and-recruitment.md` documents role scorecards and a recruitment process. The people SQL provides invite requests, owner decisions and staff invitation controls; `supabase/functions/staff-join/index.ts` accepts a valid invitation and creates/onboards the staff account. | **Not verified as a Recruitment app.** These assets support recruitment policy and post-selection staff onboarding, but this pass did not find a candidate pipeline with applications, screening, interviews, assessments, offers and candidate disposition. |
| 06 Time Off | `assets/timeoff.js` implements staff requests, balances, cancellation, manager/HR/owner decisions, team visibility and leave-type/calendar management. `supabase/proposals/app06-time-off.sql` defines the leave tables, rules, RLS and audit behaviour. PR #38 is merged (10 Dec 2026); its linked source-check run #48581098982 completed successfully. | **Partial evidence.** The proposal itself says it is not applied anywhere and requires owner approval. The DB regression suite exists as a disposable-copy test but was not executed in this pass; live migration state and authenticated browser acceptance remain unverified. |
| 07 Appraisals | No dedicated appraisal cycle, review form, goals/competencies, manager feedback or appraisal history workflow was identified in the inspected source tree. | **Not verified.** |
| 08 Payroll | No dedicated payroll calculation, payslip, deductions, payroll approval or payroll disbursement workflow was identified in the inspected source tree. Finance/payment controls do not constitute payroll. | **Not verified.** |
| 09 Fleet Management | No dedicated vehicle register, assignment, maintenance, fuel, trip or fleet-cost workflow was identified in the inspected source tree. | **Not verified.** |
| 54 Employees & Contracts | Staff profiles, positions, responsibilities, reporting relationships, invitation and member-history structures exist in the people foundation. This pass did not identify a contract repository, employment terms, contract lifecycle, renewal or signature workflow. | **Not verified as Employees & Contracts.** The employee directory/position foundation is not a complete contract-management app. |
| 55 Attendance & Shifts | No clock-in/out, attendance exception, shift roster or working-hours workflow was identified in the inspected source tree. | **Not verified.** |
| 56 Learning & Skills | No learning catalogue, onboarding course, skills matrix, competency assessment or training-progress workflow was identified in the inspected source tree. | **Not verified.** |

### People and authority controls

The position-authority assets include `tests/position-authority-ui.test.mjs` and `tests/db/position_authority_fix_test.sql`. The SQL suite is explicitly described as a private disposable-copy test with authenticated-role/RLS scenarios. The UI test is source-level inspection of the HQ code. Their presence demonstrates intentional control design; it does not prove that the suite was executed successfully against a disposable database or that the related SQL is currently deployed in production.

### Time Off status correction

The earlier first-pass row described PR #38 as draft/unmerged. That was stale: the current GitHub PR record confirms it was merged on 10 Dec 2026. The linked GitHub Actions run `48581098982` is completed with a successful conclusion. This does not change the app to accepted or released: the App 06 SQL remains explicitly marked as a proposed migration, and production application/live workflow acceptance were not established here.

### Governance & HR group conclusion

- **Partial evidence:** Apps 01 Owner / Founder, 04 Departments & Teams, and 06 Time Off.
- **Not verified:** Apps 05 Recruitment, 07 Appraisals, 08 Payroll, 09 Fleet Management, 54 Employees & Contracts, 55 Attendance & Shifts and 56 Learning & Skills.
- **Important distinction:** employee/position administration, staff invitation and onboarding are foundations; they do not substitute for candidate recruitment, employment contracts, attendance, payroll, appraisals or learning workflows.
- **Safety boundary:** no production migration, staff record write, permission change, merge or deployment was performed during this audit pass.


## Sixth-pass findings: Supply Chain & Operations (14 December 2026)

This pass searched the complete current `main` file tree for inventory, stock, manufacturing, shop-floor, procurement, barcode, maintenance, product-quality, kitchen-display, repair/returns and shipping/delivery implementation assets. It inspected the eCommerce module and proposal, the product implementation backlog, the sales/delivery playbook and the `quality.sql` note. It did not run database tests or inspect production migration history.

| Application | Newly confirmed repository evidence | Classification and remaining boundary |
|---|---|---|
| 23 eCommerce (cross-department dependency) | `assets/ecommerce-app.js` provides marketplace management, listing/source/category/settings/history screens and calls database RPCs plus the `market-sync` Edge Function. `supabase/proposals/app23-ecommerce.sql` defines marketplace categories, sources and items with RLS and RPCs; `tests/db/app23_ecommerce_test.sql` and UI stub assets exist. | **Partial evidence.** The proposal explicitly states that the marketplace displays products/services but does not own stock; inventory remains App 26, orders remain Sales (App 19), and enquiries feed CRM (App 18). The proposal is not proof of production migration, and the full live source-sync/order lifecycle remains unverified. |
| 26 Inventory | No dedicated inventory module, authoritative stock ledger, stock movement/reconciliation implementation or inventory-specific database proposal/test was identified in the current tree search. App 23 explicitly treats stock as belonging to Inventory, but that dependency is not itself an implementation. | **Not verified.** |
| 27 Manufacturing | No production order, bill-of-materials, routing, work-centre or manufacturing execution workflow was identified. | **Not verified.** |
| 28 Shop Floor | No operator terminal, work-order execution, production reporting or shop-floor workflow was identified. | **Not verified.** |
| 29 Purchase | The operating playbook describes procurement/commercial controls at a policy level, but no dedicated supplier, requisition, purchase-order, receipt or vendor-bill workflow was identified. | **Not verified.** |
| 30 Barcode | No barcode label, scanning, device workflow or barcode-linked stock movement implementation was identified. | **Not verified.** |
| 31 Maintenance | No equipment register, preventive maintenance schedule, work order or maintenance history workflow was identified. | **Not verified.** |
| 32 Quality | `supabase/quality.sql` is a short note describing project delivery reviews and client project feedback (quality checks before delivery); it is not a product/manufacturing quality-management application. No product inspection, non-conformance, batch/lot or corrective-action workflow was identified. | **Not verified.** The similarly named delivery-review foundation must not be misclassified as App 32. |
| 33 Kitchen Display | No kitchen order queue, preparation status, station routing or kitchen display workflow was identified. | **Not verified.** |
| 65 Repairs & Returns | No return authorisation, warranty, repair job, inspection/disposition or customer return lifecycle was identified. | **Not verified.** |
| 66 Shipping & Delivery | The sales/delivery playbook describes operational handoff and project completion principles, but no dedicated dispatch, carrier, shipment tracking or proof-of-delivery workflow was identified. | **Not verified.** Field Service (App 14) is not proof of a shipping/delivery application. |

### Supply Chain & Operations group conclusion

- **Partial evidence in this dependency group:** none of Apps 26–33, 65 or 66. App 23 eCommerce has partial evidence but is a separate Sales/Marketing & Web app.
- **Not verified:** Apps 26–33, 65 and 66.
- **Key dependency gap:** App 23's own architecture expects Inventory (26) to own stock and Sales (19) to own orders. Until those owner apps exist and expose trusted interfaces, marketplace listing visibility cannot be treated as inventory accuracy, order fulfilment or end-to-end commerce acceptance.
- **Safety boundary:** no production migration, stock/finance write, permission change, merge or deployment was performed during this audit pass.


## Seventh-pass findings: Communication & Knowledge (14 December 2026)

This pass inspected the current HQ page wiring, Messages module, Helpdesk module, Calendar source/migration/workflow and the Email/Files panels. It did not verify provider credentials, execute tests, apply migrations or perform authenticated live browser QA.

| Application | Newly confirmed repository evidence | Classification and remaining boundary |
|---|---|---|
| 40 Discuss & Channels | `assets/chat.js` implements one-to-one private messaging for HQ, staff and clients, with chat lists, search, unread counts, realtime `chat_messages` updates, reporting/blocking controls and visibility preferences. | **Partial evidence only for messaging.** This is not proof of a full Discuss & Channels app: this pass did not identify group channels, channel membership/roles, moderation, threaded discussions or a distinct channel lifecycle. |
| 41 WhatsApp | No WhatsApp provider connection, message send/receive webhook, template/consent management or delivery-status workflow was identified in the current tree. | **Not verified.** A generic Messages panel is not WhatsApp integration. |
| 42 Live Chat | HQ has a Messages panel that says users can chat live with clients, and `assets/chat.js` supports realtime updates for signed-in client/staff conversations. | **Not verified as a dedicated Live Chat app.** The inspected code is an authenticated one-to-one messaging experience; this pass did not establish an embedded public-site visitor chat widget, visitor identity/consent, routing queue, agent availability or live-chat analytics. |
| 43 Documents | HQ has a “Files from clients” panel listing submitted logos, photos, text and documents, and other apps can attach files. | **Not verified.** File lists/attachments do not establish document versioning, folders, metadata, access lifecycle, review/approval, retention or a dedicated Documents app. |
| 44 Knowledge | No knowledge-base article authoring, taxonomy, publishing, versioning or search workflow was identified. | **Not verified.** |
| 45 Contacts | Client profiles, staff profiles and chat people are used throughout HQ. No dedicated Contacts module or standalone contact lifecycle was identified. | **Not verified.** Shared profile records and lookup lists are not a complete Contacts app. |
| 46 Calendar | Dedicated `apps/calendar/calendar-app.js` supports month/week/agenda views, event creation/edit/delete, work/meeting/personal types, organisation/private visibility and responsive UI. Migration `202612140001_hq_calendar_events.sql` defines an app-owned table and creator/active-staff RLS. `tests/calendar-postgres.integration.sql`, migration tests, browser test and `.github/workflows/calendar-tests.yml` are present; the workflow is configured to run npm tests, PostgreSQL RLS integration and mobile browser acceptance. | **Partial evidence.** The Calendar README explicitly says its migration has not been applied to any database and host integration is a later-stage task. This pass did not find a successful run for the workflow or production migration evidence. |
| 69 Email & Inbox | HQ has an Email panel that lists client email addresses and explains that mail is forwarded to Gmail; it provides an external “Open mailbox” link to Gmail. | **Not verified as Email & Inbox.** This is a directory/hand-off surface, not a connected shared mailbox with synchronized threads, assignment, replies, delivery status and record linking. |
| 70 Meetings & Video | Calendar events can be labelled “meeting” and can store a location/meeting link. No invitation, attendance, meeting notes/decisions, action follow-up or video-provider integration workflow was identified. | **Not verified.** A meeting event type is not a Meetings & Video application. |
| 71 Notifications Center | HQ has notification badges, unread counts and some event-driven UI updates. No dedicated notification inbox, per-channel preferences, delivery attempts/outcomes, retry or escalation management surface was identified. | **Not verified.** Existing badges are shared platform behaviour, not the approved Notifications Center app. |

### Communication & Knowledge group conclusion

- **Partial evidence:** App 40 messaging foundation and App 46 Calendar.
- **Not verified:** Apps 41, 42, 43, 44, 45, 69, 70 and 71.
- **Important distinctions:** signed-in direct messages are not WhatsApp or a public visitor Live Chat; client file uploads are not a document-management system; a Gmail handoff is not an integrated shared inbox; a meeting event type is not a meeting/video workflow; notification badges are not a notification-management centre.
- **Safety boundary:** no production migration, message/file write, permission change, merge or deployment was performed during this audit pass.


## Eighth-pass findings: Intelligence & System Control (14 December 2026)

This pass inspected the current AI Studio, connected-work, governance and backup source files, database proposals/tests, restore runbook and workflow definitions. It did not execute database tests, verify secrets, inspect live database state or confirm backup workflow success.

| Application | Newly confirmed repository evidence | Classification and remaining boundary |
|---|---|---|
| 47 AI Studio | `assets/studio.js` implements an AI Studio for connecting AI/development providers, generating prototypes from client briefs, reviewing/revising/approving builds and handing work to a builder. `supabase/ai_studio.sql` defines provider records, Vault-backed secrets, owner-only connection management and AI build usage records; `supabase/ai_studio_share.sql` adds time-limited client preview/response and deposit-invoice flow. | **Partial evidence.** Source and SQL foundations exist; provider credentials, edge-function operation, cost controls, production schema state and complete authenticated user acceptance were not verified in this pass. |
| 48 Reports & Analytics | Owner dashboard and monthly-report proposal provide selected operational summaries and owner reporting. | **Not verified as a dedicated Reports & Analytics app.** A dashboard or owner report is not proof of the broader report catalogue, metrics definitions, filters, access-scoped analytics and export workflow. |
| 49 Data Cleaning | No data profiling, duplicate detection, correction queue, validation rules or data-cleaning workflow was identified. | **Not verified.** |
| 50 Databases | HQ uses Supabase and exposes some infrastructure/connection information, but no dedicated database administration application with safe project/schema/backup operations was identified. | **Not verified.** Using a database backend is not an HQ Databases app. |
| 51 Organization Settings | `supabase/org_settings.sql` describes organisation-level settings for invitation expiry, leave/task behaviour, staff workspace defaults and welcome text; related settings are exposed through the people/workspace foundation. | **Partial evidence.** The SQL note says it was applied as migration `org_settings` on 12 Nov 2026, but this pass did not independently verify live migration history or a complete organisation-settings app. |
| 52 Studio | The current dedicated `assets/studio.js` identifies itself as **AI Studio** and owns prototype/provider workflows. | **Not verified as a separate Studio app.** Do not double-count AI Studio as both App 47 and App 52 without a distinct approved workflow and route. |
| 53 General Settings | No distinct general-settings app lifecycle or dedicated configuration surface covering the broader HQ application was identified in this pass. | **Not verified.** Organisation-specific settings are only partial evidence for App 51, not proof of App 53. |
| 72 Workflow Automation | Work Router provides queues, assignment, escalation, cover and history for routed work. The inspected source does not establish a general user-configurable trigger/condition/action automation builder, schedules or automation execution history. | **Not verified.** Shared routing is not the full Workflow Automation app. |
| 73 Integration Registry & Oversight | `assets/connected-work.js` explicitly identifies App 73 and provides an owner register for connected businesses plus Work Router views. Merged PR #51 and the connections foundation cover business-part maps, routing, work kinds, permissions and the `biz-bridge` boundary. | **Partial evidence.** Strong registry/router foundation; complete connector health reporting, failure oversight and accepted end-to-end business connector lifecycle remain outstanding. |
| 74 Security & Access Control | `assets/governance.js` explicitly labels itself as Apps 74 and 75 and includes an owner governance panel with security overview, administrator roles, application registry, sessions/devices and security log. `supabase/proposals/governance-engine.sql` defines policy inheritance, delegated administration, multi-level approvals, append-only security events and session/device governance; `tests/db/governance_engine_test.sql` covers these controls on a disposable copy. | **Partial evidence.** The SQL file explicitly says the migration is not applied anywhere. Test-file presence does not establish successful execution or live access-control acceptance. |
| 75 Audit & Compliance | The same governance panel reads recent security events; the proposed engine defines an append-only security event trail with allowed/denied outcomes and actor/target/scope context. | **Partial evidence.** A security log foundation exists, but this pass did not find accepted retention controls, compliance registers, evidence collection, export or audit-case workflows. Proposal remains unapplied. |
| 76 Backup & Recovery | `.github/workflows/database-backup.yml` defines daily encrypted backups for both Lytmoz and MOZLYT databases, restore into a throwaway Supabase instance, schema/row fingerprint comparison and 90-day encrypted artifacts. `scripts/backup/run.sh`, `restore-prep.sql`, comparison/count scripts and `docs/operations/database-restore.md` provide operational steps. | **Partial evidence.** Workflow and runbook exist, but this pass could not verify recent successful runs, secret configuration, retained backup artifacts or a completed owner-approved disaster-recovery exercise. |
| 77 System Monitoring | A keep-alive workflow periodically pings the HQ database. No service-health dashboard, incident lifecycle, alert routing, error/performance telemetry or monitoring application was identified. | **Not verified.** A keep-alive ping is not system monitoring. |
| 78 Data Import & Export | Database dump and backup scripts exist for disaster recovery. No business-user import/export workflow with mapping, validation, preview, access controls and row-level error reporting was identified. | **Not verified.** Infrastructure backups are not a general data portability app. |

### Intelligence & System Control group conclusion

- **Partial evidence:** Apps 47 AI Studio, 51 Organization Settings, 73 Integration Registry & Oversight, 74 Security & Access Control, 75 Audit & Compliance and 76 Backup & Recovery.
- **Not verified:** Apps 48 Reports & Analytics, 49 Data Cleaning, 50 Databases, 52 Studio as a separate app, 53 General Settings, 72 Workflow Automation, 77 System Monitoring and 78 Data Import & Export.
- **Important distinctions:** the governance engine proposal is not deployed; the keep-alive ping is not monitoring; backup/export infrastructure is not a user-facing data portability app; and App 47 AI Studio cannot be counted twice as App 52 Studio.
- **Safety boundary:** no production migration, secret change, database write, permission change, merge or deployment was performed during this audit pass.


## Ninth-pass findings: Sales, Marketing & Web (14 December 2026)

This pass inspected the HQ page's lead, subscription, payment, reporting and site panels; the Website Builder module and proposal; the eCommerce module/proposals; the connected-work router; and the current App 22/App 79 draft PRs. It did not run the database suites, verify production schema state or perform authenticated live browser acceptance.

| Application | Newly confirmed repository evidence | Classification and remaining boundary |
|---|---|---|
| 18 CRM — Customer Relationship Management | HQ has consultation-request intake and client/project records, and the sales/delivery playbook describes a desired lead pipeline. The connected-work foundation routes customer conversations and orders to their owning apps. | **Not verified as a CRM app.** This pass did not identify a dedicated prospect/lead pipeline with qualification, owner/next-action controls, stage history, duplicate handling and conversion into approved proposals/clients. |
| 19 Sales | The merged Connections/Work Router foundation maps customer orders to App 19. `assets/connected-work.js` provides routed work queues, assignment, escalation and history across connected businesses. | **Partial evidence.** This is an operational order queue/routing foundation, not a complete sales pipeline, quotation/offer approval, order-to-cash or revenue lifecycle. |
| 20 Point of Sale (POS) | No till, cashier session, cart/checkout, receipt, cash drawer, shift close or POS-specific stock/payment reconciliation workflow was identified. | **Not verified.** |
| 21 Subscriptions | HQ has a Subscriptions panel with client/project, plan name, amount, currency, billing interval and next-renewal fields; it lists subscriptions and allows active/paused/cancelled status updates through the `subscriptions` table. | **Partial evidence.** The inspected workflow is a subscription register; it does not establish automated recurring invoice generation, payment retries, proration, customer self-service, cancellation/refund lifecycle or accepted end-to-end billing. |
| 22 Website Builder | `assets/websites-app.js` provides create/connect flows, structured questions/specifications, AI prototype handoff, checks, client approval, publish status and existing-site ownership verification/connection. `supabase/proposals/app22-website-builder.sql` defines the platform engine, history and access controls; DB/UI test assets exist. PR #78 remains open and draft, adding a project-to-builder handoff. | **Partial evidence.** The SQL proposal says it is tested only on a disposable private copy; its production application is unverified. PR #78 is not merged. Repository creation/push and Cloudflare/Supabase provisioning described as future work are not established by this PR. |
| 23 eCommerce | Dedicated marketplace module and SQL proposals support marketplace creation, listing/source/category management, sync history and public listing/enquiry flows; DB/UI test assets exist. | **Partial evidence.** It depends on separate Inventory (26), Sales (19) and CRM (18) owner workflows. Production schema, live source sync and complete order/fulfilment acceptance remain unverified. |
| 24 Blog | No dedicated HQ blog editor, post lifecycle, authoring/review/publishing schedule or blog analytics workflow was identified. Website Builder can connect to existing websites but does not establish blog management. | **Not verified.** |
| 25 Forum | No forum categories, topics, membership/moderation, replies or community workflow was identified. | **Not verified.** |
| 58 Email Marketing | The HQ Email panel hands the user to Gmail and lists client email addresses; no consent-aware campaign/list/template/send/delivery-report workflow was identified. | **Not verified.** |
| 59 Social Media | AI Studio/other publishing concepts are described in the wider programme, but this pass did not find an HQ social-account governance app with connected accounts, publishing calendar, approvals and performance reporting. | **Not verified.** Keep this distinct from any specialist Studio publishing workflow. |
| 60 Marketing Automation | No trigger-based customer journey, segmentation, automation builder, execution log or campaign workflow was identified. | **Not verified.** |
| 61 Events | Calendar supports organisation events and meeting-type events, but no public event page, registration, ticketing/attendance or follow-up workflow was identified. | **Not verified.** |
| 62 Surveys & Feedback | The `quality.sql` note describes a client project rating/comment after delivery, but no survey builder, distribution, structured response collection or survey reporting workflow was identified. | **Not verified.** Project feedback is not a full Surveys & Feedback app. |
| 63 Loyalty & Gift Cards | No points ledger, reward rules, coupon/gift-card issuance, stored balance or redemption controls were identified. | **Not verified.** |
| 79 Partners & Franchises | PR #77 remains open and draft. It proposes an owner/staff routed-work screen reusing Work Router for partner queues, assignment, notes, escalation and history. | **Partial evidence.** The proposed screen is not merged and does not include partner agreements, commissions, franchise tenant provisioning or franchise subscription management. |

### Sales, Marketing & Web group conclusion

- **Partial evidence:** Apps 19 Sales, 21 Subscriptions, 22 Website Builder and 23 eCommerce. App 79 is a separate partial-evidence addition outside this department in the approved catalogue.
- **Not verified:** Apps 18 CRM, 20 POS, 24 Blog, 25 Forum, 58 Email Marketing, 59 Social Media, 60 Marketing Automation, 61 Events, 62 Surveys & Feedback and 63 Loyalty & Gift Cards.
- **Important distinctions:** consultation intake is not CRM; routed orders are not the full Sales lifecycle; a subscription register is not recurring billing; connecting a website is not blog management; and a project rating is not a survey system.
- **Draft PRs:** PR #78 (App 22) and PR #77 (App 79) are still open and draft; neither is merged or released.
- **Safety boundary:** no production migration, commercial record write, permission change, merge or deployment was performed during this audit pass.


## App 18 implementation update (14 December 2026)

App 18 CRM has moved from unverified to partial evidence because a first implementation is now proposed in [PR #82](https://github.com/mozlyt/Lytmoz-/pull/82). The PR adds a CRM browser module mounted in the HQ Leads workspace, nine playbook stages, follow-up/assignment/qualification fields, activity history, RLS-protected detail tables and permission-checked RPCs, plus source-contract and disposable-database regression tests. PR #82 remains open and draft. The SQL remains a proposal; the database regression suite has not been executed, and no production migration, authenticated live acceptance or owner acceptance has been recorded. The deterministic browser checks use stubbed data and do not represent live production QA. The consolidated evidence tally is now 30 partial / 49 not verified / 0 accepted as complete.
