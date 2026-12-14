# Lytmoz HQ — 79-Application Evidence Register

**Audit baseline:** `main` at `b86469e2d8a7d9bcb2408127f60253a623cf4c0d` (14 Dec 2026).  
**Scope:** 53 original applications + 25 approved additions + App 79 Partners & Franchises.  
**Purpose:** Reconcile the approved catalogue with source evidence without treating menu entries, specifications, shared infrastructure, or draft PRs as completed applications.

## Executive finding

The repository and prior approved programme establish a 79-application target, but do not establish 79 completed applications. The older delivery ledger covers only 78 entries and was last updated 10 Dec 2026. App 79 was added separately and must be appended as its own application rather than silently folded into the 78.

This register is a **first-pass source inventory**, not final acceptance. “Partial evidence” means identifiable application-specific code, a proposal, a workflow, or a foundation exists; it does not mean the app is production-ready. “Not verified” means this pass did not establish sufficient app-specific workflow and persistence evidence; it is not proof that no related code exists.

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
| 06 | Governance & HR | Time Off | Partial evidence | UI, proposal SQL and tests exist; PR #38 is draft/unmerged; DB regression and acceptance remain outstanding. |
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
| 18 | Sales, Marketing & Web | CRM — Customer Relationship Management | Not verified | Shared work and contact functions are not sufficient proof of a complete CRM lifecycle. |
| 19 | Sales, Marketing & Web | Sales | Partial evidence | Shared Connected Work/Sales surface and routed order work exist; full sales pipeline, quotations and commercial lifecycle need verification. |
| 20 | Sales, Marketing & Web | Point of Sale (POS) | Not verified | No independently verified POS workflow. |
| 21 | Sales, Marketing & Web | Subscriptions | Not verified | Franchise subscription/revenue routing is described, but a dedicated subscription-management app is not verified. |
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
| 48 | Intelligence & System Control | Reports & Analytics | Not verified | Owner reports and operational summaries do not prove the complete Reports & Analytics app. |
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
| 74 | Intelligence & System Control | Security & Access Control | Not verified | Security controls exist in the platform; a complete dedicated access-review/device/session app is not verified. |
| 75 | Intelligence & System Control | Audit & Compliance | Not verified | Audit logging foundations exist; dedicated searchable audit/retention/compliance workflows are not verified. |
| 76 | Intelligence & System Control | Backup & Recovery | Not verified | No independently verified backup/restore and recovery-test workflow. |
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
