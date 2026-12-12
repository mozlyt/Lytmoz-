# App 67 — Service Cost Planner

**Placement:** App 67 — Budgets & Forecasting. This is a second workflow within the existing app, alongside the product Profit Planner. It is not a new app.
**Status:** Proposed first-release specification. No production UI, database migration, public price change or deployment is included in this PR.
**Purpose:** Establish Lytmoz's own repeatable service costing and pricing process before it has completed client projects or hired staff.

## 1. Operating decision

Lytmoz is starting without an employee payroll history, contractor history or completed client-project timesheets. The planner must therefore work in two modes:

- **Baseline planning:** use editable, explicitly provisional role-cost assumptions and estimated task effort.
- **Actual costing:** replace estimates with approved compensation, contractor invoices, time entries and direct expenses as evidence accumulates.

The system must never label a planning assumption as an actual payment or historical cost. Missing values are not zero.

The planner belongs inside App 67. It must reuse existing project, staff, timesheet, finance and service catalogue records where their contracts are suitable. It must not create duplicate people, project, expense or invoicing systems.

## 2. First-release workflow

1. Select a service package or create a custom service estimate.
2. Confirm scope, deliverables, acceptance criteria, exclusions and revision limits.
3. Break delivery into tasks and assign a role to each task.
4. Estimate effort for each task; mark each estimate as provisional until actual time exists.
5. Apply the selected role's effective labour-cost rate.
6. Add project-specific direct expenses and identify their currency and evidence.
7. Allocate shared overhead using the approved allocation method.
8. Calculate the cost floor and apply the owner-approved contribution or margin policy.
9. Cost recurring care separately, including its included work, usage limits and exclusions.
10. Compare the calculated floor with the current public reference price.
11. Save as Draft, submit for commercial review, approve, then issue a versioned quote.
12. After delivery, compare estimated hours and expenses with actuals and use the variance to improve future estimates.

## 3. Initial role-cost baseline

The first rate card is a **planning baseline**, not a hiring promise, payroll commitment or claim about current Lytmoz expenditure.

Use Ghana advertised-salary evidence as an initial proxy. JobHub Ghana's current salary guide reports:
- ICT & Software median: GH₵9,750/month, based on 27 salary-listed adverts.
- Technology & Digital median: GH₵10,500/month, based on 44 salary-listed adverts.
- Product, Project & Programme Management median: GH₵9,000/month, based on 8 salary-listed adverts.
- Creative & Design median: GH₵4,500/month, based on 11 salary-listed adverts.
- Sales, Marketing & Customer Experience median: GH₵4,500/month, based on 49 salary-listed adverts.
- Business, Finance & Administration median: GH₵4,000/month, based on 28 salary-listed adverts.

These are advertised salary medians, not verified payroll survey results. The sample sizes and category definitions must be displayed with the benchmark. Where a Lytmoz role does not match a source category exactly, the selected category is a proxy and must be labelled as such.

### Proposed initial role mapping

| Lytmoz planning role | Monthly planning amount | Benchmark mapping |
|---|---:|---|
| Software / Web Engineer | GH₵9,750 | ICT & Software |
| Systems / Product Architect | GH₵10,500 | Technology & Digital |
| Project / Delivery Manager | GH₵9,000 | Product, Project & Programme Management |
| UI / UX / Visual Designer | GH₵4,500 | Creative & Design |
| Digital Marketing Specialist | GH₵4,500 | Sales, Marketing & Customer Experience |
| Sales / Business Development | GH₵4,500 | Sales, Marketing & Customer Experience |
| Finance / Administration | GH₵4,000 | Business, Finance & Administration |

The role mapping is a management planning choice based on the closest available category, not a claim that every role in the category earns the median.

### Productive-hours assumption

For initial modelling only, use **120 productive hours per person per month** (6 productive hours × 20 working days). This is a replaceable planning assumption, not a source-reported Ghana standard.

Initial internal hourly planning cost = monthly planning amount ÷ productive hours.

The resulting illustrative hourly rates are:
- Software / Web Engineer: GH₵81.25
- Systems / Product Architect: GH₵87.50
- Project / Delivery Manager: GH₵75.00
- UI / UX / Visual Designer: GH₵37.50
- Digital Marketing Specialist: GH₵37.50
- Sales / Business Development: GH₵37.50
- Finance / Administration: GH₵33.33

The planner must show the monthly amount, productive-hours assumption, calculated hourly amount, benchmark source, sample size, benchmark date and assumption status together. It must permit the owner to edit every value and reset to the initial baseline.

Employer statutory contributions, benefits, paid leave, equipment and other employment costs are not silently assumed to be zero. Provide separate configurable cost additions. Keep them at **Not configured** until verified against the applicable Ghana rules and Lytmoz's chosen employment terms. Do not claim the planning baseline is a fully loaded payroll cost.

For contractors, use the actual agreed fee or approved contractor rate. For owner labour, use the selected role's economic replacement rate even if no cash salary is currently paid. Do not set founder labour to zero merely because the founder is unpaid.

## 4. Cost engine

For each task:

**Task labour cost = estimated or actual hours × effective hourly role cost**

For each service estimate:

**Delivery cost = task labour cost + direct project expenses + allocated overhead**

**Minimum commercial price = delivery cost + required contribution**

If management chooses a target gross margin instead:

**Price = delivery cost ÷ (1 − target gross margin)**

The interface must distinguish contribution, markup and gross margin. It must not apply a margin percentage as though it were a markup percentage.

### Labour rules
- Salaried role: monthly employment cost divided by practical productive hours, multiplied by task hours.
- Daily engagement: approved daily rate multiplied by days.
- Hourly engagement: approved hourly rate multiplied by hours.
- Contractor: agreed fee, with any separately chargeable expense shown once.
- Owner: approved economic replacement rate multiplied by time.
- No rate or task effort: flag as incomplete; never silently use zero.

### Direct expenses
Capture project-specific hosting, domain, licence, plugin, API, contractor, transport, payment and other costs. Each item must have amount, currency, recurrence, source/evidence, payer and allocation method. Annual or reusable licences must be allocated consistently. Costs already included in a contractor fee or another unit cost must not be counted twice.

### Overhead
Maintain a separately approved monthly overhead pool and an allocation basis. The initial recommended method is overhead per productive delivery hour:

**Overhead rate = monthly allocable overhead ÷ practical productive delivery hours**

**Project overhead = overhead rate × project delivery hours**

Do not include direct project costs in overhead. Do not include labour twice. If overhead evidence is missing, show the result as a partial cost, not a complete minimum price.

### Monthly care
Care is a separate recurring service with its own tasks, labour hours, direct recurring expenses, overhead allocation and contribution policy. The service definition must specify included updates, fixes, small changes, response expectations, exclusions, usage limits and treatment of new features. Do not promise new features or reports unless explicitly costed and included.

## 5. Editable assumptions and reset controls

The owner can manage the rate card and cost assumptions from App 67:
- Add, edit, activate, retire and version role rates.
- Change productive hours and employer-cost additions.
- Set engagement basis and currency.
- Set overhead pool and allocation basis.
- Set required contribution or target margin policy.
- Set service task estimates and recurring care limits.
- Reset selected assumptions or the full planning baseline to the original Lytmoz defaults.

Every change records author, timestamp, reason, previous value, new value and effective date. A reset creates a new version; it must not erase history.

Approved estimates and issued quotations retain their original rate, scope, formula and assumption snapshots. New rates apply to new estimates unless the owner explicitly creates a revised quote. Historical plans must never be silently recalculated.

## 6. Quote and publication controls

The existing public Launch references (USD 600 setup, USD 30/month care and 50% deposit) are comparison references only. They are not approved price decisions.

The planner must:
- Compare the calculated price floor with the current public reference.
- Show the difference and explain which inputs drive it.
- Flag a reference price below the cost floor.
- Keep labour rates, hours, internal expenses, overhead and margin private.
- Publish only owner-approved service names, scope, public price, payment terms and care inclusions through the approved website catalogue workflow.
- Never update the public website automatically when a rate or assumption changes.

## 7. Plan status and evidence labels

Every input and output must be labelled as one of:
- **Verified actual:** supported by approved business records.
- **External benchmark:** published third-party market evidence.
- **Lytmoz planning assumption:** owner-approved provisional value.
- **Estimate:** forecast effort or expense awaiting actual evidence.
- **Calculated:** formula result based on the displayed inputs.
- **Missing / stale:** insufficient evidence to use safely.

A plan can be mathematically costed using assumptions, but its confidence must remain provisional until actual delivery evidence is available.

## 8. Required interface sections

1. **Service & scope** — package, deliverables, acceptance criteria, exclusions and revisions.
2. **Work breakdown** — tasks, role, estimated/actual hours and completion evidence.
3. **Labour rate card** — monthly, daily and hourly costs, productive-hours assumptions and history.
4. **Direct expenses** — one-off and recurring project costs with evidence.
5. **Overhead** — allocable pool, allocation basis and rate.
6. **Care plan** — recurring scope and monthly delivery cost.
7. **Price result** — delivery cost, minimum price, contribution, margin and public-price comparison.
8. **Approval & quote history** — versions, approver, issue date and locked inputs.
9. **Actuals review** — estimated versus actual labour, expenses and margin.

Keep the default view concise and progressive. Expose detailed calculations and evidence on demand. Follow the existing HQ design system and responsive behaviour.

## 9. Acceptance tests

- The initial role rate card loads with every value marked as a provisional planning benchmark.
- Editing productive hours recalculates hourly rates without changing monthly salary assumptions.
- Changing a role rate affects new estimates, not previously approved quotes.
- The same task cannot be costed twice through overlapping role or overhead entries.
- Missing labour rates, task hours, expenses or overhead are visible and never silently treated as zero.
- Contractor fees and owner economic labour are supported as separate engagement types.
- Care is costed independently from setup delivery.
- The calculator distinguishes contribution, markup and gross margin.
- A quote below the cost floor is flagged.
- Reset creates a new auditable version and preserves previous versions.
- Internal cost data is never included in public website payloads.
- No public price, invoice, payment, purchase or staff assignment is changed without explicit owner approval.

## 10. Build gates

**Gate 1 — calculation engine:** implement and test deterministic, currency-aware calculations using decimal-safe money arithmetic.

**Gate 2 — private configuration:** store rate cards and planning assumptions in an owner-permissioned configuration source, not in public website files or public repository seed data.

**Gate 3 — App 67 workflow:** integrate this workflow into the existing Budgets & Forecasting app and reuse existing projects, timesheets and expense sources where contracts are confirmed.

**Gate 4 — quote and website integration:** publish only approved public service catalogue fields after the cost floor, scope and care definition have been approved.

No production database schema or website price changes are authorised by this design document alone.
