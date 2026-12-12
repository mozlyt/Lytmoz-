# Launch Package — Cost Evidence and Systems Audit

**Audit date:** 12 December 2026
**Scope:** Read-only review of the Lytmoz repository and connected Lytmoz Supabase project.
**Status:** Evidence audit; no pricing, production data or public website changes made.
**Related standard:** `docs/commercial/service-pricing-standard.md`

## 1. Executive conclusion

The Launch package cannot yet be cost-validated from the current connected records.

The system has project delivery records and a timesheet workflow, but it does not currently provide the complete evidence needed to calculate a reliable labour cost per role or a defensible project overhead rate. The inspected schema does not expose a payroll / compensation basis or an expense ledger that can supply the required values.

Therefore:
- Do not certify the current public setup price as profitable.
- Do not replace it with a guessed new price.
- Do not assume staff titles imply skill rates or salary amounts.
- Do not treat logged time as a cost until an approved compensation basis is linked.
- Do not treat a project monthly-care field as evidence of recurring care cost.

## 2. Public offer claims found in the repository

The current website source contains these customer-facing claims for website design:
- Launch: up to five pages.
- Setup price: from USD 600.
- Monthly care: USD 30.
- A 50% deposit starts work.
- Typical Launch delivery: two to three weeks once content is agreed.
- Website features described include mobile-first design, enquiry / booking / WhatsApp or email contact, pages for services/products/prices, search-ready setup, hosting, SSL and domain connection.
- Monthly care on the website-design page is described as updates, fixes and small changes.

The homepage FAQ describes monthly care more broadly as covering updates, fixes, new features and reports, and says the client is not left alone with the system. This is broader than the website-design page's "small changes" description. The public promise must be made consistent before the care price is approved.

These are repository-source claims. The public site could not be independently opened through the web reader during this audit, so live deployment parity is not certified here.

## 3. Connected system findings

### 3.1 People and compensation
The inspected `staff` records contain identity references, title, status, reporting and responsibility information. The `profiles` records contain account/contact information. The inspected schema does not contain an approved pay basis, salary amount, daily rate, hourly rate, employer cost, contractor fee schedule or owner economic labour rate.

**Result:** role cost cannot be derived from the current people schema.

### 3.2 Timesheets
The connected database contains `timesheets` and `time_entries`. Time entries can record minutes, date, task/project reference and billable status. The model records time and approval state, not the monetary cost of that time.

The current audited data snapshot contains no timesheet entries, so there is no historical time evidence available for estimating Launch delivery effort from this source.

**Result:** timesheets are a suitable future source of approved project hours, but not yet a cost source. They also do not currently provide historical effort for this pilot.

### 3.3 Projects and delivery
The database contains project records and work-item records. Project data supports delivery ownership, status and scheduling. A `monthly_care_cents` field exists on projects, but it records a client-facing monthly care amount, not the cost of providing care.

The current audited data snapshot does not show a website-builder platform linked to a project. The repository contains a website-builder workflow proposal and code, but that is not evidence of completed Launch project actuals.

**Result:** delivery tracking exists, but project costing and recurring service-cost evidence are not established.

### 3.4 Expenses and overhead
The inspected public-schema table/column inventory did not identify an expense ledger, payroll ledger, or service cost register that can provide project-specific direct expenses and the monthly overhead pool required by the approved pricing model.

**Result:** direct expenses and overhead must be sourced from the authoritative accounting / bank / supplier records or introduced through a controlled owner-approved evidence schedule. Do not infer them from unrelated billing fields.

### 3.5 Website builder and public catalogue
The website-builder model captures website requirements such as pages, features, style, content readiness, contact details and domain. It can associate a generated or connected platform with a client project. It is not itself a commercial service catalogue or cost calculator.

The marketplace item model is designed around listing information and public prices; it is not the source of service-project cost.

**Result:** do not force website-builder answers or marketplace listing fields to become financial cost records.

## 4. Data snapshot observed during the read-only audit

The connected Lytmoz project had:
- active schema objects for staff, projects, work items, timesheets and time entries;
- no recorded timesheet entries in the inspected snapshot;
- no detected payroll / compensation or expense-ledger fields in the inspected public schema;
- no detected website-builder platform linked to a project in the inspected snapshot.

Exact internal record counts and employee/client identifiers are deliberately omitted from this repository document. They are not needed for implementation and should not be published in a public code repository.

## 5. Launch cost evidence register

| Evidence required | Current finding | Required next action |
|---|---|---|
| Approved Launch scope and acceptance criteria | Partial public description only | Approve a versioned package scope |
| Delivery work breakdown | No measured Launch baseline found | Define tasks and roles with delivery lead |
| Actual role compensation basis | Not exposed in inspected schema | Obtain approved payroll / contractor / owner rates from authorised records |
| Historical effort by role | No time entries in audited snapshot | Start approved timesheet capture; estimate provisionally with explicit confidence |
| Domain / hosting / SSL / licence costs | Not evidenced in project cost records | Collect current invoices and identify included vs client-paid costs |
| Direct project expenses | No expense ledger identified in inspected schema | Use authoritative accounting / supplier evidence |
| Monthly overhead pool | No authoritative overhead source identified in inspected schema | Assemble approved recurring overhead schedule |
| Practical productive hours | Not established by a capacity source | Derive from work calendar and paid availability, accounting for non-project time |
| Monthly care workload and cost | Public scope inconsistent; cost evidence absent | Define care service levels and cost recurring tasks separately |
| Profit / margin policy | Not approved in available evidence | Management to select a clear target contribution or margin policy |
| FX policy | Website says local-currency equivalent, no locked quote-rate process evidenced | Approve source, timestamp and quote validity rule |
| Tax and payment terms | Public 50% deposit claim; tax treatment not established | Confirm invoice / tax and payment policies |

## 6. Recommended immediate operating procedure

Until App 67 service-pricing functionality is implemented, use a controlled, owner-approved costing worksheet for each Launch quote. It must have:
1. A versioned scope and page list.
2. Task-by-task effort estimate by role.
3. A source reference for every labour rate and direct expense.
4. An explicit overhead allocation basis.
5. A separate recurring-care workload and cost schedule.
6. A price floor, recommended price and approval record.
7. A quote currency, exchange-rate source and validity date.
8. An explicit list of assumptions and unresolved inputs.

A provisional estimate may be used to plan a first pilot, but it must be labelled provisional and cannot be represented as actual historical cost. If the cost floor cannot be substantiated, the quote remains in draft pending evidence.

## 7. Data and privacy boundary

The GitHub repository is public. Do not commit:
- staff pay, salary or contractor rates;
- staff timesheets or named work histories;
- client names, project details or commercial agreements;
- supplier invoices, bank records or overhead amounts;
- internal price floors, margins, discount exceptions or financial forecasts.

Those belong in permission-scoped private HQ records. Public repository documents may contain schemas, policies and implementation specifications, but not the underlying confidential values.

## 8. Next implementation gates

1. **Evidence capture:** agree the authorised source for compensation, expenses and overhead.
2. **Launch work breakdown:** define actual tasks and role estimates; begin timesheet capture for pilot work.
3. **Care definition:** resolve the public care-scope inconsistency and identify the actual monthly operational tasks.
4. **Cost calculation:** calculate a provisional floor only when all material inputs have sources.
5. **App 67 integration:** design service-cost records to reference existing People, Timesheets, Finance, Projects and Procurement records without duplicating their ownership.
6. **Approval:** keep all public price changes blocked until scope, cost, capacity and commercial approvals pass.

## 9. Audit limitations

This was a read-only review of the connected Lytmoz public schema and repository source. It did not inspect bank accounts, payroll documents, private contractor agreements, invoices stored outside the database, or other external accounting systems. Absence from the inspected schema does not prove those records do not exist elsewhere in the business.
