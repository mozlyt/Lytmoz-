# Lytmoz HQ — 78-Application Delivery Ledger

**Owner-approved scope:** 78 catalogue entries (53 original applications + 25 additions).  
**Delivery order:** Build → outstanding repairs → integration → general audit and corrections.  
**Last updated:** 14 December 2026 (repository status reconciliation).  
**Source of truth:** [Master Delivery Programme, Issue #37](https://github.com/mozlyt/Lytmoz-/issues/37) and [approved catalogue/gap analysis](../enterprise-app-catalog-gap-analysis.md).

## Catalogue reconciliation exception — App 79

The approved catalogue/gap analysis defines 78 applications (53 original + 25 additions). However, the current `main` branch's HQ launcher contains an additional entry:

- **App 79 — Partners & Franchises**, in Sales, Marketing & Web, with the description “Franchises, marketers & distributors”.
- Evidence: `admin.html` in the current `main` branch contains `[79, 'Partners & Franchises', 'biz', [], ...]`; the surrounding source comment says this entry was added on 11 December 2026.
- Its route list is empty, so the launcher marks it as planned; this is not evidence of an implemented workflow.
- The approved 78-app catalogue does not include App 79.

**Decision required:** preserve the approved 78-app scope unless the owner explicitly confirms App 79 as an approved 79th application. Do not silently renumber, delete, merge or count it as one of the 25 additions. If approved, update the catalogue, department count, delivery ledger, dependencies and programme title together. This explains the apparent 79-app count without assuming an 80th application.

## Counting rules

- A launcher tile, menu entry, static screen, mock-data view, specification or successful compile does **not** count as a built application.
- Mark an app **Implemented** only when its real workflows and persistence exist in a reviewable branch/PR.
- Mark it **Tested** only with named automated tests and recorded results; browser QA must be reported separately.
- Mark it **Accepted** only after evidence review and explicit acceptance. A draft PR is not accepted or released.
- The estimate that about nine apps were previously built is unverified; this ledger deliberately does not assume it.
- The 25 additions are included in the owner's 78-app delivery scope. Their distinct launcher/workflow boundaries must still be checked against the original 53 before implementation is accepted.

## Status summary

| Status | Count at ledger creation |
|---|---:|
| Merged implementation with verification still outstanding | 1 (App 06) |
| Individually audited / evidenced across all other apps | Not yet established |
| Accepted | 0 |
| Released from this ledger | 0 |

The original counts above were the ledger-creation snapshot, not a current completion count. App 06 PR #38 is now merged; its database regression suite remains outstanding, so it is not counted as fully tested, accepted or released. The remaining 77 entries have not yet been individually reconciled against all current branches, PRs, source files and live behaviour.

These are evidence statuses, not a claim that all other apps are absent. They have not yet been individually audited against the full source and live system.

## Catalogue ledger

| ID | Department | Application | Current evidence status |
|---:|---|---|---|
| 01 | Governance & Human Resources | Owner / Founder | Not yet verified |
| 02 | Governance & Human Resources | Board of Directors | Not yet verified |
| 03 | Governance & Human Resources | CEO & Executive Management | Not yet verified |
| 04 | Governance & Human Resources | Departments & Teams | Not yet verified |
| 05 | Governance & Human Resources | Recruitment | Not yet verified |
| 06 | Governance & Human Resources | Time Off | Merged via PR #38; source tests 39/39 reported; disposable-DB regression and browser QA outstanding; not accepted/released |
| 07 | Governance & Human Resources | Appraisals | Not yet verified |
| 08 | Governance & Human Resources | Payroll | Not yet verified |
| 09 | Governance & Human Resources | Fleet Management | Not yet verified |
| 10 | Projects & Services | Projects & Tasks | Not yet verified |
| 11 | Projects & Services | Timesheets | Not yet verified |
| 12 | Projects & Services | Planning | Not yet verified |
| 13 | Projects & Services | Appointments | Not yet verified |
| 14 | Projects & Services | Field Service | Not yet verified |
| 15 | Projects & Services | Helpdesk | Not yet verified |
| 16 | Projects & Services | To-do | Not yet verified |
| 17 | Projects & Services | Approvals | Not yet verified |
| 18 | Sales, Marketing & Web | CRM — Customer Relationship Management | Not yet verified |
| 19 | Sales, Marketing & Web | Sales | Not yet verified |
| 20 | Sales, Marketing & Web | Point of Sale (POS) | Not yet verified |
| 21 | Sales, Marketing & Web | Subscriptions | Not yet verified |
| 22 | Sales, Marketing & Web | Website Builder | Not yet verified |
| 23 | Sales, Marketing & Web | eCommerce | Not yet verified |
| 24 | Sales, Marketing & Web | Blog | Not yet verified |
| 25 | Sales, Marketing & Web | Forum | Not yet verified |
| 26 | Supply Chain & Operations | Inventory | Not yet verified |
| 27 | Supply Chain & Operations | Manufacturing | Not yet verified |
| 28 | Supply Chain & Operations | Shop Floor | Not yet verified |
| 29 | Supply Chain & Operations | Purchase | Not yet verified |
| 30 | Supply Chain & Operations | Barcode | Not yet verified |
| 31 | Supply Chain & Operations | Maintenance | Not yet verified |
| 32 | Supply Chain & Operations | Quality | Not yet verified |
| 33 | Supply Chain & Operations | Kitchen Display | Not yet verified |
| 34 | Finance, Legal & ESG | Accounting | Not yet verified |
| 35 | Finance, Legal & ESG | Invoicing | Not yet verified |
| 36 | Finance, Legal & ESG | Expenses | Not yet verified |
| 37 | Finance, Legal & ESG | Sign | Not yet verified |
| 38 | Finance, Legal & ESG | Equity | Not yet verified |
| 39 | Finance, Legal & ESG | ESG — Environmental, Social & Governance | Not yet verified |
| 40 | Communication & Knowledge | Discuss & Channels | Not yet verified |
| 41 | Communication & Knowledge | WhatsApp | Not yet verified |
| 42 | Communication & Knowledge | Live Chat | Not yet verified |
| 43 | Communication & Knowledge | Documents | Not yet verified |
| 44 | Communication & Knowledge | Knowledge | Not yet verified |
| 45 | Communication & Knowledge | Contacts | Not yet verified |
| 46 | Communication & Knowledge | Calendar | Not yet verified |
| 47 | Intelligence & System Control | AI Studio | Not yet verified |
| 48 | Intelligence & System Control | Reports & Analytics | Not yet verified |
| 49 | Intelligence & System Control | Data Cleaning | Not yet verified |
| 50 | Intelligence & System Control | Databases | Not yet verified |
| 51 | Intelligence & System Control | Organization Settings | Not yet verified |
| 52 | Intelligence & System Control | Studio | Not yet verified |
| 53 | Intelligence & System Control | General Settings | Not yet verified |
| 54 | Governance & Human Resources | Employees & Contracts | Scope approved; implementation not yet verified |
| 55 | Governance & Human Resources | Attendance & Shifts | Scope approved; implementation not yet verified |
| 56 | Governance & Human Resources | Learning & Skills | Scope approved; implementation not yet verified |
| 57 | Projects & Services | Service Contracts & SLAs | Scope approved; implementation not yet verified |
| 58 | Sales, Marketing & Web | Email Marketing | Scope approved; implementation not yet verified |
| 59 | Sales, Marketing & Web | Social Media | Scope approved; implementation not yet verified |
| 60 | Sales, Marketing & Web | Marketing Automation | Scope approved; implementation not yet verified |
| 61 | Sales, Marketing & Web | Events | Scope approved; implementation not yet verified |
| 62 | Sales, Marketing & Web | Surveys & Feedback | Scope approved; implementation not yet verified |
| 63 | Sales, Marketing & Web | Loyalty & Gift Cards | Scope approved; implementation not yet verified |
| 64 | Supply Chain & Operations | Product Lifecycle Management (PLM) | Scope approved; implementation not yet verified |
| 65 | Supply Chain & Operations | Repairs & Returns | Scope approved; implementation not yet verified |
| 66 | Supply Chain & Operations | Shipping & Delivery | Scope approved; implementation not yet verified |
| 67 | Finance, Legal & ESG | Budgets & Forecasting | Scope approved; implementation not yet verified |
| 68 | Finance, Legal & ESG | Fixed Assets | Scope approved; implementation not yet verified |
| 69 | Communication & Knowledge | Email & Inbox | Scope approved; implementation not yet verified |
| 70 | Communication & Knowledge | Meetings & Video | Scope approved; implementation not yet verified |
| 71 | Communication & Knowledge | Notifications Center | Scope approved; implementation not yet verified |
| 72 | Intelligence & System Control | Workflow Automation | Scope approved; implementation not yet verified |
| 73 | Intelligence & System Control | Integration Registry & Oversight | Scope approved; implementation not yet verified |
| 74 | Intelligence & System Control | Security & Access Control | Scope approved; implementation not yet verified |
| 75 | Intelligence & System Control | Audit & Compliance | Scope approved; implementation not yet verified |
| 76 | Intelligence & System Control | Backup & Recovery | Scope approved; implementation not yet verified |
| 77 | Intelligence & System Control | System Monitoring | Scope approved; implementation not yet verified |
| 78 | Intelligence & System Control | Data Import & Export | Scope approved; implementation not yet verified |

## Verified repository status at 14 December 2026

- **App 06 — Time Off:** PR #38 is **merged** to main (merge commit `87264c37ee931013785ce6bf490086db65d85df0`). The PR reports GitHub Actions run `48581098982` with `npm test`: **39 passed, 0 failed**. The database regression suite (`tests/db/time_off_test.sql`) was explicitly not run against a disposable database. Desktop/mobile browser QA is not evidenced here. Therefore App 06 has merged implementation and source-test evidence, but SQL/RLS/trigger behaviour remains unverified; it is not accepted or released.
- **App 11 — Timesheets:** open draft PR #68, branch `app11/timesheets-release-package`; adds a proposed migration and source-contract tests. The PR states that the disposable PostgreSQL suite and browser suite have not been run. Do not count as tested/accepted.
- **App 12 — Planning:** open draft PR #71, branch `app12/planning-verification`; adds source-contract tests and ledger evidence. The PR states disposable PostgreSQL and Playwright suites have not been run; authenticated production UI has not been visually inspected.
- **App 13 — Appointments:** open draft PR #72, branch `app13/appointments-verification-and-integrations`; adds source-contract and desktop/mobile Playwright checks. Calendar/Planning synchronisation remains explicitly unimplemented; verify actual workflow and CI before status promotion.
- **App 67 — Budgets & Forecasting:** open draft PR #74, branch `app67/budgets-forecasting-workflow`; implementation and migration proposals require review. No successful CI run is claimed in its PR description.
- **App 10 — Projects & Tasks:** open draft PR #75, branch `project-workflow/end-to-end-foundation`; architecture/workflow proposal is present, but the PR description says it is documentation only and no app code/schema/policies were changed.
- **App 22 — Website Builder:** branch `app22/website-builder` exists; no implementation status is inferred from branch existence alone.
- **App 23 — eCommerce:** branches `app23/ecommerce` and `app23/more` exist; no implementation status is inferred from branch existence alone.
- **App 01 — Owner / Founder:** branches `app01-owner-phase1`, `app01-phase2-report-screen`, and `app01-phase2-screens` exist. PR #30 documents a functional baseline and known gaps, but no app implementation status is promoted from documentation alone.
- **App 03 — CEO & Executive Management:** PR #30 says existing executive screens are shared organisation-structure features and do not yet prove a complete standalone app.

Branch presence, PR existence, and PR narrative are discovery evidence only. Each candidate must be inspected at file, test and workflow level before being counted as implemented or tested.

## Current phase control

Continue Phase A in catalogue order, while preparing independent non-conflicting workstreams in parallel. Phase B repairs, cross-app integration and the general audit remain paused until the build gate is complete. Existing repair PR #35 is not an active Phase A app build.

## Required evidence per application

For each app, append or link:
1. Exact approved name, ID and department.
2. Feature branch and draft PR.
3. Workflows implemented and source files changed.
4. Tables, migrations, RLS policies and RPCs proposed (never production-applied in this build phase).
5. Automated test commands and exact pass/fail counts.
6. Desktop and mobile browser evidence, or explicit statement that it was not run.
7. Permissions, empty/loading/error states and audit/history behaviour.
8. Open decisions, dependencies, overlap risks and blockers.
9. Independent review outcome and owner acceptance.

## Operating boundaries

- Keep each app build isolated from the queued Position & Authority repair branch (Issue #34).
- Do not merge, deploy, release, run production migrations, write production records, activate paid services or expose secrets.
- Do not begin cross-app integration or the general correction pass during Phase A.
- Continue building non-conflicting apps when another app has an unresolved issue.
- If exact app ownership or overlap is unclear, record the conflict and continue with non-conflicting work; do not rename, drop or silently combine apps.

## Next actions

1. Complete independent review of PR #38 (Time Off), including migration, RLS, test coverage and user-visible workflow; run the DB suite only on a disposable database.
2. Audit the authoritative HQ launcher/registry against all 53 original entries and verify the seven-department order.
3. Build a source-backed inventory of existing functionality; replace provisional statuses only when evidence supports it.
4. Continue Phase A in approved catalogue order, opening an isolated feature branch/PR for each app and recording test/browser evidence.
5. Keep the Position & Authority repair (PR #35 / Issue #34), other repairs, integrations and general audit queued for their later phases.
